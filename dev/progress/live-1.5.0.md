# Live run of 1.5.0 in five front ends (2026-12-29)

`main` at d05a6f63, installed from source, on macOS with R 4.6. Model: `claude-cli/claude-haiku-5-5`;
the session and compaction checks also with `codex/default`; System 1 with `typesafe/jev-latest`.
Front ends: terminal, RStudio 2026.11.1, VS Code 1.151.1 (R extension 3.8.0), JupyterLab 4.7.0,
Jupyter Notebook 7.7.0.

| Check | Terminal | RStudio | VS Code | JupyterLab | Notebook |
|---|---|---|---|---|---|
| One-step setup; a refused key is not saved; a saved key comes before the environment | pass | pass | pass | pass | pass |
| Default System 1 model for `choices=` | pass | pass | pass | pass | pass |
| `.gptr/` and the R Markdown record after one question | pass | pass | pass | pass | pass |
| `gptr_source()` rebuilds without a model, also after a restart of R | pass | pass | pass | pass | pass |
| `gptr_resume()` names the line that rebuilds | pass | pass | pass | pass | pass |
| `gptr_compact()`, idle and running; `peter$compact()` | pass | pass | pass | pass | pass |
| Search of the record after a compaction | pass | pass | pass | pass | pass |
| Automatic compaction at `compact_at` on a CLI route | no | no | no | no | no |
| No default token or cost limit; `max_turns` stops Claude Code | pass | pass | pass | pass | pass |
| Archives and copies in the project, and a `q` column, do not ask | pass | pass | pass | pass | pass |
| `.env`, `server.PEM` (`manual`), `grep` of a folder, deleting the project | pass | pass | pass | pass | pass |

- Terminal only: `/compact`, `/setup`, a provider typed at the prompts, Peter calling `gptr_setup()`
  itself, the setup guide of the served MCP server, a cost limit with Claude Code, a turn limit with
  Codex.
- A token limit did not stop a turn of Claude Code or Codex (57,600 and 152,400 tokens, limit 20,000).
- RStudio was driven by queued console lines, so nobody typed at `peter>` or answered the question on
  `.gptr/` there.
- Not run: automatic compaction with a real model on an API route.
- Fixed or documented after the run: D-475.
