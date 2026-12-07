# P40 Goals and loops in natural language: `/goal` and `/loop` (2026-12-06)

**Goal:** a person states when the work is done in words, not in R. `peter("Raise score.",
until = score >= 0.4, budget = list(runs = 5))` stays for a gate gptr computes; beside it,
`/goal <condition>` and `/loop <prompt>` work at the `peter>` prompt and as the literal prompt of
a `peter()` call in a script or document: `peter("/goal raise the silhouette score to at least
0.4")`. The maintainer: "instead of using hard-coded criteria, it will use a goal or a loop to
determine the actual agentic workflow". The commands follow Claude Code's `/goal` (the condition
is the first prompt and the completion criterion; after each turn a separate model without tools
judges it from what the conversation shows) and Codex's `/goal` (the work runs until it is done,
cannot go on, or needs the person). `/loop` repeats a prompt in rounds the model paces, without
Claude Code's clock: an R session blocks while it works.

**Authority:** this plan adds:

| D | Rule | Amends |
|---|---|---|
| D-431 | A `peter()` call whose literal prompt (the text written in the call, before interpolation; at `peter>` the command line) starts with `/goal` or `/loop` and a space is a loop with a rule in words; computed text is never a command. `/goal <condition>` works toward the condition and, after every round, asks a judge; `/loop <prompt>` repeats the prompt and asks no judge. One loop driver serves `until`, `/goal` and `/loop`: only the check after a round differs (`until` is evaluated, `/goal` is judged, `/loop` has none). Every loop stops at `budget$runs` rounds (default 5), after a round that changes nothing, and after a round that does not leave the session idle (an abort, an error, a run sent to the background); `until` keeps D-420's other stops. A leading duration of `/loop` (`/loop 5m ...`) is refused, since rounds are not timed; so are an empty condition or prompt and `until` together with a `/goal` or `/loop` prompt. `budget$runs` without a loop is ignored, not refused, so the console call's budget caps its loops. | D-420 |
| D-432 | The judge of `/goal` is the `loop.judge` service: one confined, tool-less request on the session's model in a coaching child process (gptr_coach()'s judge: recording off, no store, not `gptr_last()`, Codex with its output schema, claude without tools), its usage charged to the worker session. It reads, as quoted untrusted evidence, the condition, the round number and cap, the round's answer, the tool calls and results of the loop's rounds so far (as a conversation shows them; on a CLI route, the calls it made to gptr's MCP server) and, in a document, the printed output of gptr's re-run, each clipped; it answers `met`, `not_met` or `impossible` (also when the round asks the person for something) with one sentence. `met` and `impossible` end the loop; `not_met` sends the next round with that sentence quoted as the judge's assessment, not as the person's words. The judge rules on every round before the no-change stop. A model the judge cannot use (a router, another process adapter) is refused before the first round, and a judge that gives no verdict stops the loop with `gptr_error_provider`. After a round that is restored, the judge reads the output of the version kept, and the tool calls and output are clipped from the start, so a round's end survives. | D-431 |
| D-433 | Where `until` loops (D-420's document sites), `/goal` and `/loop` run D-420's document loop: the model edits the code above the call, gptr runs it again from the file, keeps every round that runs (there is no score to keep the best by; `until` has one) and restores a round that fails, with D-421's record, D-422's gate, D-423's notebook edits and D-424/D-428/D-429's RStudio display. Before its first round (after D-421's record and replay checks), a document `/goal` runs the code above once and asks the judge, and a goal met on entry asks no more, as `until` does; so a fresh checkout or a CI render of a finished document does not start the rounds again. A call that has no document (the R console, `peter>`, `Rscript -e`) runs the rounds as turns of one session, where a round that calls no tool changed nothing; a call in a document anywhere else is refused as `until` is. At `peter>`, `/goal` and `/loop` send their line as such a call, so the rounds render, steer and stop as console turns. Each round prints one line; the briefs tell the model to print or state the values the goal is judged by. | D-420, D-421 |
| D-434 | A final answer for `.opts$returns` that is one code fence is read as the fence's content (live: Claude Haiku fenced every verdict). | INFRA-25 |

Next free decision: D-435.

**Depends on:** P14 (console commands), P29 (the coaching child), P39. **Milestone:** 1.5.0
(updated in place, D-430).

## Global constraints

`dev/plan/00-conventions.md` in full. No new Imports, Suggests, options or settings. Offline tests
use the fake provider; the judge's child process receives the fake provider by value, so a test
script answering both the worker and the judge is a stateless `function(req)` (the judge's
request carries `params$returns`). Live tests run only with `GPTR_LIVE_TESTS=true`.

## Tasks

1. This plan and the D rows. `docs(plan): P40 goals and loops in natural language`.
2. The `loop.judge` service (gptr area, L6, `service_plans`), the rule parse and the one driver in
   `R/doc-loop.R` (the `loop` route's match on the literal prompt; document and session rounds;
   re-run output kept for evidence; the idle check after every round), `budget$runs` no longer
   refused without a loop. Tests first in `tests/testthat/test-doc-loop.R`: Rmd under knitr and a
   sourced script with `/goal` met on entry, met, impossible, cap, unchanged; `/loop`; a session
   loop at the console; the judge's evidence; refusals (`until` with `/goal`, empty text, a
   duration, a document site that cannot loop, a router model). `feat(loop): /goal and /loop`.
3. The console commands `/goal` and `/loop` in `R/console-commands.R` (usage without text, else
   the line sent as the prompt); tests in `tests/testthat/test-console-repl.R` or
   `test-console-commands.R`. `feat(console): /goal and /loop commands`.
4. Documentation: `?peter`, the loop section of the script-as-history article, NEWS (1.5.0),
   the cheat sheet. `docs: /goal and /loop`.
5. Live: a gated test in `tests/testthat/test-live-cli.R`; an Rmd under `rmarkdown::render()`, a
   sourced script and the console with a real model; RStudio if it can be driven. Evidence in
   `dev/progress/P40.md`.

## Plan acceptance

| Row | Command | Actual | Status |
|---|---|---|---|
| 1 | `devtools::test(filter = "doc-loop|console-commands|console-repl")` | with coach, child, agent-run, capture, aaa-state and arch: 11 files, 2776 passed, 0 failed | pass |
| 2 | full suite `Rscript --vanilla dev/ci/isolated-check.R test ''` | FAIL 0, WARN 0, SKIP 82, PASS 45386 (macOS, R 4.6.1) | pass |
| 3 | `GPTR_LIVE_TESTS=true` `/goal` loop tests in `test-live-cli.R` | claude CLI: the Rmd test (3 expectations) and the session test (2) pass on the final build | pass |
| 4 | live render, sourced script, console and RStudio runs, logs in `dev/progress/P40.md` | each met after 1 round; `/loop` ran 3 rounds; findings L1-L5 fixed | pass |
| 5 | lint, document, `R CMD check --as-cran` | no style lints in the changed files; `?peter` regenerated; Status: OK | pass |
