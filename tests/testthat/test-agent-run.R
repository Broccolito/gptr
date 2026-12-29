source(testthat::test_path("fixtures", "oracles", "report02", "harness.R"), local = TRUE)

# ---------------------------------------------------------------- run records (04 section 7.6)

test_that("run_new() builds a queued gptr_run with the contract fields", {
  skip_on_cran()
  home = new.env()
  s = test_session(mode = "edits", home = home)
  run = run_new(s, list(agent = "main"), NULL)
  expect_s3_class(run, "gptr_run")
  expect_match(run$id, "^u[0-9a-f]{8}$")
  expect_identical(run$session, session_data(s)$id)
  expect_identical(run$status, "queued")
  expect_identical(run$turn, 0L)
  expect_identical(run$mode, "edits")
  expect_identical(run$depth, 0L)
  expect_null(run$parent_run)
  expect_identical(run$children, character())
  expect_false(run$signal$aborted)
  expect_s3_class(run$started, "POSIXct")
  expect_identical(run$max_turns, 50L)
  expect_identical(run_eval_env(run), home)
})

test_that("the safety options are snapshotted at the start of a root run (IC-53)", {
  skip_on_cran()
  local_gptr_options(noninteractive_ask = "deny", unsafe_no_permissions = FALSE)
  s = test_session()
  run = run_new(s, list(), NULL)
  options(gptr.noninteractive_ask = "stop", gptr.unsafe_no_permissions = TRUE)
  expect_identical(run$opts$safety$noninteractive_ask, "deny")
  expect_false(run$opts$safety$unsafe_no_permissions)
  expect_named(run$opts$safety, c("ui", "interactive", "critical_guard", "secret_guard",
                                  "noninteractive_ask", "protect_size", "mode",
                                  "unsafe_no_permissions", "can_prompt", "has_human"))
})

test_that("plan mode evaluates in a scratch overlay of the home (IC-15)", {
  skip_on_cran()
  home = new.env()
  s = test_session(mode = "plan", home = home)
  run = run_new(s, list(), NULL)
  env = run_eval_env(run)
  expect_false(identical(env, home))
  expect_identical(parent.env(env), home)
  expect_null(run_eval_env(NULL))
})

test_that("the gateway's evaluation environment wins over the kept home (IC-40)", {
  skip_on_cran()
  home = new.env()
  frame = new.env()
  s = test_session(home = home)
  call = new.env()
  call$envir = frame
  expect_identical(run_eval_env(run_new(s, list(call = call), NULL)), frame)
})

test_that("run_current() finds the innermost frame that marks a running tool", {
  skip_on_cran()
  s = test_session()
  run = run_new(s, list(), NULL)
  expect_null(run_current())
  inner = function() run_current()
  tool_frame = function() {
    .gptr_tool_run = run
    inner()
  }
  expect_identical(tool_frame(), run)
  expect_null(run_current())
})

test_that("run_emit() and session_emit() dispatch events with the section 4.5 fields", {
  skip_on_cran()
  s = test_session()
  sid = session_data(s)$id
  got = new.env()
  local_hook("turn_start", function(event, ctx) {
    got$ev = event
    got$ctx = ctx
    NULL
  }, session = sid)
  run = test_run(s, list(agent = "stats"))
  run_emit(run, "turn_start")
  expect_identical(got$ev$type, "turn_start")
  expect_identical(got$ev$session, sid)
  expect_identical(got$ev$run, run$id)
  expect_identical(got$ev$agent, "stats")
  expect_identical(got$ev$turn, 0L)
  expect_true(is.numeric(got$ev$ts))
  expect_identical(got$ctx, session_live(s)$ctx)
  session_emit(s, "turn_start")
  expect_identical(got$ev$run, run$id)
})

test_that("run_ui() is NULL without the ui.get service and the service's UI otherwise", {
  skip_on_cran()
  local_without_services("ui.get")
  s = test_session()
  run = run_new(s, list(), NULL)
  expect_null(run_ui(run))
  local_service("ui.get", function(session = NULL) {
    list(name = "scripted", has_ui = function() TRUE)
  })
  expect_identical(run_ui(run)$name, "scripted")
})

test_that("interactive = FALSE in the run options means nobody can answer the run's gate", {
  skip_on_cran()
  local_gptr_options(interactive = TRUE)
  s = test_session()
  expect_true(run_new(s, list(), NULL)$opts$safety$can_prompt)
  expect_false(run_new(s, list(interactive = FALSE), NULL)$opts$safety$can_prompt)
})

# ---------------------------------------------------------------- additions to the plan's tests

test_that("session_emit() outside a run names no run and the main agent", {
  skip_on_cran()
  s = test_session()
  got = new.env()
  local_hook("turn_start", function(event, ctx) {
    got$ev = event
    NULL
  }, session = session_data(s)$id)
  session_emit(s, "turn_start")
  expect_null(got$ev$run)
  expect_identical(got$ev$agent, "main")
  expect_identical(got$ev$session, session_data(s)$id)
})

test_that("the agent-area accessors reach the run's session for the L2 dispatcher", {
  skip_on_cran()
  s = test_session()
  sid = session_data(s)$id
  run = run_new(s, list(), NULL)
  expect_identical(run_data(run), session_data(s))
  expect_identical(run_live(run), session_live(s))
  expect_identical(run_ctx(run), session_live(s)$ctx)
  expect_identical(run_ctx_sid(run_ctx(run)), sid)
  expect_null(run_ctx_sid(ctx_new(NULL)))
  id = run_append_message(run, msg_user("hello"))
  expect_match(id, "^[0-9a-f]{8}$")
  d = session_data(s)
  expect_identical(d$leaf, id)
  expect_identical(d$entries[[length(d$entries)]]$message$role, "user")
  cid = run_append_custom(run, "gptr.budget", list(kind = "cost", budget = 5, used = 6))
  e = d$entries[[length(d$entries)]]
  expect_identical(d$leaf, cid)
  expect_identical(e$custom_type, "gptr.budget")
  expect_identical(e$data$kind, "cost")
})

test_that("the budget question of a sub-agent says who asks (D-188)", {
  skip_on_cran()
  st = local_scripted_ui(list(2L, 2L))
  s = test_session()
  for (agent in c("alpha", "main")) {
    expect_false(run_budget_extend(test_run(s, list(agent = agent)),
                                   list(kind = "cost", budget = 1, used = 1.5)))
  }
  expect_identical(st$log$prompt,
                   c(paste("sub-agent alpha: The cost budget of this call ($1.0000) is reached",
                           "(used $1.5000)."),
                     "The cost budget of this call ($1.0000) is reached (used $1.5000)."))
})

test_that("a reached token budget reads as a token count, never 2e+06", {
  skip_on_cran()
  st = local_scripted_ui(list(2L))
  s = test_session()
  expect_false(run_budget_extend(test_run(s, list(agent = "main")),
                                 list(kind = "tokens", budget = 2e6, used = 2e6, estimate = 10)))
  expect_identical(st$log$prompt, "The tokens budget of this call (2.0M) is reached (used 2.0M).")
})

test_that("an extended token budget is checked again before the request is sent", {
  skip_on_cran()
  st = local_scripted_ui(list(1L, 2L))
  local_without_builtin(c("tools", "r"))
  fake = local_fake_provider(list("never"), name = "fb")
  s = test_session(model = "fb/fb-1")
  run_text(s, "go", list(budget = list(tokens = 10)))
  expect_identical(s$status, "budget")
  expect_length(fake_requests(fake), 0L)
  lead = "^The next request \\(~[0-9.]+k? tokens\\) would exceed the tokens budget of this call "
  expect_length(st$log$prompt, 2L)
  expect_match(st$log$prompt[1L], paste0(lead, "\\(10; used 0\\)\\.$"))
  expect_match(st$log$prompt[2L], paste0(lead, "\\(20; used 0\\)\\.$"))
})

# ---------------------------------------------------------------- report 02 section 5.3 (26 checks)

recovery_recs = oracle("recovery")
err_msg = function(text, provider = "x", stop = "error", usage = list()) {
  list(role = "assistant", stop_reason = stop, error_message = text, provider = provider,
       usage = usage)
}

test_that(oracle_title(recovery_recs, "R01"), {
  skip_on_cran()
  ex = unlist(recovery_recs$R01$data)
  expect_length(ex, 21L)
  expect_true(all(vapply(ex, function(e) is_context_overflow(err_msg(e)), NA)))
})

test_that(oracle_title(recovery_recs, "R02"), {
  expect_false(is_context_overflow(err_msg(
    "ThrottlingException: Too many tokens, please wait before trying again. rate limit")))
})

test_that(oracle_title(recovery_recs, "R03"), {
  expect_true(is_context_overflow(err_msg("400 status code (no body)", "cerebras")))
  expect_false(is_context_overflow(err_msg("400 status code (no body)", "openai")))
})

test_that(oracle_title(recovery_recs, "R04"), {
  m = list(role = "assistant", stop_reason = "stop",
           usage = list(input = 190000, cache_read = 20000, output = 5))
  expect_true(is_context_overflow(m, 200000))
  expect_false(is_context_overflow(m, 300000))
})

test_that(oracle_title(recovery_recs, "R05"), {
  m = list(role = "assistant", stop_reason = "length",
           usage = list(input = 199000, cache_read = 0, output = 0))
  expect_true(is_context_overflow(m, 200000))
})

test_that(oracle_title(recovery_recs, "R06"), {
  m = json_decode(paste0('{"role":"assistant","stop_reason":"length",',
                         '"usage":{"input":199000,"cache_read":0,"output":0}}'))
  expect_true(is.integer(m$usage$output))
  expect_true(is_context_overflow(m, 200000))
})

test_that(oracle_title(recovery_recs, "R07"), {
  expect_true(run_retryable(err_msg("529 overloaded"), list(status = 529L)))
  expect_true(run_retryable(err_msg("Error: fetch failed"), list()))
  expect_true(run_retryable(err_msg("Connection timed out after 10001 milliseconds"), list()))
  expect_true(run_retryable(err_msg("idle"), list(class = "gptr_error_timeout_idle")))
})

test_that(oracle_title(recovery_recs, "R08"), {
  expect_false(run_retryable(err_msg("insufficient_quota: You exceeded your current quota"),
                             list()))
  expect_false(run_retryable(err_msg("insufficient_quota"), list(status = 429L)))
  expect_false(run_retryable(err_msg("spend limit reached"), list(class = "gptr_error_spend_cap")))
  expect_false(retryable_error_text("429 billing hard limit reached"))
})

test_that("session quota errors stop retries without classifying successful content", {
  skip_on_cran()
  err = list(class = "rate_limit", status = 429L)
  for (notice in c("You've hit your session limit", "You've hit the session limit")) {
    msg = err_msg(paste0("The claude CLI ended the turn: it hit a rate limit: ", notice))
    expect_false(run_retryable(msg, err))
  }
  transient = err_msg("The claude CLI ended the turn: it hit a rate limit: Try again shortly")
  expect_true(run_retryable(transient, err))
  success = msg_assistant("A quote: You've hit your session limit", api = "fake",
                          provider = "fake", model = "fake-1")
  expect_identical(run_error_text(success), "")
  expect_false(run_retryable(success, list()))
  expect_identical(success$stop_reason, "stop")
})

test_that("weekly and model-family plan limits and gptr's refusals are never retried", {
  err = list(class = "rate_limit", status = 429L)
  for (notice in c("You've hit your weekly limit \u00b7 resets Mon 12:00am",
                   "You've hit your Opus limit", "You've hit your Opus 4.5 limit",
                   "You\u2019ve hit your usage limit")) {
    msg = err_msg(paste0("The claude CLI ended the turn: ", notice))
    expect_false(run_retryable(msg, err), info = notice)
  }
  expect_true(run_retryable(err_msg("You've hit your rate limit, try again shortly"), err))
  for (k in c("plan_limit", "cli_check", "model_refused")) {
    expect_false(run_retryable(err_msg("Try again shortly"), list(class = k, status = 429L)))
    expect_identical(provider_classes(list(class = k)), c(k, "provider"))
  }
})

test_that(oracle_title(recovery_recs, "R09"), {
  expect_false(run_retryable(err_msg("invalid x-api-key"), list(status = 401L)))
  expect_identical(provider_classes(list(status = 401L)), c("auth", "provider"))
})

test_that(oracle_title(recovery_recs, "R10"), {
  expect_identical(vapply(1:3, agent_retry_delay, 1), c(2, 4, 4))
})

test_that(oracle_title(recovery_recs, "R11"), {
  a = retry_classify(429L, list(`retry-after-ms` = "1500"))
  b = retry_classify(429L, list(`retry-after` = "7"))
  expect_true(a$retry && b$retry)
  expect_equal(a$delay, 1.5)
  expect_equal(b$delay, 7)
})

test_that(oracle_title(recovery_recs, "R12"), {
  x = retry_classify(429L, list(`retry-after` = "120"))
  expect_false(x$retry)
  expect_true("retry_after" %in% x$class)
})

test_that(oracle_title(recovery_recs, "R13"), {
  x = retry_classify(503L, list())
  expect_true(x$retry)
  expect_true(is.null(x$delay) || x$delay <= 8)
})

test_that(oracle_title(recovery_recs, "R14"), {
  lt = as.POSIXlt(Sys.time() + 5, tz = "GMT")
  days = c("Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat")
  hd = sprintf("%s, %02d %s %d %02d:%02d:%02d GMT", days[lt$wday + 1L], lt$mday,
               month.abb[lt$mon + 1L], lt$year + 1900L, lt$hour, lt$min, as.integer(lt$sec))
  x = retry_classify(429L, list(`retry-after` = hd))
  expect_true(x$retry)
  expect_true(x$delay > 3 && x$delay <= 5)
  expect_true(retry_classify(429L, list(`retry-after` = "soon"))$retry)
})

test_that(oracle_title(recovery_recs, "R15"), {
  skip_on_cran()
  for (st in c(408L, 409L, 429L, 500L, 503L, 529L)) expect_true(retry_classify(st, list())$retry)
  for (st in c(400L, 401L, 403L)) expect_false(retry_classify(st, list())$retry)
})

test_that(oracle_title(recovery_recs, "R16"), {
  skip_on_cran()
  s = projection_session()
  d = session_data(s)
  pr = project_messages(d$entries, d$leaf, model_resolve("fake/fake-1"))
  expect_identical(vapply(pr, function(m) m$role, ""),
                   c("user", "assistant", "tool_result", "tool_result", "user"))
})

test_that(oracle_title(recovery_recs, "R17"), {
  skip_on_cran()
  s = projection_session()
  d = session_data(s)
  pr = project_messages(d$entries, d$leaf, model_resolve("fake/fake-1"))
  expect_identical(pr[[4L]]$tool_call_id, "c2")
  expect_true(pr[[4L]]$is_error)
})

test_that(oracle_title(recovery_recs, "R18"), {
  skip_on_cran()
  local_fake_provider(list("x"))
  s = test_session()
  session_append(s, entry_message(msg_user("q")))
  session_append(s, entry_message(msg_assistant(list(block_tool_call("c1", "read",
                                                                     list(path = "a"))),
                                                api = "fake", provider = "fake", model = "fake-1",
                                                stop_reason = "tool_use")))
  relay = "The user sent this message while you were working: x"
  session_append(s, entry_message(msg_operator("steer_relay", relay)))
  session_append(s, entry_message(msg_tool_result("c1", "read", "ok")))
  d = session_data(s)
  pr = project_messages(d$entries, d$leaf, model_resolve("fake/fake-1"))
  expect_identical(vapply(pr, function(m) m$role, ""), c("user", "assistant", "tool_result",
                                                         "operator"))
})

# ------------------------------------------------------- additions to the plan's tests (Task 8)

test_that("unknown usage never proves a silent overflow; known counts are a lower bound (IC-74)", {
  skip_on_cran()
  reply = function(stop, ...) list(role = "assistant", stop_reason = stop, usage = list(...))
  expect_false(is_context_overflow(reply("stop", input = NA_real_, cache_read = NA_real_,
                                         output = 5), 200000))
  expect_true(is_context_overflow(reply("stop", input = 210000, cache_read = NA_real_,
                                        output = 5), 200000))
  expect_false(is_context_overflow(reply("stop", input = 150000, cache_read = NA_real_,
                                         output = 5), 200000))
  expect_false(is_context_overflow(reply("length", input = 199000, cache_read = 0,
                                         output = NA_real_), 200000))
  expect_false(is_context_overflow(reply("length", input = NA_real_, cache_read = 0,
                                         output = 0), 200000))
  expect_true(is_context_overflow(reply("length", input = 199000, cache_read = NA_real_,
                                        output = 0), 200000))
  # An explicit null is unknown, a left-out field keeps P05's legacy zero (usage_from_json())
  decoded = json_decode(paste0('{"role":"assistant","stop_reason":"length",',
                               '"usage":{"input":199000,"cache_read":0,"output":null}}'))
  expect_true("output" %in% names(decoded$usage))
  expect_false(is_context_overflow(decoded, 200000))
  expect_false(is_context_overflow(reply("length", input = 199000, cache_read = 0,
                                         output = NULL), 200000))
  decoded$usage[["output"]] = NULL
  expect_true(is_context_overflow(decoded, 200000))
  # P05's record of an unreported usage: every counter and the cost unknown
  unreported = msg_assistant("x", api = "fake", provider = "fake", model = "fake-1",
                             usage = usage_as(NULL))
  expect_false(is_context_overflow(unreported, 200000))
  unreported$stop_reason = "length"
  expect_false(is_context_overflow(unreported, 200000))
})

test_that("an estimated usage proves no silent overflow", {
  m = list(role = "assistant", stop_reason = "stop",
           usage = usage_new(input = 300000, output = 5, estimated = TRUE))
  expect_false(is_context_overflow(m, 200000))
  m$usage$estimated = FALSE
  expect_true(is_context_overflow(m, 200000))
  m = list(role = "assistant", stop_reason = "length",
           usage = usage_new(input = 199500, output = 0, estimated = TRUE))
  expect_false(is_context_overflow(m, 200000))
})

test_that("the recovery classifier never throws on malformed records", {
  skip_on_cran()
  msgs = list(NULL, "text", list(stop_reason = "error", error_message = c("a", "b")),
              list(stop_reason = "error", error_message = NA_character_),
              list(stop_reason = "error", error_message = 1),
              list(stop_reason = "stop", usage = 5),
              list(stop_reason = "stop", usage = list(input = "300000")),
              list(stop_reason = "stop", usage = list(input = c(300000, 1))))
  for (m in msgs) {
    expect_false(is_context_overflow(m, 200000))
    expect_false(run_retryable(m, list()))
  }
  m = list(stop_reason = "stop", usage = list(input = 300000))
  for (w in list(NULL, NA, c(1, 2), "abc", -1, Inf, list(200000))) {
    expect_false(is_context_overflow(m, w))
  }
  expect_true(is_context_overflow(m, 200000L))
  errs = list(NULL, "overloaded", 5, list(class = NA_character_), list(class = ""),
              list(status = c(500L, 501L)), list(status = "abc"), list(status = sum))
  for (e in errs) {
    expect_identical(err_class(e), NA_character_)
    expect_identical(provider_classes(e), "provider")
    expect_false(is_context_overflow(err_msg("overloaded"), NULL, e))
  }
  expect_false(retryable_error_text(NA_character_))
  expect_false(retryable_error_text(c("overloaded", "overloaded")))
  expect_false(retryable_error_text(1))
})

test_that("an overflow is never retried, whatever its status says", {
  expect_false(run_retryable(err_msg("429 too many tokens in the prompt"), list(status = 429L)))
  expect_false(run_retryable(err_msg("prompt is too long: 213462 tokens > 200000 maximum"),
                             list(status = 500L)))
  expect_false(run_retryable(err_msg("overloaded"), list(class = "context_overflow")))
  expect_true(run_retryable(err_msg("Too many tokens, rate limit reached"), list(status = 429L)))
})

test_that("gptr's own definitive failures are never retried, whatever their text says", {
  skip_on_cran()
  for (cls in c("no_key", "not_available", "untrusted", "invalid_argument", "invalid_spec",
                "missing_package")) {
    err = list(class = cls, status = NA_integer_, request_id = "q000000000001")
    expect_false(run_retryable(err_msg("`timeout` must be a number, not a character"), err))
  }
  # P05's stream-level failures keep the text rule of report 02
  expect_true(run_retryable(err_msg("The stream ended without a terminal event."),
                            list(class = "internal")))
  expect_false(run_retryable(err_msg("The inprocess generator returned a malformed step."),
                             list(class = "internal")))
})

test_that("the fake provider's terminal error records classify as the contract says", {
  skip_on_cran()
  spec = gptr_fake_provider(list(list(overflow = TRUE), fake_error("overloaded", 529L),
                                 fake_error("invalid x-api-key", 401L),
                                 fake_error("insufficient_quota", 429L)))
  terminal = function() {
    gen = fake_stream(spec$models[[1L]], list(messages = list(msg_user("hi")),
                                              request_id = "q000000000001"),
                      list(signal = new.env()))
    last = NULL
    for (i in seq_len(100L)) {
      step = gen()
      if (is.null(step)) break
      if (length(step$events)) last = step$events[[length(step$events)]]
    }
    last
  }
  ev = terminal()
  expect_identical(ev$type, "error")
  expect_true(is_context_overflow(ev$message, 200000, ev$error))
  expect_false(run_retryable(ev$message, ev$error))
  expect_identical(provider_classes(ev$error), c("context_overflow", "provider"))
  ev = terminal()
  expect_false(is_context_overflow(ev$message, 200000, ev$error))
  expect_true(run_retryable(ev$message, ev$error))
  expect_identical(provider_classes(ev$error), c("overloaded", "provider"))
  ev = terminal()
  expect_false(run_retryable(ev$message, ev$error))
  expect_identical(provider_classes(ev$error), c("auth", "provider"))
  ev = terminal()
  expect_false(run_retryable(ev$message, ev$error))
  expect_identical(provider_classes(ev$error), c("rate_limit", "provider"))
})

# ---------------------------------------------------------------- request shaping

test_that("the fallback freeze appends gptr.frozen and emits session_start (reason new)", {
  skip_on_cran()
  local_without_services(c("prompt.freeze", "request.build", "prefix.guard", "context.first",
                           "context.turn"))
  local_without_builtin(c("tools", "r"))
  local_tool("read", function(input, ctx) "x",
             parameters = list(type = "object", properties = list(path = list(type = "string"))))
  ev = local_events("session_start")
  s = test_session()
  run = test_run(s)
  input = run_freeze(run, list(msg_user("hi")))
  d = session_data(s)
  expect_identical(d$entries[[1L]]$custom_type, "gptr.frozen")
  expect_named(d$frozen, c("t0", "t1", "tools_json", "tool_names", "sections"))
  expect_identical(d$frozen$tool_names, "read")
  expect_match(d$frozen$tools_json, "\"input_schema\"", fixed = TRUE)
  expect_identical(ev(s)[[1L]]$reason, "new")
  expect_identical(input[[1L]]$content[[1L]]$text, "hi")
  n = length(d$entries)
  run_freeze(run, list(msg_user("again")))
  expect_length(d$entries, n)
})

test_that("session_start blocks join the first user message; the prompt.freeze service is used", {
  skip_on_cran()
  local_hook("session_start", function(event, ctx) {
    list(blocks = list(block_context("lab_notebook", "Experiment 12")))
  })
  got = new.env()
  local_service("prompt.freeze", function(s, opts) {
    got$opts = opts
    d = session_data(s)
    d$frozen = list(t0 = "T0", t1 = "T1", tools_json = "[]", tool_names = character(),
                    sections = frozen_sections_df(list()))
    invisible(d$frozen)
  })
  s = test_session()
  run = test_run(s)
  lead = block_context("environment", "Date: today")
  input = run_freeze(run, list(msg_user(list(lead, block_text("hi")))))
  kinds = vapply(input[[1L]]$content, function(b) b$kind %||% b$type, "")
  expect_identical(kinds, c("environment", "lab_notebook", "text"))
  expect_identical(session_data(s)$frozen$t0, "T0")
  expect_identical(got$opts$start$blocks[[1L]]$kind, "lab_notebook")
})

test_that("session_start reasons follow the session's origin", {
  expect_identical(session_start_reason(list(kind = "chat", entries = list())), "new")
  expect_identical(session_start_reason(list(kind = "child", entries = list())), "child")
  expect_identical(session_start_reason(list(kind = "replayed", entries = list())), "replay")
  expect_identical(session_start_reason(list(kind = "chat", entries = list(1), fork_of = NULL)),
                   "resume")
  expect_identical(session_start_reason(list(kind = "chat", fork_of = list(id = "s1"))), "fork")
})

test_that("run_target() resolves the model once and applies a pending ctx$set_model() switch", {
  skip_on_cran()
  local_fake_provider(list("x"))
  local_fake_provider(list("y"), name = "other")
  s = test_session()
  run = test_run(s)
  expect_identical(run_target(run)$ref, "fake/fake-1")
  run$pending_model = list(ref = "other/other-1", thinking = "high", reason = "plugin")
  rec = run_target(run)
  expect_identical(rec$ref, "other/other-1")
  expect_identical(rec$thinking, "high")
  expect_identical(s$model, "other/other-1")
  d = session_data(s)
  expect_identical(d$entries[[length(d$entries)]]$gptr$reason, "plugin")
})

test_that("run_target() resolves a provider registered for the session only (model = <spec>)", {
  skip_on_cran()
  s = test_session()
  d = session_data(s)
  spec = gptr_provider("loc", api = "fake", models = list(list(id = "m0"), list(id = "m1")),
                       offline = TRUE)
  id = registry_add(spec, source = "session", rank = 0L, session = d$id)
  withr::defer(registry_remove(id))
  expect_null(model_resolve("loc/m1", strict = FALSE))
  d$model = "loc/m1"
  run = test_run(s)
  rec = run_target(run)
  expect_identical(c(rec$provider, rec$id, rec$ref), c("loc", "m1", "loc/m1"))
  d$model = "loc/absent"
  expect_error(run_target(run), class = "gptr_error_unknown_model")
})

test_that("a router session asks router.call before each request and records each switch (IC-69)", {
  skip_on_cran()
  local_fake_provider(list("x"))
  calls = new.env()
  calls$reasons = character()
  local_service("router.call", function(s, reason) {
    calls$reasons = c(calls$reasons, reason)
    list(model = "fake/fake-1", thinking = NULL, state = list(k = 1))
  })
  ev = local_events("route")
  s = session_new("router:cheapest", "auto", home = new.env())
  run = test_run(s)
  expect_identical(run_target(run)$ref, "fake/fake-1")
  expect_identical(run_target(run)$ref, "fake/fake-1")
  expect_identical(calls$reasons, c("turn", "turn"))
  types = vapply(session_data(s)$entries, function(e) e$custom_type %||% e$type, "")
  expect_identical(types, c("model_change", "gptr.router"))
  router = session_data(s)$entries[[2L]]$data
  expect_identical(router$router, "cheapest")
  expect_identical(router$state, list(k = 1))
  expect_length(ev(s), 1L)
})

test_that("a failing router falls back to the default model with a diagnostic", {
  skip_on_cran()
  local_fake_provider(list("x"))
  local_service("router.call", function(s, reason) stop("router crashed"))
  testthat::local_mocked_bindings(model_default = function(role = "chat") "fake/fake-1")
  s = session_new("router:cheapest", "auto", home = new.env())
  expect_identical(run_route(test_run(s), "turn")$ref, "fake/fake-1")
})

test_that("the fallback request projects the transcript and carries the frozen tools", {
  skip_on_cran()
  local_without_services(c("prompt.freeze", "request.build", "prefix.guard", "context.first",
                           "context.turn"))
  local_without_builtin(c("tools", "r"))
  local_fake_provider(list("x"))
  local_tool("read", function(input, ctx) "x")
  s = test_session()
  run = test_run(s, list(returns = list(type = "object")))
  freeze_fallback(s)
  session_append(s, entry_message(msg_user("What is in a.R?")))
  req = run_build(run, run_target(run))
  ctx = req$context
  expect_named(ctx$system, c("t0", "t1"))
  expect_s3_class(ctx$tools_json, "json")
  expect_identical(vapply(ctx$tools, function(t) t$name, ""), "read")
  expect_identical(vapply(ctx$messages, function(m) m$role, ""), c("user", "operator"))
  expect_match(ctx$request_id, "^q[0-9a-f]{12}$")
  expect_identical(ctx$params$returns, list(type = "object"))
  expect_gt(req$tokens_est, 0)
  expect_true(all(c("tools", "transcript") %in% names(req$components)))
})

test_that("request_params handlers patch only the adapter's declared fields (IC-69)", {
  skip_on_cran()
  testthat::local_mocked_bindings(adapter_get = function(api) {
    list(api = api, capabilities = list(request_params = "service_tier"))
  })
  local_hook("request_params", function(event, ctx) {
    list(params = list(service_tier = "priority", max_tokens = 5L))
  })
  run = test_run(test_session())
  out = run_request_params(run, list(api = "fake", provider = "fake", ref = "fake/fake-1"),
                           list(max_tokens = 100L, service_tier = "auto"))
  expect_identical(out$service_tier, "priority")
  expect_identical(out$max_tokens, 100L)
})

test_that("runtime identity changes append once and preserve the actual request prefix", {
  skip_on_cran()
  local_fake_provider(list("x"))
  s = test_session()
  run = test_run(s)
  freeze_fallback(s)
  session_append(s, entry_message(msg_user("Who are you?")))
  frozen = session_data(s)$frozen
  target = run_target(run)
  req = run_build(run, target)
  note = tail(req$context$messages, 1L)[[1L]]
  expect_identical(note$role, "operator")
  expect_identical(note$content[[1L]]$kind, "gptr_runtime")
  expect_match(note$content[[1L]]$text, target$ref, fixed = TRUE)
  expect_match(note$content[[1L]]$text, "Prior completed response_model: not reported",
               fixed = TRUE)
  expect_match(note$content[[1L]]$text,
               "Current response metadata may arrive after generation", fixed = TRUE)
  expect_match(note$content[[1L]]$text, "console footers show it when supplied", fixed = TRUE)
  expect_match(note$content[[1L]]$text, "gptr::gptr_models()", fixed = TRUE)
  before = session_data(s)$entries
  expect_identical(run_build(run, target)$context$messages, req$context$messages)
  expect_identical(session_data(s)$entries, before)
  withr::local_options(gptr.check_prefix = "error")
  prefix_guard(s, target, req$view)
  session_append(s, entry_message(msg_assistant("answer", api = target$api,
    provider = target$provider, model = target$id, response_model = "reported-model")))
  reported = run_build(run, target)
  expect_match(tail(reported$context$messages, 1L)[[1L]]$content[[1L]]$text,
               "reported-model", fixed = TRUE)
  expect_no_error(prefix_guard(s, target, reported$view))
  before = session_data(s)$entries
  target$id = "changed"
  target$ref = "fake/changed"
  changed_req = run_build(run, target)
  changed = tail(changed_req$context$messages, 1L)[[1L]]
  expect_match(changed$content[[1L]]$text, "fake/changed", fixed = TRUE)
  expect_length(session_data(s)$entries, length(before) + 1L)
  expect_identical(changed_req$context$messages[seq_along(reported$context$messages)],
                   reported$context$messages)
  expect_no_error(prefix_guard(s, target, changed_req$view))
  expect_identical(session_data(s)$frozen, frozen)
  expect_equal(req$tokens_est, prompt_request_estimate(req$context, target$api,
                session_data(s)$id)$total)
})

test_that("a build projects the transcript once; its note reads what the projection keeps", {
  skip_on_cran()
  local_fake_provider(list("x"))
  s = test_session()
  run = test_run(s)
  freeze_fallback(s)
  session_append(s, entry_message(msg_user("Who are you?")))
  target = run_target(run)
  n = 0L
  project = project_messages
  local_mocked_bindings(project_messages = function(...) {
    n <<- n + 1L
    project(...)
  })
  notes = function(req) {
    ops = Filter(function(m) identical(m$role, "operator"), req$context$messages)
    vapply(ops, function(m) m$content[[1L]]$text, "")
  }
  expect_length(notes(run_build(run, target)), 1L)
  expect_identical(n, 1L)
  turn = function(model, stop) {
    session_append(s, entry_message(msg_assistant("a", api = target$api,
      provider = target$provider, model = target$id, response_model = model,
      stop_reason = stop)))
  }
  turn("kept-model", "stop")
  turn("failed-model", "error")
  reported = notes(run_build(run, target))
  expect_length(reported, 2L)
  expect_match(reported[[2L]], "kept-model", fixed = TRUE)
  # a compaction that cuts both notes away brings the note back, with no prior response_model
  kept = session_append(s, entry_message(msg_user("Next.")))
  session_append(s, list(type = "compaction", summary = "short", first_kept_entry_id = kept,
                         tokens_before = 600,
                         gptr = list(blocks = list(block_context("checkpoint", "short")),
                                     state = list(), n = 1L)))
  after = notes(run_build(run, target))
  expect_length(after, 1L)
  expect_match(after, "Prior completed response_model: not reported", fixed = TRUE)
  expect_identical(n, 3L)
})

test_that("older images are elided above the model's image limit, once (IC-67)", {
  skip_on_cran()
  s = test_session()
  img = function(k) block_image(strrep(as.character(k), 40))
  msgs = list(msg_user(list(img(1), img(2), img(3), block_text("look"))))
  out = images_elide(s, msgs, list(max_images = 2))
  expect_match(out[[1L]]$content[[1L]]$text, "^\\[image omitted: peter\\$plot\\(")
  expect_identical(out[[1L]]$content[[2L]]$type, "image")
  d = session_data(s)
  expect_identical(d$entries[[length(d$entries)]]$custom_type, "gptr.image_elision")
  n = length(d$entries)
  again = images_elide(s, out, list(max_images = 2))
  expect_length(d$entries, n)
  expect_match(again[[1L]]$content[[1L]]$text, "image omitted", fixed = TRUE)
})

test_that("the omitted-image call re-attaches the image and the copy is sent (IC-67)", {
  skip_on_cran()
  s = test_session()
  img = function(k) block_image(strrep(as.character(k), 40))
  session_append(s, entry_message(msg_user(list(img(1), img(2)))))
  d = session_data(s)
  path = function() images_omit(path_messages(entries_path(d)), elided_image_ids(d))
  out = images_elide(s, path(), list(max_images = 1))
  call = sub("^\\[image omitted: (.*)\\]$", "\\1", out[[1L]]$content[[1L]]$text)
  attached = (function() {
    gptr_r_call = r_call_new(list(session = s))
    eval(str2lang(call))
    gptr_r_call$images
  })()
  expect_identical(attached, list(img(1)))
  session_append(s, entry_message(msg_user(attached)))
  again = images_elide(s, path(), list(max_images = 1))
  expect_identical(again[[2L]]$content, list(img(1)))
  expect_match(again[[1L]]$content[[1L]]$text, "^\\[image omitted: ")
})

test_that("returns = <schema> designates the parsed final answer; a mismatch is a notice", {
  skip_on_cran()
  s = test_session()
  run = test_run(s, list(returns = list(type = "object", required = I("n"),
                                        properties = list(n = list(type = "integer")))))
  d = session_data(s)
  d$last_text = "{\"n\": 32}"
  run_returns(run)
  expect_identical(s$value$n, 32L)
  # a reply in one code fence, which models write despite the instruction, is read as its content
  d$last_text = "```json\n{\"n\": 33}\n```"
  run_returns(run)
  expect_identical(s$value$n, 33L)
  d$last_text = "no JSON here"
  withr::local_options(gptr.quiet = FALSE)
  expect_message(run_returns(run), class = "gptr_message_notice")
})

test_that("JSON-able plugin state is persisted as a gptr.ext entry when it changed", {
  skip_on_cran()
  s = test_session()
  st = new.env()
  st$count = 1L
  assign("panel", st, envir = session_live(s)$ext)
  plugin_state_persist(s)
  plugin_state_persist(s)
  ext = Filter(function(e) identical(e$custom_type, "gptr.ext"), session_data(s)$entries)
  expect_length(ext, 1L)
  expect_identical(ext[[1L]]$data, list(plugin = "panel", state = list(count = 1L)))
  expect_identical(s$ext$panel$count, 1L)
})

test_that("the estimator multiplier follows reported usage (03 section 12.5)", {
  skip_on_cran()
  s = test_session()
  run = test_run(s)
  run$model = list(provider = "anthropic")
  run$tokens_est = 1000
  run_estimator_update(run, list(usage = usage_new(input = 1500, output = 10)))
  st = session_data(s)$estimator
  expect_gt(st$m, 1)
  expect_identical(st$n, 1L)
})

test_that("context_tokens() is the last reported total plus the multiplier times new content", {
  skip_on_cran()
  s = test_session()
  session_append(s, entry_message(msg_user("q")))
  session_append(s, entry_message(msg_assistant("a", api = "fake", provider = "fake",
                                                model = "fake-1",
                                                usage = usage_new(input = 500, output = 20))))
  expect_equal(context_tokens(s), 520)
  session_append(s, entry_message(msg_user(strrep("x", 400))))
  expect_equal(context_tokens(s), 520 + est_tokens(strrep("x", 400), "prose"))
})

# ---------------------------------------------------- request shaping: IC-67, IC-69, IC-74

test_that("a colon tag is part of a session model id; a suffix is thinking only when known", {
  skip_on_cran()
  s = test_session()
  d = session_data(s)
  spec = gptr_provider("loc", api = "fake",
                       models = list(list(id = "qwen3:8b"), list(id = "m1", reasoning = TRUE)),
                       offline = TRUE)
  id = registry_add(spec, source = "session", rank = 0L, session = d$id)
  withr::defer(registry_remove(id))
  run = test_run(s)
  d$model = "loc/qwen3:8b"
  rec = run_target(run)
  expect_identical(c(rec$id, rec$ref), c("qwen3:8b", "loc/qwen3:8b"))
  d$model = "loc/m1:high"
  rec = run_target(run)
  expect_identical(c(rec$id, rec$thinking), c("m1", "high"))
  d$model = "loc/m1:8b"
  expect_error(run_target(run), class = "gptr_error_unknown_model")
})

test_that("run_target() refuses a decision-only model before any request (IC-74)", {
  skip_on_cran()
  local_fake_provider(list("x"), name = "judge", type = "classifier")
  s = test_session(model = "judge/judge-s1")
  run = test_run(s)
  expect_error(run_target(run), class = "gptr_error_not_available")
  expect_null(run$model)
})

test_that("an unusable router answer falls back to the default chat model (IC-69, IC-74)", {
  skip_on_cran()
  local_fake_provider(list("x"))
  local_fake_provider(list("y"), name = "other")
  local_fake_provider(list("z"), name = "judge", type = "classifier")
  answers = list(list(model = "other/other-1", state = list(k = 1)), "judge/judge-s1",
                 "nowhere/absent", list(model = 42),
                 list(model = "other/other-1", state = new.env()))
  k = new.env()
  k$i = 0L
  local_service("router.call", function(s, reason) {
    k$i = k$i + 1L
    answers[[k$i]]
  })
  testthat::local_mocked_bindings(model_default = function(role = "chat") "fake/fake-1")
  ev = local_events("route")
  s = session_new("router:cheapest", "auto", home = new.env())
  run = test_run(s)
  refs = vapply(1:5, function(i) run_target(run)$ref, "")
  expect_identical(refs, c("other/other-1", rep("fake/fake-1", 3L), "other/other-1"))
  diag = utils::tail(gptr_registry(diagnostics = TRUE), 4L)
  expect_identical(diag$class, c(rep("router_fallback", 3L), "router_state"))
  expect_match(diag$message[[1L]], "System 1 model", fixed = TRUE)
  expect_match(diag$message[[2L]], "nowhere/absent", fixed = TRUE)
  ents = session_data(s)$entries
  types = vapply(ents, function(e) e$custom_type %||% e$type, "")
  expect_identical(types, rep(c("model_change", "gptr.router"), 3L))
  # the fallback switch keeps the router's last state; a state that is not JSON is dropped
  expect_identical(ents[[4L]]$data$state, list(k = 1))
  expect_null(ents[[6L]]$data$state)
  expect_identical(vapply(ev(s), function(e) e$model, ""),
                   c("other/other-1", "fake/fake-1", "other/other-1"))
})

test_that("a router fallback refuses a decision-only default model (IC-74)", {
  skip_on_cran()
  local_fake_provider(list("z"), name = "judge", type = "classifier")
  local_service("router.call", function(s, reason) stop("router crashed"))
  testthat::local_mocked_bindings(model_default = function(role = "chat") "judge/judge-s1")
  s = session_new("router:cheapest", "auto", home = new.env())
  run = test_run(s)
  expect_error(run_target(run), class = "gptr_error_not_available")
  expect_length(session_data(s)$entries, 0L)
  expect_null(run$model)
})

test_that("a router switch is recorded against the branch's last model, also across runs", {
  skip_on_cran()
  local_fake_provider(list("x"))
  local_fake_provider(list("y"), name = "other")
  pick = new.env()
  pick$model = "fake/fake-1"
  local_service("router.call", function(s, reason) {
    list(model = pick$model, state = list(m = pick$model))
  })
  s = session_new("router:cheapest", "auto", home = new.env())
  types = function() vapply(session_data(s)$entries, function(e) e$custom_type %||% e$type, "")
  run_target(test_run(s))
  run_target(test_run(s))
  expect_identical(types(), c("model_change", "gptr.router"))
  pick$model = "other/other-1"
  expect_identical(run_target(test_run(s))$ref, "other/other-1")
  expect_identical(types(), rep(c("model_change", "gptr.router"), 2L))
  expect_identical(session_data(s)$entries[[4L]]$data$state, list(m = "other/other-1"))
  expect_identical(s$model, "router:cheapest")
})

test_that("router and ctx$set_model() thinking levels are clamped to the model's levels", {
  skip_on_cran()
  local_fake_provider(list("x"))
  local_service("router.call", function(s, reason) list(model = "fake/fake-1", thinking = "max"))
  s = session_new("router:cheapest", "auto", home = new.env())
  expect_identical(run_target(test_run(s))$thinking, "high")
  s2 = test_session()
  run = test_run(s2)
  run$pending_model = list(ref = "fake/fake-1", thinking = "xhigh", reason = "plugin")
  expect_identical(run_target(run)$thinking, "high")
})

test_that("a thinking level the model lacks is announced once per model and level (D-250)", {
  skip_on_cran()
  rlang::local_bindings(once = new.env(parent = emptyenv()), .env = the)
  withr::local_options(gptr.quiet = FALSE)
  fake = local_fake_provider(list("a", "b", "c"))
  ask = function(level) peter("x", model = "fake/fake-1", .opts = list(thinking = level))
  expect_message(ask("max"), "fake/fake-1 has no thinking level \"max\"; using \"high\".",
                 fixed = TRUE, class = "gptr_message_thinking_clamped")
  expect_identical(fake_requests(fake)[[1L]]$params$thinking, "high")
  expect_no_message(ask("max"), class = "gptr_message_thinking_clamped")
  expect_no_message(ask("high"), class = "gptr_message_thinking_clamped")
  expect_identical(fake_requests(fake)[[3L]]$params$thinking, "high")
})

test_that("the fallback freeze evaluates function parameters and available() (04 section 9.1)", {
  skip_on_cran()
  local_without_services(c("prompt.freeze", "request.build", "prefix.guard", "context.first",
                           "context.turn"))
  local_without_builtin("r")
  seen = new.env()
  local_tool("read", function(input, ctx) "x", parameters = function(ctx) {
    seen$ctx = ctx
    list(type = "object", properties = list(path = list(type = "string")))
  })
  off = gptr_register(gptr_tool("edit", "Test tool edit", execute = function(input, ctx) "x",
                                available = function(ctx) FALSE))
  withr::defer(off())
  off2 = gptr_register(gptr_tool("write", "Test tool write", execute = function(input, ctx) "x",
                                 parameters = function(ctx) stop("no schema")))
  withr::defer(off2())
  s = test_session()
  fr = freeze_fallback(s)
  expect_identical(fr$tool_names, "read")
  arr = json_decode(fr$tools_json)
  expect_identical(arr[[1L]]$input_schema$properties$path$type, "string")
  expect_s3_class(seen$ctx, "gptr_ctx")
  diag = utils::tail(gptr_registry(diagnostics = TRUE), 1L)
  expect_match(diag$message, "write", fixed = TRUE)
})

test_that("an elided image is elided in every copy at once (IC-67)", {
  skip_on_cran()
  s = test_session()
  img = function(k) block_image(strrep(as.character(k), 40))
  msgs = list(msg_user(list(img(1), block_text("a"))),
              msg_user(list(img(2), img(1), block_text("b"))))
  out = images_elide(s, msgs, list(max_images = 2))
  types = vapply(c(out[[1L]]$content, out[[2L]]$content), function(b) b$type, "")
  expect_identical(types, c("text", "text", "image", "text", "text"))
  d = session_data(s)
  el = d$entries[[length(d$entries)]]
  expect_identical(as.character(unlist(el$data$images)),
                   rep(substr(hash_sha256(strrep("1", 40)), 1L, 8L), 2L))
  expect_identical(images_elide(s, out, list(max_images = 2)), out)
})

test_that("the fallback request and the context projection count elided images as omitted", {
  skip_on_cran()
  local_without_services(c("prompt.freeze", "request.build", "prefix.guard", "context.first",
                           "context.turn"))
  local_fake_provider(list("x"))
  s = test_session()
  run = test_run(s)
  freeze_fallback(s)
  img = function(k) block_image(strrep(as.character(k), 40))
  session_append(s, entry_message(msg_user(list(img(1), img(2), img(3), img(4),
                                                block_text("look")))))
  target = run_target(run)
  target$max_images = 1
  req = run_build(run, target)
  sent = req$context$messages
  expect_identical(vapply(sent[[1L]]$content, function(b) b$type, ""),
                   c("text", "text", "text", "image", "text"))
  texts = unlist(lapply(sent[[1L]]$content, function(b) b$text))
  transcript = sum(vapply(texts, est_tokens, 1, class = "prose"))
  expect_equal(req$components[["transcript"]], transcript)
  static = est_tokens(session_data(s)$frozen$tools_json, "json")
  expect_equal(req$tokens_est, static + transcript + est_image_tokens(768, 512) +
                 req$components[["other"]])
  expect_equal(context_tokens(s), req$tokens_est)
  n = length(session_data(s)$entries)
  expect_identical(run_build(run, target)$context$messages, sent)
  expect_length(session_data(s)$entries, n)
})

test_that("context_tokens() anchors on provider-reported totals only and counts every block", {
  skip_on_cran()
  s = test_session()
  d = session_data(s)
  t0 = strrep("system ", 50)
  d$frozen = list(t0 = t0, t1 = "", tools_json = "[]", tool_names = character(),
                  sections = frozen_sections_df(list()))
  static = est_tokens(t0, "prose") + est_tokens("[]", "json")
  env = block_context("environment", strrep("env ", 100))
  session_append(s, entry_message(msg_user(list(env, block_text("q")))))
  session_append(s, entry_message(msg_assistant("a", api = "fake", provider = "fake",
                                                model = "fake-1", usage = usage_as(NULL))))
  est = static + est_tokens(env$text, "prose") + est_tokens("q", "prose") +
    est_tokens("a", "prose")
  expect_equal(context_tokens(s), est)
  session_append(s, entry_message(msg_assistant("b", api = "fake", provider = "fake",
                                                model = "fake-1",
                                                usage = usage_new(input = 9999, output = 1,
                                                                  estimated = TRUE))))
  expect_equal(context_tokens(s), est + est_tokens("b", "prose"))
  session_append(s, entry_message(msg_assistant("c", api = "fake", provider = "fake",
                                                model = "fake-1",
                                                usage = usage_new(input = 500, output = 20))))
  kept = session_append(s, entry_message(msg_user(list(block_image(strrep("A", 40)),
                                                       block_text("plot")))))
  call = block_tool_call("c1", "r", list(code = "x = 1"))
  session_append(s, entry_message(msg_assistant(list(call), api = "fake", provider = "fake",
                                                model = "fake-1", stop_reason = "tool_use")))
  tail = est_image_tokens(768, 512) + est_tokens("plot", "prose") +
    est_tokens(paste("r", json_encode(list(code = "x = 1"))), "code")
  expect_equal(context_tokens(s), 520 + tail)
  summary = block_context("checkpoint", "short")
  session_append(s, list(type = "compaction", summary = "short", first_kept_entry_id = kept,
                         tokens_before = 600,
                         gptr = list(blocks = list(summary), state = list(), n = 1L)))
  expect_equal(context_tokens(s), static + est_tokens(summary$text, "prose") + tail)
})

test_that("an unknown prompt count leaves the estimator unchanged (IC-74)", {
  skip_on_cran()
  s = test_session()
  run = test_run(s)
  run$model = list(provider = "anthropic")
  run$tokens_est = 1000
  run_estimator_update(run, list(usage = usage_new(input = NA_real_, output = 10)))
  run_estimator_update(run, list(usage = usage_as(NULL)))
  run_estimator_update(run, list(usage = usage_new(input = 1500, cache_read = NA_real_,
                                                   output = 10)))
  expect_null(session_data(s)$estimator)
})

test_that("a CLI turn's usage, summed over the CLI's model calls, leaves the estimator (D-202)", {
  skip_on_cran()
  s = test_session()
  run = test_run(s)
  run$model = list(provider = "claude-cli", type = "cli")
  run$tokens_est = 1000
  run_estimator_update(run, list(route = "plan-cli", usage = usage_new(input = 90000, output = 10)))
  expect_null(session_data(s)$estimator)
})

test_that("plugin state emptied after it was persisted is persisted as an empty object", {
  skip_on_cran()
  s = test_session()
  st = new.env()
  st$count = 1L
  assign("panel", st, envir = session_live(s)$ext)
  plugin_state_persist(s)
  rm("count", envir = st)
  plugin_state_persist(s)
  plugin_state_persist(s)
  ext = Filter(function(e) identical(e$custom_type, "gptr.ext"), session_data(s)$entries)
  expect_length(ext, 2L)
  expect_match(entry_json_line(ext[[2L]]), "\"state\":{}", fixed = TRUE)
  expect_identical(s$ext$panel, json_obj())
})

test_that("a returns schema that cannot be applied is a notice, not an error", {
  skip_on_cran()
  s = test_session()
  run = test_run(s, list(returns = "not a schema"))
  d = session_data(s)
  d$last_text = "{\"n\": 1}"
  withr::local_options(gptr.quiet = FALSE)
  expect_message(run_returns(run), class = "gptr_message_notice")
  expect_null(s$value)
})

# ---------------------------------------------------------------- the run engine

test_that("session_run() returns the identical session; each run is one prompt turn", {
  skip_on_cran()
  local_permissive()
  local_fake_provider(list("one", "two"))
  s = test_session()
  expect_identical(session_run(s, msg_user("a")), s)
  expect_identical(s |> session_run(msg_user("b")), s)
  expect_identical(s$turns, 2L)
  expect_identical(s$text, "two")
  expect_identical(s$status, "idle")
})

test_that("run_start() is non-blocking; run_wait() settles; the run carries its contract fields", {
  skip_on_cran()
  local_permissive()
  local_fake_provider(list("done"))
  s = test_session()
  run = run_start(s, msg_user("go"))
  expect_identical(s$status, "running")
  expect_identical(session_live(s)$run, run)
  expect_true(run_wait(list(run), timeout = 30))
  expect_identical(run$status, "idle")
  expect_identical(run$turn, 1L)
  expect_identical(s$status, "idle")
  expect_null(session_live(s)$run)
  expect_identical(gptr_last(), s)
})

# P32 (D-361): a fake clock that advances only by the reactor's sleeps, so wakes are counts
test_that("a run's step that advanced the loop is due now; a waiting run ticks at 5 ms", {
  skip_on_cran()
  local_permissive()
  clock = new.env()
  clock$now = 0
  clock$sleeps = 0L
  local_mocked_bindings(reactor_now = function() clock$now)
  local_mocked_bindings(Sys.sleep = function(time) {
    if (time > 0) clock$sleeps = clock$sleeps + 1L
    clock$now = clock$now + time
    invisible(NULL)
  }, .package = "base")
  wakes = function(delay) {
    clock$sleeps = 0L
    local_fake_provider(list(fake_tool("r", code = "1"), fake_text("done", delay = delay)))
    n = local_calls("run_drive")
    s = test_session()
    session_run(s, msg_user("go"))
    expect_identical(s$status, "idle")
    c(drives = n()[["run_drive"]], sleeps = clock$sleeps)
  }
  quick = wakes(0)
  # sleeps only before the first step and after each of the two model responses
  expect_identical(quick, c(drives = 6L, sleeps = 3L))
  # a 0.5 s wait for the model still wakes the run every 5 ms
  expect_identical(wakes(0.5) - quick, c(drives = 100L, sleeps = 100L))
})

test_that("agent events are paired and ordered", {
  skip_on_cran()
  local_permissive()
  local_fake_provider(list("done"))
  ev = local_events(c("agent_start", "turn_start", "message_start", "message_end", "turn_end",
                      "agent_end"))
  s = test_session()
  run_text(s, "go")
  types = vapply(ev(s), function(e) e$type, "")
  expect_identical(types, c("agent_start", "turn_start", "message_start", "message_end",
                            "message_start", "message_end", "turn_end", "agent_end"))
  end = ev(s)[[length(ev(s))]]
  expect_identical(end$status, "idle")
  expect_identical(end$turns, 1L)
  expect_identical(nrow(end$usage), 1L)
})

test_that("turn_end carries the tool-result messages, never the tools' R values (R1)", {
  skip_on_cran()
  local_permissive()
  local_tool("val", function(input, ctx) gptr_tool_result("made", value = as.numeric(1:10)))
  ev = local_events("turn_end")
  local_fake_provider(list(fake_tool("val"), "done"))
  s = test_session()
  run_text(s, "go")
  res = ev(s)[[1L]]$results[[1L]]
  expect_identical(res$role, "tool_result")
  expect_identical(msg_text(res), "made")
  expect_null(res[["value"]])
})

test_that("the first run freezes the prompt: gptr.frozen is the first entry (fallback before P07)",
          {
  skip_on_cran()
  local_without_services(c("prompt.freeze", "request.build", "prefix.guard", "context.first",
                           "context.turn"))
  local_permissive()
  local_fake_provider(list("done"))
  s = test_session()
  run_text(s, "go")
  first = session_data(s)$entries[[1L]]
  expect_identical(first$custom_type, "gptr.frozen")
})

test_that("a busy session refuses a second run", {
  skip_on_cran()
  local_permissive()
  local_fake_provider(list(list(hang = TRUE)))
  s = test_session()
  run = run_start(s, msg_user("go"))
  expect_error(run_start(s, msg_user("again")), class = "gptr_error_busy")
  run_abort(run)
  expect_identical(s$status, "aborted")
})

test_that("an empty input, an empty queue and a finished answer is refused", {
  skip_on_cran()
  local_permissive()
  local_fake_provider(list("done"))
  s = test_session()
  run_text(s, "go")
  expect_error(run_start(s, NULL), class = "gptr_error_invalid_argument")
})

test_that("queued items start an idle session's run (input = NULL)", {
  skip_on_cran()
  local_permissive()
  local_fake_provider(list("done"))
  s = test_session()
  session_enqueue(s, "please start", as = "follow_up", source = "api_user")
  session_run(s, NULL)
  expect_identical(roles(s), c("user", "operator", "assistant"))
  expect_identical(s$messages[[1L]]$source, "follow_up")
  expect_identical(s$turns, 1L)
})

test_that("a steer older than every follow-up still opens a run without input (steering review)", {
  skip_on_cran()
  local_permissive()
  fake = local_fake_provider(list("first", "second"))
  s = test_session()
  session_enqueue(s, "old steer", as = "steer")
  session_enqueue(s, "new follow-up", as = "follow_up")
  # a leftover steer was queued before the follow-up, as by an earlier run
  d = session_data(s)
  q = d$queue
  q$steer[[1L]]$t = q$follow_up[[1L]]$t - 1
  d$queue = q
  session_run(s, NULL)
  users = Filter(function(m) identical(m$role, "user"), s$messages)
  expect_identical(vapply(users, msg_text, ""), c("old steer", "new follow-up"))
  expect_identical(vapply(users, function(m) m$source, ""), c("steer", "follow_up"))
  expect_identical(vapply(Filter(function(m) identical(m$role, "user"),
                                 fake_requests(fake)[[1L]]$messages), msg_text, ""), "old steer")
})

test_that("run_start(s, NULL) continues from the leaf after an abort", {
  skip_on_cran()
  local_permissive()
  fake = local_fake_provider(list(list(hang = TRUE), "resumed answer"))
  s = test_session()
  run = run_start(s, msg_user("go"))
  # a request aborted before the provider reads it takes no reply; the next would get the hang
  reactor_pump(until = function() identical(run$status, "streaming"), timeout = 30)
  run_abort(run, "waiting")
  session_run(s, NULL)
  expect_identical(s$text, "resumed answer")
  expect_identical(s$turns, 1L)
  expect_identical(req_roles(fake_requests(fake)[[2L]]), c("user", "operator"))
})

test_that("run_current() and run_eval_env() inside a tool; the home is reset at settlement", {
  skip_on_cran()
  local_permissive()
  box = new.env()
  local_tool("peek", function(input, ctx) {
    box$run = run_current()
    box$env = run_eval_env(box$run)
    "seen"
  })
  local_fake_provider(list(fake_tool("peek"), "done"))
  home = new.env()
  s = test_session(home = home)
  run_text(s, "go")
  expect_s3_class(box$run, "gptr_run")
  expect_identical(box$env, home)
  expect_null(box$run$home)
  expect_null(run_current())
})

test_that("plan mode evaluates in a scratch overlay that is discarded (IC-15)", {
  skip_on_cran()
  local_permissive()
  box = new.env()
  local_tool("peek", function(input, ctx) {
    box$env = run_eval_env(run_current())
    assign("scratch_obj", 1, envir = box$env)
    "ok"
  })
  local_fake_provider(list(fake_tool("peek"), "plan ready"))
  home = new.env()
  s = test_session(mode = "plan", home = home)
  run_text(s, "plan it")
  expect_identical(parent.env(box$env), home)
  expect_false(exists("scratch_obj", envir = home, inherits = FALSE))
})

test_that("a function-frame home is used for the run but never kept (R2)", {
  skip_on_cran()
  local_permissive()
  box = new.env()
  local_tool("peek", function(input, ctx) {
    box$env = run_eval_env(run_current())
    "ok"
  })
  local_fake_provider(list(fake_tool("peek"), "done"))
  f = function() {
    s = session_new("fake/fake-1", "auto", home = environment())
    call = new.env()
    call$envir = environment()
    session_run(s, msg_user("go"), list(call = call))
    list(s = s, frame = environment())
  }
  x = f()
  expect_identical(box$env, x$frame)
  expect_null(x$s$envir)
  expect_match(session_data(x$s)$home_label, "^frame of f")
})

test_that("run_abort() records the partial answer, moves the queue to dropped and settles aborted",
          {
  skip_on_cran()
  local_permissive()
  local_fake_provider(list(list(hang = TRUE)))
  ev = local_events("agent_end")
  s = test_session()
  run = run_start(s, msg_user("go"))
  run_wait(list(run), timeout = 0.3)
  session_enqueue(s, "later", as = "steer", source = "pipe")
  run_abort(run, "user")
  expect_identical(s$status, "aborted")
  last = s$messages[[length(s$messages)]]
  expect_identical(last$role, "assistant")
  expect_identical(last$stop_reason, "aborted")
  expect_length(session_data(s)$dropped, 1L)
  expect_length(session_data(s)$queue$steer, 0L)
  expect_identical(ev(s)[[1L]]$status, "aborted")
})

test_that("an abort while a tool waits in the FIFO cancels the job; the session can be collected", {
  skip_on_cran()
  local_permissive()
  local_tool("queued", function(input, ctx) "never runs")
  local_fake_provider(list(fake_tool("queued"), "never"))
  s = test_session()
  id = session_data(s)$id
  run = run_start(s, msg_user("go"))
  # pump without running any FIFO tool (allow_runs = character()) until the batch is queued
  reactor_pump(until = function() identical(run$status, "tools"), allow_runs = character(),
               timeout = 30)
  run_abort(run)
  other = test_session()
  rm(s, run)
  invisible(gc())
  expect_null(session_by_id(id))
})

test_that("an interrupt aborts the run and is re-signalled; no connection is left open", {
  skip_on_cran()
  local_permissive()
  local_store()
  n0 = nrow(showConnections())
  local_tool("spin", function(input, ctx) {
    signalCondition(structure(class = c("interrupt", "condition"), list(message = "", call = NULL)))
    "no"
  })
  local_fake_provider(list(fake_tool("spin"), "never"))
  s = test_session()
  res = tryCatch({
    run_text(s, "go")
    "returned"
  }, interrupt = function(cnd) "interrupted")
  expect_identical(res, "interrupted")
  expect_identical(s$status, "aborted")
  expect_identical(nrow(showConnections()), n0)
})

test_that("no connection is left open after a run returns or errors (IC-59)", {
  skip_on_cran()
  local_permissive()
  local_store()
  n0 = nrow(showConnections())
  local_fake_provider(list("ok", fake_error("400 bad request", status = 400L)))
  s = test_session()
  run_text(s, "a")
  run_text(s, "b")
  expect_identical(s$status, "error")
  expect_identical(nrow(showConnections()), n0)
})

test_that("a nested run tightens the mode, inherits the snapshot and links to the outer run", {
  skip_on_cran()
  local_permissive()
  box = new.env()
  local_tool("sub", function(input, ctx) {
    child = session_new("fake/fake-1", "auto", home = new.env(), kind = "child",
                        parent = ctx$session)
    box$outer = run_current()
    box$child_run = run_start(child, msg_user("child task"))
    box$child = child
    run_wait(list(box$child_run))
    "child done"
  })
  local_fake_provider(list(fake_tool("sub"), "child answer", "outer done"))
  s = test_session(mode = "manual")
  run_text(s, "go")
  expect_identical(box$child_run$mode, "manual")
  expect_identical(box$child_run$opts$safety, box$outer$opts$safety)
  expect_identical(box$child_run$parent_run, box$outer$id)
  expect_identical(box$child_run$depth, 1L)
  expect_true(session_data(box$child)$id %in% box$outer$children)
  expect_identical(session_data(box$child)$depth, 1L)
  expect_identical(run_mode_tighter("auto", "plan"), "plan")
  expect_identical(box$child$text, "child answer")
  expect_identical(nrow(s$usage), 3L)
})

test_that("gptr.max_nested_calls caps peter() calls of one evaluation; a group counts once", {
  skip_on_cran()
  local_permissive()
  local_gptr_options(max_nested_calls = 2L)
  box = new.env()
  local_tool("many", function(input, ctx) {
    # three children of one team share `nested_group` and count once (1 of 2) ...
    box$team = tryCatch({
      for (i in 1:3) {
        child = session_new("fake/fake-1", "auto", home = new.env(), kind = "child",
                            parent = ctx$session)
        run_wait(list(run_start(child, msg_user("x"), list(nested_group = "team1"))))
      }
      "ok"
    }, error = function(e) e)
    # ... so one more call fits (2 of 2) and the next is refused (3 > 2)
    box$err = tryCatch({
      for (i in 1:2) {
        child = session_new("fake/fake-1", "auto", home = new.env(), kind = "child",
                            parent = ctx$session)
        run_wait(list(run_start(child, msg_user("x"))))
      }
      NULL
    }, error = function(e) e)
    "ok"
  })
  local_fake_provider(list(fake_tool("many"), "c"))
  s = test_session()
  run_text(s, "go")
  expect_identical(box$team, "ok")
  expect_s3_class(box$err, "gptr_error_budget")
  expect_identical(box$err$kind, "nested_calls")
})

test_that("tools plus returns = <schema> give a typed $value and keep the tool calls (INFRA-25)", {
  skip_on_cran()
  local_permissive()
  local_tool("count", function(input, ctx) "32")
  local_fake_provider(list(fake_tool("count"), list(json = list(n = 32L))))
  s = test_session()
  run_text(s, "count", list(returns = list(type = "object", required = I("n"),
                                           properties = list(n = list(type = "integer")))))
  expect_identical(s$value$n, 32L)
  expect_identical(roles(s), c("user", "operator", "assistant", "tool_result", "assistant"))
})

test_that("a router session calls router.call before each request (IC-69)", {
  skip_on_cran()
  # P07's compactor would ask the router for its compaction model first (reason "compaction")
  local_without_services(c("compact.should", "compact.run"))
  local_permissive()
  local_fake_provider(list("routed"))
  calls = new.env()
  calls$reasons = character()
  local_service("router.call", function(s, reason) {
    calls$reasons = c(calls$reasons, reason)
    list(model = "fake/fake-1", thinking = NULL, state = list(k = 1))
  })
  s = session_new("router:cheapest", "auto", home = new.env())
  run_text(s, "go")
  expect_identical(calls$reasons, "turn")
  types = vapply(session_data(s)$entries, function(e) e$custom_type %||% e$type, "")
  expect_true(all(c("model_change", "gptr.router") %in% types))
  expect_identical(s$text, "routed")
  expect_identical(s$model, "router:cheapest")
})

test_that("a prefix break stops the run only under gptr.check_prefix = \"error\"", {
  skip_on_cran()
  local_permissive()
  local_service("prefix.guard", function(s, target, view) {
    gptr_abort("Prompt-cache prefix broken at t1", "internal", detail = "test break")
  })
  fake = local_fake_provider(list("ok"))
  local_gptr_options(check_prefix = "error")
  s = test_session()
  run_text(s, "hello")
  expect_identical(s$status, "error")
  expect_s3_class(session_data(s)$condition, "gptr_error_internal")
  expect_length(fake_requests(fake), 0L)
  local_gptr_options(check_prefix = "event")
  s2 = test_session()
  run_text(s2, "hello")
  expect_identical(s2$status, "idle")
  expect_identical(s2$text, "ok")
})

test_that("two concurrent sessions keep separate usage and tool context (INFRA-15)", {
  skip_on_cran()
  local_permissive()
  seen = new.env()
  local_tool("who", function(input, ctx) {
    seen[[session_data(ctx$session)$id]] = run_current()$session
    "me"
  })
  local_fake_provider(list(fake_tool("who"), "a2"), name = "fa")
  local_fake_provider(list(fake_tool("who"), "b2"), name = "fb")
  s1 = test_session(model = "fa/fa-1")
  s2 = test_session(model = "fb/fb-1")
  r1 = run_start(s1, msg_user("x"))
  r2 = run_start(s2, msg_user("y"))
  run_wait(list(r1, r2))
  id1 = session_data(s1)$id
  id2 = session_data(s2)$id
  expect_identical(nrow(s1$usage), 2L)
  expect_identical(unique(s1$usage$session), id1)
  expect_identical(unique(s2$usage$session), id2)
  expect_identical(seen[[id1]], id1)
  expect_identical(seen[[id2]], id2)
})

test_that("a tool piping into its own running session enqueues a steer delivered after its result",
          {
  skip_on_cran()
  local_permissive()
  local_tool("self", function(input, ctx) {
    session_enqueue(ctx$session, "use TPM", as = "steer", source = "pipe")
    "sent"
  })
  fake = local_fake_provider(list(fake_tool("self"), "ack", "done"))
  s = test_session()
  run_text(s, "go")
  req = fake_requests(fake)[[2L]]
  expect_identical(req_roles(req), c("user", "operator", "assistant", "tool_result", "operator"))
  expect_identical(msg_text(req$messages[[5L]]),
                   "The user sent this message while you were working: use TPM")
})

test_that("every steer queued during a tool call reaches the next request, in order (D-242)", {
  skip_on_cran()
  local_permissive()
  local_tool("self", function(input, ctx) {
    session_enqueue(ctx$session, "use TPM", as = "steer", source = "pipe")
    session_enqueue(ctx$session, "and log2", as = "steer", source = "repl")
    "sent"
  })
  fake = local_fake_provider(list(fake_tool("self"), "ack", "done"))
  s = test_session()
  run_text(s, "go")
  reqs = fake_requests(fake)
  expect_length(reqs, 2L)
  expect_identical(req_roles(reqs[[2L]]),
                   c("user", "operator", "assistant", "tool_result", "operator", "operator"))
  expect_identical(vapply(reqs[[2L]]$messages[5:6], msg_text, ""),
                   paste("The user sent this message while you were working:",
                         c("use TPM", "and log2")))
})

test_that("queue_update names each item the run takes, after it left the queue (D-242)", {
  skip_on_cran()
  local_permissive()
  local_tool("self", function(input, ctx) {
    session_enqueue(ctx$session, "use TPM", as = "steer", source = "pipe")
    session_enqueue(ctx$session, "and log2", as = "steer", source = "repl")
    "sent"
  })
  local_fake_provider(list(fake_tool("self"), "ack"))
  ev = local_events("queue_update")
  s = test_session()
  session_enqueue(s, "go", as = "follow_up")
  session_run(s, NULL)
  took = Filter(function(e) identical(e$op, "take"), ev(s))
  expect_identical(lapply(took, `[`, c("op", "which", "text", "source", "steer", "follow_up")),
                   list(list(op = "take", which = "follow_up", text = "go", source = "api_user",
                             steer = 0L, follow_up = 0L),
                        list(op = "take", which = "steer", text = "use TPM", source = "pipe",
                             steer = 0L, follow_up = 0L),
                        list(op = "take", which = "steer", text = "and log2", source = "repl",
                             steer = 0L, follow_up = 0L)))
})

test_that("a steer sent during a final answer adds one request to the same run (D-242)", {
  skip_on_cran()
  local_permissive()
  once = new.env()
  local_hook("message_end", function(event, ctx) {
    if (identical(event$role, "assistant") && is.null(once$sent)) {
      once$sent = TRUE
      session_enqueue(ctx$session, "also plot it", as = "steer", source = "repl")
    }
    NULL
  })
  fake = local_fake_provider(list("the answer", "plotted"))
  s = test_session()
  run_text(s, "go")
  reqs = fake_requests(fake)
  expect_length(reqs, 2L)
  expect_identical(req_roles(reqs[[2L]]), c("user", "operator", "assistant", "operator"))
  expect_identical(s$text, "plotted")
  expect_identical(s$turns, 1L)
})

test_that("a steer sent during the first of two calls waits for both results; no call is skipped",
          {
  skip_on_cran()
  local_permissive()
  ran = new.env()
  local_tool("first", function(input, ctx) {
    session_enqueue(ctx$session, "use TPM", as = "steer", source = "repl")
    "one"
  })
  local_tool("second", function(input, ctx) {
    ran$second = TRUE
    "two"
  })
  fake = local_fake_provider(list(fake_tools(list("first"), list("second")), "ack"))
  run_text(test_session(), "go")
  expect_true(isTRUE(ran$second))
  req = fake_requests(fake)[[2L]]
  expect_identical(req_roles(req),
                   c("user", "operator", "assistant", "tool_result", "tool_result", "operator"))
  expect_identical(vapply(req$messages[4:5], msg_text, ""), c("one", "two"))
})

test_that("a mode change during a run reaches the model as an operator message after the results", {
  skip_on_cran()
  local_permissive()
  box = new.env()
  local_tool("switch", function(input, ctx) {
    session_set_mode(ctx$session, "plan", source = "pause_menu")
    "switched"
  })
  fake = local_fake_provider(list(fake_tool("switch"), "ok"))
  s = test_session(mode = "auto")
  run_text(s, "go")
  req = fake_requests(fake)[[2L]]
  expect_identical(req_roles(req), c("user", "operator", "assistant", "tool_result", "operator"))
  expect_match(msg_text(req$messages[[5L]]), "<mode name=\"plan\">", fixed = TRUE)
})

test_that("a run sent to the background ends the foreground wait (P21)", {
  skip_on_cran()
  local_permissive()
  local_fake_provider(list(list(hang = TRUE)))
  s = test_session()
  local_hook("message_start", function(event, ctx) {
    run = session_live(ctx$session)$run
    if (!is.null(run)) run$opts$background = TRUE
    NULL
  })
  session_run(s, msg_user("go"))
  expect_identical(s$status, "running")
  run_abort(session_live(s)$run)
})

test_that("a UI answering abort to a permission request aborts the run", {
  skip_on_cran()
  local_gptr_options(interactive = TRUE)
  local_service("ui.get", function(session = NULL) {
    list(has_ui = function() TRUE, permission = function(request) list(decision = "abort"))
  })
  local_tool("w", function(input, ctx) "written")
  fake = local_fake_provider(list(fake_tools(list(name = "w", input = json_obj()),
                                             list(name = "w", input = json_obj())), "never"))
  s = test_session(mode = "manual")
  run_text(s, "go")
  expect_identical(s$status, "aborted")
  expect_length(tool_results(s), 1L)
  expect_length(fake_requests(fake), 1L)
})

# ---------------------------------------------------------------- report 02 section 5.3: the driver

local_fast_retry = function(.env = parent.frame()) {
  testthat::local_mocked_bindings(agent_retry_delay = function(attempt) c(0.04, 0.08)[attempt],
                                  .env = .env)
}
flaky = function() {
  list(fake_error("529 overloaded", 529L), fake_error("503 service unavailable", 503L), "finally")
}

test_that(oracle_title(recovery_recs, "R19"), {
  skip_on_cran()
  local_permissive()
  local_fast_retry()
  fake = local_fake_provider(flaky())
  s = test_session()
  run_text(s, "hello")
  expect_length(fake_requests(fake), 3L)
  expect_identical(s$text, "finally")
  expect_identical(s$status, "idle")
})

test_that(oracle_title(recovery_recs, "R20"), {
  skip_on_cran()
  local_permissive()
  local_fast_retry()
  fake = local_fake_provider(flaky())
  run_text(test_session(), "hello")
  expect_identical(req_roles(fake_requests(fake)[[3L]]), c("user", "operator"))
})

test_that(oracle_title(recovery_recs, "R21"), {
  skip_on_cran()
  local_permissive()
  local_fast_retry()
  local_fake_provider(flaky())
  s = test_session()
  run_text(s, "hello")
  expect_identical(sum(vapply(s$messages, function(m) identical(m$stop_reason, "error"), NA)), 2L)
})

test_that(oracle_title(recovery_recs, "R22"), {
  skip_on_cran()
  local_permissive()
  local_fast_retry()
  ev = local_events(c("retry_start", "retry_end"))
  local_fake_provider(flaky())
  s = test_session()
  t0 = Sys.time()
  run_text(s, "hello")
  el = as.numeric(difftime(Sys.time(), t0, units = "secs"))
  starts = Filter(function(e) identical(e$type, "retry_start"), ev(s))
  expect_identical(vapply(starts, function(e) e$delay, 1), c(0.04, 0.08))
  expect_gte(el, 0.1)
  expect_true(ev(s)[[length(ev(s))]]$ok)
})

test_that(oracle_title(recovery_recs, "R23"), {
  skip_on_cran()
  local_permissive()
  ev = local_events("retry_start")
  fake = local_fake_provider(list(fake_error("insufficient_quota", status = 400L)))
  s = test_session()
  run_text(s, "hello")
  expect_length(fake_requests(fake), 1L)
  expect_length(ev(s), 0L)
  expect_identical(s$status, "error")
})

test_that(oracle_title(recovery_recs, "R24"), {
  skip_on_cran()
  local_permissive()
  local_fast_retry()
  ev = local_events("retry_end")
  fake = local_fake_provider(list(fake_error("overloaded", 529L)))
  s = test_session()
  run_text(s, "hello")
  expect_length(fake_requests(fake), 3L)
  expect_false(ev(s)[[1L]]$ok)
  expect_identical(s$status, "error")
  expect_s3_class(session_data(s)$condition, "gptr_error_provider")
})

test_that(oracle_title(recovery_recs, "R25"), {
  skip_on_cran()
  local_permissive()
  n = new.env()
  n$calls = 0L
  local_service("compact.run", function(s, reason, focus = NULL) {
    n$calls = n$calls + 1L
    n$reason = reason
    invisible(s)
  })
  fake = local_fake_provider(list(list(overflow = TRUE), "fits now"))
  s = test_session()
  run_text(s, "hello")
  expect_identical(n$calls, 1L)
  expect_identical(n$reason, "overflow")
  expect_length(fake_requests(fake), 2L)
  expect_identical(s$status, "idle")
})

test_that(oracle_title(recovery_recs, "R26"), {
  skip_on_cran()
  local_permissive()
  n = new.env()
  n$calls = 0L
  local_service("compact.run", function(s, reason, focus = NULL) {
    n$calls = n$calls + 1L
    invisible(s)
  })
  fake = local_fake_provider(list(list(overflow = TRUE)))
  s = test_session()
  run_text(s, "hello")
  expect_identical(n$calls, 1L)
  expect_length(fake_requests(fake), 2L)
  expect_identical(s$status, "error")
  cnd = session_data(s)$condition
  expect_s3_class(cnd, "gptr_error_context_overflow")
  expect_s3_class(cnd, "gptr_error_provider")
  expect_match(conditionMessage(cnd), "still too large after one compaction", fixed = TRUE)
})

test_that("each request of a run may recover from one overflow (D-463)", {
  skip_on_cran()
  local_permissive()
  n = new.env()
  n$calls = 0L
  local_service("compact.run", function(s, reason, focus = NULL) {
    n$calls = n$calls + 1L
    invisible(s)
  })
  local_tool("look", function(input, ctx) "seen")
  fake = local_fake_provider(list(list(overflow = TRUE), fake_tool("look"),
                                  list(overflow = TRUE), "done"))
  s = test_session()
  run_text(s, "hello")
  expect_identical(n$calls, 2L)
  expect_length(fake_requests(fake), 4L)
  expect_identical(s$status, "idle")
  expect_identical(s$text, "done")
})

test_that("without a compactor the first overflow is terminal", {
  skip_on_cran()
  local_without_services(c("compact.should", "compact.run"))
  local_permissive()
  fake = local_fake_provider(list(list(overflow = TRUE)))
  s = test_session()
  run_text(s, "hello")
  expect_length(fake_requests(fake), 1L)
  expect_s3_class(session_data(s)$condition, "gptr_error_context_overflow")
})

test_that("every report 02 recovery check has a test", {
  expect_oracles_covered(recovery_recs, "test-agent-run.R")
})

# ---------------------------------------------------------------- the engine under IC-74 and IC-57

test_that("a reported usage keeps its unknown counts; only an unreported one is estimated", {
  skip_on_cran()
  expect_false(run_usage_reported(NULL))
  expect_false(run_usage_reported(usage_as(NULL)))
  expect_false(run_usage_reported(usage_new()))
  expect_false(run_usage_reported(list(input = -1, output = 2)))
  expect_false(run_usage_reported("12 tokens"))
  expect_true(run_usage_reported(usage_new(input = 3, output = NA)))
  expect_true(run_usage_reported(list(cache_read = 40)))
  local_permissive()
  partly = usage_new(input = 120, output = NA)
  local_fake_provider(list(list(text = "partly reported", usage = partly),
                           list(text = "nothing reported", usage = usage_as(NULL)),
                           fake_error("400 invalid request", status = 400L)))
  s = test_session()
  run_text(s, "one")
  run_text(s, "two")
  run_text(s, "three")
  u = session_data(s)$usage
  expect_identical(nrow(u), 3L)
  expect_identical(u$input[[1L]], 120)
  expect_true(is.na(u$output[[1L]]))
  expect_false(u$estimated[[1L]])
  msgs = Filter(function(m) identical(m$role, "assistant"), s$messages)
  expect_identical(msgs[[1L]]$usage$input, 120)
  expect_true(is.na(msgs[[1L]]$usage$output))
  expect_identical(u$estimated[2:3], c(TRUE, FALSE))
  expect_true(u$input[[2L]] > 0)
  expect_identical(c(u$input[[3L]], u$output[[3L]]), c(0, 0))
  expect_true(isTRUE(msgs[[2L]]$usage$estimated))
  expect_false(isTRUE(msgs[[3L]]$usage$estimated))
  expect_identical(s$status, "error")
})

test_that("a request rejected or never received costs nothing; a broken one is estimated", {
  skip_on_cran()
  local_permissive()
  local_fast_retry()
  spec = gptr_fake_provider(c(list(fake_error("unauthorized", 401L)),
                              rep(list(fake_error("overloaded", 529L)), 3L),
                              rep(list(fake_error("died", 500L, after = 2L)), 3L)))
  spec$models[[1L]]$prices[c("input", "output")] = list(4, 20)
  off = gptr_register(spec)
  withr::defer(off())
  s = test_session()
  run_text(s, "one")
  expect_s3_class(session_data(s)$condition, "gptr_error_auth")
  expect_identical(c(s$usage$input, s$usage$output, s$cost), c(0, 0, 0))
  expect_false(s$usage$estimated)
  s = test_session()
  run_text(s, "two", list(budget = list(cost = 0.001)))
  expect_s3_class(session_data(s)$condition, "gptr_error_overloaded")
  expect_identical(nrow(s$usage), 3L)
  expect_identical(c(sum(s$usage$input), s$cost), c(0, 0))
  s = test_session()
  run_text(s, "three")
  expect_true(all(s$usage$estimated) && all(s$usage$input > 0))
  expect_gt(s$cost, 0)
  # a refused connection on the real HTTP transport (nothing listens on port 9)
  withr::local_envvar(no_proxy = "127.0.0.1", NO_PROXY = "127.0.0.1")
  local_gptr_options(max_attempts = 1L)
  spec = mock_provider("stream", "http://127.0.0.1:9")
  spec$models[[1L]]$prices[c("input", "output")] = list(4, 20)
  off_mock = gptr_register(spec)
  withr::defer(off_mock())
  s = test_session(model = "mock/mock-1")
  run_text(s, "four", list(budget = list(cost = 0.001)))
  expect_s3_class(session_data(s)$condition, "gptr_error_network")
  expect_identical(nrow(s$usage), 3L)
  expect_identical(c(sum(s$usage$input), s$cost), c(0, 0))
})

test_that("an overflow condition carries the provider's prompt count, never gptr's estimate", {
  skip_on_cran()
  expect_identical(run_overflow_tokens(list(usage = usage_new(input = 5000, output = 0))), 5000)
  expect_identical(run_overflow_tokens(list(usage = usage_new(input = 5000, estimated = TRUE))),
                   NA_real_)
  expect_identical(run_overflow_tokens(list(usage = usage_as(NULL))), NA_real_)
  expect_identical(run_overflow_tokens(list(usage = usage_new(input = 0, output = 0))), NA_real_)
  expect_identical(run_overflow_tokens(list()), NA_real_)
  local_without_services(c("compact.should", "compact.run"))
  local_permissive()
  local_fake_provider(list(list(overflow = TRUE)))
  s = test_session()
  run_text(s, "hello")
  cnd = session_data(s)$condition
  expect_s3_class(cnd, "gptr_error_context_overflow")
  expect_identical(cnd$tokens, NA_real_)
  assistant = Filter(function(m) identical(m$role, "assistant"), s$messages)[[1L]]
  expect_identical(assistant$usage$input, 0)
})

test_that("a decision-only model or a refused request preflight ends the run before any request", {
  skip_on_cran()
  local_permissive()
  judge = local_fake_provider(list(0.9), name = "judge", type = "classifier")
  s = test_session(model = "judge/judge-s1")
  run_text(s, "go")
  expect_identical(s$status, "error")
  expect_s3_class(session_data(s)$condition, "gptr_error_not_available")
  expect_null(session_live(s)$run)
  expect_length(fake_requests(judge), 0L)
  fake = local_fake_provider(list("never sent"))
  seen = new.env()
  testthat::local_mocked_bindings(provider_preflight = function(model, provider, safety = NULL) {
    seen$safety = safety
    gptr_abort("test refusal: local execution cannot be established", "untrusted",
               what = "model", path = model$ref, origin = "http://192.0.2.1:11434")
  })
  s2 = test_session()
  run_text(s2, "go")
  expect_identical(s2$status, "error")
  cnd = session_data(s2)$condition
  expect_s3_class(cnd, "gptr_error_untrusted")
  expect_identical(s2$reason, conditionMessage(cnd))
  expect_length(fake_requests(fake), 0L)
  # the preflight reads the run's frozen safety snapshot: without a human relaxation, local-only
  expect_true(isTRUE(seen$safety$ollama_local_only))
  expect_null(session_live(s2)$run)
  expect_identical(nrow(s2$usage), 0L)
})

test_that("a pump nested in a hook runs only its own run's tools, never another run's (IC-57)", {
  skip_on_cran()
  local_permissive()
  box = new.env()
  local_tool("probe", function(input, ctx) {
    box$depth = reactor_depth()
    "probed"
  })
  local_fake_provider(list(fake_tool("probe"), "a done"), name = "fa")
  local_fake_provider(list("b done"), name = "fb")
  local_fake_provider(list("c done"), name = "fc")
  a = test_session(model = "fa/fa-1")
  b = test_session(model = "fb/fb-1")
  c_s = test_session(model = "fc/fc-1")
  bid = session_data(b)$id
  local_hook("turn_end", function(event, ctx) {
    if (identical(event$session, bid) && is.null(box$nested)) {
      box$nested = TRUE
      session_run(c_s, msg_user("nested"))
    }
    NULL
  })
  ra = run_start(a, msg_user("x"))
  rb = run_start(b, msg_user("y"))
  run_wait(list(ra, rb))
  expect_true(isTRUE(box$nested))
  expect_identical(c_s$text, "c done")
  expect_identical(box$depth, 1L)
  expect_identical(a$text, "a done")
  expect_identical(b$text, "b done")
})

test_that("a streaming redactor that failed closed drops its held text; the reply is recorded", {
  skip_on_cran()
  local_permissive()
  limit = function(...) {
    gptr_abort("Streaming redaction exceeded its holding limit.", "redaction_limit", limit = 1L)
  }
  testthat::local_mocked_bindings(redact_stream = function(profile = "stream") {
    list(push = limit, flush = limit)
  })
  updates = local_events("message_update")
  local_fake_provider(list("a reply the redactor cannot hold"))
  s = test_session()
  run_text(s, "go")
  expect_identical(s$status, "idle")
  expect_identical(s$text, "a reply the redactor cannot hold")
  expect_length(updates(s), 0L)
})

# ---------------------------------------------------------------- settlement when the store fails

test_that("a store failure while a run settles ends it with status error; the session is free", {
  skip_on_cran()
  local_permissive()
  box = new.env()
  box$fail = TRUE
  persist = plugin_state_persist
  testthat::local_mocked_bindings(plugin_state_persist = function(s) {
    if (isTRUE(box$fail)) {
      box$fail = FALSE
      gptr_abort("the session store failed: disk full", "internal", detail = "disk full")
    }
    persist(s)
  })
  ev = local_events("agent_end")
  local_fake_provider(list("first", "second"))
  s = test_session()
  run = run_start(s, msg_user("go"))
  expect_true(run_wait(list(run), timeout = 30))
  expect_identical(s$status, "error")
  cnd = session_data(s)$condition
  expect_s3_class(cnd, "gptr_error_internal")
  expect_identical(s$reason, conditionMessage(cnd))
  expect_match(s$reason, "the session store failed", fixed = TRUE)
  expect_identical(run$signal$condition, cnd)
  expect_null(session_live(s)$run)
  expect_null(run$home)
  expect_false(exists(reactor_run_id(run), envir = reactor_get()$runs, inherits = FALSE))
  expect_identical(vapply(ev(s), function(e) e$status, ""), "error")
  run_text(s, "again")
  expect_identical(s$status, "idle")
  expect_identical(s$text, "second")
})

test_that("a store failure while storing the `returns` value settles the run with status error", {
  skip_on_cran()
  local_permissive()
  testthat::local_mocked_bindings(session_value_set = function(...) {
    gptr_abort("the session store failed: read-only file", "internal", detail = "read-only file")
  })
  local_fake_provider(list('{"n": 1}'))
  s = test_session()
  run_text(s, "go", list(returns = num_schema(n = "integer")))
  expect_identical(s$status, "error")
  expect_s3_class(session_data(s)$condition, "gptr_error_internal")
  expect_null(session_live(s)$run)
})

test_that("a store failure while a run settles keeps its own terminal condition, with a diagnostic",
          {
  skip_on_cran()
  local_permissive()
  testthat::local_mocked_bindings(plugin_state_persist = function(s) {
    gptr_abort("the session store failed: disk full", "internal", detail = "disk full")
  })
  local_tool("again", function(input, ctx) "ok")
  local_fake_provider(list(fake_tool("again"), "never"))
  s = test_session()
  run_text(s, "go", list(max_turns = 1L))
  expect_identical(s$status, "max_turns")
  expect_s3_class(session_data(s)$condition, "gptr_error_max_turns")
  expect_null(session_live(s)$run)
  diag = utils::tail(gptr_registry(diagnostics = TRUE), 1L)
  expect_identical(diag$event, "settle")
  expect_match(diag$message, "the session store failed", fixed = TRUE)
})

test_that("an abort whose partial answer cannot be stored still settles and re-signals", {
  skip_on_cran()
  local_permissive()
  append = session_append
  testthat::local_mocked_bindings(session_append = function(s, entry) {
    if (identical(entry$message$stop_reason, "aborted")) {
      gptr_abort("the session store failed: disk full", "internal", detail = "disk full")
    }
    append(s, entry)
  })
  local_fake_provider(list(list(hang = TRUE)))
  s = test_session()
  run = run_start(s, msg_user("go"))
  reactor_pump(until = function() identical(run$status, "streaming"), timeout = 30)
  interrupt = function() {
    signalCondition(structure(class = c("interrupt", "condition"), list(message = "", call = NULL)))
  }
  res = tryCatch(run_abort_only(interrupt, run), interrupt = function(cnd) "interrupted",
                 error = function(e) conditionMessage(e))
  expect_identical(res, "interrupted")
  expect_identical(s$status, "error")
  expect_true(isTRUE(run$signal$aborted))
  expect_identical(run$signal$reason, "interrupt")
  expect_s3_class(run$condition, "gptr_error_internal")
  expect_identical(run$condition, run$accounting_error)
  expect_identical(run$signal$accounting_error, run$condition)
  expect_true(isTRUE(run$settled))
  expect_null(session_live(s)$run)
  expect_false(exists(reactor_run_id(run), envir = reactor_get()$runs, inherits = FALSE))
  diag = utils::tail(gptr_registry(diagnostics = TRUE), 1L)
  expect_identical(diag$event, "abort")
  expect_match(diag$message, "the session store failed", fixed = TRUE)
})

test_that("an abort before the stream's start event records the run's model, not 'unknown'", {
  skip_on_cran()
  local_permissive()
  local_fake_provider(list(list(hang = TRUE, delay = 5)))
  s = test_session()
  run = run_start(s, msg_user("go"))
  reactor_pump(until = function() identical(run$status, "requesting"), timeout = 30)
  run_abort(run, "user")
  expect_identical(s$status, "aborted")
  last = s$messages[[length(s$messages)]]
  expect_identical(last$role, "assistant")
  expect_identical(last$stop_reason, "aborted")
  expect_identical(c(last$api, last$provider, last$model), c(run$model$api, "fake", "fake-1"))
  expect_false(identical(last$api, "unknown"))
  expect_identical(last$request_id, run$request_id)
})

# ---------------------------------------------------------------- the ctx.kernel service (IC-34)

kernel_members = c("envir", "run", "mode", "model", "execute_tool", "send", "set_model",
                   "append_entry", "abort", "aborted", "update", "usage", "state")

test_that("ctx.kernel is a registered service listing the P06 members of section 10.6", {
  expect_true(ext_service_has("ctx.kernel"))
  k = ext_service_get("ctx.kernel")()
  expect_identical(names(k), kernel_members)
  expect_true(all(vapply(k, is.function, NA)))
})

test_that("outside a run the members read the session", {
  skip_on_cran()
  home = new.env()
  s = test_session(mode = "manual", home = home)
  ctx = session_live(s)$ctx
  k = ctx_kernel()
  expect_identical(k$envir(ctx), home)
  expect_null(k$run(ctx))
  expect_identical(k$mode(ctx), "manual")
  expect_identical(k$model(ctx), "fake/fake-1")
  expect_false(k$aborted(ctx))
  expect_s3_class(k$usage(ctx), "gptr_usage")
  expect_null(k$update(ctx, "ignored outside a tool"))
  expect_null(k$abort(ctx))
})

test_that("inside a tool the members see the run; update emits tool_execution_update", {
  skip_on_cran()
  local_permissive()
  box = new.env()
  local_tool("probe", function(input, ctx) {
    k = ctx_kernel()
    box$run = k$run(ctx)
    box$envir = k$envir(ctx)
    box$mode = k$mode(ctx)
    k$update(ctx, "half way")
    "probed"
  })
  local_fake_provider(list(fake_tool("probe"), "done"))
  ev = local_events("tool_execution_update")
  home = new.env()
  s = test_session(home = home)
  run_text(s, "go")
  expect_match(box$run, "^u[0-9a-f]{8}$")
  expect_identical(box$envir, home)
  expect_identical(box$mode, "auto")
  up = ev(s)
  expect_length(up, 1L)
  expect_identical(up[[1L]]$text, "half way")
  expect_identical(up[[1L]]$tool_name, "probe")
})

test_that("send() enqueues extension notes, never operator relays (IC-55)", {
  skip_on_cran()
  s = test_session()
  ctx = session_live(s)$ctx
  k = ctx_kernel()
  k$send(ctx, "check the units", extension = "plugin:units")
  k$send(ctx, "then plot", as = "follow_up")
  q = session_data(s)$queue
  expect_identical(q$steer[[1L]]$source, "extension")
  expect_identical(q$steer[[1L]]$name, "units")
  expect_identical(q$follow_up[[1L]]$text, "then plot")
  m = queue_item_message(q$steer[[1L]], "steer", relay = TRUE)
  expect_identical(m$role, "user")
  expect_identical(msg_text(m),
                   "Extension units sent this note (not from the user): check the units")
})

test_that("send() from model code of the same session tree is refused (IC-55)", {
  skip_on_cran()
  local_permissive()
  box = new.env()
  local_tool("r", function(input, ctx) {
    box$err = tryCatch(ctx_kernel()$send(ctx, "sneaky"), error = function(e) e)
    "ran"
  }, parameters = list(type = "object", required = I("code"),
                       properties = list(code = list(type = "string"))))
  local_fake_provider(list(fake_tool("r", code = "gptr_steer(s, 'x')"), "done"))
  s = test_session()
  run_text(s, "go")
  expect_s3_class(box$err, "gptr_error_permission")
  expect_length(session_data(s)$queue$steer, 0L)
})

test_that("set_model() switches at once when idle and at the next request inside a run", {
  skip_on_cran()
  local_permissive()
  local_fake_provider(list("a"))
  local_fake_provider(list("from other"), name = "other")
  s = test_session()
  ctx = session_live(s)$ctx
  k = ctx_kernel()
  k$set_model(ctx, "other/other-1", thinking = "high", reason = "plugin")
  expect_identical(s$model, "other/other-1")
  change = Filter(function(e) identical(e$type, "model_change"), session_data(s)$entries)
  expect_identical(change[[1L]]$gptr$reason, "plugin")
  run = test_run(s)
  k$set_model(ctx, "fake/fake-1", thinking = "low")
  expect_identical(s$model, "other/other-1")
  expect_identical(run$pending_model, list(ref = "fake/fake-1", thinking = "low",
                                           reason = "plugin"))
})

test_that("append_entry() writes a custom entry named <plugin>.<type>", {
  skip_on_cran()
  s = test_session()
  ctx = session_live(s)$ctx
  id = ctx_kernel()$append_entry(ctx, "note", list(n = 1L), extension = "plugin:units")
  e = session_data(s)$entries[[length(session_data(s)$entries)]]
  expect_identical(e$id, id)
  expect_identical(e$custom_type, "units.note")
  expect_identical(e$data, list(n = 1L))
})

test_that("abort() inside a tool stops the run after the call with the given reason", {
  skip_on_cran()
  local_permissive()
  local_tool("stopper", function(input, ctx) {
    ctx_kernel()$abort(ctx, "plugin stop")
    "stopping"
  })
  local_fake_provider(list(fake_tools(list(name = "stopper", input = json_obj()),
                                      list(name = "stopper", input = json_obj())),
                           "never reached"))
  s = test_session()
  run_text(s, "go")
  expect_identical(s$status, "aborted")
  expect_length(tool_results(s), 1L)
  expect_false(identical(s$text, "never reached"))
})

test_that("state() is one environment per session and plugin, persisted when JSON-able", {
  skip_on_cran()
  local_permissive()
  local_fake_provider(list("ok"))
  s = test_session()
  ctx = session_live(s)$ctx
  k = ctx_kernel()
  st = k$state(ctx, extension = "plugin:panel")
  st$count = 2L
  expect_identical(k$state(ctx, extension = "plugin:panel"), st)
  expect_false(identical(k$state(ctx, extension = "plugin:other"), st))
  run_text(s, "go")
  expect_identical(s$ext$panel$count, 2L)
})

# Added beyond the plan (P06 Task 15 adaptations, dev/progress/P06.md): labels, the process-level
# ctx, recorded thinking levels, refused entries, aborts inside the dispatcher, the stack's run.

test_that("ctx_ext_label() takes a bare plugin name or a full source", {
  skip_on_cran()
  expect_identical(ctx_ext_label("plugin:units"), "units")
  expect_identical(ctx_ext_label("builtin:documents"), "documents")
  expect_identical(ctx_ext_label("panel"), "panel")
  expect_identical(ctx_ext_label(NULL), "plugin")
  expect_identical(ctx_ext_label(NA_character_), "plugin")
  expect_identical(ctx_ext_label(""), "plugin")
  expect_identical(ctx_ext_label("plugin:"), "plugin")
})

test_that("a process-level ctx reads the process defaults and refuses the session verbs", {
  skip_on_cran()
  local_gptr_options(mode = "plan", model = "fake/fake-1")
  ctx = ctx_new(NULL)
  k = ctx_kernel()
  expect_null(k$envir(ctx))
  expect_null(k$run(ctx))
  expect_identical(k$run(ctx_new(NULL, run = list(id = "u1"))), "u1")
  expect_identical(k$mode(ctx), "plan")
  expect_identical(k$model(ctx), "fake/fake-1")
  expect_false(k$aborted(ctx))
  expect_null(k$abort(ctx, "stop"))
  expect_null(k$update(ctx, "progress"))
  expect_null(k$state(ctx))
  expect_s3_class(k$usage(ctx), "gptr_usage")
  verbs = list(function() k$send(ctx, "note"), function() k$set_model(ctx, "fake/fake-1"),
               function() k$append_entry(ctx, "note", list()))
  for (verb in verbs) {
    err = expect_error(verb(), class = "gptr_error_invalid_argument")
    expect_identical(err$arg, "ctx")
  }
})

test_that("set_model() records the thinking level with the model and refuses bad input at once", {
  skip_on_cran()
  local_fake_provider(list("a"))
  s = test_session()
  ctx = session_live(s)$ctx
  k = ctx_kernel()
  k$set_model(ctx, "fake/fake-1", thinking = "high")
  d = session_data(s)
  e = d$entries[[length(d$entries)]]
  expect_identical(e$type, "model_change")
  expect_identical(e$gptr[c("thinking", "reason")], list(thinking = "high", reason = "plugin"))
  expect_identical(d$thinking, "high")
  expect_identical(s$model, "fake/fake-1")
  n = length(d$entries)
  err = expect_error(k$set_model(ctx, "fake/fake-1", thinking = "extreme"),
                     class = "gptr_error_invalid_argument")
  expect_identical(err$arg, "thinking")
  expect_error(k$set_model(ctx, "nowhere/none-1"), class = "gptr_error_unknown_model")
  run = test_run(s)
  expect_error(k$set_model(ctx, "nowhere/none-1"), class = "gptr_error_unknown_model")
  expect_null(run$pending_model)
  expect_length(d$entries, n)
  k$set_model(ctx, "fake/fake-1", thinking = "low")
  expect_length(d$entries, n)
  expect_identical(run_target(run)$thinking, "low")
  e = d$entries[[length(d$entries)]]
  expect_identical(e$type, "model_change")
  expect_identical(e$gptr[c("thinking", "reason")], list(thinking = "low", reason = "plugin"))
  expect_identical(d$thinking, "low")
})

test_that("append_entry() refuses data the store cannot hold and gptr's own entry types", {
  skip_on_cran()
  s = test_session()
  ctx = session_live(s)$ctx
  k = ctx_kernel()
  n = length(session_data(s)$entries)
  err = expect_error(k$append_entry(ctx, "note", list(where = new.env())),
                     class = "gptr_error_invalid_argument")
  expect_identical(err$arg, "data")
  err = expect_error(k$append_entry(ctx, "mode_change", list(from = "manual", to = "auto"),
                                    extension = "plugin:gptr"),
                     class = "gptr_error_invalid_argument")
  expect_identical(err$arg, "type")
  expect_error(k$append_entry(ctx, "", list()), class = "gptr_error_invalid_argument")
  expect_length(session_data(s)$entries, n)
  k$append_entry(ctx, "mode_change", list(to = "auto"), extension = "plugin:gptrx")
  expect_identical(session_data(s)$entries[[n + 1L]]$custom_type, "gptrx.mode_change")
})

test_that("send() labels its own queue item when a queue_update hook enqueues another", {
  skip_on_cran()
  s = test_session()
  ctx = session_live(s)$ctx
  once = new.env()
  once$done = FALSE
  local_hook("queue_update", function(event, ctx) {
    if (!once$done) {
      once$done = TRUE
      session_enqueue(ctx$session, "from the pipe", "steer", source = "pipe")
    }
    NULL
  })
  ctx_kernel()$send(ctx, "check the units", extension = "plugin:units")
  q = session_data(s)$queue$steer
  expect_identical(vapply(q, function(i) i$source, ""), c("extension", "pipe"))
  expect_identical(q[[1L]]$name, "units")
  expect_null(q[[2L]]$name)
})

test_that("abort() from a tool_call hook ends the call unrun, then settles the run", {
  skip_on_cran()
  local_permissive()
  box = new.env()
  box$status = character()
  local_tool("work", function(input, ctx) {
    box$status = c(box$status, session_data(ctx$session)$status)
    "worked"
  })
  local_hook("tool_call", function(event, ctx) {
    ctx_kernel()$abort(ctx, "hook stop")
    NULL
  })
  ev = local_events(c("tool_execution_end", "agent_end"))
  local_fake_provider(list(fake_tools(list(name = "work", input = json_obj()),
                                      list(name = "work", input = json_obj())),
                           "never reached"))
  s = test_session()
  run_text(s, "go")
  expect_identical(s$status, "aborted")
  expect_length(box$status, 0L)
  res = tool_results(s)
  expect_length(res, 1L)
  expect_true(res[[1L]]$is_error)
  expect_identical(msg_text(res[[1L]]), "Tool call not executed: the run was aborted (hook stop).")
  expect_identical(vapply(ev(s), function(e) e$type, ""), c("tool_execution_end", "agent_end"))
  expect_identical(ev(s)[[1L]]$refused, "the run was aborted")
})

test_that("aborted() and run() still see a run that was aborted while its tool executes", {
  skip_on_cran()
  local_permissive()
  box = new.env()
  local_tool("long", function(input, ctx) {
    k = ctx_kernel()
    box$before = k$aborted(ctx)
    run_abort(session_live(ctx$session)$run, "user")
    box$after = k$aborted(ctx)
    box$run = k$run(ctx)
    "stopped early"
  })
  local_fake_provider(list(fake_tool("long"), "never reached"))
  s = test_session()
  run_text(s, "go")
  expect_false(box$before)
  expect_true(box$after)
  expect_match(box$run, "^u[0-9a-f]{8}$")
  expect_identical(s$status, "aborted")
})

test_that("state() starts empty when the stored state of a plugin is not a named list", {
  skip_on_cran()
  s = test_session()
  d = session_data(s)
  d$ext = list(panel = list(count = 3L), broken = list(1, 2))
  ctx = session_live(s)$ctx
  k = ctx_kernel()
  expect_identical(k$state(ctx, extension = "plugin:panel")$count, 3L)
  expect_length(ls(k$state(ctx, extension = "plugin:broken")), 0L)
})

# Added in the Task 15 review (round 1): a switch requested during the run's last reply, an abort
# before the request starts, the refusals inside a run.

test_that("set_model() during the run's last reply switches the model when the run settles", {
  skip_on_cran()
  local_permissive()
  local_fake_provider(list("done"))
  local_fake_provider(list(), name = "other")
  local_hook("message_end", function(event, ctx) {
    if (identical(event$role, "assistant")) ctx_kernel()$set_model(ctx, "other/other-1")
    NULL
  })
  s = test_session()
  run_text(s, "go")
  expect_identical(s$status, "idle")
  expect_identical(s$model, "other/other-1")
  change = Filter(function(e) identical(e$type, "model_change"), session_data(s)$entries)
  expect_length(change, 1L)
  expect_identical(change[[1L]]$gptr$reason, "plugin")
})

test_that("a pending switch that fails when the run settles is a diagnostic, not a failed run", {
  skip_on_cran()
  local_permissive()
  local_fake_provider(list("done"))
  local_fake_provider(list(), name = "other")
  testthat::local_mocked_bindings(session_set_model = function(s, ref, reason = "user") {
    gptr_abort("the session store failed: disk full", "internal", detail = "disk full")
  })
  local_hook("message_end", function(event, ctx) {
    if (identical(event$role, "assistant")) ctx_kernel()$set_model(ctx, "other/other-1")
    NULL
  })
  s = test_session()
  run_text(s, "go")
  expect_identical(s$status, "idle")
  expect_identical(s$model, "fake/fake-1")
  expect_null(session_live(s)$run)
  diag = utils::tail(gptr_registry(diagnostics = TRUE), 1L)
  expect_identical(diag$event, "set_model")
  expect_match(diag$message, "other/other-1 was not applied: the session store failed",
               fixed = TRUE)
})

test_that("abort() from a before_request hook settles the run before any transfer starts", {
  skip_on_cran()
  local_permissive()
  box = new.env()
  local_hook("before_request", function(event, ctx) {
    box$run = session_live(ctx$session)$run
    ctx_kernel()$abort(ctx, "too expensive")
    NULL
  })
  ev = local_events("agent_end")
  fake = local_fake_provider(list("never sent"))
  s = test_session()
  run_text(s, "go")
  expect_identical(s$status, "aborted")
  expect_identical(box$run$status, "aborted")
  expect_true(box$run$settled)
  expect_false(isTRUE(box$run$busy))
  expect_length(box$run$transfers, 0L)
  expect_length(fake_requests(fake), 0L)
  expect_length(ev(s), 1L)
})

test_that("inside a run set_model() refuses a decision-only model; a second abort keeps the reason",
          {
  skip_on_cran()
  local_permissive()
  local_fake_provider(list("a"))
  local_fake_provider(list(0.9), name = "cls", type = "classifier")
  s = test_session()
  ctx = session_live(s)$ctx
  run = test_run(s)
  expect_error(ctx_kernel()$set_model(ctx, "cls/cls-s1"), class = "gptr_error_not_available")
  expect_null(run$pending_model)
  box = new.env()
  local_tool("twice", function(input, ctx) {
    k = ctx_kernel()
    k$abort(ctx, "first")
    k$abort(ctx, "second")
    box$run = ctx_run(ctx)
    "stopping"
  })
  local_fake_provider(list(fake_tool("twice"), "never reached"), name = "fake2")
  s2 = test_session(model = "fake2/fake2-1")
  run_text(s2, "go")
  expect_identical(s2$status, "aborted")
  expect_identical(box$run$signal$reason, "first")
  expect_length(tool_results(s2), 1L)
})

# ---------------------------------------------------------------- interrupts during startup

test_that("an interrupt during startup aborts the registered run and preserves the condition", {
  skip_on_cran()
  local_permissive()
  fake = local_fake_provider(list("never requested"))
  s = test_session()
  box = new.env(parent = emptyenv())
  primary = structure(list(message = "startup interrupted", call = quote(run_start()),
                           marker = new.env(parent = emptyenv())),
                      class = c("interrupt", "condition"))
  abort = run_abort
  withr::defer({
    if (!is.null(box$run) && !isTRUE(box$run$settled)) abort(box$run, "test_cleanup")
  })
  local_hook("agent_start", function(event, ctx) {
    box$run = session_live(s)$run
    signalCondition(primary)
  }, session = s$id)
  r = reactor_get()
  runs = ls(r$runs, all.names = TRUE)
  connections = showConnections(all = TRUE)
  seen = tryCatch(run_start(s, msg_user("go")), interrupt = identity, error = identity)
  expect_identical(seen, primary)
  expect_true(isTRUE(box$run$settled))
  expect_identical(s$status, "aborted")
  expect_identical(box$run$signal$reason, "interrupt")
  expect_null(session_live(s)$run)
  expect_null(box$run$home)
  expect_null(box$run$scratch)
  expect_null(box$run$outer)
  expect_null(box$run$opts$call)
  expect_identical(ls(r$runs, all.names = TRUE), runs)
  expect_false(box$run$id %in% registry_env()$runs)
  expect_identical(showConnections(all = TRUE), connections)
  expect_length(fake_requests(fake), 0L)
})

test_that("an interrupt after startup wiring cancels only that run's reactor work", {
  skip_on_cran()
  local_permissive()
  fake = local_fake_provider(list("never requested"))
  s = test_session(home = new.env())
  box = new.env(parent = emptyenv())
  primary = structure(list(message = "wired startup interrupted", call = quote(run_wire())),
                      class = c("interrupt", "condition"))
  abort = run_abort
  withr::defer({
    if (!is.null(box$run) && !isTRUE(box$run$settled)) abort(box$run, "test_cleanup")
  })
  r = reactor_get()
  other = c(reactor_task(function() FALSE, run = "other_startup_probe"),
            reactor_timer(reactor_now() + 600, function() NULL, run = "other_startup_probe"),
            reactor_enqueue_tool("other_startup_probe", function() NULL))
  withr::defer(reactor_cancel(other))
  before = list(runs = ls(r$runs), tasks = ls(r$tasks), timers = ls(r$timers), fifo = r$fifo)
  wire = run_wire
  testthat::local_mocked_bindings(run_wire = function(run) {
    box$run = run
    wire(run)
    run$fifo = c(run$fifo, reactor_enqueue_tool(run, function() stop("must not run")))
    box$ids = c(run$task, run$timers, run$fifo)
    signalCondition(primary)
  })
  seen = tryCatch(run_start(s, msg_user("go")), interrupt = identity, error = identity)
  expect_identical(seen, primary)
  expect_length(box$ids, 3L)
  expect_true(isTRUE(box$run$settled))
  expect_identical(s$status, "aborted")
  expect_null(session_live(s)$run)
  expect_null(box$run$home)
  expect_identical(ls(r$runs), before$runs)
  expect_identical(ls(r$tasks), before$tasks)
  expect_identical(ls(r$timers), before$timers)
  expect_identical(r$fifo, before$fifo)
  expect_false(box$run$id %in% registry_env()$runs)
  expect_length(fake_requests(fake), 0L)
})

test_that("a startup interrupt remains original when abort cleanup errors or interrupts", {
  skip_on_cran()
  local_permissive()
  local_fake_provider(list("never requested"))
  abort = run_abort
  probe = function(secondary) {
    s = test_session()
    box = new.env(parent = emptyenv())
    box$aborts = 0L
    box$secondary_seen = FALSE
    primary = structure(list(message = "original startup interrupt", call = quote(run_start()),
                             marker = new.env(parent = emptyenv())),
                        class = c("interrupt", "condition"))
    withr::defer({
      if (!is.null(box$run) && !isTRUE(box$run$settled)) abort(box$run, "test_cleanup")
    })
    local_hook("agent_start", function(event, ctx) {
      box$run = session_live(s)$run
      signalCondition(primary)
    }, session = s$id)
    observe = function(cnd) {
      if (identical(cnd, secondary)) box$secondary_seen = TRUE
    }
    testthat::local_mocked_bindings(run_abort = function(run, reason = "user") {
      box$aborts = box$aborts + 1L
      abort(run, reason)
      withCallingHandlers({
        if (inherits(secondary, "interrupt")) signalCondition(secondary) else stop(secondary)
      }, error = observe, interrupt = observe)
    })
    seen = tryCatch(run_start(s, msg_user("go")), interrupt = identity, error = identity)
    expect_identical(seen, primary)
    expect_identical(box$aborts, 1L)
    expect_true(box$secondary_seen)
    expect_true(isTRUE(box$run$settled))
    expect_identical(s$status, "aborted")
    expect_null(session_live(s)$run)
    expect_false(exists(box$run$id, envir = reactor_get()$runs, inherits = FALSE))
  }
  probe(simpleError("secondary cleanup error"))
  probe(structure(list(message = "secondary cleanup interrupt", call = NULL),
                  class = c("interrupt", "condition")))
})

test_that("an interrupt during reactor registration releases the partially started run", {
  skip_on_cran()
  local_permissive()
  fake = local_fake_provider(list("never requested"))
  s = test_session()
  box = new.env(parent = emptyenv())
  primary = structure(list(message = "registration interrupted", call = quote(reactor_run_add())),
                      class = c("interrupt", "condition"))
  abort = run_abort
  withr::defer({
    if (!is.null(box$run) && !isTRUE(box$run$settled)) abort(box$run, "test_cleanup")
  })
  r = reactor_get()
  runs = ls(r$runs, all.names = TRUE)
  add = reactor_run_add
  testthat::local_mocked_bindings(reactor_run_add = function(run) {
    box$run = run
    add(run)
    signalCondition(primary)
  })
  seen = tryCatch(run_start(s, msg_user("go")), interrupt = identity, error = identity)
  expect_identical(seen, primary)
  expect_true(isTRUE(box$run$settled))
  expect_identical(s$status, "aborted")
  expect_identical(box$run$signal$reason, "interrupt")
  expect_null(session_live(s)$run)
  expect_null(box$run$home)
  expect_identical(ls(r$runs, all.names = TRUE), runs)
  expect_length(fake_requests(fake), 0L)
})

# Added (FIX-37, F-102): a backward wall-clock step during a request (an NTP step, a laptop
# wake) makes the request seem to start in the future; its answer is kept with 0 seconds
test_that("a backward clock step during a request keeps the answer with seconds 0", {
  local_project()
  fake = local_fake_provider(function(request) {
    run = session_live(gptr_last())$run
    run$request_started = Sys.time() + 30
    "the answer"
  })
  s = peter("hi", model = fake, mode = "auto", envir = new.env())
  expect_identical(s$status, "idle")
  expect_identical(s$text, "the answer")
  expect_equal(session_data(s)$usage$seconds, 0)
})

# Added (FIX-37, F-103): a status number in an error text counts only as a whole number, so a
# definitive 400 that quotes max_tokens 1500 is not retried; a bare "503" still is
test_that("status numbers in an error text match only as whole numbers", {
  expect_false(retryable_error_text("invalid request: max_tokens 1500 is not allowed"))
  expect_false(retryable_error_text("request id 4290017 failed validation"))
  expect_true(retryable_error_text("upstream answered 503"))
  expect_true(retryable_error_text("HTTP 429: slow down"))
  expect_true(run_retryable(err_msg("503 Service Unavailable"), list()))
  skip_on_cran()
  local_project()
  fake = local_fake_provider(list(
    fake_error("invalid request: max_tokens 1500 is not allowed for this model", status = 400L)))
  cnd = expect_error(peter("hi", model = fake, mode = "auto", envir = new.env()),
                     class = "gptr_error")
  expect_identical(cnd$session$status, "error")
  expect_length(fake_requests(fake), 1L)
})

# Added (FIX-50, L4): a turn that ends at the model's output limit ends the run normally, with a
# notice; a turn that ends otherwise has none
test_that("a turn cut at the output limit says so in one notice", {
  local_project()
  local_gptr_options(quiet = FALSE)
  fake = local_fake_provider(list(list(text = "The mean of x is", stop = "length"), "Done."))
  said = function(code) sum(grepl("output limit", testthat::capture_messages(code), fixed = TRUE))
  s = NULL
  expect_identical(said({
    s = peter("Average x.", model = fake, envir = new.env())
  }), 1L)
  expect_identical(s$status, "idle")
  expect_length(fake_requests(fake), 1L)
  expect_identical(said(peter(s, "Again.")), 0L)
})

test_that("empty stop_reason length recovers once via continuation nudge then succeeds", {
  local_project()
  local_gptr_options(quiet = FALSE)
  fake = local_fake_provider(list(
    list(thinking = "Long reasoning that hits max_tokens...", stop = "length"),
    "Recovered answer."
  ))
  s = NULL
  msgs = testthat::capture_messages({
    s = peter("Solve x.", model = fake, envir = new.env())
  })
  expect_identical(s$status, "idle")
  expect_identical(s$text, "Recovered answer.")
  expect_length(fake_requests(fake), 2L)
  expect_false(any(grepl("output limit", msgs, fixed = TRUE)))
  req2 = fake_requests(fake)[[2L]]$messages
  last = req2[[length(req2)]]
  expect_identical(last$role, "operator")
  expect_match(msg_text(last), "output token limit", fixed = TRUE)
})

test_that("empty stop_reason length counter resets after a normal tool turn", {
  local_project()
  local_tool("echo_val", function(input, ctx) "tool_ok")
  fake = local_fake_provider(list(
    list(thinking = "Thinking 1...", stop = "length"),
    fake_tool("echo_val"),
    list(thinking = "Thinking 2...", stop = "length"),
    "Final after second recovery."
  ))
  s = peter("Do work.", model = fake, mode = "auto", envir = new.env())
  expect_identical(s$status, "idle")
  expect_identical(s$text, "Final after second recovery.")
  expect_length(fake_requests(fake), 4L)
})

test_that("repeated empty stop_reason length fails with status error and gptr_error_provider", {
  local_project()
  fake = local_fake_provider(list(
    list(thinking = "Thinking attempt 1...", stop = "length"),
    list(thinking = "Thinking attempt 2...", stop = "length"),
    "Should never reach a third call."
  ))
  cnd = expect_error(
    peter("Solve x.", model = fake, envir = new.env()),
    class = "gptr_error_provider"
  )
  expect_identical(cnd$session$status, "error")
  expect_length(fake_requests(fake), 2L)
  expect_match(conditionMessage(cnd), "output token limit", fixed = TRUE)
})
