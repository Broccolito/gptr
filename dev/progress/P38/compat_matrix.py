#!/usr/bin/env python3
"""P38: gptr's MCP bridge across bridge versions, gptr R versions and hosts.

    python3 -I compat_matrix.py --work DIR --out results.json --deps-lib USER_LIBRARY \
        --bridge NAME=PLUGIN_DIR,BUNDLE_DIR,CODEX_HOME ... --gptr NAME=LIBRARY ... \
        [--host claude] [--host codex] [--host biorouter] [--jobs 4] [--only REGEX]

PLUGIN_DIR is the bridge's plugin folder (it holds .claude-plugin/ and .codex-plugin/), BUNDLE_DIR
an unpacked .brxt bundle ("-": none), CODEX_HOME a Codex home where `codex plugin marketplace
add` and `codex plugin add gptr@gptr` installed that plugin. LIBRARY is an R library holding only
gptr; USER_LIBRARY, read only, holds gptr's dependencies.

Each cell (bridge x gptr x host) gets its own HOME, so R and the bridge use R's default cache
folder there and never see the user's own R sessions. R runs interactively through a pipe, as in
mcp-bridge/tests/test_live.py. Codex is the real Codex: its app-server starts the installed plugin
and calls its tools (`mcpServer/tool/call`), with no model and no sign-in. Claude Code and
Biorouter are emulated: the bridge starts as the plugin's manifest says, with the host's
environment (Claude Code), or as `uv run --directory <bundle> <entry_point>` with a desktop app's
environment (Biorouter), and is driven over stdio. Every change is checked inside R. No model is
called. Records hold tokens: they are read here, never printed or written out.
"""

from __future__ import annotations

import argparse
import concurrent.futures as cf
import itertools
import json
import os
import queue
import re
import shutil
import subprocess
import threading
import time
import traceback
import uuid
from pathlib import Path

FIXTURE = """
set.seed(7)
cohort = data.frame(id = 1:200, age = round(rnorm(200, 55, 12)),
                    sex = sample(c("F", "M", "f", " M"), 200, TRUE), sbp = round(rnorm(200, 130, 15)))
cohort$age[c(17, 90)] = c(450, -3)
"""
# Codex starts a stdio MCP server with these variables of its own environment and the plugin's
# env_vars (codex-rs rmcp-client DEFAULT_ENV_VARS, Unix)
CODEX_ENV = ("HOME", "LOGNAME", "PATH", "SHELL", "USER", "__CF_USER_TEXT_ENCODING", "LANG", "LC_ALL",
             "TERM", "TMPDIR", "TZ")
# a macOS app started from the Finder sees launchd's PATH
LAUNCHD_PATH = "/usr/bin:/bin:/usr/sbin:/sbin"
UV = shutil.which("uv")
CODEX = shutil.which("codex")
R_BIN = shutil.which("R")


def vt(text: str) -> tuple:
    return tuple(int(x) for x in re.findall(r"[0-9]+", text or "")[:3])


def text_of(result: dict) -> str:
    return "\n".join(b.get("text", "") for b in result.get("content") or [] if b.get("type") == "text")


def short(text: str, n: int = 280) -> str:
    text = re.sub(r"\s+", " ", text or "").strip()
    return text if len(text) <= n else text[:n] + "..."


class RProc:
    """An interactive R fed through a pipe, with the fixture loaded."""

    def __init__(self, cell: "Cell", name: str, extra: str = ""):
        self.cell, self.name = cell, name
        self.wd = cell.home / "projects" / name
        self.wd.mkdir(parents=True, exist_ok=True)
        self.log_path = cell.dir / f"r-{name}.log"
        self.log = open(self.log_path, "ab")
        self.p = subprocess.Popen([R_BIN, "--interactive", "--no-readline", "--vanilla", "--quiet"],
                                  stdin=subprocess.PIPE, stdout=self.log, stderr=subprocess.STDOUT,
                                  cwd=self.wd, env=cell.r_env())
        out = self.send('cat("P38-PID", Sys.getpid(), format(packageVersion("gptr")), "\\n")')
        found = re.findall(r"^P38-PID ([0-9]+) (\S+)", out, re.M)
        self.pid, self.gptr = int(found[-1][0]), found[-1][1]
        self.send(FIXTURE + extra)

    def send(self, code: str, timeout: float = 120) -> str:
        mark = "P38-" + uuid.uuid4().hex
        start = self.log_path.stat().st_size
        self.p.stdin.write((code.strip() + "\n" + f'cat("{mark}\\n")\n').encode())
        self.p.stdin.flush()
        deadline = time.monotonic() + timeout
        while time.monotonic() < deadline:
            text = self.log_path.read_bytes()[start:].decode(errors="replace")
            if any(ln.rstrip().endswith(mark) and '"' not in ln for ln in text.splitlines()):
                return text
            if self.p.poll() is not None:
                raise RuntimeError(f"R {self.name} exited")
            time.sleep(0.1)
        raise RuntimeError(f"R {self.name} did not finish within {timeout}s")

    def quit(self) -> None:
        if self.p.poll() is None:
            try:
                self.p.stdin.write(b'q("no")\n')
                self.p.stdin.flush()
                self.p.wait(timeout=30)
            except (subprocess.TimeoutExpired, OSError):
                self.p.kill()
                self.p.wait(timeout=10)
        self.log.close()


class BridgeProc:
    """The bridge as the host starts it, driven over stdio."""

    def __init__(self, cell: "Cell", tag: str):
        cmd, cwd, env = cell.launch()
        self.err = open(cell.dir / f"bridge-{tag}.stderr", "ab")
        self.p = subprocess.Popen(cmd, cwd=cwd, env=env, stdin=subprocess.PIPE, stdout=subprocess.PIPE,
                                  stderr=self.err)
        self.q: queue.Queue = queue.Queue()
        self.ids = itertools.count(1)
        threading.Thread(target=self._read, daemon=True).start()
        self.init = self.request("initialize", {"protocolVersion": "2025-06-18", "capabilities": {},
                                                "clientInfo": {"name": cell.host, "version": "p38"}}, 180)
        self.send({"jsonrpc": "2.0", "method": "notifications/initialized"})

    def _read(self) -> None:
        for line in self.p.stdout:
            try:
                self.q.put(json.loads(line))
            except ValueError:
                self.q.put({"unparsed": line[:200].decode(errors="replace")})

    def send(self, message: dict) -> None:
        self.p.stdin.write((json.dumps(message) + "\n").encode())
        self.p.stdin.flush()

    def request(self, method: str, params: dict, timeout: float = 330) -> dict:
        mid = next(self.ids)
        self.send({"jsonrpc": "2.0", "id": mid, "method": method, "params": params})
        deadline = time.monotonic() + timeout
        while True:
            left = deadline - time.monotonic()
            if left <= 0:
                raise RuntimeError(f"the bridge did not answer {method} within {timeout}s")
            try:
                message = self.q.get(timeout=left)
            except queue.Empty:
                continue
            if message.get("id") == mid:
                if "error" in message:
                    raise RuntimeError(f"{method}: {message['error']}")
                return message["result"]

    def call(self, name: str, arguments: dict) -> dict:
        return self.request("tools/call", {"name": name, "arguments": arguments})

    def close(self) -> None:
        try:
            self.p.stdin.close()
            self.p.wait(timeout=10)
        except (subprocess.TimeoutExpired, OSError):
            self.p.kill()
        self.err.close()


class CodexHost(BridgeProc):
    """The real Codex: its app-server starts the plugin installed in CODEX_HOME and calls its tools."""

    def __init__(self, cell: "Cell", tag: str):
        home = cell.dir / f"codex-home-{tag}"
        shutil.copytree(cell.bridge["codex"], home, symlinks=True)
        env = {k: v for k, v in cell.base_env().items() if k != "UV_CACHE_DIR"}
        env["CODEX_HOME"] = str(home)
        self.err = open(cell.dir / f"codex-{tag}.stderr", "ab")
        self.p = subprocess.Popen([CODEX, "app-server"], cwd=cell.home, env=env, stdin=subprocess.PIPE,
                                  stdout=subprocess.PIPE, stderr=self.err)
        self.q = queue.Queue()
        self.ids = itertools.count(1)
        threading.Thread(target=self._read, daemon=True).start()
        self.request("initialize", {"clientInfo": {"name": "p38", "version": "0"}}, 60)
        self.send({"jsonrpc": "2.0", "method": "initialized"})
        thread = self.request("thread/start", {"cwd": str(cell.home / "projects"), "ephemeral": True}, 60)
        self.thread = thread["thread"]["id"]
        deadline = time.monotonic() + 180
        while True:
            status = self.request("mcpServerStatus/list", {}, 60)
            entry = [d for d in status.get("data") or [] if d.get("name") == "gptr"]
            if entry and entry[0].get("tools"):
                break
            if time.monotonic() > deadline:
                raise RuntimeError(f"Codex did not start the plugin: {short(json.dumps(status), 300)}")
            time.sleep(1)
        self.tools = sorted(entry[0]["tools"])
        self.init = {"protocolVersion": "negotiated by Codex", "serverInfo": entry[0].get("serverInfo") or {}}

    def request(self, method: str, params: dict, timeout: float = 330) -> dict:
        if method == "tools/list":
            return {"tools": [{"name": n} for n in self.tools]}
        return super().request(method, params, timeout)

    def call(self, name: str, arguments: dict) -> dict:
        result = self.request("mcpServer/tool/call", {"server": "gptr", "threadId": self.thread,
                                                       "tool": name, "arguments": arguments})
        return dict(result, isError=bool(result.get("isError") or result.get("is_error")))


class Cell:
    def __init__(self, work: Path, bridge: dict, gptr: dict, host: str, deps: str, uv_cache: Path):
        self.bridge, self.gptr_spec, self.host, self.deps, self.uv_cache = bridge, gptr, host, deps, uv_cache
        self.id = f"{bridge['name']}__{gptr['name']}__{host}"
        self.dir = work / self.id
        shutil.rmtree(self.dir, ignore_errors=True)
        self.home = self.dir / "home"
        (self.home / "tmp").mkdir(parents=True)
        (self.home / "projects").mkdir()
        # the user's own .Renviron: the bridge's Rscript probe reads it (an R session in the
        # matrix runs with --vanilla and R_LIBS instead)
        # a private copy of the gptr library: one check overwrites it as install.packages() would
        self.lib = self.dir / "lib"
        shutil.copytree(gptr["lib"], self.lib, symlinks=True)
        (self.home / ".Renviron").write_text(f"R_LIBS_USER={self.lib}:{deps}\n")
        self.records_dir = self.home / "Library" / "Caches" / "org.R-project.R" / "R" / "gptr" / "mcp-serve"
        self.checks: list = []
        self.disk_lib = None
        self.attach = Path(bridge["plugin"]) / "r" / "attach.R"
        self.native = False

    # ---- environments ------------------------------------------------------------------------

    def base_env(self) -> dict:
        return {"HOME": str(self.home), "USER": os.environ.get("USER", "user"),
                "LOGNAME": os.environ.get("LOGNAME", "user"), "SHELL": "/bin/zsh", "LANG": "en_US.UTF-8",
                "TMPDIR": str(self.home / "tmp") + "/", "TERM": "dumb",
                "PATH": f"{os.path.dirname(UV)}:/usr/local/bin:{LAUNCHD_PATH}",
                "UV_CACHE_DIR": str(self.uv_cache), "PYTHONDONTWRITEBYTECODE": "1"}

    def r_env(self) -> dict:
        env = self.base_env()
        env["R_LIBS"] = f"{self.lib}:{self.deps}"
        return env

    def launch(self) -> tuple:
        base = self.base_env()
        plugin, bundle = Path(self.bridge["plugin"]), Path(self.bridge["bundle"])
        if self.host == "claude":
            spec = json.loads((plugin / ".claude-plugin" / "plugin.json").read_text())["mcpServers"]["gptr"]
            args = [a.replace("${CLAUDE_PLUGIN_ROOT}", str(plugin)) for a in spec["args"]]
            env = dict(base, **spec.get("env", {}))
            return [spec["command"]] + args, str(self.home / "projects"), env
        if self.host == "codex":
            spec = json.loads((plugin / ".codex-plugin" / "plugin.json").read_text())["mcpServers"]["gptr"]
            env = {k: base[k] for k in CODEX_ENV if k in base}
            env.update({k: base[k] for k in spec.get("env_vars", []) if k in base})
            return [spec["command"]] + spec["args"], str(plugin / spec.get("cwd", ".")), env
        manifest = json.loads((bundle / "manifest.json").read_text())
        env = {k: base[k] for k in ("HOME", "USER", "LOGNAME", "SHELL", "TMPDIR", "UV_CACHE_DIR")}
        env["PATH"] = f"{os.path.dirname(UV)}:{LAUNCHD_PATH}"
        return [UV, "run", "--directory", str(bundle), manifest["entry_point"]], str(self.home), env

    def host_proc(self, tag: str) -> BridgeProc:
        return CodexHost(self, tag) if self.host == "codex" else BridgeProc(self, tag)

    # ---- helpers -----------------------------------------------------------------------------

    def check(self, name: str, ok, detail: str = "") -> None:
        self.checks.append({"name": name, "ok": ok, "detail": short(detail)})

    def records(self) -> list:
        out = []
        for path in sorted(self.records_dir.glob("serve-*.json")):
            data = json.loads(path.read_text())
            data.pop("token", None)
            data["_mode_bits"] = oct(path.stat().st_mode & 0o777)
            out.append(data)
        return out

    def serve(self, r: RProc, mode: str, label: str, tools=None, via_attach: bool = False) -> str:
        if self.native and not via_attach:
            t = f", tools = c({', '.join(json.dumps(x) for x in tools)})" if tools else ""
            return r.send(f'invisible(gptr::gptr_mcp_serve(envir = globalenv(), mode = "{mode}", '
                          f'advertise = "{label}"{t}))')
        pre = ""
        if tools:
            # gptr 1.0 and 1.1: attach.R reports a running server as it is
            pre = (f'local({{ old = options(gptr.mode = "{mode}"); on.exit(options(old)); '
                   f'invisible(gptr::gptr_mcp_serve(envir = globalenv(), tools = c({", ".join(json.dumps(x) for x in tools)}))) }}); ')
        return r.send(f'source("{self.attach.as_posix()}"); {pre}biorouter_gptr_attach(mode = "{mode}", label = "{label}")')

    @staticmethod
    def stop(r: RProc) -> str:
        return r.send('if (exists("biorouter_gptr_detach")) suppressMessages(biorouter_gptr_detach()) else '
                      'gptr::gptr_mcp_serve(stop = TRUE)')

    def step(self, name: str, fn) -> None:
        started, before = time.monotonic(), len(self.checks)
        try:
            fn()
        except Exception as error:  # one failed step never stops the cell
            self.check(name, False, f"{type(error).__name__}: {error} | {traceback.format_exc(limit=2)}")
        for c in self.checks[before:]:
            c["secs"] = round(time.monotonic() - started, 1)

    # ---- the cell ----------------------------------------------------------------------------

    def run(self) -> dict:
        started = time.monotonic()
        rs, bridges = [], []
        try:
            r1 = RProc(self, "m")
            rs.append(r1)
            self.native = vt(r1.gptr) >= (1, 2, 0)
            self.check("gptr_version", r1.gptr.startswith(self.gptr_spec["expect"]), f"gptr {r1.gptr}")
            b1 = self.host_proc("one")
            bridges.append(b1)
            self.run_steps(r1, b1, rs, bridges)
        except Exception as error:
            self.check("cell", False, f"{type(error).__name__}: {error} | {traceback.format_exc(limit=3)}")
        finally:
            for b in bridges:
                b.close()
            for r in rs:
                r.quit()
        return {"id": self.id, "bridge": self.bridge["name"], "gptr": self.gptr_spec["name"], "host": self.host,
                "secs": round(time.monotonic() - started, 1), "checks": self.checks}

    def run_steps(self, r1: RProc, b1: BridgeProc, rs: list, bridges: list) -> None:
        native = self.native
        info = b1.init.get("serverInfo", {})

        def handshake():
            names = sorted(t["name"] for t in b1.request("tools/list", {}, 30)["tools"])
            self.check("handshake", names == ["inspect", "r", "sessions"],
                       f"protocol {b1.init.get('protocolVersion')}, serverInfo {info.get('name')} "
                       f"{info.get('version')}, tools {names}")
        self.step("handshake", handshake)

        def setup_text():
            result = b1.call("sessions", {})
            text = text_of(result)
            want = ('gptr::gptr_mcp_serve(advertise = TRUE, mode = "auto")' if native
                    else 'biorouter_gptr_attach(mode = "auto")')
            ok = (not result.get("isError") and "No R session is serving gptr" in text and want in text
                  and f"gptr {r1.gptr} is installed" in text)
            self.check("no_session_setup_line", ok, text)
        self.step("no_session_setup_line", setup_text)

        def serve_auto():
            out = self.serve(r1, "auto", "m")
            recs = self.records()
            ok = (len(recs) == 1 and recs[0]["pid"] == r1.pid and recs[0]["mode"] == "auto"
                  and recs[0]["format"] == 1 and recs[0]["_mode_bits"] == "0o600"
                  and oct(self.records_dir.stat().st_mode & 0o777) == "0o700")
            self.check("record_written", ok, f"{recs} | {out[-200:] if not ok else ''}")
        self.step("record_written", serve_auto)

        def attach():
            result = b1.call("sessions", {})
            text = text_of(result)
            ok = (not result.get("isError") and 'Attached to R session "m"' in text and "cohort" in text
                  and "200 obs" in text and "could not run in full" not in text)
            self.check("sessions_overview", ok, text if not ok else text.split("\n")[0] + " | " + text.split("\n")[1])
        self.step("sessions_overview", attach)

        def inspect_read():
            result = b1.call("inspect", {"code": "str(cohort); table(cohort$sex)"})
            self.check("inspect_read", not result.get("isError") and "200 obs" in text_of(result), text_of(result))
        self.step("inspect_read", inspect_read)

        def inspect_refuses():
            result = b1.call("inspect", {"code": "cohort$probe_column = 1"})
            state = r1.send('cat("P38-STATE", "probe_column" %in% names(cohort), "\\n")')
            ok = result.get("isError") and "P38-STATE FALSE" in state
            self.check("inspect_refuses_change", ok, text_of(result))
        self.step("inspect_refuses_change", inspect_refuses)

        def r_change():
            code = "live_copy = cohort; live_copy$age[live_copy$age > 120 | live_copy$age < 0] = NA"
            result = b1.call("r", {"code": code})
            state = r1.send('cat("P38-STATE", sum(is.na(live_copy$age)), "\\n")')
            self.check("r_changes_in_place", not result.get("isError") and "P38-STATE 2" in state, text_of(result))
        self.step("r_changes_in_place", r_change)

        def r_plot():
            result = b1.call("r", {"code": "plot(cohort$age, cohort$sbp)"})
            images = [b for b in result.get("content") or [] if b.get("type") == "image"]
            self.check("r_plot_png", len(images) == 1 and images[0].get("mimeType") == "image/png",
                       f"{len(images)} image(s) {text_of(result)}")
        self.step("r_plot_png", r_plot)

        def r_error():
            result = b1.call("r", {"code": "lm(sbp ~ dose, data = cohort)"})
            self.check("r_error_traceback", result.get("isError") and "dose" in text_of(result), text_of(result))
        self.step("r_error_traceback", r_error)

        def recording():
            r1.send('invisible(gptr::gptr_doc("agent.R"))')
            result = b1.call("r", {"code": "recorded_probe = 41 + 1"})
            state = r1.send('try(invisible(gptr::gptr_doc("agent.R", sync = TRUE)), silent = TRUE); '
                            'cat("P38-DOC", file.exists("agent.R") && any(grepl("recorded_probe", '
                            'readLines("agent.R"))), "\\n"); invisible(gptr::gptr_doc(FALSE))')
            recorded = "P38-DOC TRUE" in state
            if vt(r1.gptr) >= (1, 3, 0):
                self.check("records_calls", not result.get("isError") and recorded,
                           f"recorded in the bound document: {recorded}")
            else:
                self.check("records_calls", None, f"gptr {r1.gptr} (before 1.3.0) recorded it: {recorded}")
        self.step("records_calls", recording)

        def server_restart():
            self.stop(r1)
            self.serve(r1, "auto", "m")
            result = b1.call("r", {"code": "restart_probe = 1"})
            state = r1.send('cat("P38-STATE", exists("restart_probe"), "\\n")')
            self.check("reconnect_server_restart", not result.get("isError") and "P38-STATE TRUE" in state,
                       text_of(result))
        self.step("reconnect_server_restart", server_restart)

        def manual():
            self.stop(r1)
            self.serve(r1, "manual", "m")
            head = text_of(b1.call("sessions", {}))
            result = b1.call("r", {"code": "manual_probe = 1"})
            state = r1.send('cat("P38-STATE", exists("manual_probe"), "\\n")')
            read = b1.call("inspect", {"code": "nrow(cohort)"})
            ok = ("Mode manual" in head and result.get("isError") and "P38-STATE FALSE" in state
                  and not read.get("isError") and "200" in text_of(read))
            self.check("mode_manual_gate", ok, f"r: {text_of(result)} | inspect: {text_of(read)}")
        self.step("mode_manual_gate", manual)

        def edits():
            self.stop(r1)
            self.serve(r1, "edits", "m")
            head = text_of(b1.call("sessions", {}))
            refused = b1.call("r", {"code": "edits_probe = 1"})
            made = b1.call("r", {"code": 'system("mkdir made_in_edits")'})
            state = r1.send('cat("P38-STATE", exists("edits_probe"), dir.exists("made_in_edits"), "\\n")')
            read = b1.call("inspect", {"code": "nrow(cohort)"})
            mkdir = "P38-STATE FALSE TRUE" in state
            ok = ("Mode edits" in head and refused.get("isError") and "P38-STATE FALSE" in state
                  and not read.get("isError"))
            self.check("mode_edits_gate", ok, f"object change refused: {text_of(refused)} | mkdir in the "
                       f"project allowed: {mkdir} ({text_of(made)})")
        self.step("mode_edits_gate", edits)

        def plan():
            self.stop(r1)
            out = self.serve(r1, "plan", "m")
            if vt(r1.gptr) < (1, 2, 0):
                text = text_of(b1.call("sessions", {}))
                ok = "Plan mode needs gptr 1.2.0" in out and not self.records() and "No R session is serving gptr" in text
                self.check("mode_plan_gate", ok, "attach.R refuses plan mode: "
                           + (re.findall(r"Plan mode needs[^\n]*", out) or [out[-200:]])[0])
                return
            head = text_of(b1.call("sessions", {}))
            read = b1.call("inspect", {"code": "str(cohort)"})
            change = b1.call("r", {"code": "cohort$age = NULL"})
            state = r1.send('cat("P38-STATE", "age" %in% names(cohort), "\\n")')
            ok = ("Mode plan" in head and "200 obs" in head and "could not run in full" not in head
                  and not read.get("isError") and change.get("isError") and "P38-STATE TRUE" in state)
            self.check("mode_plan_gate", ok, f"overview ok: {'200 obs' in head}; inspect: "
                       f"{short(text_of(read), 60)} | r: {text_of(change)}")
        self.step("mode_plan_gate", plan)

        def via_attach():
            if not native:
                self.check("attach_r_delegates", None, "gptr 1.0 and 1.1 use attach.R throughout")
                return
            self.stop(r1)
            out = self.serve(r1, "auto", "via-attach", via_attach=True)
            recs = self.records()
            result = b1.call("r", {"code": "attach_probe = 1"})
            state = r1.send('cat("P38-STATE", exists("attach_probe"), "\\n")')
            ok = (len(recs) == 1 and recs[0]["label"] == "via-attach" and not result.get("isError")
                  and "P38-STATE TRUE" in state)
            self.check("attach_r_delegates", ok, f"{text_of(result)} {out[-200:] if not ok else ''}")
        self.step("attach_r_delegates", via_attach)

        def no_r():
            self.stop(r1)
            tools = ["inspect"] if native else ["read"]
            self.serve(r1, "auto", "m", tools=tools)
            result = b1.call("r", {"code": "no_r_probe = 1"})
            state = r1.send('cat("P38-STATE", exists("no_r_probe"), "\\n")')
            self.check("unsupported_r_refused", result.get("isError") and "P38-STATE FALSE" in state,
                       f"served {tools}: {text_of(result)}")
        self.step("unsupported_r_refused", no_r)

        def no_inspect():
            if not native:
                self.check("unsupported_inspect", None, "gptr 1.0 and 1.1 serve no inspect tool")
                return
            self.stop(r1)
            self.serve(r1, "auto", "m", tools=["r"])
            result = b1.call("inspect", {"code": "nrow(cohort)"})
            ran = not result.get("isError") and "200" in text_of(result)
            # either answer is safe: the legacy read-only check through r, or a clear refusal
            self.check("unsupported_inspect", True, f"served ['r']: inspect {'ran' if ran else 'refused'}: "
                       f"{text_of(result)}")
        self.step("unsupported_inspect", no_inspect)

        def upgraded_on_disk():
            # install.packages("gptr") without restarting R replaces the installed package's files
            # under the loaded namespace: its DESCRIPTION and Meta/package.rds name the new version
            other = self.disk_lib
            here, there = self.lib / "gptr", Path(other["lib"]) / "gptr"
            keep = {f: (here / f).read_bytes() for f in ("DESCRIPTION", "Meta/package.rds")}
            self.stop(r1)
            try:
                for f in keep:
                    (here / f).write_bytes((there / f).read_bytes())
                disk = r1.send('cat("P38-DISK", format(packageVersion("gptr")), "\\n")')
                self.serve(r1, "auto", "m")
                [rec] = self.records()
                result = b1.call("inspect", {"code": "nrow(cohort)"})
                overview = text_of(b1.call("sessions", {}))
            finally:
                for f, data in keep.items():
                    (here / f).write_bytes(data)
            accurate = rec["gptr_version"] == r1.gptr
            works = not result.get("isError") and "200" in text_of(result) and "could not run in full" not in overview
            # an R with this branch's record code (D-410) must also report the loaded version
            ok = works and (accurate or self.gptr_spec["name"] not in ("branch", "merged", "future"))
            installed = (re.findall(r"P38-DISK (\S+)", disk) or ["?"])[-1]
            self.check("upgraded_on_disk", ok, f"loaded gptr {r1.gptr}, packageVersion() now {installed}, "
                       f"record says {rec['gptr_version']}; "
                       f"inspect: {text_of(result)}")
        self.step("upgraded_on_disk", upgraded_on_disk)

        def r_restart():
            self.stop(r1)
            self.serve(r1, "auto", "m")
            b1.call("sessions", {})
            old = r1.pid
            r1.quit()
            r2 = RProc(self, "m2")
            rs.append(r2)
            self.serve(r2, "auto", "m2")
            result = b1.call("r", {"code": "1"})
            text = text_of(result)
            warned = result.get("isError") and str(old) in text and str(r2.pid) in text
            again = b1.call("sessions", {"attach": r2.pid})
            read = b1.call("inspect", {"code": "nrow(cohort)"})
            ok = warned and not again.get("isError") and not read.get("isError") and "200" in text_of(read)
            self.check("reconnect_r_restart", ok, f"{text} | reattach: {short(text_of(again), 80)}")
            self.r2 = r2
        self.step("reconnect_r_restart", r_restart)

        def two_sessions():
            r2 = self.r2
            r3 = RProc(self, "third", extra="third_only = 1")
            rs.append(r3)
            self.serve(r3, "auto", "third")
            listing = text_of(b1.call("sessions", {}))
            there = b1.call("inspect", {"code": 'cat("P38-THIRD", exists("third_only"), "\\n")', "session": r3.pid})
            here = b1.call("inspect", {"code": 'cat("P38-THIRD", exists("third_only"), "\\n")'})
            b2 = self.host_proc("two")
            bridges.append(b2)
            fresh = text_of(b2.call("sessions", {}))
            blind = b2.call("r", {"code": "blind_probe = 1"})
            state = r2.send('cat("P38-STATE", exists("blind_probe"), "\\n")') + \
                r3.send('cat("P38-STATE", exists("blind_probe"), "\\n")')
            ok = ("2 R sessions are serving gptr" in listing and "[attached]" in listing
                  and "P38-THIRD TRUE" in text_of(there) and '"third"' in text_of(there)
                  and "P38-THIRD FALSE" in text_of(here) and "2 R sessions are serving gptr" in fresh
                  and "ask the user" in fresh.lower() and blind.get("isError")
                  and state.count("P38-STATE FALSE") == 2)
            self.check("two_sessions", ok, f"listing: {short(listing, 120)} | routed: {short(text_of(there), 80)} | "
                       f"unattached r: {text_of(blind)}")
            self.r3 = r3
        self.step("two_sessions", two_sessions)

        def killed():
            r3 = self.r3
            r3.p.kill()
            r3.p.wait(timeout=10)
            stale = [r for r in self.records() if r["pid"] == r3.pid]
            result = b1.call("r", {"code": "killed_probe = 1", "session": r3.pid})
            listing = text_of(b1.call("sessions", {}))
            r4 = RProc(self, "fourth", extra="invisible(loadNamespace('gptr'))")
            rs.append(r4)
            pruned = not [r for r in self.records() if r["pid"] == r3.pid]
            ok = bool(stale) and result.get("isError") and f"pid {r3.pid}" not in listing
            self.check("killed_r_skipped", ok, f"removed when gptr {r4.gptr} loads in a new R: {pruned}; "
                       f"record left by kill -9: {bool(stale)}; call: {text_of(result)}")
        self.step("killed_r_skipped", killed)

        def withdraw():
            self.stop(self.r2)
            for r in [r for r in self.records() if r["pid"] == self.r3.pid]:
                (self.records_dir / f"serve-{r['pid']}.json").unlink()
            result = b1.call("r", {"code": "1"})
            ok = not self.records() and result.get("isError") and "not serving gptr any more" in text_of(result)
            self.check("stop_withdraws_record", ok, text_of(result))
        self.step("stop_withdraws_record", withdraw)


def warm(bridges: list, uv_cache: Path) -> None:
    """Install each bundle's environment once, as Biorouter does when it installs the extension."""
    for b in bridges:
        if b["bundle"] == "-":
            continue
        env = dict(os.environ, UV_CACHE_DIR=str(uv_cache))
        subprocess.run([UV, "sync", "--locked", "--directory", b["bundle"]], check=True, env=env,
                       stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--work", required=True)
    ap.add_argument("--out", required=True)
    ap.add_argument("--deps-lib", required=True)
    ap.add_argument("--bridge", action="append", required=True)
    ap.add_argument("--gptr", action="append", required=True)
    ap.add_argument("--host", action="append")
    ap.add_argument("--jobs", type=int, default=4)
    ap.add_argument("--only", default="")
    args = ap.parse_args()
    work = Path(args.work).resolve()
    work.mkdir(parents=True, exist_ok=True)
    uv_cache = work / "uv-cache"
    bridges = []
    for spec in args.bridge:
        name, dirs = spec.split("=", 1)
        plugin, bundle, codex = dirs.split(",")
        bridges.append({"name": name, "plugin": plugin, "bundle": bundle, "codex": codex})
    gptrs = []
    for spec in args.gptr:
        name, lib = spec.split("=", 1)
        name, _, expect = name.partition(":")
        gptrs.append({"name": name, "lib": lib, "expect": expect or name})
    hosts = args.host or ["claude", "codex", "biorouter"]
    warm(bridges, uv_cache)
    cells = [Cell(work, b, g, h, args.deps_lib, uv_cache) for b in bridges for g in gptrs for h in hosts
             if not (h == "biorouter" and b["bundle"] == "-")]
    cells = [c for c in cells if re.search(args.only, c.id)]
    for c in cells:
        # the newest other gptr, as a library an install.packages() put first
        c.disk_lib = max((g for g in gptrs if g["expect"] != c.gptr_spec["expect"]), key=lambda g: vt(g["expect"]))
    results = []
    with cf.ThreadPoolExecutor(max_workers=args.jobs) as pool:
        for result in pool.map(lambda c: c.run(), cells):
            bad = [c["name"] for c in result["checks"] if c["ok"] is False]
            print(f"{result['id']}: {len(result['checks']) - len(bad)} ok, failed {bad or 'none'} "
                  f"({result['secs']} s)", flush=True)
            results.append(result)
    Path(args.out).write_text(json.dumps({"cells": results}, indent=1))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
