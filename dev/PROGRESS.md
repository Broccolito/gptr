## Built, not released — setup, sessions, text and speed, updated 2026-12-29

Local branch `claude/next`, on top of `main` d60b009f, still version 1.5.0. Nothing is pushed.

- One-step setup, saved key first: D-437 to D-446. Sessions, record and rebuilding: D-451 to D-457.
  Limits and compaction: D-461 to D-464. Speed and two permission fixes: D-470 to D-473. Directory
  rule and `q` columns: D-435, D-436. Help, guides, README and messages are shorter.
- Checked on macOS: all 288 parts of the offline suite (45,586 expectations), `R CMD check --as-cran`
  without tests (Status: OK), the release checks, PERF-10 and `dev/bench/perf/corpus.R`.
- CPU time against 1.5.0: half for a prompt, an `r` call or a System 1 batch, a third for a turn of a
  long session.
- Not run: Windows, Linux, live models, RStudio. Run test-utils-calendar, test-utils-iso-time,
  test-utils-paths, test-perm-classify and test-perm-battery on Windows and Linux before a merge.
- Waits for the maintainer: the push and the release; `dev/progress/shrink-plan.md`; whether the
  Claude CLI may stay open between turns of a console (D-461 ends it after each).

## Current checkpoint — gptr 1.5.0 released as one GitHub release, updated 2026-12-06

CRAN has gptr 1.3.0. On the maintainer's decisions of 2026-12-05 (D-427), gptr 1.5.0 is one GitHub
release, `v1.5.0`, marked Latest, with `gptr_1.5.0.tar.gz`, `gptr.brxt` and `SHA256SUMS`. On
2026-12-06 it was updated in place under the same number (D-430): the tag moved from 94783ffd
(PR #140) to `main` 858d2833 (PR #143, which also carried #142), the archive is now SHA-256
6c044077... (was d1cc173b...) and `SHA256SUMS` 263f887c...; `gptr.brxt` is unchanged (SHA-256
7cf1d5ee..., which mcp-bridge run 47765081590 staged again byte for byte). Every later release is a
`vX.Y.Z` of the same form ([procedure](release/mcp-bridge.md)). In Biorouter the bridge is the
extension `gptr`, installed from Biorouter's marketplace or with `biorouter extension install
gptr.brxt` (stable download
`https://github.com/Broccolito/gptr/releases/latest/download/gptr.brxt`). The legacy `gptragent`
paths are gone, since gptr counts as never installed in Biorouter before: an existing gptr Agent
install refuses the update and is reinstalled. This release replaces the first `v1.5.0` (R only,
Latest disabled); `bridge-v1.5.0`, `bridge-v1.4.0` and v1.3.x stay as history, not install paths.
The remote keeps only `main`.

- CRAN feasibility (nothing submitted): Exact-tarball run 47765078273 on 858d2833, the release
  tree: `R CMD check --as-cran` with CRAN's remote incoming checks on Windows (release, devel),
  macOS (release) and Ubuntu (release, devel), and the dependency profiles, all pass. The
  released archive is that run's.
- Waits for the maintainer:
  - Biorouter's marketplace pin of `v1.5.0`'s `gptr.brxt` (the Biorouter session). Delete
    `bridge-v1.5.0` only after that lands and on the maintainer's word.
  - CRAN after its winter break (about Dec 22 to Jan 7), with `cran-comments.md`'s results
    filled from the final archive.
  - The Claude directory submission ([packet](directory/claude-directory.md)). D-403 has the
    directory track `plugin-release`. That branch is not created, because the maintainer asked
    to keep only `main`, so decide at submission between creating it at the release commit and
    tracking `main`.
  - D-405 ([packet](directory/community-listings.md)): the awesome-codex-plugins PR, and the
    maintainer's PyPI account (UCSF email), then PyPI (as `gptr`) and the MCP Registry at
    bridge 1.5.0.
  - The announcements in [VISIBILITY.md](VISIBILITY.md), after CRAN.
- Open: OpenAI's human specialist's answer to the allowlisting request
  ([packet](directory/openai.md), D-404). Also the maintainer's to decide: the per-serve nonce
  ([proposal](progress/P38/nonce-proposal.md)), the commit-trailer policy, an R Journal paper, an
  LLM CRAN Task View and the personal-site cleanup. P39 G13 (the RStudio editor keeping round 1's
  code) is fixed (D-428) for the reported case, checked live on 2026-12-06. That check found two
  more faults, both fixed (D-429), checked live and released in `v1.5.0`: a round of several edits
  could leave the editor stale (G16), and Run All after typing during a loop overwrote the loop's
  result (G17). G15 (Knit or Render on Save starting a second loop) and G18 (a stray RStudio prompt)
  are recorded, not fixed.
- P40 (D-431 to D-434, the maintainer's request of 2026-12-06): goals and loops in words. A
  literal `peter("/goal <condition>")` or `peter("/loop <work>")`, and `/goal` and `/loop` at the
  `peter>` prompt, run the same rounds as `until`; after each round of a goal a tool-less judge
  reads the rounds' tool calls and results (and a document's re-run output) and finds the
  condition met, not met or impossible. Checked live on the claude CLI (Codex was at its usage
  limit): an R Markdown render, a sourced script, the `peter>` console, RStudio Run All and two
  gated tests ([log](progress/P40.md)). Released in `v1.5.0` with G16 and G17 (above).

## Historical checkpoint — gptr 1.5.0 published on GitHub, 2026-12-05

CRAN has gptr 1.3.0, and GitHub Latest stays on the legacy `v1.3.1` for older Biorouter updaters.
`main` (0340f8b9) holds gptr 1.5.0, the R package and its MCP bridge. At the maintainer's request it
is released as `v1.5.0` (R, Latest disabled, with `gptr_1.5.0.tar.gz`, SHA-256 234068f9...) and
the prerelease `bridge-v1.5.0` (`gptr.brxt` = `gptr-1.5.0.brxt`, SHA-256 aa5dcb09..., staged by
run 47497607113 and identical to a local build). PR #137 merged the release branch (P37-P39,
D-426). PR #138 then merged #136 (IndexNow pings after each site deploy), the bridge provenance
branch whose text P37 had already applied, and the READMEs' release pointers. It also made gptr
Agent a public Biorouter extension in the bridge README (the maintainer's decision, 2026-12-05)
and moved the jobs that pin Python 3.12.10 to `ubuntu-24.04`. The remote keeps only `main`.

- CRAN feasibility (nothing submitted): `R CMD check --as-cran` with CRAN's remote incoming
  checks on a8b37e7b's archive, macOS R 4.6.1, Status OK with no notes. Exact-tarball run
  47495024608 on d3a724c5, the release tree: Windows (release, devel), macOS (release) and Ubuntu
  (release, devel) and the dependency profiles all pass. The released archive is that run's.
- Waits for the maintainer:
  - CRAN after its winter break (about Dec 22 to Jan 7), with `cran-comments.md`'s results
    filled from the final archive.
  - The Claude directory submission ([packet](directory/claude-directory.md)). D-403 has the
    directory track `plugin-release`. That branch is not created, because the maintainer asked
    to keep only `main`, so decide at submission between creating it at the release commit and
    tracking `main`.
  - D-405 ([packet](directory/community-listings.md)): the awesome-codex-plugins PR, and the
    maintainer's PyPI account (UCSF email), then PyPI and the MCP Registry at bridge 1.5.0.
  - Biorouter's catalog switch to `bridge-v1.5.0`. The Biorouter orchestrator has the tag and
    digest, and makes gptr Agent public on BaranziniLab/biorouter `fix/gptr-public`.
  - The announcements in [VISIBILITY.md](VISIBILITY.md), after CRAN.
- Open: OpenAI's human specialist's answer to the allowlisting request
  ([packet](directory/openai.md), D-404). Also the maintainer's to decide: the per-serve nonce
  ([proposal](progress/P38/nonce-proposal.md)), the commit-trailer policy, an R Journal paper, an
  LLM CRAN Task View and the personal-site cleanup. And P39 G13: one RStudio run whose editor kept
  round 1's code after round 2, not reproduced.

## Historical checkpoint — gptr 1.5.0 release branch, 2026-12-04

CRAN has gptr 1.3.0, and GitHub Latest stays on the legacy `v1.3.1` for older Biorouter updaters.
`main` (f68ec74f) holds R 1.3.2, never released, and bridge 1.4.0, published as the prerelease
`bridge-v1.4.0` (693340f3, 2026-12-03). `claude/v1.5.0` merges three plans over it: P37 directory
listings ([plan](plan/P37-directory-listings.md), [log](progress/P37.md), D-400..D-405), P38
plugins across gptr versions ([plan](plan/P38-plugin-version-compat.md), [log](progress/P38.md),
D-410, D-411) and P39 notebook improvement loops, `peter(until =)`
([plan](plan/P39-notebook-loops.md), [log](progress/P39.md), D-420..D-425). The R package and the
bridge are both 1.5.0 (df8bf8d2, D-426), with one NEWS section.

- Review and fix pass: [progress/review-1.4.0.md](progress/review-1.4.0.md). 18 findings:
  R140-01..15 fixed in each plan's session and verified, R140-16..18 (versions, index,
  checkpoints) done on this branch; the fix pass's further findings R140-19..23 are handled here
  (R140-23 accepted).
- Checks on the trial merge of the fixed branches (ad973b75): R suite FAIL 0 | SKIP 80 | PASS
  45304; bridge 148 OK (12 skipped); lint clean. P38's combined matrix (its merge d03580e5):
  669 of 690 checks pass, 0 fail, 21 not applicable. After the bump, `build_brxt.py --check
  --previous` passes against v1.3.1's `gptragent.brxt` and, for the gptr-named build,
  bridge-v1.4.0's `gptr-1.4.0.brxt`. `R CMD check --as-cran` is to be rerun on this branch.
- Waits for the maintainer: CI and the merge of this branch's PR; the `bridge-v1.5.0`
  prerelease; the `plugin-release` fast-forward (D-403), then the Claude directory submission
  ([packet](directory/claude-directory.md)) and whether to email the directory first; D-405
  ([packet](directory/community-listings.md)): the awesome-codex-plugins PR once this is on
  `main`, the maintainer's PyPI account, then PyPI and the MCP Registry at bridge 1.5.0; the R
  `v1.5.0` tag and CRAN after CRAN's winter break (about Dec 22 to Jan 7), then the
  announcements in [VISIBILITY.md](VISIBILITY.md). Agents never tag, publish or submit the R
  package, and submit nothing to a directory, PyPI or a registry without the maintainer.
- Open: OpenAI's human specialist's answer to the allowlisting request
  ([packet](directory/openai.md), D-404); the per-serve nonce
  ([proposal](progress/P38/nonce-proposal.md)), the commit-trailer policy, an R Journal paper, an
  LLM CRAN Task View and the personal-site cleanup, all the maintainer's decisions; P39 G13 (one
  RStudio run whose editor kept round 1's code after round 2, not reproduced); PR #136 (IndexNow).

## Historical checkpoint — gptr 1.3.1 published on GitHub, 1.3.0 at CRAN, 2026-11-27

gptr 1.1.0 is on CRAN; 1.2.0 (0280d953) was not submitted, so 1.3.0 carries it. On the
maintainer's word ("merge when green"), PR #125 merged `claude/v1.3.0` into `main` (a78ca77e,
04:13 UTC) after every check passed on 11214460: the three campaigns of 2026-11-26, their review
and fix pass, and the maintainer's 2026-11-27 request that `auto` be the default permission mode.
The final archive (sha256 `ce7159ed…`): win-builder Windows R-devel Status OK, check 516 s,
installation 90 s; `cran-comments.md` records the results. On the maintainer's word PR #128
merged (f35c2cab), the GitHub release `v1.3.0` was published at f35c2cab (05:01 UTC; its first
`gptragent` release run passed all 8 jobs and attached the bundle, sha256 `2cbe62f3…`), the
Biorouter session got the tag, the asset URL and the `SHA256SUMS` line, and the archive was
uploaded to CRAN (about 05:18 UTC), waiting for the maintainer's email confirmation. No separate
1.1.x patch: 1.3.0 carries the S6 fix.

gptr 1.3.1, a release of gptr's MCP bridge (the R code is 1.3.0's), merged into `main` as dac45704
(PR #130: the mode wording and the Baranzini Lab credit). On the maintainer's go-ahead, PR #131
moves the bridge from `gptragent/` to `mcp-bridge/` and names it gptr's MCP bridge, keeping
"gptr Agent" for the Biorouter extension (D-397). PR #131 merged (main 8189db27, CI green). On the
maintainer's decision ("merge 132 and then publish"), PR #132 (D-398, gptr's side of Biorouter's
id rename `gptragent` -> `gptr`) merged as 58280d6d (06:19 UTC on 2026-11-28) after all 57 checks
passed on 42bb8dfe (one macOS shard rerun after r-hub's R version lookup failed), tree equal to
the tested head, `main`'s CI green. The GitHub release `v1.3.1` was published at 58280d6d (06:40
UTC, Latest, no tarball); its `mcp-bridge` release run (46117686778) passed all 8 jobs and
attached `gptragent.brxt` and the identical `gptragent-1.3.1.brxt` (sha256 `446e76bf…`, `shasum
-c` OK, manifest `gptragent` 1.3.1), with no `bridge-v1.3.1` release and no gptr-named bundle.
The Biorouter session got the tag, the asset URL and the `SHA256SUMS` line. `GPTR_NAMED_BUNDLE`
stays unset: gptr releases carry no gptr-named bundle until a Biorouter release carries the
migration ([paused handoff](PAUSED_HANDOFF_2026-11-27.md), section 2).

- P34 bridge ([plan](plan/P34-agent-plugins.md), [log](progress/P34.md), D-372..D-374), P35 compact
  calls ([plan](plan/P35-compact-calls.md), [log](progress/P35.md), D-380..D-383), P36 models
  ([plan](plan/P36-model-discovery.md), [log](progress/P36.md), D-390..D-395): see
  [PAUSED_HANDOFF_2026-11-26.md](PAUSED_HANDOFF_2026-11-26.md) for what each built and checked.
- CI flake (2026-11-27): the orphan-sweep test of test-artifact-registry.R assumed processx's
  `$wait()` proves the owner dead; it now waits until `pid_alive()` reads the owner gone (37b6ac57).
- One comprehensive review (nine lenses, adversarial verification, workflow `wf_3c3af010-243`) and
  the live checks gave the ledger [progress/review-1.3.0.md](progress/review-1.3.0.md): 30 items,
  none blocker or high; one fix pass (`wf_a7de6e39-4ae`, six Opus implementers on disjoint files,
  each checked by Sonnet) fixed 29, R130-21 stays as intended. R130-30 (`/calls` empty on a CLI
  route) was found in RStudio and fixed in 76e71903.
- The default permission mode is `auto` (D-396, the maintainer's 2026-11-27 request; workflow
  `wf_99bf52df-f62`, Opus implementer and Sonnet check): one source of truth for the default, the
  gate unchanged; the prompt is `peter> ` in auto and `peter[<mode>]> ` in every other mode, and the
  banner names the mode only outside auto. Served sessions, non-interactive runs and sub-agents
  follow the setting. Docs, NEWS, `cran-comments.md` (consent), the cheat sheet, seven vignettes and
  specs 03/04 say so.
- Live, 2026-11-27. Terminal pty: Claude Code and Codex discovery (refresh 3.1 s and 1.6 s, cached
  0.03 s), named defaults, write-ins, a Claude Code default turn and a Codex `gpt-6-sol` turn; the
  two live discovery tests pass. The maintainer's `~/.codex/config.toml` default `gpt-6.1-sol` is
  rejected for their ChatGPT login ("not supported when using Codex with a ChatGPT account"),
  which gptr reports verbatim. The Anthropic live adapter test is blocked by the key's credit
  balance; no OpenAI or Gemini key is in `.secrets/llm-passwords.env`. RStudio (first live pass of
  1.3.0, access granted): compact rows, the full-code approval, 5-row output, `/model`, `/calls`
  after R130-30, the banner's named default and a write-in's error. S6 rerun at 219b4e22: the
  no-model replay (HOME present, missing, created, removed) and the harness's S6 with HOME present
  and missing all refuse the outside delete at level 4.
- Checks on 5dfaca5b: CI green (all 35 R-CMD-check jobs, Windows-check, gptragent); CRAN-mode
  `R CMD check --as-cran` Status OK with no NOTE in 215 s locally under load (tests 10 s, R code
  63 s), tarball sha256 `6331534f…`; the affected test files (57, 13,789 tests) FAIL 0; lint clean;
  `document()` no diff; check-docs and check-files 0 problems. win-builder R-devel: uploaded
  2026-11-27 01:44 UTC, result by email to the maintainer. On the final head adc9a2b0 (D-396
  in): CRAN-mode check Status OK with no NOTE in 123 s (R code 45 s, installed size 8.3 Mb),
  tarball sha256 `ce7159ed…`, uploaded to win-builder R-devel at 03:29 UTC. CI CRAN-mode lanes at 219b4e22: Ubuntu
  devel 323 s of 480, Windows 290 s of 600; no job above 13 min of 20.
- Resume (2026-11-27): `main`'s CI is green on a78ca77e (all 35 R-CMD-check jobs, Windows-check,
  gptragent, pkgdown). A read-only audit (`wf_714613ef-91f`, Sonnet, a skeptic per issue) found no
  blocker: the archive `ce7159ed…` holds `main`'s package files, PR #128 touches only
  build-ignored files, and the v1.3.0 publish is the `gptragent` release job's first run, so watch
  it. `cran-comments.md` now says why 1.3.0 follows 1.1.0 this soon and that auto writes files
  outside the project without asking (level 3), and names the macOS check's `--no-manual` and its
  separate incoming-checks run.
- Open: L-72 (symlink classified by its target); the Biorouter harness's S5, which serves without
  a mode to test manual asking and now needs `mode = "manual"` (the Biorouter session was told);
  dev/release/tests/test-interactive-examples.R's two failures, which predate 1.3.0's last changes
  (its `gptr_mcp_serve()` stub lacks `mode` and `advertise`).

Next: the maintainer confirms the CRAN submission by email; record CRAN's pretest and publication
results; a resubmission only on the maintainer's word. The maintainer's Codex config default
(`gpt-6.1-sol`, rejected for their ChatGPT login) is theirs to change.

## Historical checkpoint — gptr 1.1.0 on CRAN, 2026-11-19

gptr 1.0.0 is on CRAN (2026-11-01); 1.0.1 was not submitted, so 1.1.0 carries its fixes. `main` holds
1.1.0 and is the only branch once this checkpoint lands: P32 was built as `claude/v1.1.0` and
fast-forwarded into main (PR #113); P33 was built as `claude/p33-undo` on 5cf591cd and merged into
main after CI.

- P33, undo of large objects ([plan](plan/P33-undo-large-objects.md), [log](progress/P33.md),
  D-368..D-370), from the maintainer's 2026-11-17 request after a survey found four undo defects:
  undo keeps old values by reference and writes nothing before a call (the 2.8 s disk image of the
  T03 row is gone); one capture rule in every front end; the memory and disk limits hold after
  every call, spilled images count against `undo.disk` by their file sizes, and an object's other
  images are measured again when one leaves memory; restore streams (1x the object's RAM); a change
  made after a turn is a conflict, by fingerprint (D-369); counts and every "cannot be undone"
  message are honest and name the limit to raise. The four `gptr.undo_*` options became the
  setting `undo` (`capture_max`, `memory`, `disk`, `turns`; options `gptr.undo.<field>`), which
  `gptr_config()` shows with its dotted options; `?gptr_rewind`, `?gptr_options`, the configuration
  and execution-model articles, the cheat sheet and NEWS document it. A five-lens review with two
  refuting verifiers per finding left three findings, all fixed. Benchmark at 0.5 GB against main:
  no image before a call (main 176-512 MB), undo 2.57 to 0.71 s for a 4e6-string list, peak RSS
  2355 to 825 MB for a data frame, and a non-interactive run without `.gptr/` now restores. Live
  pass in RStudio (first time; fake provider and the Codex route) and a terminal console.

- P32, the hot path ([plan](plan/P32-hot-path.md), [log](progress/P32.md), D-356..D-367), prompted
  by the gptr-bench T03 benchmark (about 108 s of gptr's own time in a 244 s run): a size walk reads
  at most 12.5 million strings (estimates say `about`); one size per object version, shared by the
  gate, checkpoints, workspace and descriptions; served calls bind their final risk; one
  classification per final input; the scan budget covers a request; one-pass folder scans;
  linear settle; requests reuse encoded messages and project the transcript once; no reactor tick
  after a step; the Codex relay and hook start with base only. Every gate is kept; the decision
  battery (`tests/testthat/test-perm-battery.R`, recorded from 5e2992b) is unchanged apart from the
  re-recorded estimate rows. T03 minimal replay: gptr's time around a call 1.9-2.1 s to 0.03 s.
- One seven-lens review with verified findings and one fix pass by area; then final checks fixed
  three flaky tests at their root (the P30 Ctrl-C tests under an ignored SIGINT, the steer take-back
  race, FIX-35's Windows clock) and a live pass (Terminal, Claude Code and Codex CLI routes, Jupyter,
  object fidelity, the live test files; RStudio not run: its access was declined) fixed the notebook
  size epoch, notebook escape codes, the decision-only model refusal and the billing notice (D-367).
- Checks at P32's head: the offline suite FAIL 0; `R CMD check --as-cran` Status OK with no note;
  lint clean; CRAN-mode check 166 s locally (main 169 s), CI CRAN-mode 249 s Linux / 520 s Windows
  with manuals (budgets 480 / 600 s); every CI check green. At P33's head: see
  [progress/P33.md](progress/P33.md), Final checks.
- Ledger: JSONL-sink and child sessions classify twice per call (K14); the after-call walk that
  sizes a kept image of string-heavy data (1.27 s for 4e6 strings at load 60-100) is to be
  measured on a quiet machine before bounding it (P33 design review, "bound the after-call
  held-bytes walk"); undo of objects over `undo.memory` stays unavailable unless it is raised; an
  edit made at the console between requests can make an image hold more than counted until
  another image of the object leaves memory; the flagged-call line says 457.8 MB where the undo
  line says 458 MB (two formatters); G7 (dev/research) still describes the eager disk image and
  the address-only 3-way rule, superseded by D-368..D-370; gptr_coach's donttest example takes
  about 7 s; a gptr_user_dir() memo misses a retargeted symlinked HOME; Windows timings were not
  checked live.

- CRAN's incoming pretests archived the first 1.1.0 submission (sha256 `bd1be863…`) for one NOTE
  on Windows and Debian R-devel: the spelling check flagged Naur and Wason, new in DESCRIPTION
  since 1.0.0 (CRAN flags only words the released version lacks). PR #119 removed that sentence
  (the README and `?peter` keep the credit). The resubmission archive `gptr_1.1.0.tar.gz` (sha256
  `62392f4b…ef88df`, main 69fe5e25, kept in the ignored `dev/release/`): macOS R 4.6.1
  `R CMD check --as-cran` with CRAN's remote incoming checks Status OK, 0 notes; win-builder
  Windows R-devel Status OK, 0 notes; `cran-comments.md` records them. PR #117 fixed the two Windows CI failures of main's push: a test that assumed an in-place
  edit, and a real defect (an undone case-only rename on Windows kept the wrong case while reported
  restored).

- CRAN's pretest archived that resubmission too, for "Overall checktime 11 min > 10 min" on
  Windows R-devel (code checks 282 s, tests 191 s; CI-93 had left about 30 s of the 600 s budget).
  D-371: CRAN runs the security core of the tests, 7 files instead of 38 (81% less test time); the
  rebuilt archive's checks are in `cran-comments.md` and progress/P33.md.

- The third archive (sha256 `cacbe441…c1f4`, main a74ef740): macOS `--as-cran` with remote
  incoming checks Status OK; win-builder Windows R-devel Status OK, check 504 s (R code checks 275
  s, tests 41 s), installation 88 s. Submitted and confirmed on 2026-11-18 at 9:48 PM PT, on the
  maintainer's instruction to automate the submission.

- CRAN published gptr 1.1.0 on 2026-11-19 at 06:20 UTC: its pretests passed on Debian and Windows
  R-devel with no NOTE ("[CRAN-pretest-publish] ... on its way to CRAN", 10:10 PM PT).

Next: none for 1.1.0; the ledger above lists what remains.

## Historical checkpoint — gptr 1.0.1, 2026-11-03

gptr 1.0.0 is on CRAN (published 2026-11-01). `main` holds 1.0.1, a patch release ready to submit,
and is the only branch once this checkpoint lands.

- PR #107 (`claude/v1.0.1`) merges #98..#106 in order, then the fixes from their review and live
  tests: lanes A..I ([records](progress/fixes-1.0.1/), D-310..D-348) and round 2 lanes X and Y
  (D-350..D-355). It labels `install.packages("gptr")` as the install and
  `pak::pak("Broccolito/gptr")` as the development version in the README, the site, the cheat
  sheet and `cran-comments.md`, and sets the version to 1.0.1.
- PR #108 (`claude/steer-visible`) is P30, visible steering ([P30](plan/P30-visible-steering.md),
  [log](progress/P30.md), D-301..D-309): a steer is written at once as `steer> <text>` and a
  follow-up as `next> <text>`, answers are read under their question, consoles without a composer
  say how to steer, and a Ctrl-C as an answer ends keeps the console. Live tested in Terminal,
  VS Code, RStudio, Jupyter, Quarto and R Markdown on the Claude Code, Codex, Azure OpenAI, Bedrock
  and Ollama routes, with Jev and Ollama System 1 models.
- PR #109 (`claude/site-redesign`) is P31, the site figures ([P31](plan/P31-site-figures.md)):
  animated line drawings for the four home points and the articles' mechanisms, the fourth lead
  point (improving Peter on your task), the coaching article framed as recursive self-improvement,
  a described articles index, a silent 36 s launch video on the home page, and the name read as
  "a grammar for Peter", for Peter Naur and Peter Wason together.

CRAN: `R CMD check --as-cran` of the tarball has one NOTE, "Days since last update", which CRAN's
incoming check raises until the published 1.0.0 is seven days old (2026-11-08). Next: submit 1.0.1
to CRAN on or after that date.

## Historical checkpoint — 1.0 pre-release, P29 and the comprehensive fix pass (#93), 2026-10-30

PR #88 (branch `claude/v1-prerelease`) merges ten branches into `main` `7e23ebd3`, which also
holds PR #84 (CI-98: the writer prototype reports an early writer exit), and adds CI-103 and the
follow-ups that the PR's checks found; PR #90 adds CI-104 (`main` `13a917ff`), and the branch
`claude/v1-fixes` from it, PR #93, adds FIX-27..FIX-34, merged and through six review rounds, CI-105
(contributor PR #92), FIX-35 and FIX-36, P29 (`gptr_tailor()` and `gptr_coach()`, D-273..D-290) and
the comprehensive review and fix pass (FIX-37..FIX-48, CI-106, D-291..D-300), then CI-107, FIX-49
(the last fix lanes), the live release run with FIX-50, and FIX-51; CI-99..CI-107 and
FIX-21..FIX-51 in [fixes](progress/fixes.md), in id order, decisions D-255, D-257,
D-258, D-261 and D-262..D-300 and the amendments of D-188, D-211, D-233, D-239, D-243, D-244, D-245,
D-251, D-254, D-262, D-284 and D-289 in `DEVIATIONS.md`.

| Status | Result |
|---|---|
| Fixed, test only | CI-99: `tests/testthat/setup.R` blanks every host variable that `is_secret_name()` accepts, in place of a fixed list of 23, so a host secret such as `CLAUDE_CODE_MESSAGING_TOKEN` no longer enters the test vault; on a host with none (R-hub's ubuntu-gcc12) it blanks nothing. |
| Fixed | CI-100: an installed gptr in a C locale decodes invalid bytes as U+FFFD, not as the text `<U+FFFD>` with a warning (`replacement_sub()` makes its bytes per call, the BOM pattern is PCRE's; a test keeps non-ASCII strings of unknown encoding out of the namespace). |
| Fixed | CI-101: the Windows stdin drain reads the writer's and the child's liveness before the ready file, so a writer that exits right after it fails delivery, not startup. |
| Documented | CI-102: installs from GitHub work (`pak::pak()`, remotes and devtools, 12 of 12 hosted jobs); the README says to restart R when pak stops with `Subprocess is busy or cannot start` or a later call reports a missing or corrupt `gptr.rdb`, the report's two errors, both from the session. |
| Fixed, docs only | CI-103: the release spelling check (Task 15) passes again, with US spelling in four places and 11 words in `inst/WORDLIST`; it failed on `main` too. |
| Checked, docs only | CI-104 (#90): the points of the maintainer's earlier CRAN reviews (A1-A15) and the reviewers' standard points (B1-B12) are met, A7 not applicable and A15 the maintainer's, with no change needed; the Description is rewritten around the three pillars (the Title unchanged) and the README describes only the package and its setup, with no folded code blocks and four short chunks; the CRAN-mode check is Status OK with no NOTE. |
| Merged, docs only | CI-105 (#94, #93): contributor PR #92 (Gianmarco Bellucci) is merged into `main` as is, with a merge commit: the Title "Language Model Agents in Live 'R' Sessions" and a new Description (D-270) and a README arranged by task; #94 makes the three approved corrections to his README (local-only inference is the Ollama route's default, "Why Peter?" keeps the Naur rationale, `inst/WORDLIST` takes Naur's and Wason's) and carries his wording into P01, P25 and 05 (the Title), `dev/README.md`, NEWS, `cran-comments.md`, `?peter`, `?gptr_security`, the getting-started guide and the cheat sheet; #93's own merge of #92 had one conflict hunk and carries `70e67aac`'s `model =` into the re-ask sentence; review round 4 on #93: the README's and the interactive-console vignette's manual-mode sentences say that a permission rule can change what runs and asks, but an allow rule never approves a critical action, and `vignette()` is for a CRAN install. |
| Fixed | FIX-21: the bg-1 and plan-execute paths run live on claude-cli, codex and ollama, and the five defects found there fixed: an idle tick's first notice starts a row of its own; only `gptr_wait()` continues a waiting session; the resumed run records its call's block; `/exit` names `gptr_wait(gptr_last())` only for the console's own session; the execute menu sets the mode and leaves `Go ahead.` to the next prompt (D-261, amends D-252). |
| Fixed | FIX-22: a replayed script runs its own turn equal to a recorded steer; a block's notes stay only when its call returns before its run ends, and `gptr_wait()` or `gptr_step(turns = Inf)` clears them (D-255, IC-55). |
| Fixed | FIX-23: a background job's clock stops when the reactor or `kill()` sees its process end, not at the first status look. |
| Fixed | FIX-24: `gptr_source()` evaluates an expression that names no `peter()` without the document's srcrefs, so a replayed block's objects hold no part of the document (D-257). |
| Fixed | FIX-25: `gptr_export()` exports a console transcript, whose later turns pipe the handle an earlier Peter statement assigned (D-258). |
| Fixed | FIX-26: an HTTP stream checks the abort after each event and before a failure, so an abort inside a unit ends it `aborted` with what was emitted, and a failure after the flag ends `aborted` too (D-254 amended). |
| Fixed | FIX-27 (#93, issue #87): in auto and yolo a `system()`, `system2()`, `shell()` or `shell.exec()` call whose command the code computes is refused before it runs, pointing the model to `peter$sh()`; only an `r(fn:)` allow rule lifts it (D-262; D-251's nested-1 Open closed); review round 2: `?gptr_security` names what a shell reads when it runs and the functions the refusal does not resolve among what the rules and the refusal do not read; review round 3: a `peter$sh()` command is read as run in its `wd`, so a delete outside the project through `wd` asks in auto and yolo, and the page names those functions as one reached by a computed name or through a list or an environment or handed to a function of your own, as `lapply(cmd, system)` is refused; review round 4: the code a shell or Python runs (`sh -c`, `python3 -c`) is read in the directory the line moved to, and a `cd` target is a read of that directory, so a delete run in a directory outside the project asks in auto and yolo and a listing there is level 1; `setwd()`, `withr::local_dir()` and `withr::with_dir()` to a directory outside the project and `tempdir()`, or one the code computes, are level 4; a drive-relative path (`D:x`) is outside on every OS; `processx::run()`'s `wd` is read as `peter$sh()`'s unless the code computes it; `?gptr_security` names what stays unread (another interpreter's code, a path the shell computes, an escaped `sh -c` word); review rounds 5 and 6: `cmd /c` and `pwsh -Command` run every word after them, `env -C` and `--chdir=` are read as a `cd`, `callr::run()` and `sys::exec_*()` as `processx::run()`, `eval(quote(x))` as `x`, a link to a path outside the project (`file.symlink()`, `file.link()`, `Sys.junction()`, `fs::link_create()`) is level 4, and `getwd()` and the directory `setwd()` returns are where the code moved R, so `owd = setwd("data"); ...; setwd(owd)` stays level 2; a drive root or UNC path is outside on Windows R 4.2; review round 6 (gate): a relative `setwd()` or `withr::local_dir()` directory after a move is read in the directory R is in, so `setwd("data"); ...; setwd("..")` is level 2 again; a function body and `local()` bind their own names, so the save-and-restore idiom stays in the project there too; `withr::local_tempdir()` and `withr::local_tempfile()` are folded as `tempfile()` is; a `cd`, `env -C`, `git -C` or `wd` directory is one the shell computes only when the shell expands or globs its word; Python's `chdir()` is read as `setwd()` is, a relative one placed where an earlier `os.chdir()` of a literal on a line with no indentation, no `:` and no bracket left open moved R (any other `chdir()` may not have run); the evaluator's guard refuses `eval(quote(q()))`, `do.call(eval, list(quote(q())))` and `rlang::exec(eval, quote(q()))` as `q()`; fs's copies and moves write their `new_path`; `setwd(here::here())` stays level 4, a directory the code computes. |
| Fixed | FIX-28 (#93, issue #86): a T console's call turns bracketed paste on in its own modes, so a paste is one draft however late the composer reads it; timing stays for terminals without it (D-263, amends IC-76); review round 1: a newline after a paste's end in its read stays in the draft, and a pasted Ctrl-C is text; review round 3: a key batch that holds a paste marker, or is read while a paste is open, holds no Ctrl-C key, and an end marker read with no paste open ends one, the text before it pasted; review round 4: a Ctrl-C byte in the read after such a batch, on the polling beat with no empty read between, is pasted text too, so a Ctrl-C byte in a paste split again before its own end marker pauses the run only after a stall of more than about 0.1 s; review round 6: an open paste holds no Ctrl-C key only until 2 s after its last read, so a paste whose end marker a question took no longer keeps Ctrl-C from pausing the run, and at the prompt's editor a Ctrl-C byte or a cursor key inside a paste is text, no longer handing the draft over and dropping the rest of the paste. |
| Fixed | FIX-29 (#93, issue #85): a console turn's block records what its prompt was sent with as `#< ` lines (the `@file` heads and `!code` notes), which a live re-ask sends again without reading the file; block and direct R headers name what each step created (`created=`), and after each `/undo`, `/redo`, `/retry` and `!` line a direct R line that uses an undone step's object is switched off with `#~` and back on after `/redo` (D-264, IC-49 amended in place); review round 1: a name holding a comma is left out of `created=`; review round 3: a lone carriage return in the text a prompt was sent with ends a `#<` line, as R reads it; review round 6: a `!code` note is split at a lone carriage return too, so the `#<` run holds the lines it was sent with and a live re-ask sends the same `user_ran` and `user_files` blocks; a header value holding a control character (C0, DEL or C1) is quoted, which writes it as a Unicode escape, and printed output, bridge digests and the names of `uses undone <names>` write control, bidi and zero-width characters as `<U+XXXX>`. |
| Fixed | FIX-30 (#93): a console statement ends with `model = "..."` and `mode = "..."` when its turn ran with a model or mode the statement would not get without them (after `/model`, `/mode`, the plan menu, or in a console started as `peter(mode = plan)`), so a live re-ask asks each turn on the model and in the mode its statement names, else its session's from the turns before (D-265, IC-49 amended in place); this closes FIX-21's note on the console's starting mode. |
| Fixed | FIX-31 (#93): only the run of lines starting `#<` that opens a console turn's block in an `.R` document is read back, and none from a document with malformed markers; recorded code that would extend the run gets one more `#` (`##<`), as does a comment line of `!` code shaped like a console line, and `/undo`, `/undo`, `/redo`, `/redo` brings back both blocks (D-266, D-264 amended). |
| Fixed | FIX-32 (#93): the permission findings of the live sessions: deny and ask rules match a read-only command (`r(sh:cat *)` denies `peter$sh("cat f")`); `system2()`'s `env` is read as the start of its command; a refused call's text ends "Nothing in this call ran."; the computed-command refusal fits the console's row; the `<r_session>` line says "use peter$sh(); read $stdout."; a nested `peter$sh()` ask shows its command; the cheat sheet and the yolo notice name the refusal; the console's plan menu names no call for R's prompt; `?gptr_security` says that Codex's own shell runs outside gptr's gate in every mode (D-267); review round 1: the rules read a command run inside a function the code calls, and `peter$` calls in R served to claude-cli, codex or an MCP client meet the rules and the critical guard; review round 2: a nested `peter$sh()` ask shows its other inputs, and the idle gate's notice stays out of served R's result; review round 3: a question an ask rule asks offers no `[a]lways` rule, and an `sh:` glob ending in ` *` also matches the command alone (`r(sh:sh *)` denies `peter$sh("sh", input = cmd)`); review round 4: an `a` or `p` typed at an ask rule's question says which rule asks, escaped, and idle served R reads a nested `peter$sh()` in its `wd`; review rounds 5 and 6: a registered secret handed to a child through the `env` of `peter$sh()` or `peter$script()` asks as a read does, a permission question shows it as its marker, and idle served R meets the same guard; review round 6 (the secret writer): reading a registered secret asks in auto through a .env or .Renviron file or one gptr_env() loaded, a `$NAME` read of a registered name in a command line or Python, `Sys.getenv()` of a variable the code only sets to strings and a name in any letter case; `peter$sh()`, `peter$bg()` and `peter$script()` sending a secret over the network ask in yolo; an `r(secret:NAME)` deny or ask rule stops a member's `env` hand-over in the loop, in served R during a run and for `peter$script()`; no permission question or blocked condition shows a registered secret, and the console shows the model output it indents, and its warnings, redacted; its verification: `Sys.getenv()` of a variable none of whose strings names a secret is a computed name (level 3) again, so a function's argument or data mask that shadows a string binding no longer reads as level 1 (yolo had sent such a value over the network with no question); a key the environment finds again keeps its `gptr_env()` file, so reading that file asks in a run; a .env file is `.env`, `.env.<suffix>`, `<name>.env` or `.Renviron`, read in R only by a function that reads text; code that starts a process and holds a string naming a network program counts as a network sink; a nested ask rule is asked in the call's one question. |
| Fixed | FIX-33 (#93): the transcript findings of the live sessions: model code cannot write a steer, follow-up or block marker line (one more `#`; only whole comment lines read back), a block that would still leave the markers malformed is not written and is named, `sha` ignores trailing blanks and carriage returns, a `!` line that assigns a name again stays on, code that made objects is recorded though its call failed part-way or said `record = false`, `gptr_export()` admits `@objects` and leaves out undone blocks and the `#< ` run, `/retry` sends its notes again, a plan line names no deleted file, and `gptr_source(model =)` re-asks with another model (D-268); ALL-6 and PERM-8's transcript part are not fixed; review round 1: a lone carriage return in model code ends a line, as the evaluator reads it; review round 2: `gptr_export()` exports code that calls `peter$sh()`, and NEWS and the vignette say that a turn naming no model or mode gets its session's; review round 3: a bridge digest is one line, so a job name the model chose writes no steer or R line, the rewind note counts what was not redone and `/redo` says so, and the README says that `model =` picks your own model for a live re-ask; review round 6: a block main recorded before FIX-33 is fresh again by its untrimmed `sha`, so a live re-ask regenerates it, and a lone carriage return ends a line of printed output and of a document read back, as `source()` reads it; output that is not valid UTF-8 is recorded with `<xx>` bytes. |
| Fixed | FIX-34 (#93): the console findings of the live sessions: a Tab after a multi-line bracketed paste read with it sends it; an `@file` line that is not UTF-8 is read as CP1252 instead of dropping the prompt; `/model`'s switch names the full id a CLI's `default` runs; a macOS paste's echoed last line no longer shares the hint's or the re-ask's row; NEWS says a paste at a question is kept only in a macOS terminal; the docs advise `reset` after a crash; `r` code the evaluator never runs, such as `q()`, is refused without a question in every mode (D-269); review round 1: a block pasted at the pause menu's steer or follow-up question is one message, and a refusal's reason drops the guard's `Not run: `; review round 2: a block pasted at its key question is asked again, not read as a key, and its echoed last line no longer shares a row there either; review round 3: 04's IC-75 and IC-76 state the pause menu's paste rules; review round 4: completion offers no name holding a control character (C0 or C1), and readline no longer completes a `!` line's string as a file name itself; `@` completion no longer fails in a folder whose first name is not ASCII; an `@file` line's bytes CP1252 lacks read as `<xx>`, and `raw_to_utf8()` reads them as `?`, on every platform; review round 5: an `@name` is read in any script's letters, and one nothing has is read as its leading ASCII run; review round 6: a quoted `@` name too long for a path is sent as text, and R no longer prints it raw, escapes included, in a warning. |
| Fixed | FIX-35 (#93): the owned headless browser's close waits up to 2 s for the helpers it recorded to exit, then, if any still runs, signals every recorded helper (one already gone reads "dead") and waits for them in the rest of its 10 s deadline, so a Chrome renderer the scheduler starves under load no longer fails it with "The owned headless browser family did not finish cleanup." (the full-suite failures in Verified); opening retries a pending browser's failed cleanup, so a failed startup no longer leaves every later session check HTTP-only (D-271, amends D-233). |
| Fixed | FIX-36 (#93): `Sys.setenv()` and `Sys.unsetenv()` of `R_USER_CONFIG_DIR`, `XDG_CONFIG_HOME`, `APPDATA`, `HOME` or `USERPROFILE`, and a Python `os.environ` write of one, are level 4 `control`, so in auto too a person is asked before such a call moves gptr's config folder or the home, and with them the control paths (D-272); review round 1: in any letter case, also a name the classifier cannot read (`do.call(Sys.setenv, ...)`), `readRenviron()` and `dotenv::load_dot_env()`; review round 2: also `peter$knit("python", code)`'s code and `withr::local_envvar()` and `withr::with_envvar()`; review rounds 3 to 6: part names (`.n =`), helpers the code binds, a variable a registered provider reads and the names the claude and codex CLIs keep, a Python subscript read to its closing bracket and a name it cannot read are control; review round 6 (gate): `do.call()` of a `list()` or `c()` written out and `rlang::exec()` are read as the call they make, so `do.call(Sys.setenv, list(TZ = "UTC"))` is level 2 and the names passed to a setter handed to `lapply()`, `Map()`, `do.call()` or another function the classifier knows calls it (such as `sapply()` or `purrr::map()`) are level 4 `control`, as `?gptr_security` now says; Python code is read as Python joins a line ending in a backslash outside a comment and a parenthesised `os.environ`. Not covered: the variable changes Open names. |
| Merged | P29 (#93, merged as `d3c653a3`): `gptr_tailor()` builds a harness, a function called exactly like `peter()` with fixed arguments, the person's own rules and coaching (a note, skills, a review, rules); `gptr_coach()` improves the coaching by running the task in separate R processes, on API keys and on Claude Code and Codex plans; harness and coaching calls replay without a model ([P29](plan/P29-gptr-coach.md), [log](progress/P29.md), IC-83..IC-89, D-273..D-290; the gateway refreeze is D-291). |
| Fixed | The comprehensive review and fix pass (FIX-37..FIX-48, CI-106, D-291..D-300): a review of `f690afc7` with 15 lenses planned 168 items and 67 decisions; twelve lanes fixed them test first and the integration merged them on `4cf922a4`, CI green: the classifier and paths (FIX-37, D-292..D-294), secrets (FIX-38, D-295), the console (FIX-39, D-296), documents (FIX-40), coaching children and calls (FIX-41, FIX-42, D-295, D-297; F-58 held back, landed in FIX-49), the runtime (FIX-43, D-298), extensions and MCP (FIX-44, D-299), sessions (FIX-45, D-298), providers (FIX-46), the user docs (FIX-47), the CI lanes' time (CI-106), the records and the regeneration (FIX-48, D-300). |
| Fixed, CI only | CI-107: every job of `R-CMD-check.yaml` and `Windows-check.yaml` has 20 minutes, a gate 5. The whole offline suite runs only in gated shards (Ubuntu `LC_ALL=C` 4, macOS 5, the connection gate 9, Windows release 10); `ubuntu-latest (release)` gates the connection shards and `ubuntu-latest (devel)` the CRAN-mode R-devel job, which, like copy-safety, installs no Suggests, so a cold R-devel cache no longer builds duckdb for an hour; the other rows check with CRAN's test list. About 380 job-minutes, against 570, and about 20 minutes of wall clock, estimated (D-239 amended). Its first hosted run, on `1cd31f4c`, took 17.8 minutes of wall clock for `R-CMD-check.yaml` and 14.0 for `Windows-check.yaml`, the slowest job macOS shard 3 at 17.5, all 43 checks green; on `8c0d1d0a` all 43 are green too. |
| Fixed | FIX-49, the last fix lanes (copy, fence, ckpt, merged with CI-107's lane as `aaf09eb5`): an inline function forwarded through a wrapper, also from a call made off the call stack, and a worker's shipped objects are no longer copied on the next edit (copy-1, copy-2); F-58: the classifier reads the literal path of `write.csv()` and its kin, and the coaching fence refuses dynamic rows and writes to unknown or computed paths (D-297); a doubled slash in a glob word (glob-1), `assign()` and `list2env()` in loops (F-6 residual), the checkpoint baseline's classing cost (F-80) and the spelling of three error texts (ack-1). |
| Verified, live | The live release run on `1cd31f4c` (ledger live-9, with the F-58 fence): live-coach and live-cli 58 of 58, the stream at the highest reasoning effort (1143 s) not cut by the 90 s idle timeout (F-132), sessions on three models, a replay with 0 requests, and no secret in the 306 files scanned. |
| Fixed | FIX-50, the live run's four findings: the coaching record and projection count cache tokens (L1); `?gptr_step` says that a stepped session's run goes on in later blocking gptr calls, the contract's design (L2); `replay = "record"` without write consent says that nothing was recorded (L3); a turn cut at the output limit gives a notice (L4). |
| Fixed | FIX-51: the classifier reads `ggplot2::ggsave()`'s `path` as the folder of the write, so a plot saved outside the project reads as such and a coaching run can no longer write outside its scratch folder that way; the records follow FIX-49, FIX-50, CI-107 and the live run. |
| Closed | From the PRs #78-#83 Open list: the test vault's fixed key list (CI-87, by CI-99), the writer's startup order (CI-88, CI-101), bg-1 and plan-execute not run live (FIX-21), the skipped replay of a piped turn equal to a recorded steer (FIX-16, FIX-22), a job's end time at its first look (FIX-15, FIX-23), the replay srcrefs and the refused console transcript export (FIX-13, FIX-24 and FIX-25), the abort inside a unit and before a failure (CI-97, FIX-26), base `system()` with a computed command (FIX-18, by FIX-27), the live re-ask without the `@file` head and the `!code` line using an undone turn's object (FIX-20 R27 and R29, FIX-29), a model `r` call that failed after an assignment (FIX-21, FIX-33), a console turn's context object in an export (FIX-25, FIX-33), a steer line or marker comment in recorded code (FIX-31, FIX-33); of CI-93's other notes, the BOM block's warning under `LC_ALL=C` (CI-100). |
| Verified | Each record's red and green runs on its branch, in UTF-8 and under `LC_ALL=C LANG=C`. On `claude/v1-fixes`, locally on macOS, with `NOT_CRAN=true`, the SIGINT reset and a short `TMPDIR`: on the merge `0768fb35` (code `9f015596`) the neighbours (every `doc-`, `console-`, `perm`, `risk`, `rules`, `nested`, `bridge`, `gptr-`, `session-`, `ckpt-`, `eval-`, `agent-` and `tool-` file, and `copy-ckpt`) FAIL 0 WARN 0 SKIP 44 PASS 16095 under `LC_ALL=C LANG=C` and the full suite in UTF-8 under the heavy lock FAIL 9 WARN 0 SKIP 66 PASS 38818 at a load average near 215, from three timing files that pass alone (PASS 1236; artifact-app's browser cleanup failure is the kind FIX-35 traces to a renderer starved under load and fixes); the review round's CRAN verifier on `0768fb35`: CRAN-mode `R CMD check --as-cran` under `env -i` Status OK with no NOTE in 113 s (tests 14 s), incoming feasibility with remote checks OK, `dev/ci/isolated-check.R check` 0 errors, 0 warnings, 0 notes (FAIL 0 SKIP 83 PASS 38716), the URL check 0 problems; on review round 1's code `fbde4941` the same neighbours with every `mcp-` and `arch-` file FAIL 0 WARN 0 SKIP 16 PASS 17208 in UTF-8 and FAIL 0 WARN 0 SKIP 45 PASS 17010 under `LC_ALL=C LANG=C`, the full suite in UTF-8 under the heavy lock FAIL 0 WARN 0 SKIP 66 PASS 38855 (27 min), CRAN-mode `R CMD check --as-cran` under `env -i` Status OK with no NOTE (tests 16 s, tarball sha256 `034e3693`), lint of the changed files clean, `document()` no diff, `check-docs.R` 0 problems, the four plan checks pass, `dev/release/tests` PASS 290, the spelling check clean and `dev/bench/tokens/run.R --check` OK; on review round 2's code `c03c72db` the same neighbours FAIL 0 WARN 0 SKIP 45 PASS 17028 under `LC_ALL=C LANG=C`, the full suite in UTF-8 under the heavy lock FAIL 1 WARN 0 SKIP 66 PASS 38873 (29 min), the one test-artifact-app.R's headless browser cleanup, which passes alone (PASS 707), the failure FIX-35 traces to a renderer starved under load and fixes, CRAN-mode `R CMD check --as-cran` under `env -i` Status OK with no NOTE (tests 16 s, tarball sha256 `154723ba`), lint clean, `document()` no diff, `check-docs.R` 0 problems, `dev/release/tests` PASS 290 and the spelling check clean; the round's CRAN verifier on `15fd6066`: Status OK with no NOTE in 114 s, incoming feasibility OK, `isolated-check.R check` 0 errors, 0 warnings, 0 notes (FAIL 0 SKIP 83 PASS 38745), the URL check 0 problems; on review round 3's code `70e67aac` the same neighbours without `arch-` FAIL 0 WARN 0 SKIP 16 PASS 17220 in UTF-8 and FAIL 0 WARN 0 SKIP 45 PASS 17022 under `LC_ALL=C LANG=C`, lint of the 18 changed R and test files clean, `document()` no diff and `check-docs.R` 0 problems, with no full suite or `R CMD check` run on it; the round's CRAN verifier on `7fe6cff5` (code `c03c72db`): Status OK with no NOTE in 114 s, incoming feasibility OK, `isolated-check.R check` 0 errors, 0 warnings, 0 notes (FAIL 0 SKIP 83 PASS 38763), the URL check 0 problems; on review round 4's merge of `claude/v1-fix-gate` (`f5e527ac`) and FIX-36's review round 2, `8903fdb1` (`de2212c6`'s code), every `perm`, `risk`, `rules`, `nested`, `bridge`, `mcp-`, `gptr-config`, `agent-`, `tool-`, `session-`, `py`, `knit`, `console-`, `doc-`, `artifact-`, `proc-`, `auth-`, `utils-` and `zzz` file FAIL 0 WARN 0 SKIP 61 PASS 22614 under `LC_ALL=C LANG=C`, the full suite in UTF-8 under the heavy lock FAIL 0 WARN 0 SKIP 66 PASS 39246 (33 min, no headless browser cleanup failure), lint of the 10 changed R and test files clean, `document()` no diff, `check-docs.R` 0 problems, the four plan checks pass, `dev/release/tests` PASS 290 and the spelling check clean once `inst/WORDLIST` takes three words of FIX-36's help text, with no `R CMD check` run; on review round 5's merge of `claude/v1-fix-win42`, `claude/v1-fix-env3`, `claude/v1-fix-gate5`, `claude/v1-fix-secret5`, `claude/v1-fix-console5` and `claude/v1-fix-docs5` (`112f1a57`), with `getwd()` and `setwd()` read as D-272's helpers (`d84ccfd6`), and of its fix branches `claude/v1-fix-class6` and `claude/v1-fix-cons6` (`8e549ad6`), with `fs_path()` an L0 helper the console may call (`4d2aff09`), on `4d2aff09`'s code every `perm`, `risk`, `rules`, `nested`, `bridge`, `mcp-`, `gptr-config`, `agent-`, `tool-`, `session-`, `py`, `knit`, `secrets`, `auth-`, `console-`, `doc-`, `utils-`, `artifact-`, `proc-` and `zzz` file FAIL 0 WARN 0 SKIP 61 PASS 23098 under `LC_ALL=C LANG=C`, the full suite in UTF-8 under the heavy lock FAIL 0 WARN 0 SKIP 66 PASS 39692 (31 min), lint of the 19 R and test files changed since `fe873436` clean, `document()` no diff, `check-docs.R` 0 problems, the four plan checks pass, `dev/release/tests` PASS 290 and the spelling check clean, with no `R CMD check` run; on review round 6's merge of `claude/v1-fix-gate6` (with `claude/v1-fix-win6`), `claude/v1-fix-secret6`, `claude/v1-fix-console6` and `claude/v1-fix-trans6` (`909350e6`), with the docs lens's two vignette sentences (`0c3e7f2f`), on `0c3e7f2f` every `perm`, `risk`, `rules`, `nested`, `bridge`, `mcp-`, `gptr-config`, `agent-`, `tool-`, `session-`, `py`, `knit`, `secrets`, `auth-`, `console-`, `doc-`, `utils-`, `eval-` and `zzz` file FAIL 0 WARN 0 SKIP 52 PASS 18600 under `LC_ALL=C LANG=C`, the full suite in UTF-8 under the heavy lock FAIL 0 WARN 0 SKIP 66 PASS 40105 (30 min), ten of the changed test files against the installed package FAIL 0 PASS 4563 in UTF-8 and FAIL 0 SKIP 12 PASS 4467 under `LC_ALL=C LANG=C`, lint of the 34 R and test files changed since `3cd3b146` clean, `document()` no diff, `check-docs.R` 0 problems, the four plan checks pass, `dev/release/tests` PASS 290 and the spelling check clean, with no `R CMD check` run; two of the four final verdicts (gate6's and secret6's) left open items, not fixed here and recorded in `progress/open-findings.md`. For PR #88, on the merged code `556acb00`, locally on macOS: the neighbours of FIX-21 and FIX-22 (every `console-`, `agent-`, `perm-` and `doc-` file, with `gptr-sdk`, `gptr-gateway`, `session-object`, `tool-ask`, `injection-e2e`, `arch-layers`, `lint-rules` and `zzz`; `NOT_CRAN=true`, SIGINT at its default): FAIL 0 WARN 0 SKIP 3 PASS 10612 in UTF-8, FAIL 0 WARN 0 SKIP 30 PASS 10434 under `LC_ALL=C LANG=C`; lint of the 29 changed R and test files clean, `document()` leaves no diff, the plan checks pass. On the final head `e1b6ca59` (no R code changed after `556acb00`): CRAN-mode `R CMD check --as-cran` under `env -i`, with no secret-looking variable, Status OK in 149 s (tests 14 s); `dev/ci/isolated-check.R check` 0 errors, 0 warnings, 0 notes, FAIL 0 SKIP 85 PASS 38228; R-hub Windows R-devel, Windows R-release and Ubuntu gcc 12 succeed; hosted CI: PR #88's 23 checks pass, the token benchmark on a re-run after Ubuntu's apt mirror stalled it, and so do main's three workflows on the merge `c0dd52b7`, R-CMD-check after the same re-run; win-builder, with the tarball built from `e1b6ca59` (sha256 `92c94f9e`): R-release (4.6.1) and R-oldrelease (4.5.3) give Status OK and no NOTE, the whole checks 501 s and 693 s. Their first checks stopped inside "checking CRAN incoming feasibility" without a message (30 s and 91 s), on win-builder's side: the re-runs passed that step in 12 s and 18 s, and it passes locally with network access in 15 s. The R-devel queue did not run on 2026-10-26 (13 uploads waiting at 12:32, gptr's among them), so R-devel on Windows is R-hub's check. `pak::pak("Broccolito/gptr")` installs `main` (`c0dd52b7`) into the maintainer's R 4.6.1 user library in 31 s; a fresh R loads it and runs `peter()` and `example(gptr_wait)` with the scripted model. The comprehensive fix pass on `4cf922a4`: CI green (runs 41080141377 and 41080141232), the CRAN-mode checks in 256 s of 480 (Ubuntu R-devel) and 494 s of 600 (Windows), and locally `R CMD check --as-cran` in CRAN mode under `env -i` Status OK with no NOTE in 144 s (tests [20s/20s], FAIL 0 SKIP 954 PASS 3466), `check-docs.R`, `check-files.R all` and `check-examples.R` 0 problems (FIX-48). On `1cd31f4c` (FIX-49, CI-107): CI green, all 43 checks, and locally the CRAN-mode `R CMD check --as-cran` Status OK, 0 errors, 0 warnings, 0 notes in 146 s at low load, the tests FAIL 0 SKIP 954 PASS 3497 in about 20 s, installed size 8.0 to 8.1 Mb (R 6.1, doc 1.3); the incoming check's only NOTE is the 404 of `https://broccolito.github.io/gptr/articles/tailor-and-coach.html`, which resolves once `main`'s pkgdown deploys; reverse dependencies none (queried 2026-10-30). On `8c0d1d0a` (FIX-50): CI green, all 43 checks. |
| Open | Every finding still open is a row of [the ledger](progress/open-findings.md) with its status (the pass closed 32 rows and added 16): F-58's residual, a non-empty literal passed by position read as the path where R cannot place the path argument (`write.csv('a', file.path(d, 'x.csv'))` passes the fence; IC-86, 08 section 3.5 limit 4, D-297), and the rest of FIX-49's Open; copy-1's residual (an inline function written in a frame that also binds the object); the classifier's documented limits and accepted costs; P29's own (a result past 64 MiB after the fallback, a positional `wd` and unreadable code outside the fence, coaching spend not in the session file, P29h deferred); the console, transcript and Windows writer limits; the gaps of L-35..L-39; a gate's reading of a partial re-run under CI-107's layout; PERM-4 and PV-4 (b), the maintainer's. |
| Remaining | In order (F-156): (1) the final checks on the final head (L-27); (2) push, read every job until green, rewrite PR #93's title and body to cover FIX-27..FIX-51 and the live run (L-28); (3) the Windows Codex hook once (F-59), since live-coach, live-cli and the request at the highest effort (F-132) ran on `1cd31f4c` (live-9 closed); (4) merge #93, wait for the pkgdown deploy of `articles/tailor-and-coach.html`, then the incoming check with remote URLs, win-builder and R-hub on the final tarball and `cran-comments.md`'s hosted results and reverse-dependency date (L-29, F-142); (5) watch `main`'s CI (L-30); (6) clean up branches and worktrees, asking first about `claude/p29-gptr-coach` and the `gptr-p29` worktrees (L-31); (7) update the maintainer's checkout (L-32); (8) the CRAN submission and P25's live steps are the maintainer's (L-33); (9) report to the maintainer and update the memory files (L-71). |

## Historical checkpoint — P28, CI-92..97, FIX-20 and the dev docs (PRs #78-#83), 2026-10-25

`main` takes PRs #78-#83 in this order, each up to date with `main` and its 14 required checks green
before it merges; plan [P28](plan/P28-console-codex.md) and its [log](progress/P28.md), CI-92..CI-97
and FIX-20 in [fixes](progress/fixes.md), decisions D-242..D-245, D-253 and D-254 and the D-240
amendments in `DEVIATIONS.md`.

| Status | Result |
|---|---|
| Merged | #78: P28, the Codex-style `peter()` console (Tasks 1-92), `b90a0040`. #79: CI-92, INFRA-03's driver answers the pause menu at its chevron; CI-93, the check fits CRAN's 600 s budget (the cran-mode lane fails on a NOTE or over 480 s, the new `windows-latest (release, NOT_CRAN=false)` job checks the package as CRAN does and fails on a NOTE or over 600 s, the CRAN test list goes from 66 files to 35), `f8c48802`. #80: FIX-20, the console review fixes (33 of 34 findings fixed, R29 in part; D-253), `5ee45a04`. #81: CI-94, a paste on the polling beat is timed by its last key's read (`console_keys()`, `console_typed_chars()`); CI-95, the 4 security test blocks of 500 ms or more on Windows skip on CRAN again (D-240); CI-96, the macOS row of `R-CMD-check.yaml` has 60 minutes; `cbb1897d`. #82: CI-97, an HTTP stream checks the abort before each unit and the body's end (D-254), `b58d1e1b`. #83: the dev docs (one format for `dev/*.md`, the `dev/README.md` inventory and CI table, `AGENTS.md` as an exact copy of `CLAUDE.md`, the cheat sheet `07d70c6a`, P28's A7, the CI-94 rate, `cran-comments.md` from the final win-builder and R-hub runs). Before them, #52-#77 (CI-74..CI-91, FIX-13..FIX-19). FIX-20's R22 also closes FIX-13's note that `/exit` released the console session's undo images (`gptr_rewind(s)` after `/exit` restores no object on `b90a0040`, restores it on `f04c3309`). |
| Verified | Final code (`main` `b58d1e1b`, tree `ff2f16d9`, #82's head `1536c273`): `dev/ci/isolated-check.R` on a fresh worktree 0 errors, 0 warnings, 0 notes (25 min); `R CMD check --as-cran` of the built tarball in CRAN mode (`NOT_CRAN` unset, CRAN's timing thresholds, both manuals) Status OK in 129 s, `Running 'testthat.R' [12s/13s]`, installed size 7.9 Mb (INFO); `main` at `cbb1897d`: R-CMD-check (40227045686), Windows-check (40227045682) and pkgdown (40227045758) green; win-builder and R-hub: see `cran-comments.md`. #78: all 22 check runs green on `ecfad58c`. #79: INFRA-03 30 of 30 runs PASS 145 and 10 of 10 at load 254-465; with P28 merged 5 of 5 PASS 151 (UTF-8) and 3 of 3 PASS 136 SKIP 1 (`LC_ALL=C`); the CRAN list 12.3-12.9 s from 21.2-23.1 s; `R CMD check --as-cran --no-manual` in CRAN mode Status OK in 139 s. #80 at `e8f2728f`: console neighbours FAIL 0 SKIP 2 PASS 8796, `LC_ALL=C` FAIL 0 SKIP 29 PASS 8618, INFRA-03 run in both. #81 and #82: 23 of 23 checks green. #83: both letter pages of the sheet fit (column slack [5, 3, 15, 0] and [11, 10, 2, 0] px, no text wider than its column); `dev/release/tests` (pkgdown) PASS 17 in UTF-8 and `LC_ALL=C`; `check-files.R pkgdown` 0 problems; the four plan checks pass. |
| Open | Found, not fixed: base `system()` with a command computed at run time escapes `sh:` rules (advisory gate, FIX-18); a new piped turn equal to a steer recorded in an earlier replayed block is skipped on replay (IC-55, FIX-16); a background job's end time is its first status look (FIX-15); bg-1 and plan-execute not exercised live; `gptr_source(replay = "replay")` keeps srcrefs, so replayed ggplot scale calls carry the document's text, and `gptr_export()` refuses console transcripts (FIX-13); `tests/testthat/setup.R` blanks a fixed list of keys, so a host secret can enter the test vault (CI-87); the writer's startup branch checks the ready file before liveness (CI-88); Windows setup's pak download sometimes times out (60 s; `R_DEFAULT_INTERNET_TIMEOUT` if it recurs); no CRAN test reaches 10 R files (CI-93); a live re-ask does not resend an `@file`'s head (FIX-20 R27); a `!code` line using an undone turn's object stays live in the transcript (FIX-20 R29); a paste still splits when a read comes more than about 145 ms late (IC-76's 0.2 s bound; only bracketed paste could detect a paste without timing, CI-94); a Windows security block near 500 ms can cross D-240's 500 ms line between runs (CI-95); the macOS row's time grows with its serial pty tests (CI-96); a transfer failure in the same reactor iteration as an abort still ends `error`, and events inside one unit still follow the flag (CI-97); on 2026-10-25 Ubuntu's apt mirror stalled twice, and after setups of 30 and 19 minutes two Ubuntu jobs reached their 45-minute limit in R CMD check, both passing on a re-run. The other Open notes of CI-93 and FIX-20 are in their records. |
| Remaining | The CRAN submission and P25's live steps are the maintainer's. |

## Historical checkpoint — P27 Windows coverage (PR #51), 2026-10-19

Branch `claude/windows-coverage-p27` (draft PR #51 into `main`, merged from `main` at `74de8c6` and
`d9a7840`), code head `406befb`; plan [P27](plan/P27-windows-coverage.md), fixes CI-25..CI-73 in
[fixes](progress/fixes.md), decisions D-228..D-235, the D-019 item 2 correction and the D-231 and
D-233 amendments in `DEVIATIONS.md`. Windows behaviour is claimed only from hosted runs.

| Status | Result |
|---|---|
| Fixed | Product: patch moves keep file links and 8.3 aliases; dangling Windows links are refused by write, edit, the scrub locks and the wire log and read as absent elsewhere, POSIX keeping the readlink rule (D-231); a `.gptr` junction onto a foreign directory is refused; cmd output is UTF-8 (D-229); the PowerShell route resolves a bare name as cmd does and returns the last command's status (D-235); Store aliases reached by 8.3 name are skipped; `kill_all()` stops a shell's background children on macOS and reads descendants from ps's own handle (D-233); the owned Chrome's close waits for its helpers; a background job's done read holds all output; per-turn `/undo` rows (D-228); gptr's own document writes (D-232); an exited app's family at launch; the DevTools port (D-230). CI and tests: plan gates, registries, Python, pwsh, startup guards, runner streams, RSS cap, mock accept, the suite's Windows profile, the job tests' release file, the R 4.2 mock, the observer retries (snapshots and construction), the observer's delete-pending files, the abort tests' first poll. |
| Unskipped | `skip_on_os("windows")` sites 77 -> 60; 8 tests renamed (P27 table). |
| Hosted | On `d9a7840` (`404b90a` merged with `main`): R-CMD-check run 39274424747 green on both attempts except `windows-latest (oldrel-4)` (native-08's observer construction, CI-72; native-01's delete-pending entry, CI-73) and `ubuntu-latest (oldrel-4)` (the 45-minute timeout, CI-71), so Windows release is green twice and the POSIX readlink rule (CI-68) and `proc_children()` (CI-69) passed hosted; the ordinary windows-by-file full suite (runs 39274424599, 39274441623), rscript-native (39274414158, 39274432989), the optional Windows packet (39274419504, 39274437600) and Exact-tarball on all five legs (39274429016, 39274447505) green twice. Earlier, on `85e5883` and its merge `74de8c6`: Windows release green on both and oldrel-4 on `74de8c6`, with both artifact session checks run on system Google Chrome. Local macOS on `d9a7840`: full suite FAIL 0 WARN 0 SKIP 63 PASS 34827, `R CMD check --as-cran` 0 errors, 0 warnings, 0 notes. |
| Open | Fixed after `d9a7840` and not yet run on hosted CI: the abort tests' race behind the ubuntu oldrel-4 hang (CI-71; why it lost on both attempts is not established), the observer's initial-deadline retry (CI-72) and the exactly delete-pending file (CI-73; the cause is inferred, and a pending directory would still fail). The observer retries (CI-70) did not cover native-01's entry. Unproven: CI-64's ubuntu cleanup race (about 1% of jobs) and INFRA-01's rate (CI-62); both ordinary by-file runs on `74de8c6` skipped the first session check as a browser startup failure. |
| Remaining | Every lane green on the final head, each Windows lane twice (P27 acceptance A1-A7, A9); nothing has run on `406befb`; Plan-gates and Optional-integrations have not run on this branch. |

## Historical checkpoint — final integration, 2026-10-15

Resumed from `dev/PAUSED_HANDOFF_2026-10-15.md`; the coordinator is
`/Users/wgu/.codex/worktrees/release-validation-notes/gptr`. Evidence:
`dev/.validation/readiness-20261011/resume-20261015-claude/` (ignored).

| Status | Result |
|---|---|
| Fixed, test only | `ubuntu-latest (release, LC_ALL=C)` failed on 138 because the wrapped-raw export test sourced a UTF-8 file with `encoding = "UTF-8"`, which stops at the first non-ASCII comment in a C locale. The test now sources in the native encoding; RED 3 failures, GREEN 211/0 in C and UTF-8 locales. |
| Fixed, test only | The bc13 Windows release binary-writer case timed out because a 1.93 s cold start used the 2 s no-progress window that IC-60 starts before lazy startup. The case now admits the production writer under its own 2 s deadline, then runs both timed writes unchanged. No production file changed; cold-start coverage stays in native04/native09. Two hosted Windows optional runs at `35536d4` pass it (22/0); both retain the optional-only absence-probe failure seen in every optional by-file run since 2026-10-12. |
| PASS, authenticated Jupyter | Fresh K run `k-4`: human local token sign-in, seven cells 1..7 with no errors, Idle, all 13 GUI predicates, widths 1440/320/768/1440, saved MIME/state/cleanup gates and authenticated shutdown; raw log has zero warnings (no heartbeat warning). 166.9 s, 779 MiB peak. `k-2` (DevTools 404) and `k-3` (stale-token 401) remain strict NONPASS. |
| NONPASS, VS Code terminal | Exact owned Code window and private R terminal started, but VS Code migrated `extensions.autoUpdate` to `"off"` and rewrote the private settings, so the packet's bind-time re-admission refused; the width body never ran. The agent's computer-use access is click-only in IDEs, so keyboard input must come from the maintainer. Editor LSP probe not run. |
| PASS, final local check | Head `5384c4d` (test fixes plus a documentation pass that removed 560 lines across README, NEWS, 14 guides, roxygen examples and site assets; R code unchanged): `R CMD check --as-cran --no-manual` Status OK, 0/0/0, 30,643 passed, 446 skipped, 474.5 s. Build 21.8 s, install 14.3 s. The final head adds only three prose corrections and deviation D-182: archive 2,635,034 B; normal installation 6,960,570 B (`R/gptr.rdb` 5,046,495 B, doc 1,189,909 B). |
| Unchanged | K build/install, as-CRAN, user install, Shiny, models/workflows, RStudio, R.app, PTY, Rscript/R Markdown results keep their scopes; Quarto closure serialization stays an external NONPASS. Installed size above 5 MB remains unmet. |
| Remaining | Final-head 13 required checks, PR6 merge, clean main install, public Pages verification. Final live Windows verification is the maintainer's separate last step. |

## Historical checkpoint — K Mac validation, 2026-10-15

Current evidence and exact source boundaries are recorded in
[Mac validation checkpoint](progress/mac-validation-20261015.md).
Package candidate K `2bf18595` in `/Users/wgu/.codex/worktrees/mac-final-integration/gptr`
passes its combined normal build/install, full as-CRAN check (0 errors/warnings/notes),
standard-user loading, plan checks and local site rebuild. Separate release notes
are integrated in `/Users/wgu/.codex/worktrees/release-validation-notes/gptr` while
active GUI tests retain K unchanged. The three focused fixes and a separate Qwen
steering/replay comparison pass; original failures and qualifications remain visible.
Native Code/Jupyter continuation, final-head required CI, PR6 merge and public-site
verification have separate gates in the linked checkpoint and ignored local
`host-r-reinstall-20261015/PLAN.md` ledger. No submission or release is claimed.
Final live Windows verification remains last after Mac work.

## Historical checkpoint — fresh Mac validation preparation, 2026-10-15

Coordinator worktree: `/Users/wgu/.codex/worktrees/skipped-platform-tests/gptr`,
branch `codex/skipped-platform-tests`. Package source is `a75fe3839cb20b700509d08396a2f030684d9e39`.
The maintainer replaced the VM route with a clean R installation on the original
Mac. The old R environment is backed up on WD_BLACK; R 4.6.1 ARM64 and R.app
GUI 1.83/build 8608 are installed and verified. The temporary-installer cleanup
failure is resolved by a separately reviewed successful cleanup; its original
failure receipt remains preserved. The primary dirty checkout, user files,
shared Ollama models and documentation servers are untouched.

| Status | Evidence and next action |
|---|---|
| Complete, fresh dependencies | 139 compatible binary packages cover 40 explicit testing/documentation/frontend roots plus rtiktoken. All selected namespaces verify with zero warnings. Cold magick and IRkernel initialization is isolated in a disposable probe; all eight installer-parent state checks pass. No old package library was restored. |
| Complete execution; independent review active | Fresh normal build/install: source archive 2,656,120 bytes; installed package 7,007,000 bytes; all 14 guides included. Whole family 41.336 seconds, peak sampled RSS 489.5 MiB; build/install 19.818/14.226 seconds. Original compilation and package contents retained. Installed 5 MB goal remains unmet. |
| Running, fresh validation | Three lanes bind the verified fresh artifact: Shiny/browser; models/workflows/compaction; frontends/UX. New-R source batches, full as-cran and plan checks remain pending. Prepared routes and old passes are not new-R acceptance. |
| Complete, preceding source scope | The same a75 source passed 200 files, 4,210 cases and 33,418 assertions with 44 accounted skips in the prior R environment. All eight caller, full-connection and owned-cleanup gates passed; one direct test-owned process warning remains qualified. |
| Retained, preceding full check | The a75 archive ran 30,625 assertions, zero test failures/warnings and 445 accounted skips. Its sole current-time NOTE remains visible and the strict controller was NONPASS. Fresh R as-cran must settle independently. |
| Complete, current hosted CI | All 13 a75 required jobs pass. Each Windows host preserves all 32 original native witnesses; oldrel-4's size NOTE remains visible. Final live Windows verification is a separate last gate. |
| Queued, delivery | PR6 remains draft/unmerged. Current-main synchronization, actual public Pages publication and the final standard-user-library installation follow Mac validation. CRAN submission is being prepared, not submitted. |

Root owns shared documents, dependencies, integration, Git and rebuilds. Fast alone
controls GUI interactions. Agents use separate private files, sessions, working
directories and outputs. Run independent tests concurrently after resource checks:
at most four private families/12 GiB aggregate declared R caps, ordinary CPU 1,
and at most two internally parallel heavy jobs/12 CPU workers. Admit a GPU or
large-memory test separately; never evict a shared model or stop an unowned process.
Preserve every original correctness, security, deadline, state and cleanup check.

Fresh-host evidence and the detailed local execution plan are in the ignored
`dev/.validation/readiness-20261011/host-r-reinstall-20261015/` tree. Outstanding
Mac work includes genuine Shiny create/edit/interaction and Shiny-specific history
exports/replay; fresh provider, worker/fan-out and compaction tests; native R.app,
RStudio, terminal, Code, R Markdown, Quarto and authenticated Jupyter checks;
combined source/as-cran checks; current-head CI, reviewed merge and public-site
verification. Earlier large in-memory, file/plugin/skill/MCP/search/download and
`.gptr` evidence retains its exact source scope. Client-specific limitations stay
explicit. Finish all Mac work before final live Windows verification.

The historical sections below retain their original dates, source revisions and
NONPASS qualifications. The UTM route is superseded. Rerun all four cross-plan
tools after this saved-plan update, using the clean control revision required
by the original native preflight. Those checks remain queued at this checkpoint.

## Historical integration checkpoint — `1d0e40f`, 2026-10-15

Coordinator worktree: `/Users/wgu/.codex/worktrees/skipped-platform-tests/gptr`, branch
`codex/skipped-platform-tests`. The tested RStudio width correction is committed at
`1d0e40fdfcef84daac6069b81fdc04b781dc808a`. The preceding normal artifact and comprehensive results
certify `1f9c18996bf3ff49f6174a95a7d0869647fe5ca7`; they do not certify the new correction. Primary
`/Users/wgu/Desktop/gptr`, working R/Code sessions, shared Ollama models and documentation servers
remain protected. PR6 is draft/unmerged; current public publication and CRAN submission remain
pending.

| Status | Evidence and next action |
|---|---|
| COMPLETE, causal RStudio diagnostic | Actual physical widening changes the host metric to99; eval_open changes width52 to100 and eval_restore resets a paired width99 to52. Fourteen retained trace rows establish the restoration cause. Original numerical/body/selected cleanup gates pass; full-width remains NONPASS. Diagnostic-only functions are restored and owned app/session16611/16625 are absent. |
| INTEGRATED, focused RStudio correction | Preserve an already-current width only when an interactive RStudio host metric changed during the tool, the metric is a valid integer10-10000, and it exactly matches the current width option. Ordinary, invalid, unmatched, unchanged, noninteractive and other-client widths still restore. Existing35 plus2 new cases pass286 assertions; two lints are zero. Success/error/interrupt, later tools, fixed cli.width, other options and full connections are covered. Baseline has six failures confined to the new genuine-resize case. Fresh normal build, native production resizing and combined checks are QUEUED. |
| COMPLETE, preceding source and models | The1f9 source scope passes200 files/4208 cases/33358 assertions with44 accounted skips, all-eight/full-connections/cleanup gates. Five live cases/ten phases pass: Claude/Codex exact dat regressions and zero-request replay; Azure steering/history/raw replay; two actual overlapping workers returning3/6; INLINE fanout/compaction/resume/replay. Inline fanout does not imply process parallelism. No paid/GPU/large-memory repeat is needed solely for this RStudio-specific correction. |
| COMPLETE, preceding native decisions | Current1f9 Jev logical/choice/score LIVE and fresh zero-request replay pass. Jev->Versa->Jev composition passes two native decisions/one chat, preserves session/copy/connection state and cleanup. Timings1.463/1.431/2.542s. No calibration, native wire-POST freshness or continuous memory-peak inference. |
| NONPASS, current Jupyter client | Human signed in at49582; all seven cells are saved with counts1-7 and zero cell errors, including actual R-tool42. Twelve of13 GUI predicates pass; completion remains Unknown. Full raw retains25 ping warnings plus one login401 warning. Controller589.251s/793.172MiB/519 valid samples; authenticated shutdown200, owned server27866/parent27796 and tab gone, protected7 exact. Installed JupyterServer2.21.1/Tornado6.5.10 use conflicting heartbeat units; the introduced30s flag was not unchanged-effective configuration. A private dependency compatibility correction and actual retry remain ONGOING; no authentication, warning, idle or keepalive waiver. Host notebook clipping is retained as client-specific evidence. |
| SOURCE READY, VS Code | Original Code4 refuses prebody because Foundation maps /private/tmp to /tmp. A private Darwin realpath correction passes positive/negative controls and compile/typecheck, retaining strict PID/cwd/env/AX checks. Runtime terminal and separate R-extension/editor completion are QUEUED against the fresh artifact; no old1f9 launch or admission bypass. |
| PREPARED, isolated R.app | Human approved private UTM. Official UTM4.7.5 build118, compatible Apple macOS26.6.2 restore image and trusted R4.5.0/GUI1.81 installer are downloaded and verified. VM created/booted FALSE; guest2CPU/4GiB/64GiB sparse disk requires6GiB host budget after healthy admission. Human completes Setup Assistant/password locally. Fresh archive, exact dependency versions and read-only guest transfer are QUEUED; host libraries/keys/preferences are not copied. Native guest UI/completion/scaling/progress remains UNRUN. |
| COMPLETE, preceding CI; delivery open | All13 required1f9 checks pass with strict main protection. Both Windows hosts have31646 ordinary assertions/107 skips and1906 native assertions/32 original witnesses/one native skip, zero failures/warnings. Oldrel-4 retains9.8Mb size NOTE. Current hosted Mac Status OK is separate from local clock NOTE. Final correction CI/reviewed merge/main sync/actual Pages publication are QUEUED; final live Windows follows completed Mac work. |
| RETAINED, package size and full check | Accepted preceding normal archive2655073B, installed6990541B/Rdb5039747B, combined docs1726611B/data0; build/install20.786/14.640s. Installed5MB goal remains unmet; source/docs/data goals met. Full archive check30565 passes/zero test failures or warnings/445 accounted skips, sole unable-to-verify-current-time NOTE. Strict controller remains NONPASS; no clock/trust change or suppression. Fresh measurements/check follow the correction. |
| RETAINED, other Mac scopes | Saved generated Shiny GUI, site preview, terminal completion/formatting, in-memory4GiB, file formats, skills/plugins/MCP/download/search, .gptr, ML/single-cell and history/replay retain their exact preceding-source scopes. Genuine Shiny deadline, scientific model-tool error, Quarto client-closure comparison and allocator-emitter limitations remain visible. Final relevant installed smoke checks and public deployment are pending. |

Three parallel lanes remain active: Shiny/browser; models/workflows/compaction; frontends/UX. Root
alone manages shared documents, dependencies, integration, Git and rebuilds; Fast alone controls
GUI. Independent agents use separate private sessions/libraries/working directories/output paths and
file ownership. At most four private families/12GiB aggregate declared caps, ordinary CPU1, at most
two internally parallel heavy jobs/12 workers; one GPU/high-memory family only if separately
admitted. Recheck CPU, memory pressure, interval swap, disk and thermal state before overlap.
GUI/auth waits leave independent bounded tests available. Preserve working sessions/shared models;
signal only verified owned identities. Finish Mac integration, native verification, current CI,
reviewed merge and actual publication before final live Windows verification.

Evidence root: `/Users/wgu/Desktop/gptr/dev/.validation/readiness-20261011`. RStudio exact fix
`eval-host-width-1f9c189-source-only-v2/ACTUAL-ACCEPTANCE.json` (9be1b1ed), integration
`root-eval-host-width-INTEGRATED.json`; trace
`native-rstudio-width-1f9c189-eval-trace-bound-prepared-v2`; Jupyter `CLIENT-ACTUAL-NONPASS.json`
(fed15297) and `GUI-SETTLEMENT-SOURCE-PROOF.json` (39ce876d); Jev/composition
`ACTUAL-DECISIONS-ACCEPTANCE.json` (b20aa444); all13 CI `FINAL-1F9C-DELIVERY-ACTUAL-ACCEPTANCE.json`
(ec8226db); UTM `GUI-SETUP.md` (9cdf19ab). All earlier prepared, paused and NONPASS evidence below
remains historical. Repeat four cross-plan tools after adopting this saved-plan update; prepared
packets are not actual passes.

## Historical validation checkpoint — certified `1f9c189`, 2026-10-15

Worktree `/Users/wgu/.codex/worktrees/skipped-platform-tests/gptr`, branch
`codex/skipped-platform-tests`; accepted artifact source `1f9c18996bf3ff49f6174a95a7d0869647fe5ca7`.
The supported zero-duration host-event yield is integrated and pushed. Primary
`/Users/wgu/Desktop/gptr`, working sessions and shared models remain protected. PR6 is
draft/unmerged; public deployment and CRAN submission are pending.

| Status | Settled evidence and next condition |
|---|---|
| COMPLETE, normal build/install | Archive 2,655,073 B; installed 6,990,541 B; `R/gptr.rdb` 5,039,747 B; combined doc/help/html 1,726,611 B; extdata 83,185 B/data 0. All 667 inputs/121 R files/14 guide pairs/64 exports/read-only installation match. Whole family 44.598 s/516.234 MiB sampled; inner build/install 20.786/14.640 s. Installed 5 MB goal remains unmet. |
| COMPLETE tests, check NOTE open | Original archive as-cran: 30,565 passes/zero test failures or warnings/445 accounted skips (418 On CRAN/27 specific). Sole NOTE: unable to verify current time. Child0/controller1 remains strict NONPASS; 573.627 s/1,961.375 MiB/487 samples0errors, all100 traced identities gone. No clock skew or exclusive cause is established. |
| COMPLETE, source scope | Five independent private sessions cover 200 files/4,208 cases/33,358 assertions/44 exact original skips. Each preserves all eight caller predicates/full connections/source/parent/owned cleanup. 1,030 samples0errors/peak3,256.141 MiB. B4 retains one test-owned direct ps_find_tree warning; captured wrapper and production process warnings are empty. No single-session or universal warning-signal claim. |
| COMPLETE, affected LIVE controls | Five cases/ten phases: Claude and Codex exact dat regression/raw replay; Azure Peter pipeline/history/raw replay; two genuine overlapping worker PIDs returning3/6; INLINE fanout/compaction plus fresh resume and strict replay. All scoped caller/resource/cleanup gates pass; resume/replay make zero requests. INLINE fanout does not establish process parallelism; unknown costs and unwitnessed CLI argv remain qualified. |
| COMPLETE, four plan tools | All four original tools pass119.475 s/1,587.188 MiB:25 plans/1,446 blocks/912 findings (822 INFO/90 historical WARN/zero ERROR),770 R blocks parse/style clean, lint0. Repeat after adopting this plan update. |
| ONGOING, native RStudio width | Supported host yield permits active-output shrink1,200->800 with reported81->52, but widening1,440 remains52. The original full-width gate remains NONPASS. A private eval_open/eval_restore trace is source-clear; its first attempt stops prebody at guarded input. No causal restoration diagnosis, complete width cure or trace acceptance yet. |
| NONPASS, native Jupyter authentication | Current V3 standard-auth test58947 closes before deadline without human login; no seven-cell execution/13GUI acceptance. Controller860.977 s/137.172 MiB/757 samples0errors/ownedcleanup; authenticated shutdown200, owned server79191/parent79188 and tab gone, protected sessions intact. Original RuntimeError/review/expired token instructions retained. Older V2 executes seven cells but has two host-warning NONPASS. Fresh lease needs renewed human readiness; no token disclosure or authentication bypass. |
| SOURCE READY, VS Code | Code4 public LaunchServices exact-PID startup, cleanup mocks and current-artifact binding are independently source-clear; private output root0700. Original180 s/2GiB terminal runtime remains queued after GUI settlement, with strict PID/cwd/env/AX guard before input. R-extension/editor completion remains separately queued. |
| HUMAN ENVIRONMENT PENDING, R.app | Same-user preference/window isolation is not established. No VM/user was created. Choice of a private UTM VM or separate Mac GUI user session is pending; VM setup requires compatible Apple restore image, local human Setup Assistant and verified guest UI route. Working R.app remains untouched. |
| RETAINED, previous frontend scopes | Genuine Shiny deadline NONPASS and separate saved-v2 GUI PASS remain distinct. Site render/responsive visual and plain-R terminal completion/formatting/control-C evidence retain their exact713 scopes; public documentation is unchanged by the reactor yield. Strict Quarto client-closure, scientific model-tool-error and narrow allocator limitations stay visible. |
| RUNNING, final-head CI/delivery | All13 current1f9 required job statuses succeed at18:02:19UTC; the finite final Windows oldrel raw/witness readback is being sealed. Current Windows release has31,646 ordinary assertions/107 original skips and1,906 native assertions/32 complete witnesses/one original skip, zero failures or warnings; cleanup and original guards pass. Hosted Mac Status OK/33,036 assertions/65 skips/zero failures or warnings is distinct from local clock NOTE. Reviewed PR6/main sync/public Pages remain pending; final live Windows verification follows completed Mac work. |

Evidence root `/Users/wgu/Desktop/gptr/dev/.validation/readiness-20261011`: normal
`ROOT-ACTUAL-ACCEPTANCE.json` (7bde16c2), normal Consumer (020a7636), source
`ALL-FIVE-SOURCE-ACTUAL-ACCEPTANCE.json` (2c0f6ee4), full check `PR5-ACTUAL-NONPASS.json`
(15be3612), independent B1/check (33d6462a), live `FIVE-CASE-TEN-PHASE-ACTUAL-ACCEPTANCE.json`
(0bfdbb95), plan actual (19552105), Jupyter `CLIENT-AUTH-BLOCKED-ACTUAL-NONPASS.json` (21c33879).
Historical source-only, paused, deadline, warning, model-style and resource failures below remain
unchanged.

Root coordinates three parallel lanes: Shiny/browser; models/workflows/compaction; frontends/UX. Use
separate private sessions/libraries/working directories/output paths and file ownership, with one
GUI owner. At most four private families/12GiB combined declared R caps, ordinary CPU1; at most two
internally parallel heavy jobs/12 aggregate workers. Check CPU, memory pressure, interval swap, disk
and thermal state before heavier overlap. GUI/authentication waiting leaves independent bounded
lanes available. Preserve working sessions/shared models; never stop unowned processes. Finish all
remaining Mac acceptance, integration/current CI/reviewed merge and actual publication before final
live Windows verification. Prepared packets and preceding artifacts are not current completion.

## Historical checkpoint — host-event yield integration, 2026-10-15

The short-process-poll path now uses a supported zero-duration R yield to service host events and
interrupts. Private red/green controls retain all 44 existing reactor cases: the baseline has seven
failures only in the three new cases; the fix passes 47 cases/239 assertions with zero errors,
warnings or skips. Both configured lints are zero; all eight caller-state checks, full connections
and source/parent/owned cleanup pass. Five hundred immediately-ready polls take 0.007 s in this
scoped test, with no added scheduling delay.

Fresh combined build/check, native RStudio resizing, affected live CLI/stream/worker/fanout controls
and final-head CI are pending. The following certified713 measurements belong to the preceding
artifact and do not certify the integrated yield. Root coordinates the same three parallel lanes;
Windows live verification remains last. Evidence:
`/Users/wgu/Desktop/gptr/dev/.validation/readiness-20261011/reactor-host-yield-713ba29-source-only-v2/ACTUAL-ACCEPTANCE.json`
(5c8e50b3).

## Historical checkpoint — certified `713ba29`, 2026-10-15

Coordinator source and accepted artifact: `713ba29f5e472a9926f7c2d79be7e850e5ecd8ee`, branch
`codex/skipped-platform-tests`, in `/Users/wgu/.codex/worktrees/skipped-platform-tests/gptr`.
Calendar-helper preservation, responsive Shiny guidance and socket-first browser cleanup are
integrated. Primary `/Users/wgu/Desktop/gptr`, working sessions and shared models remain protected.
No merge, submission or release completion is claimed.

| Status | Current evidence and remaining condition |
|---|---|
| COMPLETE, normal build/install | Archive 2,654,400 B; installed 6,989,513 B; `R/gptr.rdb` 5,039,714 B; combined documentation 1,725,639 B; extdata 83,185 B/data 0. Exact 667 inputs/121 R files/14 guide pairs/64 exports/read-only installation match. Family 45.252 s/516.516 MiB sampled. Installed 5 MB goal remains unmet. |
| COMPLETE tests, clock NOTE open | Original archive as-cran: 30,550 passes/zero test failures or warnings/445 accounted skips (418 On CRAN/27 specific). Sole NOTE: unable to verify current time; strict controller remains NONPASS. 554.842 s/1,877.578 MiB. The primary clock probe fails before datetime parsing; no clock skew or exclusive network/certificate cause is established. |
| COMPLETE, offline source scope | Five independent sessions cover all 200 files/4,205 cases/33,343 assertions/44 exact admitted skips. Each has all eight caller states, full connections, wrapper W0 and source/parent/owned cleanup intact. This is not a single-session suite or whole-warning-signal claim. |
| COMPLETE, four plan tools | All four pass in 118.110 s: 25 plans/1,446 blocks/912 findings, 822 INFO/90 historical WARN/zero ERROR; 770 R blocks parse/style clean and lint zero. Repeat after adopting this documentation update. |
| PARTIAL, genuine Shiny | The live generated workflow retains its deadline NONPASS. Its unchanged saved v2 passes a separate model-free GUI: 320/768/1,440 px, native 200% zoom, numeric and keyboard controls; GUI publication 144.831 s, whole family 164.668 s, complete raw streams quiet. No new paid generation or independent R-connection predicate is inferred. |
| COMPLETE, site preview | Current render and separate visual review pass: 14 guides/64 exports, white light default/dark logos, 320/768/1,440/1,920 px and native 200% to 100% zoom. Owned preview/tab are closed. Public deployment remains pending. |
| COMPLETE, scoped plain-R PTY | Actual 120 to 80 to 120 widths; default ANSI, inline completion before/after handled error, Ctrl-C recovery, tool/text fences and progress pass with all eight states/connections/W0/cleanup. Four manual RAM samples qualify resource coverage; no GUI or live-model extrapolation. |
| NONPASS, scientific PTY | Scientific steering observes 95 to 99 recovery, but the clean-path gate fails: the model calls unavailable `stats::mean`, then repairs it. Numerical recovery and cleanup do not erase the original tool error. Earlier recorded ML/single-cell Peter pipeline/raw-R replay remains separately accepted. |
| PARTIAL / NONPASS, native clients | Jupyter V2 runs seven cells/13 GUI predicates, but retains two host-warning strict NONPASS; V3 expires at the original 890 s authentication deadline before any cells, owned server/tab closed. VS Code3 has no owned AX window or R input; prebody 181.204 s timeout/owned cleanup remains NONPASS. R.app needs proven window/preference isolation or a separate GUI environment/deferral, not more general permission. Strict Quarto client-closure NONPASS remains separate. |
| ONGOING, RStudio width | Ordinary R without gptr shrinks physically 1,200 to 800 px and host width 81 to 52; Peter remains at 81. The return-to-1,200 leg was missed. Minimal poll/event-yield investigation and native verification are ongoing; neither a package fix nor a universal host limitation is established. |
| COMPLETE, narrow allocator controls | Three commands preserve four measured environment/options/cwd/RNG predicates after namespace preload. The original MallocStackLogging warning was not reproduced; its emitter remains unproved. Retain the RStudio app Electron ERR_CONNECTION_REFUSED diagnostic; no cold all-eight or whole-native-quiet claim. |
| COMPLETE CI, delivery open | All 13 required current713 checks succeed. Both Windows hosts run 1,906 native assertions/32 complete witnesses and 31,631 ordinary assertions with zero failures/warnings; ordinary skips 107/native skip 1 remain accounted. Oldrel-4 installed-size NOTE 9.8 Mb stays visible. PR6 is draft/unmerged; focused source review finds no concrete blocker. Remaining native Mac gates, merge/main sync and publication precede final live Windows verification/submission. |

**Coordinator update before adoption/merge:** replace the pending native GUI and event-yield fields
only when their final scoped receipts settle; do not infer passes from prepared packets or older
artifacts. CRAN submission is being prepared, not submitted. README installation continues to target
`main`.

Evidence root: `/Users/wgu/Desktop/gptr/dev/.validation/readiness-20261011`. Key receipts:
`normal-final-713ba29-CONSUMER-ACTUAL-ACCEPTANCE.json`, `c713/peer/PR5-ACTUAL-NONPASS.json`,
`mac-comprehensive-713ba29-final-five-batches-prepared/ALL-FIVE-SOURCE-ACTUAL-ACCEPTANCE.json`,
`plan-crosschecks-713ba29-final-checkpoint-bound-prepared/ACTUAL-ACCEPTANCE.json`,
`saved-generated-shiny-713-GUI300-ACTUAL-READBACK.json`,
`final-adopted-site-713ba29-bound-prepared/SITE-VISUAL-ACTUAL.json`, and the completion/scientific
PTY actuals. Retain all earlier NONPASS, paused, TZDIR, supervisor FIFO, native EOF, timeout and
model-style evidence with its original scope.

Root coordinates three lanes: Shiny/browser; models/workflows/compaction; frontends/UX. Private
sessions and separate ownership; one GUI lease. At most four families/12 GiB combined declared R
caps, ordinary CPU1; at most two internally parallel heavy jobs/12 aggregate workers. Recheck CPU,
memory pressure, interval swap, disk and thermal state before heavy overlap. Preserve working
sessions/shared models; signal only verified owned processes. An idle authentication/GUI wait leaves
independent bounded lanes available without adding another GUI owner. Finish Mac validation before
final live Windows verification.

## Historical checkpoint — certified `f48f825`, 2026-10-14

Clean product source is `2654a21`; normal/check/source acceptances remain `f48f825`. Tested builtin
guidance and Windows fixture changes are integrated; their fresh combined artifact/check is pending.
Historical results stay historical.

Normal build/install passes with five quiet logs and exact source/archive/read-only witnesses.
Archive is 2,654,286 B; installed 6,989,229 B; Rdb 5,039,928 B. Documentation is doc/help/html
1,224,500/485,171/15,771 B (combined 1,725,442 B), extdata 83,185 B, data 0. Outer build/install are
22.139/15.277 s; whole 43.790 s, sampled peak 520.84375 MiB. Default compilation and all guides
remain; installed 5 MB is unmet.

Full as-cran is Status OK: no errors/warnings/notes; 30,538 assertions and 445 skips (418 On CRAN/27
specific), 495.431 s/2,025.234375 MiB. Keep-source check size 10,069,760 B/Rdb 8,129,421 B is a
different profile; 10.5 Mb installed/R 8.5 Mb is INFO, not a NOTE. Prior clock/socket/memory
failures remain retained.

All five source batches pass 200 files/4,205 cases/33,331 assertions/44 accounted skips, with all
eight caller states, full connections and cleanup preserved per session. No single-session or
whole-signal warning claim follows. Four integration flows/history replay and strong INLINE fan-out
LIVE/resume/replay pass selected current scopes; no fresh historical-provider or process-parallel
inference.

Production-default saved modified Shiny passes; genuine generation retains the returned-version
failure. Plain-R handle controls pass; guidance is integrated, with fresh generation validation
pending. Site render passes 14 guides/64 exports/265 files/2,885 links, all eight states/no observed
warnings; full connections and visual/publication were not established.

Native history passes 11 restoration checks/default black text and owned cleanup (104.063 s); active
width retains 181.208 s deadline NONPASS, 800/1,440 unverified. Earlier frontend/PTY evidence keeps
its scope; strict Quarto serialization remains NONPASS. Current required CI at 03:22 UTC October 15
was pending/zero jobs; f48 plan CI succeeded, predecessor 6715 had 11 successes/two Windows jobs
running. Fresh combined artifact/check, remaining native clients/native Windows, PR6 merge and
publication remain pending. Repeat all four plan checks after adoption.

Bounded parallelism: at most four private families and 12 GiB combined declared R memory caps;
ordinary CPU1, one GUI owner. Recheck CPU, memory pressure, interval swap, disk and thermal state
before heavier overlaps. Preserve working sessions/shared models and original per-job security,
state, deadline and cleanup checks. Finish Mac validation before final live Windows verification.

## Historical checkpoint — certified `ef5201e`, updated 2026-10-14 10:15 UTC

Current artifact source is `ef5201ecc65b109c682a4cf81fd9e84aaed8a5fa`; normal build/install is
accepted. Earlier `68e3e1f`/`aeb5702` sections below are historical and retain their original
results. Main merge, publication and final platform acceptance are not complete.

| Status | Current evidence |
|---|---|
| DONE, build/install only | Certificate `94deab2f`, archive `a65ed9ee`; source 2,627,841 B, installation 6,973,927 B, Rdb 5,023,427 B, combined docs 1,727,218 B, extdata 83,185 B/data 0. Build 20.620 s/install 14.564 s/family 44.816 s/526.375 MiB sampled. Installed 5 MB target unmet; retain size NOTE history and CRAN consideration request. |
| COMPLETE, NOTE open | Exact-archive as-cran: 29,708P/0F/0W/441S/one clock NOTE, 462.626 s/2,189.125 MiB. Three exact R clock probes fail with all-eight preserved; no unchanged retry. |
| FAILED, completion unavailable | Mac source199 single-load family: 800.292 s/4,099.109 MiB above unchanged 4,096 MiB. Final canonical/all-eight completion unavailable; scoped registry-cycle proof does not establish the full RSS cause. |
| DONE, scoped live controls | Exactly two real workers return 3 and 6, one fresh history block/genuine overlap/all-eight/W0 (`517d5215`); two native decisions plus one Azure chat/all-eight/connections/W0. Exact `dat` Claude live 7.727 s/replay 0.221 s/zero requests/all-eight/W0 (connections unasserted). Stronger Qwen transformed-data fidelity LIVE passes in 19.816 s/replay zero requests; original overwrite NONPASS and raw `<-` style gap remain retained. |
| DONE, corrected Clef LIVE/replay | Independently accepted (`e9823d9a`): 6.584 s/4 POST/3 native usage/typed outputs/all-eight/connections/W0, replay zero requests. Original `names(d)` NONPASS/one POST/no replay retained. |
| DONE, scoped auto-two compaction | Independent `940c2e36`: actual summaries 4,210->2,667/5,232->2,676; fixed 3,634 cap/hysteresis, eight durable rows/24,716 tokens/eight turns. All-eight outer/W0/data addresses preserved/zero resume requests; one standard `predict.lm` tool warning and unknown costs retained, no byte-prefix claim. |
| Registry HOLD; C/MCP scoped ready | Registry-cycle 81P/lint scope retained, but broader 260 actual `test-session-live.R:310` shutdown-hook failure (`log$mine` NULL) puts weak-registry proposal HOLD; C-locale 8P in C/UTF-8/lint clear remains ready. MCP accepted (`1b5f2a4e`): cold/ordinary 11P each, whole 30/172P/0FEW/one original .cmd platform skip/lint 0/all-eight/connections/cleanup. Original init failure retained; no full-source RSS or current-CI cure. |
| OPEN | Shiny V2 corrected-context baseline 108P/5 expected F/0EWS/all-eight/connections; amended 11 cases/113P/0FEWS +offline original error/amended named-sidebar HTML 6,957 B/data preserved/four lint paths 0/all-eight/connections/W0/cleanup. Independent acceptance `dccefa91` is complete; no browser/server/live-generated-app claim. Original supervisor 3->5 NONPASS retained. Fresh RStudio computer control selected Main, no R input; guard cleanup/four protected sessions preserved. Native Mac, allocator, final frontends and Windows live remain pending. Completed CI: six successes/seven failures. Six Linux jobs retain observer status1/root (C-locale also one Unicode failure). Windows oldrel4 native08 observer-snapshot-deadline has one sampling error; ordinary MCP initialize -32601/1F. Mac/Windows release pass; connections completes all 199/32,233P/0F/0W/52S. Tested C-locale correction awaits integration; current required failures remain. |

Broader 260 preflight title-metadata NONPASS retained; corrected execution now fails the
collected-session shutdown hook, so weak-registry proposal is not ready for integration. Fan-out
LIVE completed 6.905 s driver/8.302 s whole/199.5 MiB/four actual requests plus one manual
summary/9,072 tokens/five turns; RESUME completed 0.284 s driver/1.477 s whole/33.03125 MiB/zero
requests/all-eight/W0/root-journal-only 21 fields. All three fan-out phases exit 0, but
parent-summary fidelity remains OPEN/NONPASS: 2,478->2,826 checkpoint says no taskwork/computations
despite child AIC 156.6523. Narrow runtime/accounting scopes may pass; summarization remains open.

[TESTING_PLAN.md](TESTING_PLAN.md) retains the execution order: finish Mac gaps and final checks,
then final live Windows verification. No scoped pass closes source199, native UI, merge or
publication gates. Root owns the four shared documents and required cross-plan checks after
adoption.

## Historical checkpoint — integrated `68e3e1f`, certified artifact `aeb5702`, 2026-10-14

Current clean source is `68e3e1f9a58d4dcc3f95926b015bb35c712ebb29`; retained certified artifact
source is `aeb5702cb3a362cc616ab37a11f0a3e50fb612a5`. Fresh combined normal build/install, full
check, source199 and CI for this integrated HEAD remain pending; prior certified aeb sizes and
results are unchanged. Certified aeb normal `65e8dc6a`/archive `f6206703` is accepted for
build/install: 2,624,087 B archive, 6,973,605 B logical installation, Rdb 5,023,081 B; Measured
build 20.491 s; install 14.581 s; whole family 44.768 s/548 MiB sampled/36 samples, zero sampling
errors. Installed doc/ is 1,224,500 B, help/ 486,962 B and html/ 15,771 B (combined documentation
1,727,233 B); extdata 83,185 B and data 0 B. The 121 R files, 14 guide pairs, 79 read-only files and
five MD5s are exact (`97dca8a2`).

Complete original-archive local as-cran is accepted (`cd4aa464`): Status OK/zero errors, warnings
and notes, 29,618P/441S, all 15 complete raw logs quiet; 493.69 s/2,232 MiB sampled/419 samples,
zero sampling errors, positive input/Python-parent/owned cleanup. Skips are 414 On CRAN plus 27
optional/live/source/locale cases. Windows-only entry scripts were no-ops here; R caller all-eight
and release-ready scope remain false.

Certified aeb Mac source199 is NONPASS after 117/199 files started: 798.466 s/4,121.25 MiB above the
unchanged 4,096 MiB cap (`dacb57dc`; controller `881d5fda`), input/parent/owned cleanup positive.
Three bp-disk-observer reporter glyphs have no retained condition messages; canonical conditions,
whole warnings and final caller states are unavailable. Earlier 171/199 timeout, 122/199 RSS refusal
and ENV-only failures remain historical. Private RStudio V1 pre-GPTR admission/deadline NONPASS is
retained. V2 passes only two actual admission guards across seven cases: 1.346 s/49.796875 MiB/all
eight states/W0/connections, zero sampling errors. Native GUI/width/completion proof remains
pending. User approval to close the unowned duplicate RStudio app is a separate cleanup item, not a
prerequisite for fresh owned native verification.

The certified aeb artifact includes adopted compaction/startup/browser/skill/SDK and tested
README/main-link/hook changes. Scoped controls remain startup134/655P, compaction15/420P,
browser36/1,826P, ordinary8/133/1,598P, cold real openssl3 and docs2/10P; original failures
retained.

Root integrated 17 exact tested and peer-reviewed files in six task commits: worker `edf1a61`,
parser `e5357bb`, compaction `84fc54e`, observer `abbc2d1`, Linux diagnostics `4c2bb54` and display
`68e3e1f` (`root-aeb5702-reviewed-task-INTEGRATED.json`). Worker V2 (`7988a092`) is integrated
source/control evidence, not fresh two-worker LIVE success. Parser V2 is accepted focused15/90P with
both configured lints zero/all-eight/W0/connections and independent peer (`35a49d6b`); exact
baseline sole lazy-text failure and V1 lint NONPASS are retained. BP focused V4 is accepted
exact8/145P/0FEWS/all-eight/W0/connections (`c2bf6105`), without source199 or native scope. Cold
absent1 remains fixture NONPASS for Matrix DCF1.7-6 versus canonical packageVersion1.7.6;
loaded-path identity gate was not reached (`b66adb8b`). Genuine fresh cold absent/custom V2 is
independently/Root accepted (`766a7ca6`): strict all-eight/connections/W0/version/path identity,
optional-owner fixture scope only. CP V3 full16/452P/0FEWS and one owned lint0 are
independently/Root accepted/all-eight/connections/W0/cleanup (`eec1cb44`). Original V1 .824s, V2
full449P/1F and manually reviewed overflow NONADMISSION remain retained. Session-print V3
baseline144/823P/5F/two genuine invalid-UTF8 warnings/0E/S is manually qualified, with other141
clean; the corrected oracle has no remaining class mismatch. GREEN144/828P/0FEWS/canonicalempty and
five configured lint paths zero are Root/peer accepted (`4d3d8bdb`, peer `025d4359`):
all-eight/connections/W0/source/parent/owned cleanup. The tested shared L0 sanitizer is integrated.
No native/default ANSI acceptance. Original allocator warning remains OPEN, emitter unproven. Root
repaired local Quarto with a nonoverwriting symlink to the bundled launcher; ordinary
shell1.10.18/exit0 is observed, applicable final-artifact checks pending. No memory, native
quietness or new artifact LIVE cure is inferred.

Final live `a657c204` records scoped Codex/Jev/Azure pairs, integration4, history/replay, two
automatic checkpoints/resume and inline fanout LIVE/resume/replay PASS/all-eight/W0/owned cleanup.
Claude remains dat-semantic NONPASS (mtcars used; no replay). Genuine worker remains
status1:442->400 proof truncation plus two unknown-cost warnings; real PID overlap/death/all-eight
does not establish numeric success. Four installed frontends `1e9e8ad1` pass public23/250P/all-eight
and Rscript/defaultRmd/Jupyter24 history rows/latest8/all13 cleanup flags/six ENV phases/W0/zero
requests. Additive `485b015d` accepts all three Rmd modes (all13 cleanup flags/W0/six ENV phases),
Quarto origin controls19/84P/all-eight/connections/W0, and scoped functional Quarto (user
names/values, source-origin closures and12 other states). Original Quarto serialized objects remain
FALSE/NONPASS for .QuartoInlineRender; no whole-state or native GUI claim.

Site `adf342f1`/RootGUI `47ad3055`
passes14guides/64exports/265files/2,885links,99.675s/916.390625MiB/all-eight/W0;
representative320/768/1440/1920 and actual200% zoom(inner720/DPR2)/theme/navigation/contained
code/table scrolling checked.100%/light/default viewport restored, owned tab closed;
preview-server67555 exit0 verified by Root, no deployment. RootPTY `078cf4be` is scoped two-cell
width/selected-cleanup PASS with NO_COLOR1/manual sparse RSS.80->120 resize followed
completion;120->80 during run approximate13.983s, no exact active-prose/default ANSI/whole
all-eight/raw-warning/connection proof. Fresh owned native RStudio GUI remains pending; approval for
unowned duplicate-app cleanup is independent. Final generated Shiny pending; prior edited-model-free
functional/visual PASS still overall/native NONPASS for CV, unknown-close/visual deadlines retained.
Historical17 Qwen/five-consumer/two-profile scopes remain separate. Current Qwen regression/replay,
native Clef typed/cache/replay, isolated system-wide Jev default/precedence/service use and live
System1->System2 composition remain pending (`d3cd5281`). Historical17 Qwen is separate;
catalog/authentication and source/control proposals do not establish final LIVE or release
acceptance.

Certified aeb required CI38515623544 at06:38Z is all13SUCCESS for exact aeb (`0f8e4bfe`), PR6 still
open/unmerged. Both Windows ordinary30,861P/0F/0W/103S: release Status OK/size9.8Mb INFO, oldrel4
one sizeNOTE9.7Mb/no directory NOTE. Two HTTP-only browser-startup skips persist; success artifacts
omit full native Routs/32-witness proof. Hosted Linux source199 (`1ae8e21a`) completed all199 exact
contexts/32,143P/0F/0W/52S in1,996.9s with explicit unchanged connection tables; no final
all-eight/RSS scope. Linux directory NOTEs and oldrel4 size NOTE remain; residual causes unknown.
Old8e oldrel4 ordinary30,836P/13F/0W/103S/1ERROR/sizeNOTE9.7Mb and separate native1,824P/32-witness
subPASS remain historical. Mac source1994GiB NONPASS, prior945 failures/skips, worker LIVE/Claude
semantic failures and final native/model/GUI/win-builder/main-merge/publication gates remain open.
Installed5MB target unmet; keep-source10.5Mb INFO/historical size NOTEs distinct. Fresh combined
normal build/install, full check, source199 and CI for this integrated HEAD remain pending; prior
certified aeb sizes and results are unchanged. Root owns these four shared docs and four cross-plan
tools before checkpoint adoption.

Earlier evidence below remains historical; it does not override these current gates.

- DONE/current plot capture (`10ba94d`): record existing display lists before enabling
  recording. Tests-first58 cases/328P/4F becomes58/332P/0F/E/W/S; eight caller-state flags
  TRUE and four lints0. Repeat current Depends acceptance with optional stringi absent.
- DONE/current sampling/provider tests (`ff8639d`): twice-confirmed vanished declared entries
  avoid file.info warnings; present, replaced, undeclared and unknown cases stay fatal. Observe
  positive child registration before completion.73/947P/3F/1W becomes73/948P/0F/E/W/S,
  eight state flags TRUE, three lints0. Hosted Windows acceptance remains required.
- DONE/current browser ownership (`ba3fcd3`): retain the exact owner through failed close and
  recovery; confirm local process death before websocket settlement.10 pure cases33P/33F/1E
  becomes70P/0F/E/W/S, eight state flags TRUE and two lints0. Native quiet shutdown stays OPEN.
- DONE/current package closures (`e153bc1`): five utils::removeSource calls affect only
  package-created literals. Retain user functions/data, environments and registry state.
  Complete extension/worker-secret scope115/837P/20F becomes115/857P/0F/E/W/S; eight flags
  TRUE and three lints0. The unchanged full4MB worker assertion still needs current CI.
- DONE/current C-locale writer (`c115b7c`): gzip+Base64 metadata and three fixed trusted
  literals fit unchanged9998/12000 limits; no arbitrary user closure stripping. Original
  C-locale92 cases918P/3F/3E becomes970P/0F/E/W, eight exact Windows guards and all eight
  caller flags TRUE. UTF-8 repeats970P with the same guards/state; four lints0. ASCII edit
  controls always run; Unicode optional-stringi controls stay explicitly guarded.
- DONE/held helper context (`d2baa7a`): the isolated helper now has real testthat path context;
  five pure cases82P/0F/E/W/S, all eight outer-state flags TRUE and two lints0. Framework
  warmup occurs before the snapshot. This is prerequisite evidence, not native denial proof.
- DONE/Windows postcondition diagnostic (`a037618`): preserve the ordinary51,608-byte helper
  prefix, thirteen original predicates/order/short circuits, token restoration and five-second
  caps. Seven pure controls153P/0F/E/W/S and all eight state flags TRUE; three lints0. The earlier
  g1820 fixture failure remains retained; expression-return capture fixes it without suppressing
  its required warning. Original held38302326460 selected75 but ran27/653P before missing path
  context; held-native32P/1F restored tokens/ACLs and settled children but failed a postcondition.
  Correct current exact75 and native diagnosis remain WAITING; no native predicate is relaxed.
- DONE/previous full CI witness (`10ba94d`,38304913361): unchanged spec6,052,915B,
  registry6,051,479B, eight records. Shared measurements overlap and are not additive.
  Connections28,359P/1F/0W/52 guards; C-locale28,198P/8F/0W/74 guards. Other completed
  jobs pass; Windows release/oldrel4 remain running in the retained pre-push snapshot.
  Those outcomes precede the current closure/writer corrections. Canceled jobs are not passes.
- DONE/current normal build/private install (`c115b7c`): exact643 Git inputs,120 R sources and14
  guides; normal vignettes build and same-archive installation.44.798s/532.4375MiB sampled
  family/46,825,583B witnessed CSV output/0 sampling errors; all three owned cleanups TRUE, five raw
  logs without warnings/errors. Archive13d187fb, exact guide hashes, five installed file hashes and
  read-only library identity verified. Streamed preflight rejects normalized tar aliases and
  oversized entries. Five consumers, dependency profiles and native acceptance stay WAITING.
- DONE/current compaction (`756c2b1`): finite public waits yield the same retained checkpoint;
  repeated waits, abort, known/unknown accounting, retry, fallback, overflow, durable rebuild,
  active-session/manual boundaries and all eight caller-state checks pass. Tests-first15/319P/
  58F/1E becomes15/399P/0F/E/W/S; broad unchanged runtime331/2027P/0F/E/W/S. Braces-only
  successor repeats399P and all four lints0. Broad67.247s/1069.3125MiB; scoped12.283s/
  623.65625MiB, no sampling errors and owned cleanup TRUE. Native/live continuity OPEN.
- DONE/current helper binding (`0ad0687`): bind testthat::test_path in the isolated helper
  scope. Tests-first8/157P/6F/1E becomes8/167P/0F/E/W/S; all eight state flags and three lints0.
- DONE/current held empty-directory cleanup (`dfe0797`): admit only two exact owned paths,
  inspect immediate dot entries, then non-force recursive unlink and confirm real absence.
  Populated, missing and foreign paths remain fatal.10/161P/3F/3E becomes10/196P/0F/E/W/S,
  all eight state flags and three lints0. Ordinary-prefix counterpart and native replay OPEN.
- FAILED/current held38310763285 (`c281c72`): registered75, executed27/678P/0F/W/S before
  the unqualified helper test_path error; writer48 absent. Protocol2/50P passed. Native1/32P/1F
  restored all six PROBE1 controls/tokens/ACLs and settled children, then failed empty-directory
  removal. New scoped fixes do not certify this Windows native case; exact75 rerun required.
- FAILED/current automatic38310716071: headc281c72, actual PR mergeb53de70b. Eight completed
  Mac/Linux jobs share six invalid-state errors closing the headless browser's WebSocket;
  connections adds worker spec4,758,068B exceeding the unchanged4MB limit. No warnings in
  inspected suite summaries. Oldrel4 installed9.7Mb and owned temporary-directory notes remain
  OPEN. Both Windows jobs later fail with one assertion, one browser error and two dangling-file
  metadata warnings; current ordinary-cleanup and metadata diagnosis remain OPEN. No historical
  run or local scoped pass overrides these.
- DONE/private site renderer: Pandoc3.10 path/bytes/SHA admitted in2.339s/91.859375MiB;
  same-public259-input/all14-guide render74.965s/869.203125MiB/23,263,677B, zero R warnings and zero
  raw native warning/error lines, zero sampling errors and owned cleanup TRUE. Prior229 deprecations
  retained. Public build helper/CI compatibility and refreshed changed-source reference render
  remain WAITING; scoped configuration/index appearance passes below; this is a source preview only.
- DONE/current registry callbacks (`95fcb28`): remove source metadata only from the package-created
  unregister literal; keep the original closure environment, registry identity and user functions.
  Tests-first31/203P/2F becomes31/205P/0F/E/W/S; affected150/1012P/0F/E/W with the named Windows
  parent-death guard only. All eight caller flags TRUE, two lints0; affected35.262s/1063.328125MiB,
  zero sampling errors and owned cleanup TRUE. Local full retained-source4MB proof now passes;
  current CI stays OPEN.
- HISTORICAL/held cleanup reruns: Windows38316032571 at784522f fails six offline empty-directory
  controls before native/security execution. Canonical-path successor v4 reproduces12/199P/7F/1E
  then reaches209P/3F,0E/W/S/all eight TRUE; three failures expose an outdated synthetic path seam.
  Source-reviewed v5 corrects only that seam and checks all thirteen postconditions/nineteen labels;
  actual v5 and exact75 native reruns remain WAITING. The sandbox-sampling attempt is invalid
  evidence.
- HISTORICAL/native browser diagnostic: retained Chrome process dies while its socket is still open;
  one public child-loop pump settles the close callback, then unchanged cleanup releases ownership.
  Actual3.363s/1465.46875MiB has abnormal close1006/native EOF and changes seed/objects despite
  zero R warnings. Native Chrome stderr also contains allocator/display diagnostics. Graceful-close
  and scoped RNG preservation are independently source-reviewed; actual quiet/state acceptance OPEN.
- HISTORICAL/history export: immutable initial draft refuses ambiguous/missing/secret records and
  keeps raw recorded R versus inert Peter comments distinct. Actual nine-case baseline4P/9E and
  amended5P/9E expose missing fixture byte helpers and wrong doc_file_arg format arguments; zero W/S
  and all eight caller flags TRUE do not make those runs passes. Corrected per-operand notes,
  parse/raw numeric+plot replay, affected checks, lint, roxygen sync and public examples remain
  under implementation.
- DONE/scoped documentation appearance: actual Chrome200% zoom and320px effective width stay within
  the page; mobile navigation opens and keyboard-scrollable tables contain their own overflow.
  Light/dark logo switching persists and light restores white. Configuration/index HTML and assets
  match the warning-free private render; the served Peter reference is older HTML with identical
  CSS. This does not certify fresh changed-source references or generated Shiny/native-console
  layout.
- SOURCE PREPARED/generated Shiny: real Azure create/revise fixture uses locked iris data,
  independent reactive/plot oracles, revision immutability, authenticated HTTP/browser
  checks,320/768/1440px screenshots, actual200% zoom, distinct owned processes and exact shutdown.
  Execution waits for browser acceptance and a fresh current archive/library certificate; no
  generated app pass is claimed.
- DONE/main protection: active ruleset24955100 requires PRs, all13 automatic package checks,
  an up-to-date base and resolved threads. No bypass actors; force pushes/deletion blocked;
  zero required approvals, feature branch and existing merge methods unchanged.
- PLANNED/history and Shiny acceptance: deterministic readable Peter pipelines, commented
  previous output/notes/steering and interleaved user R; separately runnable raw R with explicit
  provenance/limitations. Bound scripts preserve user lines; truncated top-level context is
  not a complete executable transcript. Test generated Shiny interactions, revision/reopen,
  responsive aesthetics, dependency/startup/error/cancel/security and exact owned cleanup.
- DONE/historical evidence only (`02ceac9`): five normal consumers Status OK/0E/W/N;
  129,180P/2,308 guards. Suggests Status OK; reverse inventory empty/PASS; Depends retains four
  failures. Three-OS worker/Shiny assertions9,462P/0F/E/RW still emit30 native websocket close
  lines. Private Azure/files/extensions/MCP/network/storage/history evidence remains retained.
- DONE/GitHub: legacy issues1/2 closed as completed; fresh inventory has zero open issues.
  PR6 remains the only open draft PR. Current narrow corrections have independent source review.
- WAITING: current full CI4MB/C/Windows/security acceptance, five archive consumers and
  Depends/Suggests profiles; oldrel4 size/teardown; quiet native Chrome and fresh references;
  generated Shiny appearance; native R/RStudio/VS Code/documents and resize/completion; current
  Claude CLI/Codex CLI/Jev/Azure and exact Ollama workflows; in-memory ML/simulation/ synthetic RNA,
  steering/abort/inline!, real parallel teams, .gptr layout/replay/compaction. Verify the owned
  fresh RStudio project before any commands; preserve original port27070.

Four serial cross-plan stages pass at `plan-current-a037-20261012`:39 source files unchanged,
770 R blocks with zero parse/style problems and zero lints;136.046s/1632.015625MiB sampled
family/33,913,476B output/0 sampling errors and owned cleanup TRUE.

Evidence is in ignored primary `dev/.validation/readiness-20261011/`. At17:00 PDT: load
17.29/14.05/15.73, CPU48.6% idle,109G used/18G unused, swap19,316.38MiB with zero
sampled paging, disk440GiB and no thermal/performance warning. One bounded serial family
is admitted; remote source lanes continue without increasing concurrency or shared-model changes.
User authorizes one serial private family capped at2GiB sampled RSS/512MiB output; heavy/GPU
work stays held. Sampled RSS is not a true instantaneous peak. Update the plan after actual
outcomes and rerun all four cross-plan checks after plan edits. Finish all applicable Mac,
hosted and functional gates, reviewed merges and merged-artifact testing before the final
live Windows desktop UI verification. Readiness and only-Windows-remaining claims remain false.

## Previous follow-up — 2026-10-12 (through `ee5088a`)

Startup identity fix committed/pushed: 14 controls, 145 passes, zero failures/errors/warnings/skips;
all eight caller-state checks and three-file lint pass. Native Windows run38280873805 succeeded;
raw artifact audit and the original unchanged full ACL file still need review/rerun.

Diagnostic c3 closure, eleven-stage `.gptr` storage and loopback HTTP all pass: zero model
requests/warnings, hashes unchanged, cleanup/restoration true. Storage6.184s/436.469MiB/6 samples;
HTTP4.978s/196.328MiB/4 samples. Remaining live/matrix/compaction and GUI checks are open.

Billing notice controls and five-file lint pass. Seven affected files preserve all eight
caller-state checks (88 cases/648 assertions). Codex41/450 assertions pass, but cold testing
adds GIT_ASKPASS/SSH_ASKPASS and an RNG seed. Both state changes remain under investigation;
interrupted512MiB runs and fixture failures are retained. Fake CLI files use a nominated1GiB
sampled-family guard one at a time; all observed groups settle. No final current archive yet.

The RStudio tool still selects original port27070 despite two running app instances; no new
R input was sent. Preserve both sessions and shared Ollama. Original ACL timeout, all-five
archive/dependency gates and draft PR6 readiness remain open. Plan consistency checks are
recorded separately in the current validation evidence.

# GPTR 1.0 implementation progress

Implementation authorized by the maintainer on 2026-10-03. Current state, running lanes and next
steps: [HANDOFF.md](HANDOFF.md). Per-plan evidence: `progress/Pxx.md`; CI and tooling:
`progress/infra.md`; fixes: `progress/fixes.md`; simplicity packages: `progress/simplicity.md`.

## Current diagnostic checkpoint — 2026-10-12 (prepared from `bae88bf`)

Prepared from docs `bae88bf719eea6eb1258c873759a7f4de35d092f`; reviewed billing is uncommitted.
The following proof applies only to its diagnostic source; final current-source archive WAITING.

- DI01 DONE/diagnostic: install 13.996 s / controller 16.216 s; sampled family RSS
  426.047 MiB / 16 samples / 0 sampling errors. All 120 R records, 14 guide pairs and five
  read-only installed hashes pass. release_ready=false/profiles blocked; R map matches a4 only.
- DI02 DONE/diagnostic: four Rmd renderers, Quarto and fresh actual IRkernel pass: 0 warnings,
  requests, fresh usage/native-row growth; all 11 restore flags/hashes, full 24/latest eight,
  inert text/HTML/Markdown, no LaTeX and holder removal. Retain first private-base `tail()`
  failure and source-cleared isolated `utils::tail` fix `f729`. IRkernel: 2.041677 s /
  173.344 MiB / 3 samples; Quarto: 2.13175 s / 458.281 MiB / 3 samples; 0 sampling errors.
  Rmd: 0.56-0.80 s / one pre-fork sample each; true memory peak is unproved. GUI stays WAITING.
- DI03 ONGOING: closure PASS 2.771 s / 184.734 MiB / 3 samples, 0 warnings/exact restoration;
  storage, HTTP, live extensions/team and compaction WAITING.
- UX01 DONE/offline: RED 4 cases / 34 passes / 21 failures; GREEN 4 / 55 / 0. Both have 0
  errors/test warnings/skips/all eight state flags TRUE. Genuine warnings 1 + 1 remain, outside
  unknown warnings 0; only removal is informational. Filtering intact; affected/lint ONGOING.
- WS01 FAILED/controller: a4 run38276750681 has four ABBA DONE/status0/stderr0 attempts
  (0.29-0.33 s), parent five/attempt settlement TRUE. Four unknown observations result from
  numeric time passed to POSIXct-only `ps_handle`, not four proven survivors. Identity fix
  adoption/native replay/full ACL rerun WAITING; original 5 s limit remains unchanged.
- ARCHIVE FAILED: c3 run38269972934 has 126,006 passes / 1 failure / 0 warnings / 2,308 guards,
  four Status OK and one Windows-devel ERROR; dependency profiles SKIPPED/blocked.
- WAIT: final archive/dependencies, remaining live/native/GUI proof and independent review.
  Draft PR6 is open/not ready; merge waits. Original RStudio port27070 received no new input;
  allocator origin unproved. Preserve original sessions, dirty primary and shared Ollama.

Resource09:38: load11.97/12.95/17.16, CPU46.78% idle,118G used/9,676MiB unused, pressure75%
free, swap20,392MiB/zero sampled paging, disk119GiB/no thermal warning. Heavy/GPU work held.
Root must run four fresh serial plan checks after this delta; none ran in the author lane.

## Current readiness delta — 2026-10-12 09:01 PDT (through `0c82999`)

Candidate `0c82999d8f2e1c390d2531d015e73d70ab721a0e` is committed and pushed.
Preserve all earlier checkpoint/failure records, the dirty primary checkout, original R
sessions and shared Ollama. These are scoped offline results, not native or release acceptance.

- DONE/O: `1134e76` qualifies the private token decoder. Actual controller9 cases/175P
  and protocol7/136P have0F/E/W/S, all eight caller-state witnesses TRUE and three
  configured lints0. Strict native PROBE2 remains failed pending an exact-source rerun.
- DONE/O: `596257b` retains safe observer failure reasons. Actual RED7/49P/130F/1E has
  options restoration FALSE; GREEN7/194P/0F/E/W/S restores all eight state witnesses,
  with two configured lints0. Initial setup failures remain; native stage=files cause
  remains unidentified. Actual evidence manifest `3c39063f` is retained in the primary.
- DONE/O: `7fb9df3` adds a default-off, isolated Windows startup diagnostic and preserves
  original conditions through interrupt/cleanup/final publication. Proper warmed RED is
  10 cases/75P/2F/1E with options restoration FALSE; GREEN10/81P/0F/E/W/S restores all
  eight state witnesses. Existing shared-controller66/3,296P/0F/E/W/S restores all eight;
  four configured lints0. Actual evidence manifest `9e6f8353`; native startup remains WAIT.
  Retain the earlier raw-fixture `identity` shadow, seven brace findings, lazy TZDIR
  initialization delta and first sandbox-ps monitor failure. Timezone conversion is
  warmed before the new snapshot; no environment delta is ignored. The fresh bounded
  replay is verified; initial raw child results alone do not certify their failed monitor.
- DONE/O: `0c82999` requires all three new observer diagnostic titles in the strict CI
  registry. Actual RED67/3,351P/27F retains options restoration FALSE; amended67/3,378P
  has0F/E/W/S and all eight state witnesses TRUE, with two configured lints0. Main rows
  become75; registry37 files/185 titles; lint55 paths unchanged. Unknown skips and raw
  failures remain rejected. Actual evidence manifest `98b596a8`; native replay is pending.
- FAILED/F plus ongoing consumers, frozen09:01 snapshot: archive38269972934 nominates
  `c3dad3d`. Raw Windows release is Status OK/0E/W/N,25,160P/0F/495 guards. Raw devel is
  25,152P/1F/495 guards,1ERROR/0W/N: the original five-second PowerShell deny launch times
  out with only stage=launch, before its first observed script-entered marker. No ACL
  failure or deeper startup cause is proved. Mac and Linux release run; Linux devel waits.
  This failed consumer blocks dependency profiles/inventory and whole-archive acceptance.
  Original tar/source values match both Windows manifests (CRLF differs). Producer
  SUCCESS and one clean consumer do not certify all five or later candidate source.
- WAIT: certified archive/installation, dependency profiles/reverse dependencies,
  current examples/site/frontends, live providers/extensions/team/fan-out/compaction/
  fresh replay, native security/startup/GUI/interrupt/resource acceptance and final
  independent review/merge/sync. No readiness or only-Windows-remaining claim.
  RStudio control still selects original port27070; the alternate application times out.
  No R input was sent; original objects remain intact. Allocator origin is unproved.

Resource snapshot08:48: load12.47/12.37/11.41, CPU66.26% idle,118G used/9GB free,
swap20,392MiB with zero sampled paging, disk123GiB and no thermal warning. Active swap
and disk below200GiB keep heavy/GPU work held; use only small isolated serial jobs.
Source evidence is in the ignored primary `dev/.validation/readiness-20261011/` directory.
Root must run four fresh serial plan checks after the final document delta.

## Current readiness checkpoint — 2026-10-12 08:26 PDT

Candidate `c3dad3da9154165d3e71ef55965dfa2d77bcd543` is committed and pushed.
Preserve the dirty primary checkout, original R sessions and shared Ollama model.
Only executed evidence below is complete; archive and frontend gates remain open.

- DONE/O: `29e07ed` fixes the two Linux sidecar fixtures without changing production
  path matching or security oracles. Exact baseline fails twice; amended cases pass37,
  full file passes669 with0F/E/W/S, configured lint0. Retain the first lint process's
  512MiB-cap termination and unloaded-helper findings separately.
- DONE/O: `89d23d2` replaces the timed-out Naur announcement with the primary ALGOL60
  report in both guide sources. Actual precompute checks one guide/zero problems.
  `c9bdf26` qualifies the restricted-scope publisher's `utils::head`; baseline error
  retained, amended66 cases/3,296 passes/0F/E/W/S and two configured lints0.
- DONE/O: `c3dad3d` registers17 Python and five R controller controls. Actual controls
  pass; final R lint0, YAML has three jobs. Preserve original ownership/publication
  failures and three lint findings. Actual evidence manifest `e4c9c653`; native
  restricted-dependency checks and public CRAN reverse-dependency inventory are pending.
- FAILED/F: original archive38255722226 source575 now has all five consumers audited:
  125,995 passes/18 failures/0 warnings/2,300 guards, each1ERROR; NOTEs remain. Fixes
  `028c389`, `167082c`, `457c707`, `29e07ed`, `89d23d2` require a fresh whole check.
- ONGOING: exact archive38269972934 nominates full `c3dad3d`, builds once and checks the
  same bytes on five contexts, then two serial dependency profiles/inventory. Maximum
  two hosted consumers; producer success alone is insufficient for adoption.
- FAILED/F: Windows38267442559 sourcec9 reaches the compiler and all26 token records.
  Main72 rows have1,216P/3F; protocol7/136P; native1/28P/3F, all0 raw E/W/S. All eight
  outer cleanup witnesses and nine native families settle. A1/B/A2 is permit/deny/permit
  with exact restoration of three privileges, but original PROBE2 still fails. Bare
  `tail()` in the private decoder and an unidentified stage=files observation error
  need separately reviewed corrections/diagnostics; no security or resource waiver.
- DONE/source-preview: native per-tab Chrome media-query dark/light transitions keep
  Auto selected and apply the appropriate background without reload. Restore no
  emulation and original Light, then close the owned tab. Evidence `ac2d8758`, source
  1356296; extension-decorated favicon URLs are not exact asset evidence.
- WAIT: corrected certified archive installation, current examples/site/frontends,
  live providers/extensions/team/fan-out/compaction/fresh replay, and native GUI tests.
  RStudio control selects original port27070; alternate application times out, original
  objects remain intact and no R input was sent. PowerShell startup route is under review.
  Final review/merge/sync and every non-Windows-desktop gate remain required; no release.

Resource08:24: load8.53/9.47/10.12, CPU19.45% idle,119G used/8,175MiB unused,
pressure74% free, swap20,408MiB with zero sampled paging, disk127GiB/no thermal warning.
Keep local heavy/GPU work held; run small isolated jobs serially. Detailed raw packets
remain in the ignored primary `dev/.validation/readiness-20261011/` directory.

## Historical readiness checkpoint — 2026-10-12 (prepared from `167082c`)

Candidate `167082ce93fade1ae4f22e3e3343cfd510e7ab6f` is pushed to
origin/codex/skipped-platform-tests. Archive/resource facts are frozen07:15; results prove their
stated source only. Preserve original sessions, data and shared Ollama. Exact575 three-OS
source/installed audit passes6×213 titles/9,462 assertions,0F/E/row or invocation warnings; guards
Mac4/Windows3/Linux4 are not coverage,57 controls/54 lints/ 62 settled families/zero sampling
errors. Setup advisories remain.

Source-preview135:91 HTML/0 build problems or warning markers, static links/logos,
12 widths and normal/opaque-read/12MiB write-denied theme UI pass. Native Chrome100-200%
zoom/three pages/no overflow/menu reachability restores100% before owned close. Retain
8MiB unsupported and ineffective IAB shortcut; real media-query transition remains WAIT.
Token330 offline controller8/164/protocol7/136/registry65/3,277/Python13/new3+old55 lint
pass with caller state/assets unchanged; runner RED remains. Windows compile/native
restoration/strict six-control denial/PROBE1 remain WAIT.
Offline compaction fixtures: original guards4/27 rerun/new R3/41/Python6 collector
controls pass, R0F/E/W/S/parent state restored/six configured lints0. Retain both new
baseline REDs and prior lint15 RED. Reviewed ddd154 adopts six ignored fixture files only,
production unchanged; certified/live team/replay gates WAIT, no model/archive claim.

Local f312 Peter example baseline failed, final32 rows/11 columns/same session/data
unchanged/live=false/0W; roxygen8.1.1 oneRd/0W/metadata unchanged/lint0, two bootstrap
failures retained. 028c accounting18/184/0F/E/W/S/lint0/targeted codetools0;167 guard-only
correction Mac10/48/0F/E/W/S/lint0. Native-empty oracles unchanged; Windows rerun WAIT.
Archive575 producer2,543,483B/SHA4a6d4aea/120 R/14 Rmd+HTML is not a certificate. Windows
release/devel fail6/7, each1ERROR/1NOTE/0WARN/491 guards; Mac25,235 passes/1 failure/0WARN/
438 guards/Status1ERROR1NOTE (delayed-aborted-checkpoint fake_requests0, expected1, cause
unresolved); Linux release FAILURE/raw audit pending, Linux devel IN PROGRESS/one lease.
Four681 plans39 unchanged/770 R/0 errors or lints/
90 historic WARN need four fresh checks. Windows PowerShell startup diagnosis stays WAIT.
WAIT: certified archive/CRAN/dependency profiles/examples/guides/frontend/provider/team/
compaction/replay/native GUI/resource and final PR/merge/sync; no release/readiness claim.
RStudio original stays untouched; New Session diagnostic cause is unproved and no new
session selectable. Root07:15 load10.48/11.49/11.40, CPU50.81% idle,106G used/21G unused,
pressure68% free/swap20,917.88MiB/zero paging/disk126GiB/no thermal warning. Heavy/GPU/
shared model held; only leased small serial work. Historical ledger stays exact.

## Milestone ledger

| Milestone | Plans | Status | Evidence |
|---|---|---|---|
| M0 Foundation | P01-P04 | **closed**: tag `gptr-1.0-m0` on `5e01bf4` (local gates + hosted CI 13/13) | P01-P04 logs; `progress/infra.md` |
| M1 Offline session kernel | P05-P08 | **closed**: tag `gptr-1.0-m1` on `5e01bf4` (local gates + hosted CI 13/13) | P05 `df47cbe`, P06 `a535986`, P07 `698e495`, P08 `7d89173` |
| M2 Live R agent and decisions | P09-P13 | **closed**: tag `gptr-1.0-m2` on `ef21d3f` (local gates + hosted CI 13/13) | P09 `4ef76fa`, P10 `2823b07`, P12 `3b26e32`, P13 `1968f1c` |
| M3 Interactive, recorded, reversible | P14-P17 | **closed**: tag `gptr-1.0-m3` on `240db69` (local gates + hosted CI 13/13) | P14 `ee23bab`, P15 `84d85db`, P16 `c38ffe0`, P17 `59d7987` |
| M4 Interop and scale-out | P18-P21 | **closed**: tag `gptr-1.0-m4` on `240db69` (local gates + hosted CI 13/13) | P18 `552e95f`, P19 `c8248c2`, P20 `dde8fad`, P21 `38d1bdb` |
| M5 Polyglot, apps, release | P22-P25 | all plans complete; offline and coordinator rows pass (2026-10-07); live, network and submission steps: maintainer | P22 `fa9c171`, P23 `f6aa1c8`, P24 `3299ff5`, P25 `f6be1fa`, `489080d` |

## Resume log

- 2026-10-12 04:56 PDT: pushed `3694161` visible help guards; 47 release cases/201 passes,
  five lint paths clean and roxygen 8.1.1 zero warnings. Current Linux native repeat still
  fails three pre-GPTR fixture checks; Windows denial remains failed with safe runtime refusal.
  See the latest [handoff](HANDOFF.md) for exact scopes, retained failures and open gates.
- 2026-10-12 03:45 PDT: durable recovery062f1f2 passes18cases184P and491affected
  cases2749P/0F/E/W/S, 8lint0. No-follow gates8754d77 pass3236P; registered PhaseB38236352196
  Windows969P/1F/Linux553P/0F/W+17Windows guards, raw audit complete. Exactc1692a6 consumer gate now
  true CRAN/zero notes;12pure controls. Raw2e111e0 plan38234265477 all4stages pass; latest plan
  needs4fresh checks. Portable reader docs/revdeps controls ongoing; all current
  native/artifact/live gates remain explicitly open.
- 2026-10-12: fixed optional vanilla-Rscript controller passes3184 assertions; hosted exact
  f3299e5 Windows/Linux observer8cases pass145/144P,0F/W/S,10Python controls each and all cleanup.
  Native Python6cases/CI committedbfd2341 with18lint0; native213case3OS run pending.
  Nofollow2helper samplerd6a32d3/lint0 committed; explicit flag/native security-writer pending.
  CP07 corrected tests-first26F/53P; uncommitted runtime10F/120P reveals JSON precision loss;
  exact codec/affected/live validation pending. Original user RStudio remains untouched.
  See current handoff and TESTING_PLAN for remaining artifact/frontend/CRAN/documentation gates.
- 2026-10-10: expanded usage documentation to 13 guides, refreshed reference comments and grouped
  pkgdown navigation; 71 documentation assertions and all 58 reference example pages passed;
  built and inspected the local site (89 HTML pages, no broken local links/fragments). Remote/PR
  synchronization and independent PR #5 review complete; PR stays unmerged. Read-only model-access
  inventory saved only in ignored LOCAL_SETUP.md; no inference run. Evidence:
  [documentation-20261010.md](progress/documentation-20261010.md),
  [pr-review-20261010.md](progress/pr-review-20261010.md).
- 2026-10-03: implementation started; P01-P04 committed (M0 local gates), P05 complete.
- 2026-10-04: P06, P07, P12 complete; P08 and the early lanes (P09, P10, P11, P13, P15, P17, P18,
  P20) under way; FIX-1..4, CI-3/CI-4.
- 2026-10-05 (morning): P08, P09, P10, P13 complete (all local M1 commands pass); CI-5/CI-6; D-135
  (`peter()`, simplicity first); simplicity review and plan; paused at 11:20 for a hand-off.
- 2026-10-05 (resume): hosted CI green on `2823b07`; FIX-7; P15 and P17 complete; 14 simplicity
  packages; records condensed (DOC-1/DOC-2, `31118fb`); `peter()` rename (`bd8eeaf`); Stage 1
  lanes (P11 redesign, simplicity, P16/P19/P20/P21/P22/P23/P24/P25 early tasks).
- 2026-10-06: simplicity plan complete; P20 complete; P11 Tasks 2b-6, P16 1-4, P22 1-4/6-8, P23
  1-8/11, P24 offline tasks, P21 1-3, P25 1; FIX-8, FIX-9; CI-7..CI-10 (INFRA-23 headroom, hermetic
  CLI tests, connection leak, GC-isolated FIX-1 test).
- 2026-10-06 (later): CI-11..13; hosted CI green on `5e01bf4`; tags `gptr-1.0-m0`, `gptr-1.0-m1`;
  P11 complete (Tasks 7-11, FIX-9); Stage 3 lanes: P18, P14, P19, P16+P21, P22+P23.
- 2026-10-06 (evening): tag `gptr-1.0-m2`; P14, P16, P18, P20 (acceptance), P21, P22, P23 complete;
  P19 Tasks 2-11; P24 e2e suites (Tasks 9, 10, 12) and polyglot baseline; P25 Task 2; CI-14 (a real
  cancel defect).
- 2026-10-06 (night): P19, P24 complete; P25 Tasks 3-15 (offline parts; Version 1.0.0); CLEAN-1;
  FIX-10 (a worker spec carried the registry), FIX-11; CI-15..17 (CI-17: keep-source installs
  shipped package state to workers).
- 2026-10-07: M3+M4 local gate and the final gate pass on clean exports (full suite 23,798,
  `R CMD check --as-cran` 0/0/1 local clock NOTE); A14 cache-sim refresh; P25 review nits; CI-18
  (token benchmark pins `<r_env>`), CI-19 (hosted job budgets), CI-20 (INFRA-03 race), FIX-12
  (keyring warning), PERF-2 (stream redaction 3.5x faster), DOC-3 (roxygen link warnings), WIN-1..3
  (Windows workers, killed children, a timing test); final gate re-run on `240db69` (23,865 tests;
  check 0/0/0); hosted CI 13/13; tags `gptr-1.0-m3`, `gptr-1.0-m4`. Remaining: the maintainer's
  release steps (HANDOFF section 5).

## Execution and recording rules

1. Authority: contract section 15 (with IC-74, `spec/07-local-ollama.md`) > architecture >
   decomposition > plan literal code > plan expected counts.
2. Dependency order; parallel lanes need disjoint ownership and stable interfaces. A plan is
   complete only when all its prerequisites and acceptance checks pass.
3. Per task: actual red/green counts, skips, fixes and the commit, in the short format of
   conventions section 11; never substitute historical expected counts for observed results.
4. Keep this file and `HANDOFF.md` current at plan boundaries and before stopping.
5. Implementation, independent review and milestone acceptance are separate; local tests, hosted CI
   and live-provider checks are tracked separately.
6. Every meaningful deviation gets a short D-entry in `DEVIATIONS.md`; never silently weaken a
   scientific, privacy or compatibility gate.
7. No credentials, machine inventories or private conversations in Git; tests are offline; live
   validation only when the maintainer enables it.

## Delivery boundary

The maintainer authorized end-to-end implementation, development setup, GitHub synchronization,
README and GitHub About updates. No release or CRAN acceptance is claimed until its gates pass;
tags, releases and CRAN submission need the maintainer's explicit approval.
