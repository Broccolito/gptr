# gptr 1.4.0 comprehensive review ledger (2026-12-04)

One review (memory `gptr-review-cadence`) of a trial merge, `b029651a`, of the three 1.4.0 branches
over main `f68ec74f`:

- P37 `claude/gptr-directory-listing-383e9b` at `9737632e`;
- P38 `claude/gptr-version-compat-f9380b` at `3d13643e`;
- P39 `claude/gptr-notebook-loop-6b732f` at `a1e6c609`.

The review used six lenses on Sonnet (P39 correctness, bridge and compatibility, claims and docs,
integration and release, simplicity, safety and CRAN). An adversarial verifier checked each lens's
findings (workflow `wf_97ee3ca0-c83`). One finding was refuted: that the bridge README states its
no-data guarantees twice.

Checks on the trial merge:

- R suite: FAIL 2 | SKIP 80 | PASS 45279. Both failures are R140-01.
- Bridge unit tests: 148 OK, 12 skipped.
- `R CMD check --as-cran --no-manual`: OK, 0 errors, 0 warnings, 0 notes. The CRAN test subset
  passed 1161.
- roxygen: in sync.

Merge: only append conflicts, in `dev/DEVIATIONS.md` and `dev/plan/00-index.md`; keep both sides.

Maintainer decisions the same day:

- Claude's directory tracks `plugin-release` (D-403 accepted).
- The next bridge is 1.5.0; the R package is 1.4.0.
- Private vulnerability reporting is on for Broccolito/gptr.
- The listing's contact email is confirmed.
- RStudio is to be live-tested for P39.

The one fix pass runs in each plan's session. The integration items run once, on the release
branch.

| ID | Sev. | Plan | Where | Finding | Disposition |
|---|---|---|---|---|---|
| R140-01 | blocker | P39 | `tests/testthat/helper-arch.R` | `R/doc-loop.R` is missing from the layer table (and architecture section 3.2), so the layering tests fail | sent to P39 |
| R140-02 | major | P39 | `R/doc-loop.R` (`loop_code`, `loop_rerun`) | Re-runs evaluate earlier `peter()` calls: a plain call asks the model each round; a second `until` loop in one document always fails and is restored | sent to P39 |
| R140-03 | minor | P39 | `R/doc-loop.R` | Unverified: the loop record key ignores the call position, and `loop-*.json` records are never cleaned | sent to P39 to check |
| R140-04 | minor | P39 | `man/peter.Rd`, vignette, NEWS | The score is only the left side of `until`; `0.85 <= auc` never improves | sent to P39 |
| R140-05 | nit | P39 | `man/peter.Rd`, vignette | Only the document is restored; the model's edits to other files are neither confined nor undone | sent to P39 (document it) |
| R140-06 | nit | P39 | `R/doc-loop.R:43` | `loop_bytes()` duplicates `read_raw()` | sent to P39 |
| R140-07 | nit | P39 | `R/doc-loop.R:70` | `loop_units()` has a lazy default fed by a second argument | sent to P39 |
| R140-08 | nit | P39 | `tests/testthat/test-live-cli.R:84` | Line over 100 characters | sent to P39 |
| R140-09 | nit | P39 | `tests/testthat/ci-shard.R` | `test-doc-loop.R` is missing from the timing table | sent to P39 |
| R140-10 | nit | P39 | `dev/plan/P39-notebook-loops.md` | Milestone "after 1.3.2"; 1.3.x is skipped | sent to P39 |
| R140-11 | minor | P37 | `mcp-bridge/README.md:125` | Says every host starts `uv run --locked --script server.py`; Biorouter starts the `gptragent` entry point | sent to P37 |
| R140-12 | minor | P37 | `mcp-bridge/README.md:6,48` | "Records each call that runs": read-only `inspect` calls and plan mode are not recorded | sent to P37 |
| R140-13 | nit | P37 | `dev/release/mcp-bridge.md` | No `plugin-release` fast-forward step (D-403, now accepted) | sent to P37 |
| R140-14 | nit | P38 | `tests/testthat/test-mcp-advertise.R:29` | Line over 100 characters; `mcp_advertise()` in P38 prose warns in the cross-plan check | sent to P38 |
| R140-15 | nit | P38 | `dev/progress/P38.md` | The compat matrix ran on each branch, not on the combined code; CI live-versions skips gptr 1.3.0 for the branch bridge | sent to P38 (rerun combined) |
| R140-16 | minor | all | `DESCRIPTION`, `NEWS.md`, `README.Rmd`, manifests | R still 1.3.2 and bridge 1.4.0; NEWS has a development heading over 1.3.2 and no P37/P38 items | integration: R 1.4.0, bridge 1.5.0, one `# gptr 1.4.0` section |
| R140-17 | minor | all | `dev/plan/00-index.md`, `05-plan-decomposition.md` | No P37 row; P37-P39 missing from the decomposition | integration |
| R140-18 | minor | all | `dev/HANDOFF.md`, `dev/PROGRESS.md` | Checkpoints stop at 1.3.1; nothing on P37-P39 or D-400..D-423 | integration |
