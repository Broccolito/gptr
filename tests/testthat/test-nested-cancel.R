# tests/testthat/test-nested-cancel.R -- later callbacks (an app's Stop) while sub-agents run inside
# an `r` tool: a cancel gets through, and what IC-57 keeps out of a nested wait stays out (D-481)

# A fake whose prompts named in `code` call the r tool with that code; a prompt "task" streams for
# `seconds`, and any other gets "done"
local_nested = function(code, seconds = 5, .env = parent.frame()) {
  skip_on_cran()
  skip_if_not_installed("later")
  local_project(.env = .env)
  local_gptr_options(mode = "yolo", model = "fake/fake-1", .env = .env)
  local_fake_provider(function(request) {
    said = function(x) startsWith(request$last_user, x)
    if (length(request$last_results)) return("done")
    for (prompt in names(code)) if (said(prompt)) return(fake_tool("r", code = code[[prompt]]))
    if (said("task")) list(text = strrep("x", 20L), chunk = 1L, gap = seconds / 20) else "done"
  }, .env = .env)
}

nested_team = "team = gptr_parallel(a = peter(\"task a\", envir = new.env()),
  b = peter(\"task b\", envir = new.env()), c = peter(\"task c\", envir = new.env()),
  max_active = 2)
after = TRUE"

# The code of the r tool "Run it" calls: `log` gets its start and its end
logged = function(code) {
  paste0("log$of = c(log$of, \"start\")\n", code, "\nlog$of = c(log$of, \"end\")")
}

# The sub-agents of `s`, at any depth, whose model is answering
answering = function(s) {
  kids = unname(s$children)
  own = Filter(function(ch) identical(session_live(ch)$run$status, "streaming"), kids)
  c(own, do.call(c, lapply(kids, answering)))
}

# Call `fun(agents)` from a later callback, as an app does, once `n` sub-agents of `s` answer and
# a pump at `depth` waits for them
later_when_answering = function(s, n, fun, depth = 2L) {
  poll = function() {
    agents = answering(s)
    ready = length(agents) >= n && reactor_depth() == depth
    if (ready) fun(agents) else later::later(poll, 0.02)
  }
  later::later(poll, 0.02)
}

statuses = function(s) vapply(unname(s$children), function(ch) ch$status, "")

test_that("gptr_cancel() from a later callback ends a run with nested sub-agents (issue 165)", {
  for (case in list(list(code = nested_team, n = 2L),
                    list(code = "peter(\"task\")\nafter = TRUE", n = 1L))) {
    fake = local_nested(c("Run it" = case$code))
    e = new.env()
    s = peter("Run it", envir = e, .run = FALSE)
    later_when_answering(s, case$n, function(agents) gptr_cancel(s))
    gptr_wait(s, timeout = 20)
    expect_identical(s$status, "aborted")
    expect_identical(sum(statuses(s) == "aborted"), case$n)
    # the third member never starts, and the code does not go on without its answers
    expect_length(fake_requests(fake), case$n + 1L)
    expect_null(e$after)
    # the tool call keeps a result, so the next prompt runs
    s |> peter("Go on")
    expect_identical(s$status, "idle")
    result = Filter(function(m) identical(m$role, "tool_result"), s$messages)
    expect_match(msg_text(result[[1L]]), "This run was stopped", fixed = TRUE)
  }
})

test_that("code that catches the stop starts no further sub-agent", {
  fake = local_nested(c("Run it" = "for (i in 1:3) try(peter(\"task\"), silent = TRUE)"))
  s = peter("Run it", envir = new.env(), .run = FALSE)
  later_when_answering(s, 1L, function(agents) gptr_cancel(s))
  gptr_wait(s, timeout = 20)
  expect_identical(s$status, "aborted")
  expect_length(fake_requests(fake), 2L)
})

test_that("the stopped step is recorded before its run ends, so it can be undone", {
  local_nested(c("Run it" = "x = 2\npeter(\"task\")"))
  e = new.env()
  e$x = 1
  s = peter("Run it", envir = e, .run = FALSE)
  ends = character()
  for (type in c("tool_execution_end", "agent_end")) {
    gptr_on(s, type, function(event, ctx) {
      ends <<- c(ends, event$type)
      NULL
    })
  }
  later_when_answering(s, 1L, function(agents) gptr_cancel(s))
  expect_no_warning(gptr_wait(s, timeout = 20))
  expect_identical(ends, c("tool_execution_end", "agent_end"))
  expect_identical(e$x, 2)
  gptr_rewind(s)
  expect_identical(e$x, 1)
})

test_that("a cancel reaches the sub-agents of a sub-agent, and a callback belongs to no run", {
  local_nested(c("Run it" = "peter(\"Run deeper\")", "Run deeper" = "peter(\"task\")"))
  local_gptr_options(subagents.max_depth = 2L)
  s = peter("Run it", envir = new.env(), .run = FALSE)
  seen = new.env()
  later_when_answering(s, 1L, function(agents) {
    seen$agents = agents
    seen$own = peter("Go on", envir = new.env(), .run = FALSE)
    gptr_cancel(s)
  }, depth = 3L)
  gptr_wait(s, timeout = 20)
  expect_identical(s$status, "aborted")
  expect_identical(statuses(s), "aborted")
  expect_identical(seen$agents[[1L]]$status, "aborted")
  expect_null(session_data(seen$own)$parent_id)
})

test_that("cancelling one sub-agent leaves its siblings and the parent alone", {
  local_nested(c("Run it" = nested_team), seconds = 1)
  e = new.env()
  s = peter("Run it", envir = e, .run = FALSE)
  later_when_answering(s, 2L, function(agents) gptr_cancel(agents[[1L]]))
  gptr_wait(s, timeout = 20)
  expect_identical(s$status, "idle")
  expect_true(e$after)
  expect_identical(statuses(e$team), c("aborted", "idle", "idle"))
})

test_that("a callback's output stays out of the result, and its waits need a time limit", {
  fake = local_nested(c("Run it" = "peter(\"task\")\n\"from the tool\""), seconds = 1)
  s = peter("Run it", envir = new.env(), .run = FALSE)
  queued = peter("app prompt", envir = new.env(), .run = FALSE)
  refused = function(expr) tryCatch(expr, gptr_error_invalid_argument = conditionMessage)
  seen = new.env()
  later_when_answering(s, 1L, function(agents) {
    print("app print")
    message("app message")
    warning("app warning")
    seen$wait = refused(gptr_wait(s))
    seen$start = refused(gptr_wait(queued))
    seen$step = refused(gptr_step(queued))
    seen$peter = refused(peter("app prompt", envir = new.env()))
    seen$team = refused(gptr_parallel(a = peter("app prompt", envir = new.env())))
    seen$last = TRUE
  })
  gptr_wait(s, timeout = 20)
  expect_true(seen$last)
  for (call in c("wait", "start", "step", "peter", "team")) {
    expect_match(seen[[call]], "time limit", fixed = TRUE)
  }
  expect_identical(s$status, "idle")
  prompts = vapply(fake_requests(fake), function(request) request$last_user, "")
  expect_false(any(grepl("app prompt", prompts, fixed = TRUE)))
  result = Filter(function(m) identical(m$role, "tool_result"), s$messages)
  expect_match(msg_text(result[[1L]]), "from the tool", fixed = TRUE)
  expect_no_match(msg_text(result[[1L]]), "app ", fixed = TRUE)
})

test_that("a message sent after the stop waits for the next run", {
  fake = local_nested(c("Run it" = "peter(\"task\")"))
  s = peter("Run it", envir = new.env(), .run = FALSE)
  gptr_steer(s, "before the stop", as = "follow_up")
  later_when_answering(s, 1L, function(agents) {
    gptr_cancel(s)
    s |> peter("Start again")
  })
  gptr_wait(s, timeout = 20)
  expect_identical(s$status, "aborted")
  gptr_wait(s, timeout = 20)
  expect_identical(s$status, "idle")
  prompts = vapply(fake_requests(fake), function(request) request$last_user, "")
  expect_match(prompts[[3L]], "Start again", fixed = TRUE)
  expect_false(any(grepl("before the stop", prompts, fixed = TRUE)))
})

test_that("without a time limit, callbacks run after the nested wait as before", {
  local_nested(c("Run it" = logged("peter(\"task\")")), seconds = 1)
  e = new.env()
  e$log = log = new.env()
  off = gptr_register(gptr_hook("before_request", function(event, ctx) {
    later::later(function() log$of = c(log$of, "app"), 0)
    NULL
  }))
  withr::defer(off())
  peter("Run it", envir = e)
  end = match("end", log$of)
  expect_identical(log$of[c(end - 1L, end)], c("start", "end"))
})

test_that("callbacks that wait for the run do not pile up in a nested wait", {
  local_nested(c("Run it" = "peter(\"task\")"), seconds = 1)
  s = peter("Run it", envir = new.env(), .run = FALSE)
  depths = integer()
  # the next tick is due before this one's wait is over
  tick = function() {
    if (!s$status %in% c("running", "waiting")) return()
    later::later(tick, 0.01)
    depths <<- c(depths, reactor_depth())
    gptr_wait(s, timeout = 0.03)
  }
  later_when_answering(s, 1L, function(agents) tick())
  gptr_wait(s, timeout = 20)
  expect_identical(s$status, "idle")
  expect_gt(length(depths), 3L)
  expect_lte(max(depths), 2L)
})

test_that("no sibling's r tool and no background run executes in a nested wait (IC-57)", {
  local_nested(c("Run it" = logged("peter(\"task\")"), "Run sibling" = "log$of = c(log$of, \"s\")",
                 "Run bg" = "log$of = c(log$of, \"bg\")"), seconds = 2)
  local_gptr_options(background_tools = "idle")
  withr::defer(bg_shutdown())
  e = new.env()
  e$log = log = new.env()
  s = peter("Run it", envir = e, .run = FALSE)
  other = peter("Run sibling", envir = e, .run = FALSE)
  # the app's tick for its other session
  tick = function() {
    gptr_wait(other, timeout = 0.05)
    if (is.null(log$over)) later::later(tick, 0.02)
  }
  later_when_answering(s, 1L, function(agents) {
    tick()
    log$ticks = bg_state()$ticks
    log$bg = peter("Run bg", envir = e, background = TRUE)
    # the background timer and the sibling's reply both come while the sub-agent answers
    later::later(function() {
      log$waiting = reactor_depth()
      log$ticks = bg_state()$ticks - log$ticks
    }, 0.4)
  })
  gptr_wait(list(s, other), timeout = 20)
  log$over = TRUE
  gptr_wait(log$bg, timeout = 20)
  expect_identical(log$waiting, 2L)
  expect_identical(log$ticks, 0L)
  expect_setequal(log$of, c("start", "end", "s", "bg"))
  expect_identical(match("end", log$of), match("start", log$of) + 1L)
})

test_that("gptr_mcp_serve() answers no request in a nested wait, but after it (IC-57)", {
  skip_if_not_installed("httpuv")
  skip_if_not_installed("openssl")
  local_nested(c("Run it" = logged("gptr_parallel(a = peter(\"task\", envir = new.env()))")),
               seconds = 1)
  e = new.env()
  e$log = log = new.env()
  h = gptr_mcp_serve(envir = e, mode = "auto")
  withr::defer(gptr_mcp_serve(stop = TRUE))
  msg = mcp_test_msg("tools/call", list(name = "r", arguments = list(
    code = "log$of = c(log$of, \"served\")")))
  spec = list(url = h$url, method = "POST", body = json_encode(msg), headers = list(
    `Content-Type` = "application/json", Authorization = list("Bearer ", h$token),
    `MCP-Protocol-Version` = "2026-07-28", `Mcp-Method` = "tools/call"))
  off = gptr_register(gptr_hook("subagent_start", function(event, ctx) {
    reactor_http(spec, on_bytes = function(raw) NULL, on_fail = stop,
                 on_done = function(status, headers) log$status = status)
    NULL
  }))
  withr::defer(off())
  gptr_wait(peter("Run it", envir = e, .run = FALSE), timeout = 20)
  reactor_pump(until = function() !is.null(log$status), timeout = 20)
  expect_identical(as.integer(log$status), 200L)
  expect_identical(log$of, c("start", "end", "served"))
})
