# P39 Notebook improvement loops: `peter(until =)` (2026-12-04)

**Goal:** a notebook or report improves itself under a gate gptr enforces. The last chunk of an
R Markdown, Quarto or Jupyter (R kernel) document, or the last lines of a sourced R script, calls
`peter("Improve the model...", until = auc >= 0.85)`; Peter edits the earlier chunks in place,
gptr runs them again from the file and checks `until`, and the loop stops at the target, a round
cap or a stall. Running the document again does not start a finished loop again. The person
watches the code (and, after a run, the tables and plots) change in JupyterLab, Jupyter Notebook,
RStudio or Quarto preview. The maintainer: "use gptr as an auto-research tool in notebooks ... a
final chunk calls peter() to read all previous chunks and improve performance ... by editing those
chunks in place; the whole document runs again, peter() runs again, and so on; peter() gates the
loop".

The before-runs of 2026-12-04 (evidence in `dev/progress/P39.md`) found nine gaps:

| Gap | Found |
|---|---|
| G1 | Without recording consent the model is not told which document and chunk it runs in; it guesses from the working directory. |
| G2 | In a Jupyter kernel gptr's edit tool refuses the open notebook (IC-50), so the loop cannot edit the cells; only a CLI route's own file edits get through. |
| G3 | No gate: the stopping rule lives in the prompt; nothing caps runs across document runs; Quarto preview re-renders after each edited render (three renders, three model sessions). |
| G4 | The rendered report shows the outputs of the code before the edits. |
| G5 | JupyterLab without jupyter-collaboration shows edits only through its "File Changed" Overwrite/Revert dialog; Quarto preview shows nothing while its own render runs. |
| G6 | A worse edit stays in the document; nothing keeps the best version. |
| G7 | A notebook is read and edited as escaped JSON with base64 outputs. |
| G8 | The project trust question blocks the first interactive Jupyter run (expected, kept). |
| G9 | Recorded blocks would replay instead of improving again (recording is the wrong model for a loop). |

**Authority:** this plan adds:

| D | Rule | Amends |
|---|---|---|
| D-420 | `peter(until =)` takes an R expression, kept unevaluated and evaluated in `envir`. A top-level call with `until` in a document (an Rmd or qmd chunk, a notebook cell, a sourced R script) is a loop of rounds: the model edits the file, gptr runs the R code above the call again from the file in `envir`, then evaluates `until`. It stops when `until` is TRUE (also on entry: no model call), after `budget$runs` rounds (default 5), after two rounds in a row without improvement, or after a round that leaves the file unchanged. When `until` compares a value with a bound (`auc >= 0.85`, `rmse < 3`), that value is the score (higher is better for `>`/`>=`, lower for `<`/`<=`) and only a round that improves it is kept: any other round (no improvement, an error, a change to the calling chunk or what follows it) is undone by writing back the best text and running it again. Without a score every round that runs is kept. The first message names the document, the calling chunk, the rule and the code above the call; later ones report the score. A loop records no block and needs no recording consent. Refused: with `agents`, `parallel`, `background`, `.run = FALSE`, inside a run, outside a document, and under `Rscript` (it reads the script while it runs). A dirty IDE buffer of the document is saved first. Returns the session invisibly, NULL when no model was asked. | 04 6.1.1 routes, 7.15 sites |
| D-421 | A finished loop is remembered by document, prompt and `until` with the hash of the code it left, not outputs (`.gptr/cache/tmp/`, else the user cache). A run of the same unchanged document makes no model call and says how the loop ended; `replay = "live"` starts it again; under `replay = "replay"` a loop never asks the model. | IC-45 replay modes |
| D-422 | The re-run is the model's code by proxy: gptr gates it as an `r` call of the session that nobody can approve at that moment (the idle gate of served R, IC-57). Auto and yolo run it; a mode or rule that would ask stops the loop with the best text kept and says why. | IC-53 |
| D-423 | A loop may write the notebook open in its Jupyter kernel (IC-50 stays for recording). gptr's edit tool edits a notebook's code cells by their source text in a loop. JupyterLab and Jupyter Notebook show the round lines and offer to reload the file on their next save (Revert loads the edits); with jupyter-collaboration JupyterLab shows the edits live, but the running cell loses its lines. In a notebook the first message says that the edit tool matches cell source text. | IC-50 |
| D-424 | In RStudio, after each round and a restore, gptr writes the file's text into the document's editor buffer and saves it, when that editor is active and still holds the text the loop last showed (RStudio reloads a changed file only when its window gains focus). The loop prints its own lines rather than signalling messages: RStudio's inline chunk output drops a chunk's messages once its code drew on an off-screen device, as each re-run does. Without rstudioapi in RStudio or Positron the refusal names the package. | D-420 |
| D-425 | The re-run and the brief leave out the statements above the call that call peter() and their recorded blocks (re-run, each would ask its model again, or refuse as a second loop). A loop's record key adds the call's place counted from the document's end, so identical loop calls keep separate records. Loop records outside any `.gptr/` are temporary files for `gptr_cache()`. A decision-only model is refused by the session's own check (IC-74) before any request. | D-420 |

Next free decision: D-431 (D-426, D-427 and D-430 are the 1.5.0 release's; D-428 amends D-424
and D-429 amends D-428).

**Depends on:** P15 (documents), P36. **Milestone:** 1.5.0.

## Global constraints

`dev/plan/00-conventions.md` in full. No new Imports or Suggests; no new options or settings.
Offline tests use the fake provider (its scripted edits) and temporary documents; the live test
runs only with `GPTR_LIVE_TESTS=true`. Packages for the dogfood documents (modeldata, rsample,
yardstick, ggplot2, IRkernel) live only in the isolated library `tmp/p39/rlib`.

## Tasks

1. Fixtures and evidence: `dev/dogfood/p39/` (the credit-default Rmd, qmd and ipynb), the
   before-runs, this plan and `dev/progress/P39.md`. `docs(plan): P39 notebook improvement loops`.
2. `until` and `budget$runs` (D-420 to D-423), one module `R/doc-loop.R` with the `loop` route
   (order 5) in builtin:documents: the rounds and the keep-best rule, the record of a finished
   loop and the replay modes, the permission gate of the re-run, and the doc.edit branch that
   edits a notebook's cells by their source text. Tests first:
   `tests/testthat/test-doc-loop.R` (Rmd under knitr, sourced R script, notebook in a kernel;
   met on entry, met, cap, stall, unchanged, failing code, protected chunk, record, replay
   modes, a re-run that needs approval, refusals). `feat(doc): peter(until =) improvement loops`.
3. Documentation: `?peter`, a section of the script-as-history article with the worked example,
   NEWS, the fixtures in the `until` form. `docs: until loops in notebooks`.
4. Live reruns: `rmarkdown::render()`, `quarto render`, `quarto preview`, JupyterLab with and
   without jupyter-collaboration, Jupyter Notebook 7, RStudio; before and after screenshots.

## Plan acceptance

| Row | Command | Actual | Status |
|---|---|---|---|
| 1 | `devtools::test(filter = "doc-loop")` | FAIL 0, PASS 69 | done |
| 2 | `devtools::test(filter = "doc-|gateway|capture")` | FAIL 0, PASS 4559 before the review fixes; after them within row 6 | done |
| 3 | `GPTR_LIVE_TESTS=true` loop on the Rmd fixture (codex route) | `test-live-cli.R` loop test: FAIL 0, PASS 2; the credit fixtures live in task 4 | done |
| 4 | front ends of task 4, screenshots in `dev/progress/P39/` | render, quarto render, quarto preview, JupyterLab with and without collaboration, Notebook 7, RStudio | done |
| 5 | lint of the changed files | 0 lints in `R/doc-loop.R`, `R/doc-locate.R` and their tests, beside the `object_usage_linter` notes on package helpers that HEAD has too | done |
| 6 | `Rscript --vanilla dev/ci/isolated-check.R test ''` (full suite) | FAIL 0, WARN 0, SKIP 80, PASS 45303 | done |
