# gptr: a coding agent in your R session

[gptr](https://github.com/Broccolito/gptr) is a coding agent that lives inside R. At the R
prompt, `peter()` works with the model you choose (Claude, OpenAI, Gemini, a private
OpenAI-compatible endpoint, a local Ollama model, or a Claude Code or Codex login) and the MCP
servers you add, under gptr's own permission and privacy settings. With a local model and local
tools, the whole workflow stays local.

This bridge lets you work through gptr from Claude Code, Codex or Biorouter, in an R session you
already have open: the agent inspects, analyses, plots and fixes the objects in memory without
reloading data. Every call passes gptr's permission checks, and gptr records the code that ran,
so the work can be replayed as a script. In Claude Code and Codex it is the plugin `gptr`; in
Biorouter, the extension gptr Agent.

Current version: **1.5.0** (release `bridge-v1.5.0`)
<!-- mcp-name: io.github.Broccolito/gptr -->

The bridge and the gptr R package share a version number at each joint release; a fix to only
one of them moves just its patch number.

## What you need

- R with the gptr package, 1.0 or later (`install.packages("gptr")`), and gptr's serving
  packages `httpuv`, `later` and `openssl`; plan mode needs gptr 1.2.0 or later, and recording
  1.3.0.
- [uv](https://docs.astral.sh/uv/) 0.5.23 or later on your `PATH`. It runs the bridge, a Python
  program with no dependencies, and downloads a Python 3.11 or later when your computer has none.
- An interactive R: RStudio, Positron, R.app or R in a terminal. gptr answers while R waits at its
  prompt, so Rscript, knitr, Quarto and Jupyter kernels do not work.
- An app that starts local MCP servers on your computer: Claude Code (terminal, IDE or the
  desktop app's Code tab), Codex or Biorouter. Claude's chat on the web, desktop or mobile does
  not start them, so the tools are not offered there.

## Serve your R session

In the R session you want the agent to work in, run one line. With gptr 1.2.0 or later:

```r
gptr::gptr_mcp_serve(advertise = TRUE, mode = "auto")
```

With gptr 1.0 or 1.1, use the helper in this folder (the `sessions` tool prints its full path on
your computer):

```r
source("<the bridge's folder>/r/attach.R"); biorouter_gptr_attach(mode = "auto")
```

With `mode = "auto"`, the default from gptr 1.3.0, the agent may change objects, and gptr still
refuses critical code (deleting the project or files outside it, `rm(list = ls())`, its own
configuration, reads of registered secrets). Serve with `mode = "manual"` to let the agent only
read the session. Stop serving with
`gptr::gptr_mcp_serve(stop = TRUE)` (or `biorouter_gptr_detach()`).

To keep a runnable record of the agent's work, bind a document first:
`gptr::gptr_doc("agent.R")`. Each `r` call that runs is written into it (read-only `inspect`
calls are not, and plan mode records nothing), and
`gptr::gptr_export("agent.R", "analysis.R")` turns it into a plain R script. Without a document,
the calls are kept on the session (`gptr::gptr_last()`), and `gptr::gptr_last() |> gptr::peter()`
continues from them.

## Install

### Claude Code

```bash
claude plugin marketplace add Broccolito/gptr
claude plugin install gptr@gptr
```

In a session: `/plugin marketplace add Broccolito/gptr`, then `/plugin install gptr@gptr`. Check
with `claude mcp list`, which shows `plugin:gptr:gptr ... Connected`. The tools are
`mcp__plugin_gptr_gptr__sessions`, `__inspect` and `__r`, and the skill is `gptr:gptr-live-r`.

### Codex

```bash
codex plugin marketplace add Broccolito/gptr
codex plugin add gptr@gptr
```

Start a new thread afterwards. Check with `codex mcp get gptr`. The plugin sets a tool timeout of
300 seconds, as Codex's default of 60 would cut long calls. Codex asks before each `r` call,
because the tool can change objects; `codex exec`, which has nobody to ask, refuses it unless
its approval settings allow the server's tools.

### Biorouter

Install **gptr Agent** from the BAAM marketplace, or from a downloaded bundle:

```bash
biorouter extension install gptragent.brxt
```

The legacy bundle is `gptragent.brxt` on [gptr v1.3.1](https://github.com/Broccolito/gptr/releases/tag/v1.3.1).
Named `gptr.brxt` bundles use explicitly pinned `bridge-vX.Y.Z` prereleases.

## Try it

To try it on sample data, run this in R before serving the session; the last line fails on
purpose:

```r
set.seed(37)
cohort = data.frame(id = 1:200, age = round(rnorm(200, 55, 12)), bmi = round(rnorm(200, 27, 4), 1),
                    group = sample(c("case", "control"), 200, TRUE))
cohort$bmi = as.character(cohort$bmi); cohort$bmi[3] = "27,4"
bmi_z = function(d) (d$bmi - mean(d$bmi)) / sd(d$bmi)
cohort$z = bmi_z(cohort)
```

Then ask in your own words, for example:

- "Summarise the data frames in my R session and suggest a first analysis."
- "`cohort$z = bmi_z(cohort)` fails in my R session. Fix it in place and rerun my call."
- "Fit a linear model of bmi on age and group in `cohort`, check its residuals and plot the fit."

The agent attaches with `sessions`, looks with `inspect`, changes objects with `r` and checks the
result.

## Tools

| Tool | What it does |
| --- | --- |
| `sessions` | Lists the R sessions gptr serves on this computer, attaches to one and returns an overview: R version, folder, packages, the objects in memory and the last traceback. One live session attaches by itself. With none, it returns the line to run in R. |
| `inspect` | Runs R code gptr classifies as read-only (risk level 0), such as `str(x)` or `summary(x)`. Anything else is refused without running. Marked read-only, so an agent's approval can run it without asking. |
| `r` | Runs any R code through gptr's permission gate in the mode the session was served with: changes in place, models, plots (returned as images) and fixes. Marked destructive, so an agent asks before it runs where its settings say so. |

The `gptr-live-r` skill tells the model how to work in a live session: look first, never reload,
change in place, fix from the traceback and verify.

## What it runs, reads and sends

- **Runs.** The bridge's own source, Python's standard library only. Claude Code and Codex start
  `uv run --locked --script server.py` in this folder, as the lockfile `server.py.lock` pins it;
  Biorouter starts the bundle's `gptragent` entry point with `uv run --directory <install
  folder>`, as `uv.lock` pins it. The first time, uv downloads a Python 3.11 or later if your
  computer has none. While no session record is found, the bridge runs `Rscript` at most once a minute,
  in a new empty folder, to ask R where its cache folder is.
- **Reads.** The discovery records gptr writes for the sessions it serves (below) and the
  folders that hold them, the path variables it needs to find them and `Rscript`, and nothing
  else of yours. The `Rscript` it runs reads your own `.Renviron`.
- **Sends.** Each call goes to one R session on a loopback address (`127.0.0.1`), with that
  session's bearer token. The
  R session runs the code. What the tools return (object summaries, printed output, plots) goes
  to your agent app, which sends it to the model you chose.
- **Never.** No account, telemetry or analytics, no other network connection, no change to your
  app's permission settings.

### How it finds your session

`gptr_mcp_serve(advertise = TRUE)` serves the session on `127.0.0.1` with a random port and a
192-bit bearer token, and writes them to a private discovery record:

```
tools::R_user_dir("gptr", "cache")/mcp-serve/serve-<pid>.json
```

The folder is private to you (0700 and the file 0600 on macOS and Linux; your user profile's
permissions on Windows), and gptr removes the record when the server
stops, when gptr is unloaded and when R exits; the next gptr load removes the record of an R that
was killed. The bridge looks for records in, in order:

1. `GPTR_MCP_DISCOVERY_DIR`, if you set it;
2. the folder R would use with the agent's environment (`R_USER_CACHE_DIR`, `XDG_CACHE_HOME` or
   the platform default);
3. the folder R reports for itself, asked with `Rscript` in a new empty folder (which reads your
   own `.Renviron`, never a project's, and runs no `.Rprofile`) at most once a minute while no
   session is found;
4. the platform default, because a desktop app started from the Finder or the Start menu does not
   see a shell's variables.

Codex passes a plugin only a few environment variables; the plugin forwards
`GPTR_MCP_DISCOVERY_DIR`, `GPTR_RSCRIPT` (or its earlier name `GPTRAGENT_RSCRIPT`), `R_USER_CACHE_DIR`
and `XDG_CACHE_HOME`.

It uses a record only when it is your own regular file with no group or other permissions (on
macOS and Linux) and names a loopback address. It talks to gptr with Python's `http.client`, never
through a proxy and never following a redirect. On Windows it never sends a signal to an R
process (signal 0 there would interrupt R); a refused connection tells it the server is gone.

## Privacy

The bridge collects nothing. It has no account, telemetry or analytics, and it connects only to
R sessions on your own computer. Its authors receive no data from it.

A live R session can hold anything, including clinical extracts. What the tools return is sent
by your agent app to the model you chose, under that provider's terms: Anthropic's for Claude
Code, OpenAI's for Codex. Serve only a session whose data you may share with that provider, or
serve with `mode = "manual"`. To keep the data with a private or local model, use gptr's own
agent in R, `peter()`, with that model. Biorouter's marketplace marks gptr Agent private: private models
(for example Versa, Llama Server or a local Ollama) can use it, and chats on public models do not
see its tools. A chat that uses it becomes private.

## Troubleshooting

- **`sessions` finds no session.** Run the serve line above in an interactive R that is waiting
  at its prompt. When your app was started from the Finder or the Start menu and R uses a custom
  cache folder, set `GPTR_MCP_DISCOVERY_DIR` for the app to the folder that holds `serve-<pid>.json`.
- **The server does not start** (`claude mcp list` or `codex mcp get gptr` shows it failed). Check
  `uv --version` in a terminal. An app started from the Finder or the Start menu may not see a
  `PATH` set in your shell profile; install uv with its standalone installer, or start the app
  from a terminal.
- **"unexpected argument '--script'".** Your uv is older than 0.4.19. Update it with
  `uv self update` or your package manager. A uv before 0.5.23 starts the bridge without
  checking `server.py.lock`; update it too.
- **A call times out.** R was busy. It may still be running the code: press Esc (RStudio,
  Positron, R.app) or Ctrl-C (R in a terminal) to stop it.
- **A call is refused.** gptr's mode does not allow it. The answer says what you can do; serve
  with another mode or run the code yourself at the R prompt.

## Limits

- R must be at its idle prompt. While R runs other code, a call waits; when it waits longer than
  the call's timeout (280 seconds at most, so that with its answer it stays under Biorouter's 300
  second limit), the answer says R may still be running it.
- Stopping the agent does not stop R code. Press Esc (RStudio, Positron, R.app) or Ctrl-C (R in a
  terminal) in R.
- Loopback only: an R session on another computer (HPC, RStudio Server) is not reached.
- gptr's classifier and an agent's own approvals prevent mistakes by a cooperative agent; neither
  is a security boundary.

## Support and security

Ask questions and report bugs at [github.com/Broccolito/gptr/issues](https://github.com/Broccolito/gptr/issues).
Report a security vulnerability privately with **Report a vulnerability** on the repository's
[Security tab](https://github.com/Broccolito/gptr/security), not in a public issue.

## Develop

The folder is part of the gptr repository and outside the R package. From `mcp-bridge/`:

```bash
uv sync --locked
uv run python -m unittest discover -s tests -v
uv run python scripts/build_brxt.py          # dist/gptragent.brxt and SHA256SUMS
uv run python scripts/build_brxt.py --name gptr --out dist-gptr   # the named bundle
GPTR_MCP_BRIDGE_LIVE=1 uv run python -m unittest tests.test_live -v   # needs R with gptr (macOS, Linux)
```

`scripts/version.py X.Y.Z` moves the bridge version across the manifests, Python package and this
README. Run `uv lock` to update the lockfile, and `uv lock --script server.py` when the header of
`server.py` changes. `DESCRIPTION` is the R package version. The named bundle uses the extension id
`gptr` (tools such as `gptr__r`) and keeps the `gptragent` entry point used by installed
configurations. Both bundles and both plugins run the same Python module. The release steps are in
[`dev/release/mcp-bridge.md`](https://github.com/Broccolito/gptr/blob/main/dev/release/mcp-bridge.md).

## Provenance and credits

Curated and organized by Wanjun Gu, Baranzini Lab, UCSF.
Made by the Baranzini Lab (Wanjun Gu, UCSF).

The bridge depends on the [gptr R package](https://github.com/Broccolito/gptr)
(gptr >=1.0, Apache-2.0). The R package is installed independently and is not
bundled with the bridge.

## Provenance and credits

Curated and organized by Wanjun Gu, Baranzini Lab, UCSF.
Made by the Baranzini Lab (Wanjun Gu, UCSF).

The bridge depends on the [gptr R package](https://github.com/Broccolito/gptr)
(gptr >=1.0, Apache-2.0). The R package is installed independently and is not
bundled with the bridge.

## Licence

Apache-2.0. See `LICENSE` and `NOTICE`.
