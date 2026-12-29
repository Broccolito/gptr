# gptr benchmark suites

Development only (`dev/` is excluded from the package build). Run every command from the
repository root with `Rscript --vanilla`. Token counts use rtiktoken `o200k_base`, a development
tool that is never in DESCRIPTION. P24's runners exit 0 when they pass, 1 when a gate fails
(`gptr_error_token_regression`) or an error occurs, and 2 when a development tool is missing (the
step stops for the maintainer; nothing is installed).

| Suite | Command | Gate (architecture 12.7) |
|---|---|---|
| Golden transcripts NS-1..NS-11 (P07's runner) | `dev/bench/tokens/run.R [--check] [--update [ids]]` | prefix +2%, input and output totals +5%, requests and image tokens +0, describer facts no loss, catalogs +5% |
| Shiny vs HTML/JS (G2 part a), on demand; needs Chrome or Edge | `dev/bench/shiny-html/check.R [--set=apps\|revised\|mutants]`, `dev/bench/shiny-html/tokens.R` | apps and revisions pass the ladder, mutants fail; ratio and edit-vs-rewrite tracked in `results.csv` |
| Live calibration (IC-73), at release (P25); paid requests | `GPTR_LIVE_TESTS=true dev/bench/tokens/live.R` after `run.R` | requests +2 and input 20% of the golden transcript (o200k x provider prior), in `live-<date>.csv` |
| Polyglot tasks (G5); a task whose program or R package is missing is skipped | `dev/bench/polyglot/run.R [--check] [--update]` | B and C totals within 10% (at least 6 tasks in common) |
| Cache economics (G4), before layout or TTL changes | `dev/bench/cache-sim/run.R [--check] [--update]` | simulated session cost +2% |
| Performance (report 21, plan P32), on demand | `dev/bench/perf/run.R [--check] [--full] [--only=PERF-n,...]` | PERF-1 grep, read, SSE and diff within their bars (200 ms typical, 1 s large); PERF-2 a `peter()` call over a fake 50 KB streamed reply under 3 s; PERF-3 to PERF-9 P32's hot-path gates; PERF-10 counts of the work a request repeats |
| INFRA-24 (architecture 6.18), CI bench job | `dev/bench/perf/infra-time.R` | the 29 INFRA acceptance files pass with `NOT_CRAN=false`; their INFRA-nn tests take under 60 s (D-178) |
| Development tests | `Rscript --vanilla -e 'testthat::test_dir("dev/bench/tests")'` | green |

`dev/bench/tokens/run.R`, its NS-2/NS-3 fixtures and `baseline.csv` belong to P07; P10, P13, P15,
P18, P19, P22, P23 and P24 add fixtures and baseline rows; `perf/workload.R` and `perf/p32/`
belong to P32; every other file here belongs to P24. A fixture without a baseline row fails
`run.R --check`: review the replayed numbers, then run
`Rscript --vanilla dev/bench/tokens/run.R --update <fixture id>`. A row is refreshed only by the
plan that owns its fixture, never to make a regression pass.

P32's hot-path gates (PERF-3 to PERF-9; plan P32, "Performance gates") install the tree byte
compiled into a temporary library and run each gate in three `Rscript --vanilla` children of
`dev/bench/perf/workload.R`, which load that build and replay the investigation's workloads (T03's
workspace and inputs at 300 tables; `--full` 1,231, about 12 GB). A row is the children's median.
Hard bars: PERF-3 one classification per call; PERF-4 no walk of an unchanged binding and gap(300)
/ gap(50) at most 1.3; PERF-5 exact sizes byte-identical to 5e2992b, sampled ones at least 98% of
the budget-off walk, time(N) / time(N / 4) at most 1.5; PERF-6 one plain walk per version of
`raw`, at most one shared walk; PERF-7 at most 4 scans per ten-call request at 600 entries, scan
seconds at most the budget plus two scans, no scan in calls 4-10, whose time at 600 entries is at
most 1.3 times the 0-entry time; PERF-8 no walk of an unchanged binding, one settle `match()` per
call; PERF-9 no message encoded again, turn(300) / turn(0) at most 1.3 (D-364 for the details).
Times are barred at about twice a task's median in PERF-3 (T5), PERF-6 (T3, 300 tables only) and
PERF-8 (T8); PERF-7's scan times and PERF-9's turn and relay times print without a bar.
PERF-10 counts, with `trace()`, the calls of a few functions that a request repeats (registry
reads, catalog builds, static scans, calendar guards) in four small workloads; its bars are today's
counts, lowered by each change that deletes repeated work, and its CPU seconds have no bar.
`Rscript --vanilla dev/bench/perf/corpus.R` prints which of 1,624 recorded answers of the risk
classifier a change moved (D-470; macOS path classes, on demand, no gate).
`--only=PERF-4` checks one gate; the size-walk prototypes and their logs are in
`dev/bench/perf/p32/`.

`dev/bench/cache-sim/baseline.csv` holds for the machine that recorded it (T1's `<r_env>` and the
`<environment>` block are measured live): on another machine, run `--update` on the unchanged tree
before measuring a change.
