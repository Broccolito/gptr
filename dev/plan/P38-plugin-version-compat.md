# P38 Plugins across gptr versions (2026-12-04)

**Goal:** the Claude Code plugin, the Codex plugin and Biorouter's gptr Agent keep working whatever
gptr R package the user's session runs, older or newer than the plugin, and refuse only what that
session cannot do, with a message that says so. The maintainer (2026-12-04): the plugins "must not
depend on the exact gptr R version ... The plugin finds the best match and keeps working, and only
operations the R side cannot support are refused, with a clear message." The next release, chosen by
the maintainer on 2026-12-04: 1.5.0 for both the R package and the bridge, released apart
(D-426, CLAUDE.md "Release policy"); the bump happens once, at integration.

The survey of 2026-12-04 (main f68ec74f, bridge 1.4.0 from PR #134): the bridge negotiates the MCP
protocol, checks the tools the record lists and the server's `tools/list`, reads record format 1
only, and gates on the gptr version in two places where no capability shows it: the read-only
check through `r` for gptr 1.0 and 1.1 (no `inspect` tool) and plan mode before 1.2.0. gptr 1.0
to 1.3.2 answer the same four legacy protocol versions; `R/mcp-server.R` is unchanged since 1.3.0.
The reverse pairing (the published bridge 1.3.1 against R from main) was planned in the campaign
receipts and never run. CI runs the bridge against this checkout's gptr and CRAN's current one
only. Both the record (`mcp_client_info()`) and `r/attach.R` report `utils::packageVersion("gptr")`,
which after `install.packages("gptr")` without a restart names the installed files, not the gptr
that runs.

**Authority:** this plan adds:

| D | Rule | Amends |
|---|---|---|
| D-410 | the discovery record, `r/attach.R`'s record and gptr's MCP `serverInfo`/`clientInfo` name the gptr that runs (its namespace version), not the one installed since | P34's discovery record (`R/mcp-server.R`), `r/attach.R` |
| D-411 | CI runs the live bridge tests against every published gptr (1.0.0, 1.1.0 and 1.3.0 from CRAN, 1.2.0 from its tag) and the published legacy bridge (v1.3.1) against this checkout's gptr; the P38 matrix is rerun before each bridge or R release | `.github/workflows/mcp-bridge.yaml` |

Next free decision in this plan's range: D-412.

**Depends on:** P34, PR #134. **Milestone:** 1.5.0. **Siblings:** P37 (directory listings) owns
the manifests and the plugin launcher; its launcher (`uv run --locked --script server.py`) is a
column of the final matrix.

## Global constraints

`dev/plan/00-conventions.md` in full. No new Imports. The record stays `format = 1`, its path,
fields and mode values unchanged (Biorouter's GptrAgent parses it); the per-serve nonce is a
proposal for the maintainer, not code. Old gptr versions install only into isolated libraries.
The matrix runs offline (no model; Codex's app-server calls the plugin's tools without one) and
never reads the user's own R sessions: each cell has its own HOME.

## Tasks

1. **The matrix.** `dev/progress/P38/compat_matrix.py` runs bridge {1.3.1 (the published
   `gptragent-1.3.1.brxt`, sha256 446e76bf...), 1.4.0 (`gptr-1.4.0.brxt`, a667a370...), this
   branch} x gptr {1.0.0, 1.1.0, 1.3.0 (CRAN archive), 1.2.0 (tag), main} x host {Claude Code,
   Codex, Biorouter}. Checks: discovery and the setup line, the record, handshake and tool list,
   the overview, inspect, inspect refusing a change, r, plots, errors, recording, each mode's gate
   (auto, manual, edits, plan), a server restart, an R restart, two sessions, a killed R, an
   update installed under a running gptr, tools the session does not serve, and withdrawal.
   Evidence in `dev/progress/P38.md`. Commit: `test(mcp-bridge): P38 compatibility matrix`.
2. **The record names the gptr that runs (D-410), R side.** `mcp_client_info()` returns
   `getNamespaceVersion("gptr")`. Test: `test-mcp-advertise.R` (an installed version that differs
   does not reach the record). Commit: `fix(mcp): the discovery record names the gptr that runs`.
3. **The same in `r/attach.R` (D-410).** It is what the bridge reads for gptr 1.0 and 1.1, where
   a newer version in the record turned off the read-only check and the overview. Test:
   `test_attach.py` (a stub updated on disk under the loaded one). Commit:
   `fix(mcp-bridge): attach.R names the gptr that runs`.
4. **The release self-test's `gptr_mcp_serve()` stub** takes `mode` and `advertise`, and the
   expected example has the advertising lines. Commit: `test(release): the MCP example advertises`.
5. **CI (D-411).** A `live-versions` job in `mcp-bridge.yaml`; `R/mcp-client.R` joins its paths.
   Commit: `ci(mcp-bridge): live tests across published gptr and bridge versions`.
6. **The nonce proposal** for the maintainer: `dev/progress/P38/nonce-proposal.md`, costs and
   benefits, no code. Commit with task 7.
7. **Final matrix and report:** rerun with this branch's bridge and R, P37's launcher and a
   synthetic future gptr (9.0.0); record every cell in `dev/progress/P38.md`, the gaps left and a
   proposal for each. Commit: `docs(dev): P38 matrix, evidence and proposals`.
