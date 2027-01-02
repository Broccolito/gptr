## Submission

This is a minor update (1.3.0 -> 1.6.1). 1.5.0 and 1.6.0 were released on GitHub only, and 1.4.0 was
skipped so that the version matches the package's MCP bridge (outside the package, see Consent and
side effects). It follows 1.3.0 (published 2026-11-27) because it fixes two permission defects of
1.3.0. In the default mode, the `read` tool opened a `.env` file or gptr's saved keys without
asking, and an agent connected to a served session could send a value it had read from a secret file
over the network. NEWS.md lists each change.

No exported function or argument was removed. Maintainer, license and dependencies are unchanged.
`gptr_setup()` and `gptr_compact()` are new; `peter()` gains the argument `until`, its `budget` the
field `runs`, and `gptr_provider()` the argument `label`. Each session is now also kept as an R
Markdown record, and a call has no limit on tokens or cost by default (1.3.0 stopped at 2 million
tokens or 5 US dollars).

Improvement loops are new as well: a call such as `peter("Improve the model", until = auc >= 0.85)`
in a document lets the model edit the code above the call until `until` holds (see Consent and side
effects).

## Consent and side effects

* At load time the package only stops child processes that an earlier gptr session left running
  when it was killed or crashed, and deletes their records and the discovery records of R
  processes that are gone in its own cache directory: no network access, no new files, no option
  or environment changes.
* Files are written only into a path the user passes (for example `gptr_init(path)`, which has
  no default path), into a project's `.gptr/` directory, which an interactive session creates (next
  point) or the user makes with `gptr_init()`, into documents the user named with `gptr_doc()` or confirmed
  interactively, into the document whose `peter(until =)` call the user runs (below), into
  `tools::R_user_dir("gptr")` (settings, trust decisions and credentials the user stores, and small
  caches), into `tempdir()`, or by model code that a prompt of the user starts, as its permission
  mode allows (below). gptr itself writes nothing else outside `tempdir()` in a non-interactive
  session.
* New in this version: in an interactive session, before the first run that the user starts in a
  project, gptr creates the folder `.gptr/` there with a `.gitignore` and keeps the project's
  sessions (prompts, code, output) in it; in a package source it also adds the folder to
  `.Rbuildignore`. It does not ask: a message says so when the folder is created and names the
  setting that turns it off, `gptr_config(workspace = FALSE, .scope = "user")`. gptr creates no
  folder in a non-interactive session, in the home folder, at a file system root or in `tempdir()`.
  Without the folder, sessions and their R Markdown records stay under `tempdir()`.
* `gptr_setup()`, also new, stores what the user gives it: a provider's address, its key (in the
  user configuration directory, for the R session only, or with 'keyring') and the acknowledgment
  described below. To check the key it asks that provider for its list of models, which sends only
  the key; for 'Claude Code' and 'Codex' it runs the CLI's own sign-in status command. Model code
  can name only the provider, and the user answers the questions.
* Model-generated R code is evaluated in the environment the user passes to `peter()` or
  `gptr_mcp_serve()` (by default the caller's frame), or in a separate R process for worker
  sub-agents. Model code runs only after the user gives `peter()` a prompt or serves the session
  with `gptr_mcp_serve()`. In the default `auto` permission mode it then runs without a question per
  action, as the user's own code would: it can create and change objects and files, files outside
  the project included, and start processes. gptr asks the user first (a served session refuses)
  before actions its static classifier labels critical (deleting the project, files outside it or
  protected files such as `.git` and `.env`, `rm(list = ls())`, moving the working directory out of
  the project, changing gptr's own configuration or R startup files) and before reading a registered
  secret, a `.env` file or gptr's saved keys, and it refuses code that would end or pause R. The
  user can choose `manual` with `gptr_config(mode = "manual", .scope = "user")`, which asks before
  every action the classifier does not label read-only. The classifier is advisory, not a security
  boundary, as `?gptr_security` says. A non-interactive run that would need an approval stops with a
  classed error. gptr itself never assigns objects in the global environment. Model code in a
  top-level run, and in a plain `peter()` sub-agent it starts, draws from the user's random-number
  stream, as the user's own code would; members of a team, a fan-out or `gptr_parallel()` draw from
  their own stream, and the user's `.Random.seed` is restored after them.
* `peter(until =)` runs only when the user's document calls it at the top level of an R Markdown or
  Quarto chunk, a Jupyter notebook cell or a script run with `source()`; it is refused in a script
  that `Rscript` runs. Each round the model edits that document, as the permission mode allows, and
  gptr runs the code above the call again in the call's environment, gated as model code that nobody
  can approve: where gptr would ask or refuse, the loop stops. It also stops when `until` holds,
  after `budget$runs` rounds (5 by default) or after two rounds in a row without improvement. gptr
  itself writes only that document: it puts the best version back after a round that did not improve
  the score, and in RStudio and Positron it first saves the document's editor buffer (in RStudio it
  also writes each change into that buffer and saves it). Other files the model changed are not
  restored. A finished loop leaves one small record, the SHA-256 of the document it left and how it
  ended, as `loop-<hash>.json` in the `.gptr/cache/tmp/` of the document's project or, for a
  document outside any `.gptr/`, in `file.path(tools::R_user_dir("gptr", "cache"), "pending")`, so
  that running the unchanged document again asks no model. `gptr_cache("prune", "tmp")` removes the
  records older than `getOption("gptr.spill_days", 7)` days and `gptr_cache("clear", "tmp")` all of
  them (those under a `.gptr/` when run in its project). A loop records no block in the document.
* Prompts and data are sent to a model provider only when the user runs a prompt with its model,
  or when model code that the permission mode allowed starts a sub-agent with that model.
  Before automatic session context first goes to a provider, gptr shows what it contains
  (including the R expressions the user ran since the previous prompt) and asks for an
  acknowledgment; a non-interactive run needs a recorded acknowledgment. This also applies to
  `context = "none"`, which keeps project instructions and a short description of the R
  environment but omits workspace listings, changes and attached-object descriptions. A System 1
  question sends its inputs and also needs the acknowledgment. Offline providers and local
  providers on a loopback address
  (such as a local 'Ollama' server while its local-only inference is on, the default) need none.
  There is no telemetry.
* The external programs named in SystemRequirements (an 'Ollama' server, 'claude', 'codex',
  'quarto' and a 'Chrome'-family browser) are optional: gptr starts or contacts them only when
  the user selects a feature that needs them, and the package passes its checks without them.
* The `claude-cli` and `codex` routes ask the installed CLI which models it offers only when the
  user starts a run on that route, types `/model` there, sets it up with `gptr_setup()` or calls
  `gptr_models(provider = "codex", refresh = TRUE)` (or `"claude-cli"`): gptr starts the CLI as a
  child process, sends no prompt and spends no tokens, and keeps the answer for the R session and
  CLI version. 'Claude Code' loads the user's settings for this, so their SessionStart hooks run.
* Only `gptr_mcp_serve(advertise = TRUE)`, or a label in place of `TRUE`, writes a discovery
  record, so that a local client finds the served session: `serve-<pid>.json` in
  `file.path(tools::R_user_dir("gptr", "cache"), "mcp-serve")`, holding the server's loopback
  address and bearer token, R's process id, the working folder and versions, readable only by the
  user on Unix (mode 0600 in a folder of mode 0700). gptr removes it when the server stops, when
  gptr is unloaded and when R exits; model code that reads it meets the secret guard.
* The repository's `mcp-bridge/` folder (gptr's MCP bridge, in Python: the 'Claude Code' and 'Codex'
  plugin gptr, and the gptr extension in Biorouter) and the plugin marketplaces `.claude-plugin/`
  and `.agents/` are outside the package: `.Rbuildignore` excludes them, so the tarball holds none
  of their code and installing gptr installs no plugin.
* The help page `?gptr_security` documents what the package does on the user's behalf and where
  its protections end, and `?gptr_egress` documents what is sent to providers.
* Precedents on CRAN with the same kind of behavior: 'btw' 1.5.0 (an opt-in tool that runs
  model-written R code, with a "Security Considerations" section), 'aisdk' 1.4.12 (evaluates
  model code in its interactive console), 'ellmer' 0.5.0 (tool calling with approval hooks) and
  'mcptools' 1.0.3 (external agents run tools inside a live R session).

## Examples, tests and vignettes

* Every example runs offline and without keys. Examples that run a session use the exported scripted
  model `gptr_fake_provider()`; scripted models that run R code evaluate it in a new environment
  (`?gptr_rewind`) or in separate R processes (`?gptr_coach`), and every file an example writes,
  including the records of the processes it starts, is under `tempdir()`. While `R CMD check`
  runs the examples, every model call without its own `replay =` argument runs in replay mode,
  where only offline providers answer; no example passes another value, so no example can reach a
  model server, remote or local.
* No example uses `\dontrun{}` or `@examplesIf`, and one uses `\donttest{}`: `gptr_coach()`
  coaches one scripted model with another, which starts seven R processes and takes several
  seconds, so its call sits in `\donttest{}`; it still runs offline and without keys. Three
  pages keep examples inside visible `if` guards: `gptr_login()` (with `gptr_logout()`) and
  `gptr_setup()` under `if (interactive())`, because a person enters a key or completes a sign-in,
  and `gptr_mcp_serve()` under `if (interactive() && ...)`, because it opens a listening loopback
  HTTP port and needs three suggested packages.
* Tests use the scripted model and recorded wire fixtures. `tests/testthat/setup.R` points
  `HOME`, `R_USER_*_DIR` and `TMPDIR` at a temporary directory that is deleted afterwards,
  blanks secret-looking variables such as provider keys and sets replay mode. With `NOT_CRAN`
  unset that directory is under `tempdir()`, tests that start a local server (a mock provider, an
  MCP server or a Shiny app) or optional sub-agent workers are skipped, and the suite needs no
  network. Small automatic checkpoint tests scan local synthetic files in the R session; the
  large filesystem stress tests run only in the full offline CI suite.
  To keep the check well inside CRAN's ten minutes on Windows, `tests/testthat.R` runs on CRAN 7
  test files: the permission rule, plan and gate tests, the redaction and secret tests, and the
  package load and metadata tests, without their slowest blocks. GitHub Actions runs the whole
  suite, consent regressions included, on Windows, macOS and Linux. Live provider tests run only
  when `GPTR_LIVE_TESTS` is `"true"`.
* The 12 vignettes are precomputed from `vignettes/*.Rmd.orig` (in the GitHub repository, not in
  the tarball); the shipped `.Rmd` files contain no code chunks, so building them runs no code.
* Under `R CMD check` every pool of child processes is capped at two.

## Test environments

* Local: macOS (aarch64), R 4.6.1: the whole offline test suite, and `R CMD check --as-cran` of
  the submission archive with CRAN's remote incoming checks.
* win-builder: Windows, R-devel, the submission archive.
* GitHub Actions, `R CMD check --as-cran` of the submission archive with CRAN's incoming checks and
  the manual: Ubuntu and Windows (release, devel) and macOS (release), each failing on any NOTE.
* GitHub Actions, `R CMD check --as-cran` of the source, each job failing on any warning: the whole
  offline test suite in shards on macOS (release), Windows (release) and Ubuntu (release, under
  `LC_ALL=C`), and CRAN's test list on Ubuntu (oldrel-1, oldrel-4), Ubuntu without Suggests and
  Windows (oldrel-4). Two jobs check as CRAN does (`NOT_CRAN=false`, CRAN's timing thresholds), each
  failing on any NOTE and over its time budget: Ubuntu R-devel without Suggests (480 s) and Windows
  release with both manuals (600 s).

## R CMD check results

PLACEHOLDER: fill in on the submission day, for the submission archive `gptr_1.6.1.tar.gz` (sha256
and the commit of its package files): the status, notes and times of each check under Test
environments.

## Installed size

The installed size is mostly `R`, the byte-compiled code of 132 R files, with no data sets
and no compiled code, and `doc`, the 12 HTML vignettes. Current R versions report the size as
INFO; the older R 4.2 check reported it as a NOTE while keeping the package source.

## Reverse dependencies

`tools::package_dependencies("gptr", reverse = TRUE, which = "all")` run on 2026-12-30:
none.
No package depends on, imports, links to or suggests gptr.
