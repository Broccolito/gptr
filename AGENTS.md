# gptr development

gptr 1.0 is a ground-up rebuild: an AI agent harness that lives inside the R session (CRAN package, pure R).
All design material is under `dev/` and excluded from the package build.
Machine-specific inventories belong in the ignored `dev/LOCAL_SETUP.md`, if needed.
Implementation status and resume instructions: `dev/PROGRESS.md`, `dev/HANDOFF.md`,
`dev/DEVIATIONS.md`, and task evidence in `dev/progress/`.

## Read before working

1. `dev/plan/00-index.md`: execution order, milestone gates, preflight.
2. `dev/plan/00-conventions.md`: global constraints for every plan.
3. `dev/spec/03-architecture.md`, `dev/spec/04-interface-contract.md` (§15 wins over earlier sections),
   `dev/spec/05-plan-decomposition.md`, and `dev/spec/07-local-ollama.md` (IC-74).
4. The plan you are implementing, `dev/plan/Pxx-*.md`. Follow it task by task (test first, then code, then commit).

Research is in `dev/research/` (start with `README.md` and `00-digest.md`). A report's Verification log
overrides its body.

## Release policy

- The gptr R package and its MCP bridge share one version number (1.5.0, 1.6.0, ...), which moves
  only when the maintainer says so (D-430). A fix to either goes into the current release under
  the same number: its `vX.Y.Z` tag moves to the fixed commit on `main`, and the changed assets
  and `SHA256SUMS` are replaced. The package also follows its usual library distribution
  channels, including CRAN.
- Each release is one GitHub release `vX.Y.Z`, marked Latest, with the current R source archive
  (`gptr_X.Y.Z.tar.gz`), the bridge bundle `gptr.brxt` and `SHA256SUMS`
  (`dev/release/mcp-bridge.md`). In Biorouter the bridge is the extension `gptr`. Earlier
  releases (v1.3.x, `bridge-vX.Y.Z`) are history, not install paths.
- Determine compatibility from the negotiated MCP protocol and the capabilities advertised
  by the running R session. Stop operations with unsupported protocols or missing capabilities.
  Keep gptr's R-side permission checks active for every call.

## Non-negotiable rules

- **Simplicity first (Occam's razor), maintainer's priority.** Build the smallest design that meets
  the contract and the plan's acceptance. No redundant code, wrappers, options, abstractions,
  comments, phrases or scripts; prefer one general, conservative rule over many special cases;
  delete what is not needed. Unnecessary complexity is a defect in review (conventions section 11).
- **Naming.** The package is `gptr`; the main entry point users call is `peter()` (in scripts and at
  the console), and its member namespace is `peter$...`. Other exports keep the `gptr_` prefix.
  `dev/research`, `dev/spec/proposals`, `dev/progress` and DEVIATIONS predate D-135; there
  `gptr()`/`gptr$` mean `peter()`/`peter$`.
  The name honours Peter Wason (System 1 / System 2 reasoning) and Peter Naur (Backus-Naur form;
  sessions recorded as runnable documents); keep that rationale in the README and `?peter`.
- **License.** gptr is licensed under the Apache License 2.0 (D-237). In `dev/progress`,
  `dev/research/assets/design-review-resolution/edits/` and notes about gptr 0.7.0, "MIT" and `LICENSE`
  describe the old license; third-party notices stay in `inst/COPYRIGHTS`.
- R style: assign with `=`, never `<-`; pipe with `|>`, never `%>%`. `.lintr` (created by P01 Task 1) enforces it.
- After editing any plan, re-run the cross-plan checks in `dev/research/assets/consolidation-tools/README.md`.
- Run R as `Rscript --vanilla`. Tests: `Rscript --vanilla -e 'devtools::test(filter = "<name>")'`.
- Do not depend on or bridge to any R LLM package (ellmer, tidyllm, btw, mcptools, ...). Do not use httr2.
  Imports are fixed in `03-architecture.md` §9; no plan adds one.
- No compiled code in v1.
- Tests are offline. Use the fake provider and helpers from P01. Live tests only run with
  `GPTR_LIVE_TESTS=true`.
- Local credentials are in `.secrets/jev-key.env` (Jev variable `jev-key`) and
  `.secrets/llm-passwords.env`. The directory is owner-only and excluded from Git and R builds.
  Load keys only through `gptr_env()` in explicitly enabled live tests once implemented.
  Never print, log, copy or commit them; preserve the ignore rules when replacing setup files.
- Never write to `.GlobalEnv` by name, never leave `options()`, working directory, seed or env vars changed, and
  keep user objects copy-safe (architecture §6.4).
- Commit one task at a time with the conventional message the plan gives.
