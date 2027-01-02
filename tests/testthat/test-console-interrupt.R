# tests/testthat/test-console-interrupt.R -- the interrupt policy and the pause menu (plan P14).
# Task 3: menu, steering, abort and nesting with simulated interrupts. Task 7 appends the
# INFRA-03 test with real SIGINTs.

# A simulated Ctrl-C: an `interrupt` condition with a `resume` restart, as R's onintr() signals
# it during a computation (report 18 section 2.2.1). One that is neither resumed nor caught fails
# the test instead of jumping to the top level.
fake_interrupt = function() {
  cnd = structure(class = c("interrupt", "condition"), list(message = "", call = NULL))
  resumed = withRestarts({
    signalCondition(cnd)
    FALSE
  }, resume = function() TRUE)
  if (!isTRUE(resumed)) stop("the interrupt was neither resumed nor caught")
  invisible(TRUE)
}

# Menu answers for gptr_readline(), in order (a function answer is called: it may signal a
# second interrupt); a terminal front end where someone can answer
local_menu_answers = function(answers, .env = parent.frame()) {
  log = new.env(parent = emptyenv())
  log$answers = as.list(answers)
  log$prompts = character()
  testthat::local_mocked_bindings(gptr_readline = function(prompt = "") {
    log$prompts = c(log$prompts, prompt)
    a = if (length(log$answers)) log$answers[[1L]] else "a"
    log$answers = log$answers[-1L]
    if (is.function(a)) a() else a
  }, front_end = function() "terminal", .env = .env)
  local_gptr_options(interactive = TRUE, .env = .env)
  log
}

# run_abort() replaced by a recorder (the runs below are stand-ins with the 04 section 7.6
# fields the policy reads: id, status, opts)
local_abort_log = function(.env = parent.frame()) {
  log = new.env(parent = emptyenv())
  log$aborted = character()
  testthat::local_mocked_bindings(run_abort = function(run, reason = "user") {
    log$aborted = c(log$aborted, run$id)
    run$status = "aborted"
    invisible(run)
  }, .env = .env)
  log
}

stand_in_run = function(id = "u0000run1", status = "streaming", background = FALSE) {
  run = new.env(parent = emptyenv())
  run$id = id
  run$status = status
  run$opts = list(background = background)
  class(run) = "gptr_run"
  run
}

policy_session = function(.env = parent.frame()) {
  local_project(.env = .env)
  peter("hello", model = gptr_fake_provider(list("ok")), .run = FALSE, envir = new.env())
}

local_tracked = function(run, s, .env = parent.frame()) {
  console_track(run$id, s)
  withr::defer(console_drop(run$id), envir = .env)
  invisible(run)
}

notices = function(expr) {
  out = NULL
  err = utils::capture.output({
    out = utils::capture.output(expr)
  }, type = "message")
  c(out, err)
}

test_that("Positron's console is no terminal REPL and offers the pause menu (visual review)", {
  local_mocked_bindings(gptr_is_interactive = function() TRUE, stdin_tty = function() TRUE,
                        is_windows = function() FALSE, gptr_can_prompt = function() TRUE,
                        front_end = function() "positron")
  # what the person types there goes to Positron's own input, never to R's fd 0
  expect_false(repl_terminal(repl_state(NULL, new.env())))
  expect_true(console_menu_available())
  local_mocked_bindings(front_end = function() "terminal")
  expect_true(repl_terminal(repl_state(NULL, new.env())))
})

test_that("RStudio's console offers the pause menu; its s steers the run (steering review)", {
  local_project()
  local_gptr_options(unsafe_no_permissions = TRUE, verbose = 2L)
  utf8 = l10n_info()[["UTF-8"]]
  withr::local_options(cli.unicode = utf8, cli.num_colors = 1L)
  person = if (utf8) "\u203a" else ">>"
  off = gptr_register(gptr_tool("slow", "Test tool slow", execute = function(input, ctx) {
    fake_interrupt()
    "slow done"
  }))
  withr::defer(off())
  fake = local_fake_provider(list(fake_tool("slow"), "ack", "done"))
  s = session_new("fake/fake-1", "auto", home = new.env())
  log = local_menu_answers(c("s", "use mpg"))
  local_mocked_bindings(front_end = function() "rstudio")
  expect_true(console_menu_available())
  enqueue = session_enqueue
  sources = character()
  local_mocked_bindings(session_enqueue = function(s, text, ..., source = "api_user") {
    sources <<- c(sources, source)
    enqueue(s, text, ..., source = source)
  })
  run = local_tracked(run_start(s, msg_user("go")), s)
  out = notices(with_interrupt_policy(function() run_wait(run), list(run), mode = "repl"))
  # one steer, from the menu; the tool resumed and the run went on to its end
  expect_identical(sources, "pause_menu")
  # the key under the menu's question, the text at its receipt's word (D-301)
  expect_identical(log$prompts, c(paste0("  ", person, " "), "steer> "))
  expect_identical(run$status, "idle")
  msgs = fake_requests(fake)[[2L]]$messages
  expect_identical(msg_text(msgs[[length(msgs)]]),
                   "The user sent this message while you were working: use mpg")
  # read at its receipt's word, the line read is the receipt: nothing is written again for it,
  # when it is sent or at the boundary
  expect_false(any(grepl("use mpg", out, fixed = TRUE)))
})

test_that("a block pasted at the pause menu's steer question is one steer (review round 1)", {
  local_project()
  local_gptr_options(unsafe_no_permissions = TRUE)
  off = gptr_register(gptr_tool("slow", "Test tool slow", execute = function(input, ctx) {
    fake_interrupt()
    "slow done"
  }))
  withr::defer(off())
  fake = local_fake_provider(list(fake_tool("slow"), "ack", "done"))
  s = session_new("fake/fake-1", "auto", home = new.env())
  local_menu_answers(c("s", "use mpg"))
  local_mocked_bindings(front_end = function() "rstudio")
  # a macOS terminal hands the rest of a paste over as lines waiting after the answer; the key
  # was typed, the steer pasted
  rd = new.env(parent = emptyenv())
  rd$left = c("and gear", "!file.create('x')")
  rd$n = 0L
  rd$waiting = function() {
    rd$n = rd$n + 1L
    if (rd$n < 2L) return(character())
    x = rd$left
    rd$left = character()
    x
  }
  local_mocked_bindings(console_repl_find = function() list(reader = rd))
  run = local_tracked(run_start(s, msg_user("go")), s)
  notices(with_interrupt_policy(function() run_wait(run), list(run), mode = "repl"))
  msgs = fake_requests(fake)[[2L]]$messages
  expect_identical(msg_text(msgs[[length(msgs)]]), paste(
    "The user sent this message while you were working: use mpg\nand gear\n!file.create('x')"))
  expect_identical(rd$left, character())
})

test_that("a block pasted at the pause menu's key question is no answer (review round 2)", {
  local_project()
  local_gptr_options(unsafe_no_permissions = TRUE)
  off = gptr_register(gptr_tool("slow", "Test tool slow", execute = function(input, ctx) {
    fake_interrupt()
    "slow done"
  }))
  withr::defer(off())
  fake = local_fake_provider(list(fake_tool("slow"), "done"))
  s = session_new("fake/fake-1", "auto", home = new.env())
  log = local_menu_answers(c("s", "c"))
  local_mocked_bindings(front_end = function() "rstudio")
  rd = new.env(parent = emptyenv())
  rd$left = "!file.create('x')"
  rd$waiting = function() {
    x = rd$left
    rd$left = character()
    x
  }
  kept = NULL
  queued = character()
  local_mocked_bindings(console_repl_find = function() list(reader = rd),
                        gptr_is_interactive = function() TRUE,
                        console_history_add = function(x) {
                          kept <<- x
                          TRUE
                        },
                        session_enqueue = function(s, text, ...) queued <<- c(queued, text))
  run = local_tracked(run_start(s, msg_user("go")), s)
  out = notices(with_interrupt_policy(function() run_wait(run), list(run), mode = "repl"))
  # the paste is asked again and kept in the history, never a steer or a follow-up
  expect_true(any(grepl("a pasted block is not an answer", out, fixed = TRUE)))
  expect_identical(kept, "s\n!file.create('x')")
  expect_length(log$prompts, 2L)
  texts = vapply(fake_requests(fake)[[2L]]$messages, msg_text, "")
  expect_false(any(grepl("file.create", texts, fixed = TRUE)))
  expect_length(queued, 0L)
  expect_identical(run$status, "idle")
})

test_that("an interrupt right behind the first still opens the pause menu (RStudio's Esc)", {
  skip_on_cran()
  skip_on_os("windows")
  skip_if_sigint_ignored()
  # RStudio sets R's interrupt flag for one Esc and again with the SIGINT it sends: the second,
  # pending as the menu's handler starts, would reach only the policy's abort
  log = local_menu_answers("c")
  write = console_write
  # the menu's first row is a point where R takes a pending interrupt
  local_mocked_bindings(console_write = function(...) {
    Sys.sleep(0)
    write(...)
  })
  pol = new.env(parent = emptyenv())
  pol$mode = "call"
  sent = FALSE
  makeActiveBinding("runs", function() {
    if (!sent) tools::pskill(Sys.getpid(), tools::SIGINT)
    sent <<- TRUE
    list()
  }, pol)
  cnd = structure(class = c("interrupt", "condition"), list(message = "", call = NULL))
  res = NULL
  err = notices({
    res = tryCatch(withRestarts(policy_menu(cnd, pol), resume = function() "resumed"),
                   interrupt = function(e) "aborted")
  })
  expect_identical(res, "resumed")
  expect_true(any(grepl("Paused", err, fixed = TRUE)))
  expect_length(log$prompts, 1L)
})

test_that("continue resumes the interrupted computation", {
  log = local_menu_answers("c")
  res = NULL
  err = notices({
    res = with_interrupt_policy(function() {
      fake_interrupt()
      "finished"
    }, list(), mode = "call")
  })
  expect_identical(res, "finished")
  # without a session only continue and abort; no notice says it continues
  expect_identical(err, c("", "  ? Paused", "    c continue - a abort"))
})

test_that("the pause menu is a console question: its keys under it, read at the chevron (D-243)", {
  s = policy_session()
  run = local_tracked(stand_in_run(), s)
  menu = function(answers = "c", runs = list(run), mode = "call") {
    log = local_menu_answers(answers)
    out = notices(with_interrupt_policy(function() fake_interrupt(), runs, mode = mode))
    list(out = out, prompts = log$prompts)
  }
  # a blank row, `? Paused` and under its text the keys as an approval's, read at the answer's
  # chevron under the question (D-301)
  keys = "    s steer - f follow-up - c continue - a abort - b background"
  m = menu()
  expect_identical(m$out, c("", "  ? Paused", keys))
  expect_identical(m$prompts, "  >> ")
  testthat::local_reproducible_output(width = 80, unicode = TRUE)
  m = menu()
  expect_identical(m$out[[3L]], gsub(" - ", " \u00b7 ", keys, fixed = TRUE))
  expect_identical(m$prompts, "  \u203a ")
  # at 60 columns the keys wrap between the options, a row never ending in the separator
  testthat::local_reproducible_output(width = 60, unicode = FALSE)
  expect_identical(menu()$out[-1L], c("  ? Paused",
                                      "    s steer - f follow-up - c continue - a abort",
                                      "    b background"))
  # at 256 colours ? is blue, the title and the keys bold, what they do dim
  testthat::local_reproducible_output(width = 80, unicode = TRUE)
  withr::local_options(cli.num_colors = 256L)
  sym = console_style()
  what = c(paste0(" ", c("steer", "follow-up", "continue", "abort"), " \u00b7 "), " background")
  expect_identical(menu()$out[2:3], c(
    paste0("  ", sym$blue("?"), " ", cli::style_bold("Paused")),
    paste0("    ", paste0(cli::style_bold(c("s", "f", "c", "a", "b")), sym$dim(what),
                          collapse = ""))
  ))
  # an answer other than a key or its word is kept in the history, never sent, and one dim row in
  # the console's terms says so and names the keys, bold; the menu reads again: text meant as a
  # steer never aborts (visual round 3: two sentences that repeated the title)
  local_abort_log()
  local_mocked_bindings(gptr_is_interactive = function() TRUE)
  kept = character()
  local_mocked_bindings(timestamp = function(stamp, ...) kept <<- c(kept, stamp),
                        .package = "utils")
  m = menu(c("add a legend", "continue"), mode = "repl")
  row = m$out[-(1:3)]
  expect_identical(cli::ansi_strip(row), "    not a key · kept in history ↑ · s, f, c or a")
  expect_true(startsWith(row, paste0("    ", sub("x.*$", "", sym$dim("x")), "not a key")))
  for (k in c("s", "f", "c", "a")) expect_match(row, cli::style_bold(k), fixed = TRUE)
  expect_length(m$prompts, 2L)
  expect_identical(kept, "add a legend")
  local_gptr_options(history = FALSE)
  m = menu(c("add a legend", "continue"), mode = "repl")
  expect_identical(cli::ansi_strip(m$out[[4L]]), "    not a key · s, f, c or a")
  expect_identical(kept, "add a legend")
  withr::local_options(cli.num_colors = 1L)
  # one title when more than one session is paused too, never a session id the person has not
  # seen (visual round 3)
  s2 = policy_session()
  run2 = local_tracked(stand_in_run("u0000run2"), s2)
  expect_identical(menu(runs = list(run, run2))$out[[2L]], "  ? Paused")
})

test_that("an abort at the pause menu takes the call's modes back before the run stops (Task 34)", {
  s = policy_session()
  run = local_tracked(stand_in_run(), s)
  local_abort_log()
  set = character()
  local_mocked_bindings(tty_modes = function(modes = "-g") {
    set <<- c(set, paste(modes, collapse = " "))
    "SAVED"
  })
  old = the$tty
  withr::defer(assign("tty", old, envir = the))
  for (answer in c("a", NA)) {
    the$tty = list2env(list(saved = "SAVED", set = "CALL"))
    set = character()
    local_menu_answers(answer)
    notices(with_interrupt_policy(function() fake_interrupt(), list(run), mode = "repl"))
    # the menu read in the saved modes, then the call's again: keys typed while the run stops are
    # not echoed
    expect_identical(set, c("SAVED", "CALL"), info = answer)
    expect_false(isTRUE(the$tty$asking), info = answer)
  }
})

test_that("steer and follow-up queue the text with source pause_menu (IC-55)", {
  s = policy_session()
  run = local_tracked(stand_in_run(), s)
  log = local_menu_answers(c("s", "use only mpg", "f", "then plot it"))
  res = NULL
  err = notices({
    res = with_interrupt_policy(function() {
      fake_interrupt()
      fake_interrupt()
      "done"
    }, list(run), mode = "call")
  })
  expect_identical(res, "done")
  q = session_data(s)$queue
  expect_identical(q$steer[[1L]]$text, "use only mpg")
  expect_identical(q$steer[[1L]]$source, "pause_menu")
  texts = vapply(q$follow_up, function(i) i$text, "")
  expect_true("then plot it" %in% texts)
  expect_true(any(grepl("s steer - f follow-up - c continue - a abort", err, fixed = TRUE)))
  # [s] and [f] read their text at their receipt's word, so the line read is the receipt, never
  # written again, and no question title stands above it (D-301)
  expect_identical(log$prompts, c("  >> ", "steer> ", "  >> ", "next> "))
  expect_false(any(err %in% c("  ? Steer", "  ? Follow-up")))
  expect_false(any(grepl("use only mpg|then plot it", err)))
  expect_false(any(grepl("[gptr] steering", err, fixed = TRUE) |
                     grepl("follow-up queued", err, fixed = TRUE)))
})

test_that("on a CLI route the pause menu's steer says it waits for the CLI's answer (P30 review)", {
  s = policy_session()
  run = local_tracked(stand_in_run(), s)
  live = session_live(s)
  live$run = list(model = list(type = "cli"))
  withr::defer(assign("run", NULL, envir = live))
  local_menu_answers(c("s", "use only mpg"))
  err = notices(with_interrupt_policy(function() {
    fake_interrupt()
    "done"
  }, list(run), mode = "call"))
  # under the line read at `steer> `, which is its receipt, the note alone
  expect_identical(sum(err == paste0(strrep(" ", 7L), "(after the CLI's answer)")), 1L)
  expect_false(any(grepl("use only mpg", err, fixed = TRUE)))
})

test_that("!code read at the pause menu's `steer> ` says it runs after the answer (P30 review)", {
  s = policy_session()
  run = local_tracked(stand_in_run(), s)
  rd = new.env(parent = emptyenv())
  rd$typed = character()
  local_mocked_bindings(console_repl_prompt = function() list(reader = rd))
  local_menu_answers(c("s", "!ls"))
  err = notices(with_interrupt_policy(function() {
    fake_interrupt()
    "done"
  }, list(run), mode = "call"))
  # the next prompt, as at the composer; one receipt, the note saying what `steer> ` did not
  expect_identical(rd$typed, "!ls")
  expect_identical(sum(err == paste0(strrep(" ", 7L), "(runs after this answer)")), 1L)
  expect_false(any(grepl("!ls", err, fixed = TRUE)))
})

test_that("the pause menu leaves the answer's held row to continue after it (visual review)", {
  s = policy_session()
  run = local_tracked(stand_in_run(), s)
  rec = console_record(list(run = run$id))
  local_menu_answers("c")
  out = notices({
    rec$md = render_markdown_stream(80L)
    rec$md$write("The heaviest cars, so part of this")
    with_interrupt_policy(function() fake_interrupt(), list(run), mode = "call")
    rec$md$write(" gap is the weight effect.\n")
    rec$md$finish()
  })
  # the sentence is whole, one row after the menu, never cut at the menu
  row = "The heaviest cars, so part of this gap is the weight effect."
  expect_identical(utils::tail(out, 1L), row)
  expect_true(which(out == "  ? Paused") < length(out))
})

test_that("in the console margin the menu's rows are an approval's, its prompt under them", {
  s = policy_session()
  run = local_tracked(stand_in_run(), s)
  local_gptr_options(verbose = 2L)
  withr::local_options(cli.dynamic = TRUE)
  log = local_menu_answers(c("s", "use only mpg"))
  err = notices(with_interrupt_policy(function() fake_interrupt(), list(run), mode = "call"))
  # the menu starts on a line of its own (a terminal may have echoed ^C); its [s] reads the text at
  # `steer> `, the receipt's word
  expect_identical(err, c("", "  ? Paused",
                          "    s steer - f follow-up - c continue - a abort - b background"))
  expect_identical(log$prompts, c("  >> ", "steer> "))
})

test_that("the pause menu says once that a T console's draft is kept (review)", {
  s = policy_session()
  run = local_tracked(stand_in_run(), s)
  log = local_menu_answers(c("s", "use only mpg"))
  rd = new.env(parent = emptyenv())
  rd$compose = list(draft = "and colour by gear")
  rd$waiting = function() character()
  local_mocked_bindings(console_repl_find = function() list(reader = rd))
  tty = the$tty
  the$tty = list(keys = TRUE)
  withr::defer(assign("tty", tty, envir = the))
  err = notices(with_interrupt_policy(function() fake_interrupt(), list(run), mode = "call"))
  # once: the [s] text right after it reads at `steer> ` (D-301)
  kept = "    -> draft kept, back after your answer - and colour by gear"
  expect_identical(err[2:4], c("  ? Paused",
                               "    s steer - f follow-up - c continue - a abort - b background",
                               kept))
  expect_identical(sum(err == kept), 1L)
})

test_that("the output of resumed code and its result stay one block below the menu (review)", {
  s = policy_session()
  run = local_tracked(stand_in_run(), s)
  rec = console_record(list(run = run$id))
  # an r call the person approved: its ask was the record's last block
  rec$last = "prompt"
  local_gptr_options(verbose = 2L)
  withr::local_options(cli.dynamic = TRUE)
  local_menu_answers("c")
  out = notices({
    # the menu opens inside the call's evaluation, a tool on the stack
    with_interrupt_policy(function() {
      .gptr_tool_run = run
      fake_interrupt()
    }, list(run), mode = "call")
    # the evaluator's tee writes the rest of the code's output with no block gap, then the result
    cat("    Min. 1st Qu.\n")
    console_gap(rec, "tool")
    cat("    done\n")
  })
  expect_identical(utils::tail(out, 4L), c(
    "    s steer - f follow-up - c continue - a abort - b background", "", "    Min. 1st Qu.",
    "    done"))
})

test_that("pause-menu text passes the input event with source steer", {
  s = policy_session()
  run = local_tracked(stand_in_run(), s)
  off = gptr_register(gptr_hook("input", function(event, ctx) {
    if (identical(event$source, "steer")) list(action = "transform", text = toupper(event$text))
  }))
  withr::defer(off())
  local_menu_answers(c("s", "use mpg"))
  notices(with_interrupt_policy(function() fake_interrupt(), list(run), mode = "call"))
  expect_identical(session_data(s)$queue$steer[[1L]]$text, "USE MPG")
})

test_that("abort in mode repl aborts the runs and returns NULL", {
  s = policy_session()
  run = local_tracked(stand_in_run(), s)
  aborted = local_abort_log()
  local_menu_answers("a")
  res = "not set"
  err = notices({
    res = with_interrupt_policy(function() {
      fake_interrupt()
      "not reached"
    }, list(run), mode = "repl")
  })
  expect_null(res)
  expect_identical(aborted$aborted, "u0000run1")
  expect_true("aborted - the session is kept" %in% err)
})

test_that("abort in mode call re-signals the interrupt so loops stop", {
  s = policy_session()
  run = local_tracked(stand_in_run(), s)
  aborted = local_abort_log()
  local_menu_answers("a")
  res = NULL
  notices({
    res = tryCatch(with_interrupt_policy(function() {
      fake_interrupt()
      "not reached"
    }, list(run), mode = "call"), interrupt = function(e) "outer handler saw it")
  })
  expect_identical(res, "outer handler saw it")
  expect_identical(aborted$aborted, "u0000run1")
})

test_that("a second Ctrl-C while the menu waits aborts", {
  s = policy_session()
  run = local_tracked(stand_in_run(), s)
  aborted = local_abort_log()
  second = function() {
    signalCondition(structure(class = c("interrupt", "condition"),
                              list(message = "", call = NULL)))
    "c"
  }
  local_menu_answers(list(second))
  res = "not set"
  notices({
    res = with_interrupt_policy(function() fake_interrupt(), list(run), mode = "repl")
  })
  expect_null(res)
  expect_identical(aborted$aborted, "u0000run1")
})

test_that("Ctrl-C at the pause menu's chevron ends the terminal's line (review)", {
  local_readline(character())
  local_live_console("T")
  out = written(function() expect_identical(console_ask(), NA_character_))
  expect_identical(out, "\n")
})

test_that("a key typed before the menu's chevron showed answers it; other text is kept (review)", {
  s = policy_session()
  run = local_tracked(stand_in_run(), s)
  local_menu_answers(character())
  local_mocked_bindings(gptr_is_interactive = function() TRUE)
  local_gptr_options(history = TRUE)
  # every line read too soon (a slow stty under load): a text that is no key is kept, never sent to
  # the agent; `s` answers; the steer's text is taken whenever it was typed
  rl = local_readline(c("use the median", "s", "and log it"), secs = 0.01)
  err = notices(with_interrupt_policy(function() fake_interrupt(), list(run), mode = "call"))
  expect_identical(rl$kept, "use the median")
  expect_true(kept_line("use the median") %in% err)
  q = session_data(s)$queue$steer
  expect_identical(vapply(q, function(i) i$text, ""), "and log it")
})

test_that("keys read with Ctrl-C answer the pause menu and its text question (steering review)", {
  rl = local_readline(character())
  keys = c("", "s", "f", "c", "a", "steer", "follow-up", "continue", "abort")
  acc = function(x) tolower(trimws(x)) %in% keys
  # the keys a T console's composer read after Ctrl-C (console_keys())
  ahead = function(tail, accept = acc) {
    rd = new.env(parent = emptyenv())
    rd$after_interrupt = tail
    x = NULL
    out = utils::capture.output({
      x = console_ahead(rd, accept)
    })
    list(x = x, out = out, rest = rd$after_interrupt)
  }
  sym = console_style()
  # an answer is echoed at the answer's chevron under the question, as readline leaves it
  answer = paste0("  ", sym$person, " s")
  expect_identical(ahead("s\r"), list(x = "s", out = answer, rest = ""))
  # a line that is no key is kept in the history, never sent; the key after it answers
  expect_identical(ahead("foo\rs\r"), list(x = "s", out = c(kept_line("foo"), answer), rest = ""))
  # the lines after the answer wait for the next question; [s]'s text question takes any line
  a = ahead("s\ruse the median\r")
  expect_identical(a[c("x", "rest")], list(x = "s", rest = "use the median\n"))
  expect_identical(ahead(a$rest, function(x) TRUE)$x, "use the median")
  # the edit keys act; an unterminated line waits for the question's read; Enter alone continues
  expect_identical(ahead("x\177s\r")$x, "s")
  expect_identical(ahead("s"), list(x = NULL, out = character(), rest = "s"))
  expect_identical(ahead("foo\ruse the med\177d"),
                   list(x = NULL, out = kept_line("foo"), rest = "use the med"))
  expect_identical(ahead("\r")$x, "")
  expect_identical(ahead(""), list(x = NULL, out = character(), rest = ""))
  expect_identical(rl$kept, c("foo", "foo"))
})

test_that("a line begun with Ctrl-C begins the answer the question reads (review)", {
  rl = local_readline(c("", "ian"))
  rd = new.env(parent = emptyenv())
  local_mocked_bindings(console_repl_find = function() list(reader = rd))
  sym = console_style()
  # Ctrl-C, then `s`, the Enter in a later read: the menu's answer is s, shown after the chevron
  rd$after_interrupt = "s"
  expect_identical(console_ask(function(x) x %in% c("", "s", "c")), "s")
  # `use the med` read with the Ctrl-C and `ian` typed later steer `use the median`
  rd$after_interrupt = "use the med"
  expect_identical(console_ask(function(x) TRUE, "steer> "), "use the median")
  expect_identical(rl$prompts, c(paste0("  ", sym$person, " s"), "steer> use the med"))
  expect_identical(rd$after_interrupt, "")
})

test_that("a line typed before the pause menu appeared never answers it (IC-75)", {
  local_mocked_bindings(gptr_is_interactive = function() TRUE)
  rl = local_readline(c("a", "c"), secs = c(0.01, 1))
  expect_identical(console_ask(), "c")
  expect_identical(rl$i, 2L)
})

test_that("the policy is abort-only where resuming is unverified (Rgui, Jupyter), not in R.app", {
  s = policy_session()
  run = local_tracked(stand_in_run(), s)
  aborted = local_abort_log()
  log = local_menu_answers("c")
  for (fe in c("rgui", "jupyter")) {
    local_mocked_bindings(front_end = function() fe)
    run$status = "streaming"
    res = "not set"
    notices({
      res = with_interrupt_policy(function() fake_interrupt(), list(run), mode = "repl")
    })
    expect_null(res)
  }
  expect_identical(log$prompts, character())
  expect_identical(aborted$aborted, rep("u0000run1", 2L))
  # R.app is front end rgui too; resuming there is verified (steering review)
  local_mocked_bindings(front_end = function() "rgui", platform_gui = function() "AQUA")
  expect_true(console_menu_available())
})

test_that("nested policies show one menu and the inner runs join the outer one", {
  s = policy_session()
  outer_run = local_tracked(stand_in_run("u0000run1"), s)
  inner_run = local_tracked(stand_in_run("u0000run2"), s)
  aborted = local_abort_log()
  log = local_menu_answers("a")
  box = new.env(parent = emptyenv())
  res = "not set"
  notices({
    res = with_interrupt_policy(function() {
      with_interrupt_policy(function() {
        box$seen = vapply(policy_find()$runs, function(r) r$id, "")
        fake_interrupt()
      }, list(inner_run), mode = "call")
    }, list(outer_run), mode = "repl")
  })
  expect_null(res)
  expect_identical(box$seen, c("u0000run1", "u0000run2"))
  expect_identical(log$prompts, "  >> ")
  expect_setequal(aborted$aborted, c("u0000run1", "u0000run2"))
})

test_that("[b]ackground hands a foreground run to bg.register (P21) and resumes", {
  s = policy_session()
  run = local_tracked(stand_in_run(), s)
  old = the$services
  withr::defer({
    the$services = old
  })
  got = new.env(parent = emptyenv())
  ext_service_set("bg.register", function(session) {
    got$session = session
    invisible(session)
  }, provided_by = "test")
  local_menu_answers("b")
  res = NULL
  err = notices({
    res = with_interrupt_policy(function() {
      fake_interrupt()
      "kept running"
    }, list(run), mode = "call")
  })
  expect_identical(res, "kept running")
  expect_identical(got$session, s)
  expect_true(any(grepl("b background", err, fixed = TRUE)))
  # dim rows in the menu's words, the service's notice one of their terms (visual round 3), and
  # the blank row before the prompt
  ext_service_set("bg.register", function(session) {
    gptr_inform("Background sessions are experimental (?\"gptr-background\").", "notice")
    invisible(session)
  }, provided_by = "test")
  local_menu_answers("b")
  local_gptr_options(quiet = FALSE)
  withr::local_options(cli.num_colors = 256L)
  # the answer's cut row closes it right after the menu, then the status rows as one block of
  # their own
  local_mocked_bindings(console_render_pause = function() console_write("  the answer's cut..."))
  err = notices(with_interrupt_policy(function() fake_interrupt(), list(run), mode = "call"))
  dim = console_style()$dim
  # at R's prompt the call alone: `!!` is the chat prompt's R code, a double negation here
  expect_identical(utils::tail(err, 5L), c(
    "  the answer's cut...", "", dim("  in the background (experimental, ?\"gptr-background\")"),
    dim("  gptr::gptr_wait(gptr::gptr_last()) continues it here"), ""))
  local({
    # a call under the chat (a prompt's, or its `!` code's) returns to its prompt, which takes `!!`
    local_mocked_bindings(console_repl_find = function() new.env())
    local_menu_answers("b")
    err = notices(with_interrupt_policy(function() fake_interrupt(), list(run), mode = "call"))
    expect_identical(utils::tail(err, 2L), c(
      dim("  !!gptr::gptr_wait(gptr::gptr_last()) continues it here"), ""))
  })
  expect_false(any(grepl("Background sessions", err, fixed = TRUE)))
  expect_false(any(grepl("[gptr]", err, fixed = TRUE)))
  withr::local_options(cli.num_colors = 1L)
  local_menu_answers(c("b", "c"))
  err = notices(with_interrupt_policy(function() fake_interrupt(), list(run), mode = "repl"))
  expect_false(any(grepl("b background", err, fixed = TRUE)))
})

test_that("[b] keeps the REPL's held lines and draft in the history, not sent (steering review)", {
  s = policy_session()
  run = local_tracked(stand_in_run(), s)
  old = the$services
  withr::defer({
    the$services = old
  })
  ext_service_set("bg.register", function(session) invisible(session), provided_by = "test")
  rd = new.env(parent = emptyenv())
  rd$typed = "summarise after"
  rd$compose = list(draft = "a draft")
  rd$waiting = function() character()
  rs = new.env(parent = emptyenv())
  rs$reader = rd
  local_mocked_bindings(console_repl_prompt = function() rs, console_repl_find = function() rs)
  local_gptr_options(history = TRUE)
  kept = character()
  local_mocked_bindings(timestamp = function(stamp, ...) kept <<- c(kept, stamp),
                        .package = "utils")
  local_menu_answers("b")
  err = notices(with_interrupt_policy(function() fake_interrupt(), list(run), mode = "call"))
  expect_identical(kept, c("summarise after", "a draft"))
  # listed once, after the menu's last row and before the blank row above the prompt
  expect_identical(utils::tail(err, 3L), c(
    "  in the background - !!gptr::gptr_wait(gptr::gptr_last()) continues it here",
    kept_line(c("summarise after", "a draft")), ""))
  expect_identical(rd$typed, character())
  expect_null(rd$compose)
  # nothing reaches the session: its queue holds the deferred prompt only
  q = session_data(s)$queue
  expect_identical(vapply(c(q$steer, q$follow_up), function(it) it$text, ""), "hello")
  # with nothing held there is no list
  rd$compose = list(draft = "")
  local_menu_answers("b")
  err = notices(with_interrupt_policy(function() fake_interrupt(), list(run), mode = "call"))
  expect_false(any(grepl("kept in history", err, fixed = TRUE)))
  expect_identical(kept, c("summarise after", "a draft"))
})

test_that("a steer typed while a tool runs is queued once no tool is on the stack", {
  s = policy_session()
  tool_run = stand_in_run("u0000tool")
  local({
    local_mocked_bindings(run_current = function() tool_run)
    notices(policy_enqueue(s, "after the tool", "steer"))
    expect_length(session_data(s)$queue$steer, 0L)
  })
  reactor_pump(until = function() length(session_data(s)$queue$steer) > 0L, slice_ms = 10L,
               timeout = 5)
  expect_identical(session_data(s)$queue$steer[[1L]]$text, "after the tool")
  expect_identical(session_data(s)$queue$steer[[1L]]$source, "pause_menu")
})

test_that("a steer typed while a tool runs reaches the request after the tool result", {
  local_project()
  local_gptr_options(unsafe_no_permissions = TRUE)
  off = gptr_register(gptr_tool("slow", "Test tool slow", execute = function(input, ctx) {
    fake_interrupt()
    "slow done"
  }))
  withr::defer(off())
  fake = local_fake_provider(list(fake_tool("slow"), "ack", "done"))
  s = session_new("fake/fake-1", "auto", home = new.env())
  local_menu_answers(c("s", "use mpg"))
  run = local_tracked(run_start(s, msg_user("go")), s)
  notices(with_interrupt_policy(function() run_wait(run), list(run), mode = "call"))
  msgs = fake_requests(fake)[[2L]]$messages
  expect_identical(msgs[[length(msgs)]]$role, "operator")
  expect_match(json_encode(msgs[[length(msgs)]]), "use mpg", fixed = TRUE)
})

test_that("an r call the pause menu resumed returns its output, then the steer (steering review)", {
  local_project()
  local_gptr_options(unsafe_no_permissions = TRUE)
  code = paste0("invisible(withRestarts(signalCondition(structure(class = c('interrupt', ",
                "'condition'), list())), resume = function() NULL))\n1 + 1")
  fake = local_fake_provider(list(fake_tool("r", code = code), "ack", "done"))
  s = session_new("fake/fake-1", "auto", home = new.env())
  local_menu_answers(c("s", "use mpg"))
  run = local_tracked(run_start(s, msg_user("go")), s)
  notices(with_interrupt_policy(function() run_wait(run), list(run), mode = "call"))
  msgs = fake_requests(fake)[[2L]]$messages
  n = length(msgs)
  # the code ran to its end, so the model reads its output, never an interrupt, then the relay
  expect_identical(msgs[[n - 1L]]$role, "tool_result")
  expect_match(json_encode(msgs[[n - 1L]]), "[1] 2", fixed = TRUE)
  expect_no_match(json_encode(msgs[[n - 1L]]), "interrupted", fixed = TRUE)
  expect_identical(msgs[[n]]$role, "operator")
  expect_match(json_encode(msgs[[n]]), "use mpg", fixed = TRUE)
})

test_that("a steer typed in a tool and then aborted is kept in the history, never sent later", {
  local_project()
  local_gptr_options(unsafe_no_permissions = TRUE, history = TRUE)
  local_mocked_bindings(gptr_is_interactive = function() TRUE)
  kept = character()
  local_mocked_bindings(timestamp = function(stamp, ...) kept <<- c(kept, stamp),
                        .package = "utils")
  off = gptr_register(gptr_tool("slow", "Test tool slow", execute = function(input, ctx) {
    fake_interrupt()
    fake_interrupt()
    "slow done"
  }))
  withr::defer(off())
  fake = local_fake_provider(list(fake_tool("slow"), "done", "done"))
  s = session_new("fake/fake-1", "auto", home = new.env())
  local_menu_answers(c("s", "use mpg", "a"))
  run = local_tracked(run_start(s, msg_user("go")), s)
  err = notices({
    with_interrupt_policy(function() run_wait(run), list(run), mode = "repl")
    run_wait(run_start(s, msg_user("an unrelated prompt")))
  })
  expect_identical(run$status, "aborted")
  expect_identical(kept, "use mpg")
  expect_identical(sum(grepl(kept_line("use mpg"), err, fixed = TRUE)), 1L)
  expect_length(session_data(s)$queue$steer, 0L)
  reqs = fake_requests(fake)
  expect_no_match(json_encode(reqs[[length(reqs)]]$messages), "use mpg", fixed = TRUE)
})

test_that("outside an interactive R a steer the run did not take stays queued, unlisted (D-242)", {
  local_project()
  local_gptr_options(history = TRUE)
  kept = character()
  local_mocked_bindings(timestamp = function(stamp, ...) kept <<- c(kept, stamp),
                        .package = "utils")
  fake = local_fake_provider(list(list(error = "bad request", status = 400L, delay = 0.3)))
  s = session_new("fake/fake-1", "auto", home = new.env())
  run = local_tracked(run_start(s, msg_user("go")), s)
  reactor_timer(at = reactor_now() + 0.1, fn = function() gptr_steer(s, "please also check units"))
  err = notices(run_wait(run))
  expect_identical(run$status, "error")
  # Rscript, knitr and API users have no history: the steer waits for the session's next run
  expect_identical(vapply(session_data(s)$queue$steer, function(it) it$text, ""),
                   "please also check units")
  expect_identical(kept, character())
  expect_false(any(grepl("kept in history", err, fixed = TRUE)))
})

test_that("a steer typed in a tool that pumps the reactor reaches the next request", {
  local_project()
  local_gptr_options(unsafe_no_permissions = TRUE)
  off = gptr_register(gptr_tool("slow", "Test tool slow", execute = function(input, ctx) {
    fake_interrupt()
    reactor_pump(slice_ms = 1L, allow_runs = character(), timeout = 0.001)
    "slow done"
  }))
  withr::defer(off())
  fake = local_fake_provider(list(fake_tool("slow"), "ack", "done"))
  s = session_new("fake/fake-1", "auto", home = new.env())
  # the tool_execution_end hook of builtin:console (Task 7); the steer is queued when it returns
  box = new.env(parent = emptyenv())
  off_hook = gptr_register(gptr_hook("tool_execution_end", function(event, ctx) {
    console_on_tool_end(event, ctx)
    box$queued = length(session_data(s)$queue$steer)
    NULL
  }))
  withr::defer(off_hook())
  local_menu_answers(c("s", "use mpg"))
  run = local_tracked(run_start(s, msg_user("go")), s)
  notices(with_interrupt_policy(function() run_wait(run), list(run), mode = "call"))
  expect_identical(box$queued, 1L)
  msgs = fake_requests(fake)[[2L]]$messages
  expect_identical(msgs[[length(msgs)]]$role, "operator")
  expect_match(json_encode(msgs[[length(msgs)]]), "use mpg", fixed = TRUE)
})

test_that("a [b]ackground refusal is a notice and the menu asks again", {
  s = policy_session()
  run = local_tracked(stand_in_run(), s)
  old = the$services
  withr::defer({
    the$services = old
  })
  ext_service_set("bg.register", function(session) {
    gptr_abort("Background sessions need the 'later' package.", "missing_package")
  }, provided_by = "test")
  log = local_menu_answers(c("b", "c"))
  res = NULL
  err = notices({
    res = with_interrupt_policy(function() {
      fake_interrupt()
      "kept running"
    }, list(run), mode = "call")
  })
  expect_identical(res, "kept running")
  expect_true(any(startsWith(err, "  cannot run in the background - Background sessions need")))
  expect_false(any(grepl("[gptr]", err, fixed = TRUE)))
  expect_identical(log$prompts, c("  >> ", "  >> "))
})

test_that("the policy is the console.interrupt_policy service of builtin:console", {
  expect_identical(the$services[["console.interrupt_policy"]]$provided_by, "P14")
  expect_identical(the$services[["console.interrupt_policy"]]$builtin, "console")
  expect_identical(names(formals(the$services[["console.interrupt_policy"]]$fun)),
                   c("expr_fun", "runs", "mode"))
})

# ---------------------------------------------------------------- Task 7: INFRA-03 (real SIGINTs)

# Drives an interactive R child through processx like a user at a terminal (report 18 A.8
# e2_driver.R): reads its merged stdout/stderr, waits for markers, sends lines; a wait is an
# expectation, and a failed one shows the child's whole output
infra03_driver = function(p) {
  st = new.env(parent = emptyenv())
  st$out = ""
  st$seen = 0L
  pump = function(ms = 200L) {
    p$poll_io(ms)
    x = p$read_output()
    if (nzchar(x)) st$out = paste0(st$out, x)
    invisible(NULL)
  }
  st$wait_for = function(pattern, timeout = 30) {
    deadline = Sys.time() + timeout
    repeat {
      pump()
      rest = substring(st$out, st$seen + 1L)
      pos = regexpr(pattern, rest, fixed = TRUE)
      if (pos > 0L) {
        st$seen = st$seen + pos + nchar(pattern) - 1L
        return(testthat::succeed())
      }
      if (!p$is_alive() || Sys.time() > deadline) {
        return(testthat::fail(paste0("No '", pattern, "' in the child's output:\n", st$out)))
      }
    }
  }
  # an answer goes 0.2 s after its chevron: a line read sooner counts as typed ahead (IC-75)
  st$send = function(x) {
    Sys.sleep(0.2)
    p$write_input(paste0(x, "\n"))
  }
  st$has = function(pattern) grepl(pattern, st$out, fixed = TRUE)
  st$value = function(key) {
    m = regmatches(st$out, regexpr(paste0(key, "\\[[^]]*\\]"), st$out))
    if (!length(m)) return(NA_character_)
    sub("\\]$", "", sub(paste0("^", key, "\\["), "", m))
  }
  st
}

# The child script: loads gptr (tracemem_loader(), P01), defines one function per scenario
infra03_child = function(providers) {
  c(
    tracemem_loader(),
    paste0("options(gptr.interactive = TRUE, gptr.verbose = 2L, gptr.record = 'off', ",
           "cli.num_colors = 1L)"),
    sprintf("prov = readRDS('%s')", providers),
    "e = new.env(parent = globalenv())",
    "msg_texts = function(msgs) vapply(msgs, function(m) {",
    "  paste(vapply(Filter(function(b) identical(b$type, 'text'), m$content),",
    "               function(b) b$text, ''), collapse = '')",
    "}, '')",
    "step_ttft = function() {",
    "  s = peter('first', model = prov$ttft, envir = e, mode = auto)",
    "  cat('STATUS-TTFT', s$status, '\\n')",
    "}",
    "step_tool = function() {",
    "  fake = gptr_fake_provider(list(",
    "    list(tool = 'r', input = list(code = 'Sys.sleep(3); 1')), 'after the tool'))",
    "  peter('tool', model = fake, envir = e, mode = auto)",
    "  req = fake$log$requests[[2L]]$messages",
    "  roles = vapply(req, function(m) m$role, '')",
    "  steer = which(grepl('use base R only', msg_texts(req), fixed = TRUE))",
    "  tool = which(roles == 'tool_result')",
    "  ok = length(steer) == 1L && length(tool) >= 1L && steer[[1L]] > tool[[1L]]",
    "  cat('STEER-AFTER-TOOL', ok, '\\n')",
    "}",
    "step_abort = function() {",
    "  res = tryCatch(peter('stream', model = prov$stream, envir = e, mode = auto),",
    "                 interrupt = function(i) 'INTERRUPTED')",
    "  s = gptr_last()",
    "  m = s$messages[[length(s$messages)]]",
    "  cat('STOP', m$stop_reason, '\\n')",
    "  cat('PARTIAL[', msg_texts(list(m)), ']\\n', sep = '')",
    "  cat('ABORT-DONE', identical(res, 'INTERRUPTED'), '\\n')",
    "}",
    "cat('CHILD READY\\n')"
  )
}

test_that("INFRA-03: real SIGINTs continue, steer and abort runs (acceptance 5)", {
  skip_on_cran()
  skip_on_os("windows")
  skip_if_not(identical(Sys.getenv("CI"), "true"), "INFRA-03 drives an interactive R on CI")
  skip_if_sigint_ignored()
  ttft = local_mock_server("ttft", delay = 3, n = 4L, interval = 0.05)
  stream = local_mock_server("stream", n = 40L, interval = 0.25)
  dir = withr::local_tempdir("gptr-infra03-")
  dir.create(file.path(dir, ".gptr"))  # a project that keeps its sessions, so peter() says nothing
  providers = file.path(dir, "providers.rds")
  saveRDS(list(ttft = ttft$provider, stream = stream$provider), providers)
  child = file.path(dir, "child.R")
  writeLines(infra03_child(normalizePath(providers, winslash = "/")), child)
  # a complete environment (processx rejects NA, IC-60) without the IDE variables that would
  # make front_end() report RStudio, Positron, VS Code or Jupyter (abort-only, no menu)
  env = unclass(Sys.getenv())
  env = env[!names(env) %in% c("RSTUDIO", "POSITRON", "TERM_PROGRAM", "JPY_SESSION_NAME",
                               "QUARTO_DOCUMENT_PATH", "QUARTO_DOCUMENT_FILE")]
  env[["GPTR_PROJECT_ROOT"]] = dir
  env[["TERM"]] = "xterm"
  env[["LANG"]] = "en_US.UTF-8"
  env[["R_LIBS"]] = paste(.libPaths(), collapse = .Platform$path.sep)
  # `R --interactive`, not rscript_path(): only R reads its console from a pipe interactively
  # (report 18 A.8); an absolute path, so R CMD check's dummy `R` on PATH is never used (IC-60)
  p = processx::process$new(file.path(R.home("bin"), "R"),
                            c("--vanilla", "--interactive", "--quiet", "--no-echo"),
                            stdin = "|", stdout = "|", stderr = "2>&1", env = env,
                            cleanup = TRUE)
  withr::defer(if (p$is_alive()) p$kill())
  drv = infra03_driver(p)
  p$write_input(sprintf("source('%s')\n", normalizePath(child, winslash = "/")))
  drv$wait_for("CHILD READY", timeout = 120)

  # 1. SIGINT once the mock holds the request (3 s to the first byte), then [c]ontinue: the
  # request completes
  drv$send("step_ttft()")
  deadline = Sys.time() + 30
  while (!nrow(ttft$log()) && Sys.time() < deadline) Sys.sleep(0.05)
  expect_identical(nrow(ttft$log()), 1L)
  p$interrupt()
  drv$wait_for("Paused")
  drv$wait_for(pty_asked())
  drv$send("c")
  drv$wait_for("STATUS-TTFT idle")
  expect_true(drv$has("tok04"))

  # 2. SIGINT while a tool runs, then [s]teer, its text read at `steer> ` (D-303): the steer
  # arrives after the tool result
  drv$send("step_tool()")
  drv$wait_for("Sys.sleep(3)")
  Sys.sleep(0.5)
  p$interrupt()
  drv$wait_for("Paused")
  drv$wait_for(pty_asked())
  drv$send("s")
  drv$wait_for("steer> ")
  drv$send("use base R only")
  drv$wait_for("STEER-AFTER-TOOL TRUE")

  # 3. SIGINT mid-stream, then [a]bort: the socket closes and the partial is what arrived
  drv$send("step_abort()")
  drv$wait_for("tok03")
  p$interrupt()
  drv$wait_for("Paused")
  drv$wait_for(pty_asked())
  drv$send("a")
  drv$wait_for("ABORT-DONE TRUE")
  expect_true(drv$has("STOP aborted"))
  partial = drv$value("PARTIAL")
  full = paste(sprintf("tok%02d ", 1:40), collapse = "")
  expect_true(nzchar(partial))
  expect_true(startsWith(full, partial))
  expect_lt(nchar(partial), nchar(full))
  deadline = Sys.time() + 15
  closed = FALSE
  while (!closed && Sys.time() < deadline) {
    closed = any(stream$log()$disconnected %in% TRUE)
    if (!closed) Sys.sleep(0.25)
  }
  expect_true(closed)
  p$write_input("q('no')\n")
})
