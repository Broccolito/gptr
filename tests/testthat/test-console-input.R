# tests/testthat/test-console-input.R -- the composer of a terminal console (P28; IC-76, D-243):
# its pure key machine.

# console_compose() on `chars` from the draft `draft` at time `now`; the completer knows a few
# full words and offers those starting with the trigger word
compose = function(chars, draft = "", now = 0, enter_kind = "steer", state = list(draft = draft),
                   paste = FALSE) {
  words = c("@mtcars", "@mtcars_copy", "/mode", "/model", "mtcars_copy", "peter$send")
  complete = function(line, end) {
    word = console_trigger(substr(line, 1L, end))
    words[startsWith(words, word)]
  }
  console_compose(state, chars, now, enter_kind, complete, paste)
}

# Each case: the keys, the draft before, the draft after and the action; a difference names its
# case as 'draft + keys'
expect_keys = function(cases, enter_kind = "steer", paste = FALSE) {
  got = lapply(cases, function(x) {
    r = compose(x[[1L]], x[[2L]], enter_kind = enter_kind, paste = paste)
    list(r$state$draft, r$action)
  })
  names(got) = vapply(cases, function(x) encodeString(paste0(x[[2L]], " + ", x[[1L]])), "")
  expect_identical(got, stats::setNames(lapply(cases, `[`, 3:4), names(got)))
}

sent = function(kind, text) list(type = "send", kind = kind, text = text)

test_that("printable text is added at the draft's end; DEL, BS, Ctrl-U and Ctrl-W edit it", {
  expect_keys(list(
    list("use base R", "", "use base R", NULL),
    list("x", "use base R", "use base Rx", NULL),
    list("\177", "use base Rx", "use base R", NULL),
    list("\b", "use base Rx", "use base R", NULL),
    list("\177", "", "", NULL),
    list("\025", "use base R", "", NULL),
    list("\027", "use base R  ", "use base ", NULL),
    list("\027", "and plot it", "and plot ", NULL),
    list("typo\177\177\177\177ok", "", "ok", NULL)
  ))
})

test_that("a key is one character: UTF-8 and wide characters", {
  expect_keys(list(
    list("café", "", "café", NULL),
    list("\177", "café", "caf", NULL),
    list("数据", "plot ", "plot 数据", NULL),
    list("\177", "plot 数据", "plot 数", NULL),
    list("\027", "plot 数据", "plot ", NULL),
    list("\r", "plot 数据", "", sent("steer", "plot 数据"))
  ))
})

test_that("cursor keys and other sequences are dropped up to their final byte", {
  expect_keys(list(
    list("\033[D", "abc", "abc", NULL),
    list("\033[C", "abc", "abc", NULL),
    list("\033OH", "abc", "abc", NULL),
    list("\033[1;5C", "abc", "abc", NULL),
    list("\033[15~", "abc", "abc", NULL),
    list("\033b", "abc", "abc", NULL),
    list("\001\005\004", "abc", "abc", NULL),
    list("ab\033[Dc", "", "abc", NULL),
    list(paste0("\033", "é"), "", "é", NULL),
    # a terminal's late answers to the background probe are never typed text (review of Tasks 22-27)
    list("h\033]11;rgb:ffff/ffff/ffff\033\\i\033[?62;22c", "", "hi", NULL),
    list("\033]11;rgb:1c1c/1c1c/1c1c\a", "hi", "hi", NULL)
  ))
})

test_that("an escape sequence cut short is held for 50 ms, then dropped", {
  esc = compose("\033", "abc", now = 0)
  expect_identical(esc$state$draft, "abc")
  expect_identical(esc$state$esc, "\033")
  expect_null(esc$action)
  # completed in time: a cursor key, dropped
  r = compose("[D", state = esc$state, now = 0.01)
  expect_identical(r$state[c("draft", "esc")], list(draft = "abc", esc = ""))
  # still incomplete at 40 ms: held from the time its first byte came
  csi = compose("[1;", state = esc$state, now = 0.04)
  expect_identical(csi$state$esc, "\033[1;")
  expect_identical(csi$state$t, 0)
  r = compose("5C", state = csi$state, now = 0.045)
  expect_identical(r$state[c("draft", "esc")], list(draft = "abc", esc = ""))
  # its rest at 1 s is typed, the sequence dropped
  expect_identical(compose("5C", state = csi$state, now = 1)$state$draft, "abc5C")
  # at 60 ms a lone Esc is dropped: the next key is text, not part of a sequence
  r = compose("", state = esc$state, now = 0.06)
  expect_identical(r$state[c("draft", "esc")], list(draft = "abc", esc = ""))
  r = compose("d", state = esc$state, now = 0.06)
  expect_identical(r$state[c("draft", "esc")], list(draft = "abcd", esc = ""))
  r = compose("[A", state = compose("\033", now = 0)$state, now = 0.06)
  expect_identical(r$state$draft, "[A")
  expect_null(r$action)
  # a batch ending in a new sequence holds it from now
  r = compose("x\033[", "abc", now = 1)
  expect_identical(r$state, list(draft = "abcx", esc = "\033[", t = 1, bracket = FALSE))
})

test_that("Up on an empty draft takes back; as a batch of its own or its end (review)", {
  back = list(type = "take_back")
  expect_keys(list(
    list("\033[A", "", "", back),
    list("\033OA", "", "", back),
    list("\033[A", "abc", "abc", NULL),
    list("\033[Ax", "", "x", NULL),
    list("\033[A\033[A", "", "", back),
    # a batch ending in Up, as console_keys() cuts typed keys: Ctrl-U, then Up; after a newline
    # it is dropped, as console_keys() cuts it off first
    list("\025\033[A", "x", "", back),
    list("x\n\033[A", "", "", sent("steer", "x"))
  ))
  r = compose("[A", state = compose("\033", now = 0)$state, now = 0.01)
  expect_identical(r$action, back)
})

test_that("Enter sends the draft; a batch holding newlines is one message (the paste rule)", {
  expect_keys(list(
    list("\r", "use base R", "", sent("steer", "use base R")),
    list("\n", "use base R", "", sent("steer", "use base R")),
    list("\r", "", "", NULL),
    list("\r", "   ", "", NULL),
    list("b\nc", "a", "c", sent("steer", "ab")),
    list("line 1\nline 2\n", "", "", sent("steer", "line 1\nline 2")),
    list("x = 1\r\ny = 2\rz", "", "z", sent("steer", "x = 1\ny = 2")),
    list("a\tb\n", "", "", sent("steer", "a\tb")),
    list("abc\n\177", "", "", sent("steer", "abc")),
    list("typo\025fixed\n", "", "", sent("steer", "fixed"))
  ))
  expect_keys(list(
    list("\r", "use base R", "", sent("follow_up", "use base R")),
    list("a\nb", "", "b", sent("follow_up", "a"))
  ), enter_kind = "follow_up")
})

test_that("a batch read on the polling beat that ends in text is a paste: one draft (review)", {
  expect_keys(list(
    list("a\rb\rc", "", "a\nb\nc", NULL),
    list("a\rb\rc\r", "", "", sent("steer", "a\nb\nc")),
    list("tail of\rtwo lines", "abc ", "abc tail of\ntwo lines", NULL),
    list("abc\n\177", "", "", sent("steer", "abc")),
    list("\nabc\ndef", "", "abc\ndef", NULL),
    list("!x = 1\ny = 2", "", "!x = 1\ny = 2", NULL),
    list("\r", "!x = 1\ny = 2", "", sent("follow_up", "!x = 1\ny = 2")),
    list("\r", "one\ntwo", "", sent("steer", "one\ntwo"))
  ), paste = TRUE)
})

test_that("a bracketed paste is text: its newlines stay and its keys do not act (D-263)", {
  cases = list(
    list("\033[200~a\rb\rc\r\033[201~", "", "a\nb\nc\n", NULL),
    list("\033[200~two\rlines\033[201~\r", "abc ", "abc two\nlines\n", NULL),
    list("x\r\033[200~p\rq\033[201~", "", "p\nq", sent("steer", "x")),
    list("\033[200~\r\rfoo\033[201~", "", "foo", NULL),
    list("\033[200~/mode\033[201~\r", "", "/mode\n", NULL),
    # keys before the markers are typed, also on the polling beat; a newline after a paste's
    # end in its read is text, so only a later Enter sends
    list("\033[200~a\rb\033[201~\rc", "", "a\nb\nc", NULL),
    list("\033[200~@mt\t", "", "@mt\t", NULL)
  )
  expect_keys(cases)
  expect_keys(cases, paste = TRUE)
})

test_that("pasted text holding an end marker cannot send what follows it (review round 1)", {
  # a terminal that does not filter pastes lets the text hold the markers
  expect_keys(list(
    list("\033[200~\033[201~\r!file.create('X')\r\033[201~", "", "!file.create('X')\n", NULL),
    list("\033[200~early\033[201~\rmore\r\033[200~x\033[201~", "", "early\nmore\nx", NULL)
  ))
  r = compose("\r", state = compose("\033[200~early\033[201~\rmore\033[201~")$state)
  expect_identical(r$action, sent("steer", "early\nmore"))
})

test_that("a lone end marker ends a paste: the text before it is pasted (review round 3)", {
  # the rest of a paste after a read that ended at an end marker its text holds, then the
  # terminal's own end marker
  expect_keys(list(
    list("\r!file.create('X')\r\033[201~", "early", "early\n!file.create('X')\n", NULL),
    list("\r!file.create('X')\r\033[201~", "", "!file.create('X')\n", NULL)
  ))
  r = compose("\r!cat(1)\r\033[201~", state = compose("\033[200~x\033[201~")$state, now = 1)
  expect_null(r$action)
  expect_identical(r$state$draft, "x\n!cat(1)\n")
  expect_identical(compose("\r", state = r$state, now = 2)$action, sent("steer", "x\n!cat(1)\n"))
})

test_that("a bracketed paste spans reads; its end marker is held however late (D-263)", {
  r = compose("\033[A", state = compose("\033[200~", now = 0)$state, now = 1)
  expect_null(r$action)
  r = compose("\033[200~one\rtw", now = 0)
  expect_true(r$state$bracket)
  expect_identical(r$state$draft, "one\ntw")
  expect_null(r$action)
  r = compose("o\t", state = r$state, now = 5)
  expect_identical(r$state$draft, "one\ntwo\t")
  expect_null(r$action)
  r = compose("\r\033[20", state = r$state, now = 10)
  expect_identical(r$state$esc, "\033[20")
  r = compose("1~", state = r$state, now = 20)
  expect_identical(r$state[c("draft", "esc", "bracket")],
                   list(draft = "one\ntwo\t\n", esc = "", bracket = FALSE))
  r = compose("\r", state = r$state, now = 20)
  expect_identical(r$action, sent("steer", "one\ntwo\t\n"))
  # after the paste a lone Esc is dropped after 50 ms again
  r = compose("\033", state = r$state, now = 21)
  expect_identical(compose("x", state = r$state, now = 21.1)$state$draft, "x")
})

test_that("a marker cut at a read's end joins its rest however late (D-263)", {
  for (cut in c("\033", "\033[", "\033[20")) {
    rest = paste0(substring("\033[200~", nchar(cut) + 1L), "a\rb")
    r = compose(rest, state = compose(cut, "x", now = 0)$state, now = 1)
    expect_null(r$action)
    expect_identical(r$state[c("draft", "esc", "bracket")],
                     list(draft = "xa\nb", esc = "", bracket = TRUE))
  }
  # cut at every byte, each read a second after the last: held while a marker may still follow
  r = compose("\033", "x", now = 0)
  for (i in 2:6) r = compose(substr("\033[200~", i, i), state = r$state, now = i)
  r = compose("a\rb", state = r$state, now = 7)
  expect_identical(r$state[c("draft", "esc", "bracket")],
                   list(draft = "xa\nb", esc = "", bracket = TRUE))
  # FIX-28's probe: cut after the Esc and after `[2`, read 1 s and 10 ms later
  r = compose("[2", state = compose("\033", now = 0)$state, now = 1)
  expect_identical(r$state[c("draft", "esc", "t")], list(draft = "", esc = "\033[2", t = 0))
  r = compose("00~a\rb", state = r$state, now = 1.01)
  expect_null(r$action)
  expect_identical(r$state[c("draft", "esc", "bracket")],
                   list(draft = "a\nb", esc = "", bracket = TRUE))
  # once no marker can follow, a late start is a lone Esc, dropped, and keys typed
  r = compose("[2", state = compose("\033", now = 0)$state, now = 1)
  expect_identical(compose("x", state = r$state, now = 2)$state$draft, "[2x")
  expect_identical(compose("\r", state = r$state, now = 2)$action, sent("steer", "[2"))
  r = compose("[", state = compose("\033", "a", now = 0)$state, now = 1)
  expect_identical(r$state[c("draft", "esc")], list(draft = "a", esc = "\033["))
  expect_identical(compose("1, 2]", state = r$state, now = 2)$state$draft, "a[1, 2]")
})

test_that("Esc then Tab, or a cut sequence then Up, in one read is the key (FIX-28)", {
  expect_keys(list(
    list("\033\t", "use base", "", sent("follow_up", "use base")),
    list("\033[\033[A", "", "", list(type = "take_back")),
    list("\033O\t", "x", "", sent("follow_up", "x"))
  ))
  expect_identical(compose("\t", state = compose("\033", "x", now = 0)$state, now = 0.01)$action,
                   sent("follow_up", "x"))
})

test_that("a Tab after a bracketed paste in one read is the key: its newlines are text (FIX-34)", {
  cases = list(
    list("\033[200~summarise it\rin two lines\033[201~\t", "", "",
         sent("follow_up", "summarise it\nin two lines")),
    list("\033[200~@mt\rx\033[201~\t", "use ", "", sent("follow_up", "use @mt\nx")),
    # a newline typed outside the paste still makes the Tab text
    list("x\r\033[200~p\rq\033[201~\t", "", "p\nq\t", sent("steer", "x"))
  )
  expect_keys(cases)
  expect_keys(cases, paste = TRUE)
  # a paste open since an earlier read
  r = compose("o\rthree\033[201~\t", state = compose("\033[200~one\rtw", now = 0)$state, now = 1)
  expect_identical(r$action, sent("follow_up", "one\ntwo\nthree"))
  expect_identical(r$state[c("draft", "bracket")], list(draft = "", bracket = FALSE))
})

test_that("/ and ! drafts are follow-ups, whatever the key", {
  expect_keys(list(
    list("\r", "/status", "", sent("follow_up", "/status")),
    list("\r", "  !x = 1", "", sent("follow_up", "  !x = 1")),
    list("!x = 1\nuse x\n", "", "", sent("follow_up", "!x = 1\nuse x")),
    list("\t", "/model gpt", "", sent("follow_up", "/model gpt"))
  ))
  expect_keys(list(
    list("\t", "/model gpt", "", sent("follow_up", "/model gpt")),
    list("\r", "!!plot(x)", "", sent("follow_up", "!!plot(x)"))
  ), enter_kind = "follow_up")
})

test_that("Tab completes a trigger word and never queues it; other drafts go as the other kind", {
  listed = function(...) list(type = "complete", candidates = c(...))
  expect_keys(list(
    list("\t", "use @mtc", "use @mtcars", NULL),
    list("\t", "use @mtcars", "use @mtcars", listed("@mtcars", "@mtcars_copy")),
    list("\t", "(@mtcars_", "(@mtcars_copy", NULL),
    list("\t", "/mo", "/mode", NULL),
    list("\t", "/mode", "/mode", listed("/mode", "/model")),
    list("\t", "!!summary(mtcars_c", "!!summary(mtcars_copy", NULL),
    list("\t", "ask peter$se", "ask peter$send", NULL),
    # a trigger word without a match: nothing happens
    list("\t", "use @zz", "use @zz", NULL),
    list("\t", "/status", "/status", NULL),
    list("\t", "!zz", "!zz", NULL),
    # natural language and other $ and @ uses are no trigger words
    list("\t", "summarise the da", "", sent("follow_up", "summarise the da")),
    list("\t", "mail a@b.com", "", sent("follow_up", "mail a@b.com")),
    list("\t", "cost is $5", "", sent("follow_up", "cost is $5")),
    list("\t", "use $name", "", sent("follow_up", "use $name")),
    list("\t", "x$y", "", sent("follow_up", "x$y")),
    list("\t", "wow! x", "", sent("follow_up", "wow! x")),
    list("\t", "", "", NULL),
    # a Tab ending a batch, as console_keys() cuts typed keys, is the key; one inside a batch is
    # text, as in a paste
    list("then plot\t", "", "", sent("follow_up", "then plot")),
    list("use @mtc\t", "", "use @mtcars", NULL),
    list("a\tb", "", "a\tb", NULL)
  ))
  expect_keys(list(
    list("\t", "summarise the da", "", sent("steer", "summarise the da")),
    list("\t", "use @mtc", "use @mtcars", NULL)
  ), enter_kind = "follow_up")
})

# ---- Task 17: the live row ---------------------------------------------------------------------

# The live row's text for each state at `width`, as a named list a difference names (c() drops
# the status width a row with a draft carries)
live_rows = function(states, width) {
  stats::setNames(lapply(states, function(s) c(console_live_row(s, width))), names(states))
}

live_states = list(
  rstudio = list(what = "thinking", secs = 6, queued = "steer", key = "Esc", pause = TRUE,
                 steer = TRUE, typed = TRUE),
  positron = list(what = "thinking", secs = 6, queued = "steer", key = "Ctrl-C", pause = TRUE,
                  steer = TRUE),
  menu = list(what = "r", secs = 65, key = "Ctrl-C", pause = TRUE),
  hint = list(what = "thinking", secs = 6, draft = ""),
  follow = list(what = "thinking", secs = 6, draft = "", enter = "follow_up"),
  queue = list(what = "thinking", secs = 6, queued = c("follow_up", "steer"), draft = "",
               newest = list(kind = "steer", text = "use log(mpg)\ninstead")),
  draft = list(what = "thinking", secs = 6, queued = "steer",
               draft = "and plot the residuals against the fitted values please"),
  question = list(what = "edit", secs = 11, question = TRUE, draft = "and plot the residu"),
  complete = list(what = "thinking", secs = 3, candidates = c("@mtcars", "@mtcars_copy"),
                  draft = "use @mtc")
)

test_that("the live row says what the run does, its queue and the person's draft (D-243)", {
  withr::local_options(cli.unicode = TRUE, cli.num_colors = 1L)
  # the queue is counted, its kind named where one waits; the receipts show the text (D-301)
  expect_identical(live_rows(live_states, 80L), list(
    rstudio = "▌ thinking 6s · 1 steer queued · esc, then s, to steer",
    positron = "▌ thinking 6s · 1 steer queued · ctrl-c, then s, to steer",
    menu = "▌ r 1m 05s · ctrl-c pause",
    hint = "▌ thinking 6s   enter steer · tab follow-up · ctrl-c pause",
    follow = "▌ thinking 6s   enter follow-up · tab steer · ctrl-c pause",
    queue = "▌ thinking 6s · 2 queued   ↑ edit",
    draft = "▌ thinking 6s   › and plot the residuals against the fitted values please",
    question = "▌ edit 11s · question waiting   › and plot the residu",
    complete = "▌ @mtcars  @mtcars_copy   › use @mtc"
  ))
  # one collapse rule: whole terms go from the right (the hint's, then the queue and a waiting
  # question); the draft keeps its tail
  expect_identical(live_rows(live_states, 40L), list(
    rstudio = "▌ thinking 6s · 1 steer queued",
    positron = "▌ thinking 6s · 1 steer queued",
    menu = "▌ r 1m 05s · ctrl-c pause",
    hint = "▌ thinking 6s   enter steer",
    follow = "▌ thinking 6s   enter follow-up",
    queue = "▌ thinking 6s · 2 queued   ↑ edit",
    draft = "▌ 6s   › …inst the fitted values please",
    question = "▌ edit 11s   › and plot the residu",
    complete = "▌ @mtcars  @mtcars_copy   › use @mtc"
  ))
  expect_identical(live_rows(live_states, 30L), list(
    rstudio = "▌ thinking 6s",
    positron = "▌ thinking 6s",
    menu = "▌ r 1m 05s · ctrl-c pause",
    hint = "▌ thinking 6s   enter steer",
    follow = "▌ thinking 6s",
    queue = "▌ thinking 6s · 2 queued",
    draft = "▌ 6s   › …itted values please",
    question = "▌ 11s   › and plot the residu",
    complete = "▌ @mtcars  @mtc…   › use @mtc"
  ))
  # no queued text on the row; the time is the floor
  follow_up = list(what = "thinking", secs = 28, queued = "follow_up", draft = "",
                   newest = list(kind = "follow_up", text = "then save the plot as plot.png"))
  expect_identical(console_live_row(follow_up, 80L), "▌ thinking 28s · 1 follow-up queued   ↑ edit")
  expect_identical(console_live_row(follow_up, 25L), "▌ thinking 28s")
  expect_identical(console_live_row(follow_up, 12L), "▌ 28s")
  # every row fits width - 1 as the terminal draws it: the glyphs are one column, wide
  # characters two (review: each glyph counted two and cut rows that fitted)
  expect_true(all(nchar(unlist(live_rows(live_states, 60L)), type = "width") <= 59L))
  expect_identical(live_rows(live_states["hint"], 60L)$hint,
                   "▌ thinking 6s   enter steer · tab follow-up · ctrl-c pause")
  wide = live_rows(list(a = list(secs = 0, draft = "数据 été αβ")), 20L)
  expect_identical(wide$a, "▌ 0s   › …据 été αβ")
  expect_identical(nchar(wide$a, type = "width"), 19L)
  expect_identical(console_live_row(list(secs = 0), 4L), "")
  withr::local_options(cli.unicode = FALSE)
  expect_identical(live_rows(live_states[c("queue", "draft")], 80L), list(
    queue = "# thinking 6s - 2 queued   Up edit",
    draft = "# thinking 6s   >> and plot the residuals against the fitted values please"
  ))
})

test_that("a question clears the live row first; none is drawn before its answer (P30, D-305)", {
  local_live_console("L")
  withr::local_options(cli.num_colors = 1L, cli.unicode = TRUE, cli.width = 60L)
  # a row that erases cleanly (RStudio's, a terminal's), shown, at the sink written() reads
  row = console_live()
  row$erase = TRUE
  row$sinks = sink.number() + 1L
  the$live_row = row
  withr::defer(assign("live_row", NULL, envir = the))
  show = function() written(function() row$draw(list(what = "r", secs = 1)))
  show()
  # every read clears it before its prompt, as gptr_confirm()'s question is the prompt
  seen = NA
  read = function(p) {
    seen <<- row$shown
    "y"
  }
  out = written(function() gptr_readline("Trust this project? [y/N] ", read = read))
  expect_false(seen)
  expect_identical(out, "\r\033[K")
  # a question too long for readline's prompt is written first, and no row is drawn after it, where
  # RStudio would keep it in the transcript (live check: two stale rows after one consent question)
  show()
  long = paste(rep("Send this request to the provider?", 8L), collapse = " ")
  out = written(function() gptr_readline(long, read = function(p) "y"))
  expect_false(grepl("\u258c", out, fixed = TRUE))
  expect_false(row$shown)
  # a console question clears it before its rows, also with no foreground run on record
  show()
  written(function() console_before_message(kind = "prompt", tools = TRUE))
  expect_false(row$shown)
})

test_that("the live row shows from the run's start, its clock from the prompt's Enter (#98)", {
  local_project()
  local_live_console("T")
  local_gptr_options(verbose = 2L)
  withr::local_options(cli.dynamic = TRUE, cli.num_colors = 1L, cli.width = 60L)
  local_fake_provider(list("ok"))
  s = session_new("fake/fake-1", "auto", home = new.env())
  run = run_new(s, list(), NULL)
  live = session_live(s)
  live$run = run
  withr::defer({
    console_drop(run$id)
    live$run = NULL
  })
  # the console's send of a prompt: Enter was 5 s ago (provider checks, a CLI's model listing); its
  # row shows from then
  rs = list2env(list(started = as.numeric(Sys.time()) - 5))
  written(function() console_live_start(list2env(list(t0 = rs$started, sent = TRUE))))
  send = function() {
    .gptr_repl = rs
    force(.gptr_repl)
    console_on_agent_start(ev_new("agent_start", run = run$id), live$ctx)
  }
  out = written(send)
  rec = console_record(list(run = run$id))
  expect_identical(the$live_row$rec, rec)
  expect_match(out, "thinking 5s", fixed = TRUE)
  expect_null(rs$started)
  # the run's row is drawn over the prompt's, never cleared first: no blank row between (#108)
  expect_match(out, "^\r[^\r]*$")
})

test_that("a prompt's live row shows from Enter, before its run starts; a refusal ends it (#98)", {
  local_project()
  local_live_console("T")
  local_gptr_options(verbose = 2L)
  withr::local_options(cli.dynamic = TRUE, cli.num_colors = 1L, cli.unicode = TRUE,
                       cli.width = 60L)
  # the checks before the run: a CLI's model listing, consent; here they refuse
  seen = new.env(parent = emptyenv())
  local_mocked_bindings(gateway_guards = function(...) {
    seen$shown = isTRUE(the$live_row$shown)
    stop("refused")
  })
  rs = repl_state(NULL, new.env())
  rs$model = gptr_fake_provider(list("ok"))
  res = NULL
  out = written(function() res <<- console_send(rs, "hello"))
  expect_identical(res$status, "error")
  expect_true(seen$shown)
  # no run takes a message yet; Ctrl-C stops the call
  expect_match(out, "thinking 0s", fixed = TRUE)
  expect_match(out, "ctrl-c stop", fixed = TRUE)
  expect_null(the$live_row)
  expect_identical(trimws(utils::tail(term_rows(out), 1L)), "")
  # a T console's composer reads the keys once the run starts: they steer and pause it then; a
  # draft a question before the run kept shows (D-306)
  tty = the$tty
  the$tty = list(keys = TRUE)
  withr::defer(assign("tty", tty, envir = the))
  rd = new.env()
  local_mocked_bindings(console_repl_prompt = function() list(reader = rd))
  sent = list2env(list(sent = TRUE, t0 = as.numeric(Sys.time()) - 3, what = "thinking"))
  row = function() c(console_live_row(console_live_state(sent), 80L))
  expect_identical(row(), "▌ thinking 3s   enter steer · tab follow-up · ctrl-c pause")
  rd$compose = list(draft = "draft words")
  expect_identical(row(), "▌ thinking 3s   › draft words")
})

test_that("a launch clears a sub-agent group's row, which no foreground record owns (#99 review)", {
  local_live_console("T")
  withr::local_options(cli.num_colors = 1L, cli.unicode = TRUE, cli.width = 60L)
  row = console_live()
  row$erase = TRUE
  row$sinks = sink.number() + 1L
  the$live_row = row
  withr::defer(assign("live_row", NULL, envir = the))
  show = function() written(function() row$draw(list(what = "sub-agents 0/2", secs = 1)))
  # a direct team's row is a child's: a process the child launches writes past gptr
  row$rec = list2env(list(child = list(label = "alpha")))
  show()
  expect_identical(written(function() console_before_message(kind = NULL)), "\r\033[K")
  expect_false(row$shown)
  # a notice is written through the row, which draws again after it
  show()
  written(function() console_before_message())
  expect_true(row$shown)
})

test_that("Positron's and RStudio's rows say the key, then s, steers there (steering review)", {
  withr::local_options(cli.unicode = TRUE, cli.num_colors = 1L)
  # RStudio holds a typed line for the next prompt: typing there never steers (D-301)
  rstudio = list(what = "thinking", secs = 6, steer = TRUE, typed = TRUE, pause = TRUE,
                 key = "Esc")
  expect_identical(console_live_row(rstudio, 80L),
                   "▌ thinking 6s · esc, then s, to steer · typed lines run after this answer")
  expect_identical(console_live_row(rstudio, 60L), "▌ thinking 6s · esc, then s, to steer")
  state = list(what = "thinking", secs = 6, steer = TRUE, pause = TRUE, key = "Ctrl-C")
  expect_identical(console_live_row(state, 80L), "▌ thinking 6s · ctrl-c, then s, to steer")
  # the term goes whole, as every term does
  expect_identical(console_live_row(state, 40L), "▌ thinking 6s")
  expect_identical(console_live_row(state, 30L), "▌ thinking 6s")
  withr::local_options(cli.unicode = FALSE)
  expect_identical(console_live_row(state, 80L), "# thinking 6s - ctrl-c, then s, to steer")
})

test_that("while R code runs in this process the row has no clock and says keys wait (review)", {
  withr::local_options(cli.unicode = TRUE, cli.num_colors = 1L)
  r = list(what = "r", secs = 5, frozen = TRUE, key = "Ctrl-C", pause = TRUE)
  states = list(keys = c(r, draft = ""), draft = c(r, draft = "and plot"), ide = r,
                queued = c(r, queued = "steer", draft = "p1 third line"),
                all = c(r, list(queued = c("steer", "steer")), question = TRUE, draft = "and plot"),
                asks = c(r, question = TRUE, draft = ""),
                widest = c(r, draft = "and plot", status_w = 26L))
  # with a draft the status words say keys wait too, before the queue (steering review); a question
  # waiting reads keys, so its row has the clock and the keys (review of Tasks 22-27)
  expect_identical(live_rows(states, 80L), list(
    keys = "▌ r · keys show when r returns", draft = "▌ r · keys wait   › and plot",
    ide = "▌ r · ctrl-c pause", queued = "▌ r · keys wait · 1 steer queued   › p1 third line",
    all = "▌ r 5s · 2 queued · question waiting   › and plot",
    asks = "▌ r 5s · question waiting   enter steer · tab follow-up · ctrl-c pause",
    widest = paste0("▌ r · keys wait", strrep(" ", 13L), "   › and plot")
  ))
  # a long draft keeps its tail; the cue and the queue go whole
  long = strrep("abcdefghij", 12L)
  states = list(long = c(r, queued = "steer", draft = long))
  expect_identical(live_rows(states, 80L)$long, paste0("▌ r   › …", substring(long, 51L)))
  expect_identical(live_rows(states, 40L)$long, paste0("▌ r   › …", substring(long, 91L)))
})

test_that("the r call's own end unfreezes the row, not a nested call's (review)", {
  rec = new.env()
  rec$tools = new.env()
  active = console_state()$active
  assign("u_run", rec, envir = active)
  withr::defer(suppressWarnings(rm(list = "u_run", envir = active)))
  local_mocked_bindings(console_foreground = function(rec, tools = FALSE) FALSE,
                        console_live_state = function(rec) list(frozen = !is.null(rec$frozen)))
  ev = function(id, name = "r") list(run = "u_run", tool_call_id = id, tool_name = name)
  console_on_tool_start(ev("c1"), NULL)
  # peter$describe() inside the r code: a nested call `<id>/<k>` starts and ends
  console_on_tool_start(ev("c1/1", "describe"), NULL)
  console_on_tool_end(ev("c1/1", "describe"), NULL)
  expect_true(console_live_state(rec)$frozen)
  console_on_tool_end(ev("c1"), NULL)
  expect_false(console_live_state(rec)$frozen)
})

test_that("during a sub-agent the row ticks and shows the queue; keys wait in its r call", {
  testthat::local_reproducible_output(unicode = TRUE)
  withr::local_options(cli.dynamic = TRUE)
  local_live_console()
  newest = NULL
  local_mocked_bindings(console_queued = function(s) if (!is.null(newest)) "steer",
                        console_newest = function(s, rd) newest,
                        console_repl_prompt = function() list(reader = list(compose = list())),
                        console_render_on = function(rec) FALSE, front_end = function() "terminal")
  tty = the$tty
  the$tty = list(keys = TRUE)
  withr::defer(assign("tty", tty, envir = the))
  # the parent's r call runs the sub-agent, a peter() call whose own reactor reads the keys
  parent = new.env()
  parent$what = "r"
  parent$frozen = TRUE
  parent$t0 = as.numeric(Sys.time())
  kid = new.env()
  kid$child = list(label = "'a' #1", run = list())
  active = console_state()$active
  assign("u_parent", parent, envir = active)
  assign("u_kid", kid, envir = active)
  withr::defer(suppressWarnings(rm(list = c("u_parent", "u_kid"), envir = active)))
  row = function(width) {
    state = console_live_state(parent)
    state$secs = 7
    c(console_live_row(state, width))
  }
  state = console_live_state(parent)
  expect_false(state$frozen)
  expect_identical(state[c("what", "short")],
                   list(what = "sub-agent 'a' #1", short = "sub-agent #1"))
  hint = "▌ sub-agent 'a' #1 7s   enter steer · tab follow-up · ctrl-c pause"
  expect_identical(c(row(80L), row(120L)), c(hint, hint))
  newest = list(kind = "steer", text = "s11 during the sub-agent")
  expect_identical(row(80L), "▌ sub-agent 'a' #1 7s · 1 steer queued   ↑ edit")
  # the sub-agent's own r call evaluates in this process; the hint names the tool, not the label
  kid$frozen = TRUE
  expect_identical(row(80L), "▌ sub-agent 'a' #1 · 1 steer queued · keys show when r returns")
  # once it returns, the parent's r call is the one that runs
  rm(list = "u_kid", envir = active)
  expect_identical(row(80L), "▌ r · 1 steer queued · keys show when r returns")
  # the row's task draws while a sub-agent shows, though a tool is on the stack
  written(function() console_live_start(parent))
  pass = function() written(reactor_get()$tasks[[the$live_row$task]]$fn)
  expect_identical(pass(), "")
  kid$frozen = NULL
  assign("u_kid", kid, envir = active)
  expect_match(pass(), "sub-agent 'a' #1 [0-9]+s · 1 steer queued")
})

test_that("a sub-agent's long label gives way to its number before the person's text (review)", {
  withr::local_options(cli.unicode = TRUE, cli.num_colors = 1L)
  kid = list(what = "sub-agent 'count the cars in fuel' #1", short = "sub-agent #1", secs = 4,
             key = "Ctrl-C", pause = TRUE)
  draft = "s11 during the sub-agent"
  steer = list(kind = "steer", text = "s1 use the median")
  expect_identical(live_rows(list(
    draft = c(kid, draft = draft),
    queued = c(kid, queued = "steer", draft = "", list(newest = steer)),
    frozen = c(kid, frozen = TRUE, draft = ""), wide = c(kid, draft = "")), 60L), list(
    draft = "▌ sub-agent #1 4s   › s11 during the sub-agent",
    queued = "▌ sub-agent #1 4s · 1 steer queued   ↑ edit",
    frozen = "▌ sub-agent #1 · keys show when r returns",
    wide = "▌ sub-agent #1 4s   enter steer · tab follow-up"
  ))
  # its short form stays where the whole label does not fit, also while its r call runs (#164)
  expect_identical(c(console_live_row(c(kid, frozen = TRUE, draft = ""), 30L)), "▌ sub-agent #1")
  # the whole label where it fits; a bare clock is not padded to the run's widest status
  whole = "▌ sub-agent 'count the cars in fuel' #1 4s   enter steer · tab follow-up · ctrl-c pause"
  expect_identical(c(console_live_row(c(kid, draft = ""), 100L)), whole)
  expect_identical(c(console_live_row(c(kid, draft = draft, status_w = 30L), 40L)),
                   "▌ 4s   › s11 during the sub-agent")
})

test_that("the live row counts its group and shows active phases without hiding pending work", {
  withr::local_options(cli.unicode = FALSE, cli.num_colors = 1L)
  local_mocked_bindings(console_queued = function(s) character(),
                        console_repl_prompt = function() list(reader = NULL))
  active = console_state()$active
  runs = lapply(1:2, function(i) {
    r = new.env()
    r$id = paste0("u_group", i)
    r$settled = FALSE
    r
  })
  group = list2env(list(n = 3L, labels = c("alpha", "beta", "gamma"), models = rep("", 3L),
                        runs = c(runs, list(NULL))))
  recs = lapply(1:2, function(i) {
    runs[[i]]$group = group
    rec = new.env()
    rec$what = c("r", "thinking")[[i]]
    rec$child = list(label = group$labels[[i]], run = runs[[i]])
    assign(runs[[i]]$id, rec, active)
    rec
  })
  withr::defer(rm(list = vapply(runs, function(r) r$id, ""), envir = active))
  parent = list(session = NULL, t0 = as.numeric(Sys.time()), what = "r")
  state = console_live_state(parent)
  expect_match(state$what, "sub-agents 0/3 done - 2 active - 1 pending", fixed = TRUE)
  expect_match(state$what, "alpha r, beta thinking", fixed = TRUE)
  expect_identical(state$short, "sub-agents 0/3 - 2 active - 1 pending")
  # `queued` is the person's messages only, never the members not started (#99 review)
  row = console_live_row(utils::modifyList(state, list(queued = c("steer", "steer"), draft = "")),
                         120L)
  expect_identical(lengths(regmatches(row, gregexpr("queued", row))), 1L)
  expect_match(row, "1 pending [0-9]+s - 2 queued")
  for (width in c(20L, 40L, 80L, 120L)) {
    row = console_live_row(c(state, draft = "use the median"), width)
    expect_lte(cli::ansi_nchar(row, type = "width"), width - 1L)
  }
  runs[[1L]]$settled = TRUE
  rm(list = runs[[1L]]$id, envir = active)
  withr::defer(assign(runs[[1L]]$id, recs[[1L]], active))
  expect_match(console_live_state(parent)$what,
               "sub-agents 1/3 done - 1 active - 1 pending", fixed = TRUE)
  # a direct group's row counts the group's time, not its owner's, which a later child takes over
  # (#99 review: the clock went back from 1.2 s to 0.9 s)
  group$t0 = as.numeric(Sys.time()) - 30
  recs[[2L]]$t0 = as.numeric(Sys.time()) - 2
  expect_gte(console_live_state(recs[[2L]])$secs, 30)
  expect_lt(console_live_state(parent)$secs, 30)
  withr::local_options(cli.dynamic = TRUE)
  local_live_console()
  recs[[2L]]$what = "working"
  written(function() console_live_start(recs[[2L]]))
  expect_identical(recs[[2L]]$what, "working")
  # A direct group has no root chat to steer, even inside the console's R escape.
  tty = the$tty
  the$tty = list(keys = TRUE)
  withr::defer(assign("tty", tty, envir = the))
  local_mocked_bindings(console_repl_prompt = function() {
    list(reader = list(compose = list(draft = "not for this child")))
  }, front_end = function() "positron")
  expect_null(console_live_state(recs[[2L]])$draft)
  expect_false(console_live_state(recs[[2L]])$steer)
})

test_that("the draft keeps its column as the status changes; the status only widens (review)", {
  withr::local_options(cli.unicode = TRUE, cli.num_colors = 1L)
  rows = function(...) {
    widest = 0L
    vapply(list(...), function(s) {
      row = console_live_row(c(s, draft = "and label the axes", status_w = widest), 80L)
      widest <<- max(widest, attr(row, "status_w"))
      c(row)
    }, "")
  }
  r = rows(list(what = "thinking", secs = 5), list(what = "r", secs = 5),
           list(what = "thinking", secs = 12), list(what = "r", secs = 13))
  # `r 5s` keeps `thinking 5s`'s column; a wider status moves the draft right once, never back
  expect_identical(c(regexpr("›", r, fixed = TRUE)), c(17L, 17L, 18L, 18L))
  expect_identical(r[[2L]], "▌ r 5s          › and label the axes")
  # a completion list, shown until the next key, moves the draft only while it shows (IC-81)
  r = rows(list(what = "thinking", secs = 5),
           list(what = "thinking", secs = 5, candidates = c("@fuel", "@fuel.csv")),
           list(what = "thinking", secs = 6))
  expect_identical(c(regexpr("›", r, fixed = TRUE)), c(17L, 22L, 17L))
  # so does the hint of a / or ! draft (D-244)
  r = rows(list(what = "thinking", secs = 5),
           list(what = "thinking", secs = 5, draft = "/mode"),
           list(what = "thinking", secs = 6))
  expect_identical(c(regexpr("›", r, fixed = TRUE)), c(17L, 42L, 17L))
  # and the words that go when r returns or the question is asked (review of Tasks 22-27): a draft
  # typed later starts beside its status
  r = rows(list(what = "thinking", secs = 5), list(what = "r", frozen = TRUE),
           list(what = "thinking", secs = 9, question = TRUE), list(what = "thinking", secs = 27))
  expect_identical(c(regexpr("›", r, fixed = TRUE)), c(17L, 19L, 36L, 18L))
})

test_that("a leading ! takes the chevron's place; / and ! drafts say when they run (D-244)", {
  testthat::local_reproducible_output(unicode = TRUE)
  states = list(
    bang = list(what = "thinking", secs = 6, draft = "!summary(fuel$mpg)"),
    twice = list(what = "thinking", secs = 6, draft = "!!x = 1"),
    slash = list(what = "thinking", secs = 6, queued = "steer", draft = "/mode"),
    spaced = list(what = "thinking", secs = 6, draft = "  /mode"),
    text = list(what = "thinking", secs = 6, draft = "wow! /x")
  )
  expect_identical(live_rows(states, 80L), list(
    bang = "▌ thinking 6s   runs after this answer   ! summary(fuel$mpg)",
    twice = "▌ thinking 6s   runs after this answer   ! !x = 1",
    slash = "▌ thinking 6s · 1 steer queued   runs after this answer   › /mode",
    spaced = "▌ thinking 6s   runs after this answer   ›   /mode",
    text = "▌ thinking 6s   › wow! /x"
  ))
  # the hint is the first term to go
  expect_identical(live_rows(states["bang"], 40L)$bang, "▌ thinking 6s   ! summary(fuel$mpg)")
  # it goes with the draft where it fits beside the status at its widest this run, so it does not
  # come and go with the status words (visual check: at 60 columns the draft jumped each time)
  rows = function(width) {
    widest = 0L
    steps = list(list(what = "thinking", secs = 4), list(what = "r", frozen = TRUE),
                 list(what = "thinking", secs = 5))
    vapply(steps, function(s) {
      row = console_live_row(c(s, draft = "!summary(fuel$mpg)", status_w = widest), width)
      widest <<- max(widest, attr(row, "status_w"))
      c(row)
    }, "")
  }
  expect_identical(rows(60L), c("▌ thinking 4s   ! summary(fuel$mpg)",
                                "▌ r · keys wait   ! summary(fuel$mpg)",
                                "▌ thinking 5s   ! summary(fuel$mpg)"))
  expect_identical(rows(80L)[[2L]],
                   "▌ r · keys wait   runs after this answer   ! summary(fuel$mpg)")
  # the ! bold and red, as Codex's shell mode; plain text is never restyled
  withr::local_options(cli.num_colors = 256L)
  expect_identical(c(console_live_row(states$bang, 80L)), paste0(
    "\033[38;5;67m▌\033[39m \033[38;5;244mthinking 6s   runs after this answer\033[39m",
    "   \033[1m\033[38;5;167m!\033[39m\033[22m summary(fuel$mpg)"))
  expect_identical(c(console_live_row(states$text, 80L)), paste0(
    "\033[38;5;67m▌\033[39m \033[38;5;244mthinking 6s\033[39m   › wow! /x"))
})

test_that("in a CJK locale every character outside ASCII counts two columns (D-243)", {
  withr::local_options(cli.unicode = TRUE, cli.num_colors = 1L)
  ok = suppressWarnings(withr::with_locale(c(LC_CTYPE = "ja_JP.UTF-8"), Sys.getlocale("LC_CTYPE")))
  skip_if_not(grepl("^ja", ok), "no ja_JP.UTF-8 locale")
  withr::local_locale(c(LC_CTYPE = "ja_JP.UTF-8"))
  # a terminal there draws East Asian ambiguous widths (the glyphs, Greek, accents) wide
  wide = live_rows(list(a = list(secs = 0, draft = "数据 été αβ")), 20L)
  expect_identical(wide$a, "▌ 0s   › …αβ")
  expect_lte(live_fit(wide$a), 19L)
})

test_that("the live row's block is the agent's blue, its words dim and the draft ink (D-243)", {
  testthat::local_reproducible_output(unicode = TRUE)
  withr::local_options(cli.num_colors = 256L)
  expect_identical(c(console_live_row(live_states$question, 80L)), paste0(
    "\033[38;5;67m▌\033[39m \033[38;5;244medit 11s · question waiting\033[39m",
    "   › and plot the residu"))
  withr::local_options(cli.num_colors = 16L)
  expect_identical(console_live_row(live_states$menu, 80L),
                   "\033[34m▌\033[39m \033[2mr 1m 05s · ctrl-c pause\033[22m")
})

test_that("the live row is drawn with \\r and erased to the line end, or padded (D-243)", {
  testthat::local_reproducible_output(unicode = TRUE)
  withr::local_options(cli.width = 40L)
  state = live_states$menu
  row = "▌ r 1m 05s · ctrl-c pause"
  draws = function(cls) {
    local_mocked_bindings(console_class = function() cls)
    lv = console_live()
    c(written(function() lv$draw(state)), written(lv$clear), written(lv$clear))
  }
  # a T console: on the input band where the background is known, then the reset
  withr::local_options(cli.ansi = TRUE)
  local_mocked_bindings(front_end = function() "terminal")
  expect_identical(draws("T"), c(paste0("\r", row, "\033[K"), "\r\033[K", ""))
  withr::local_options(cli.num_colors = 256L)
  local_mocked_bindings(console_background = function() "dark")
  expect_identical(draws("T")[[1L]], paste0("\r\033[48;5;237m",
                                           console_live_row(c(state, band = TRUE), 40L),
                                           "\033[K\033[0m"))
  withr::local_options(cli.num_colors = 1L, cli.ansi = FALSE)
  # RStudio honours \033[K: no padding stays in its transcript (visual review)
  local_mocked_bindings(front_end = function() "rstudio")
  expect_identical(draws("L"), c(paste0("\r", row, "\033[K"), "\r\033[K", ""))
  # R.app, Rgui, TERM=dumb and Positron, whose console erases with spaces, pad to width - 1
  for (fe in c("rgui", "terminal", "positron")) {
    local_mocked_bindings(front_end = function() fe)
    blank = strrep(" ", 39L)
    expect_identical(draws("L"), c(paste0("\r", row, strrep(" ", 39L - nchar(row))),
                                   paste0("\r", blank, "\r"), ""), info = fe)
  }
})

test_that("on the input band the live row's words take the band's grey (review)", {
  withr::local_options(cli.unicode = TRUE, cli.num_colors = 256L, cli.width = 40L, cli.ansi = TRUE)
  local_mocked_bindings(front_end = function() "terminal", console_class = function() "T")
  state = live_states$menu
  # #878787 on the band was about 2.8:1 (light) and 3.2:1 (dark)
  local_mocked_bindings(console_background = function() "light")
  expect_match(written(function() console_live()$draw(state)),
               "\033[38;5;242mr 1m 05s", fixed = TRUE)
  local_mocked_bindings(console_background = function() "dark")
  expect_match(written(function() console_live()$draw(state)),
               "\033[38;5;247mr 1m 05s", fixed = TRUE)
  # off the band, and in the transcript, the one grey stays
  local_mocked_bindings(console_background = function() NA)
  expect_match(written(function() console_live()$draw(state)),
               "\033[38;5;244mr 1m 05s", fixed = TRUE)
})

test_that("the live row keeps the console's colours when drawn inside an evaluation (review)", {
  testthat::local_reproducible_output(unicode = TRUE)
  withr::local_options(cli.width = 40L, cli.ansi = TRUE)
  local_mocked_bindings(front_end = function() "terminal", console_background = function() NA)
  state = live_states$menu
  coloured = withr::with_options(list(cli.num_colors = 256L), console_live_row(state, 40L))
  # an evaluation's options say 1 colour; it holds the colours of the console it started from
  inside = function() {
    .gptr_console_colors = 256L
    force(.gptr_console_colors)
    written(function() console_live()$draw(state))
  }
  expect_identical(inside(), paste0("\r", coloured, "\033[K"))
})

test_that("a console write clears the live row and redraws it after its whole lines (D-243)", {
  testthat::local_reproducible_output(unicode = TRUE)
  withr::local_options(cli.width = 40L, cli.ansi = TRUE)
  local_mocked_bindings(front_end = function() "terminal",
                        console_live_state = function(rec) live_states$menu)
  row = "\r▌ r 1m 05s · ctrl-c pause\033[K"
  writes = function(...) written(function() for (x in list(...)) gptr_message_write(x, "stdout"))
  draw = function() written(function() the$live_row$draw())
  withr::defer(assign("live_row", NULL, envir = the))
  # the row is drawn and written at the sink written() opens
  the$live_row = console_live()
  the$live_row$sinks = sink.number() + 1L
  expect_identical(writes("x\n"), "x\n")
  expect_identical(draw(), row)
  # a terminal mode's control alone shows nothing and leaves the row (D-263)
  expect_identical(writes("\033[?2004h"), "\033[?2004h")
  expect_true(the$live_row$shown)
  expect_true(the$live_row$on)
  # bytes that are not UTF-8 are written as they are, with no warning
  expect_no_warning(writes("\xff\n"))
  expect_identical(writes("  a notice\n"), paste0("\r\033[K", "  a notice\n", row))
  expect_true(the$live_row$shown)
  # a partial line leaves the row cleared until the run next waits
  expect_identical(writes("partial"), "\r\033[Kpartial")
  expect_false(the$live_row$shown)
  expect_false(the$live_row$on)
  expect_identical(writes("\n"), "\n")
  # where the row is padded, the first write ends it: no spaces stay on the rows after it
  local_mocked_bindings(front_end = function() "rgui")
  withr::local_options(cli.ansi = FALSE)
  the$live_row = console_live()
  the$live_row$sinks = sink.number() + 1L
  draw()
  expect_identical(writes("  one\n", "  two\n"),
                   paste0("\r", strrep(" ", 39L), "\r  one\n  two\n"))
  expect_false(the$live_row$on)
  # so does one write of several strings
  the$live_row$on = TRUE
  draw()
  expect_identical(writes(c("  one\n", "  two\n")),
                   paste0("\r", strrep(" ", 39L), "\r  one\n  two\n"))
  expect_false(the$live_row$on)
  # text written into another sink (a capture in the agent's code) leaves the row alone
  the$live_row$on = TRUE
  draw()
  inner = NULL
  expect_identical(utils::capture.output({
    inner = writes("  captured\n")
  }), character())
  expect_identical(inner, "  captured\n")
  expect_true(the$live_row$shown)
})

test_that("console_class() decides the console's class by capability (D-243)", {
  local_mocked_bindings(gptr_is_interactive = function() TRUE, stdin_tty = function() TRUE,
                        is_windows = function() FALSE, front_end = function() "terminal")
  withr::local_envvar(RADIAN_VERSION = NA)
  withr::local_options(cli.ansi = TRUE, cli.dynamic = TRUE)
  expect_identical(console_class(), "T")
  withr::local_options(cli.ansi = FALSE)
  expect_identical(console_class(), "D")
  withr::with_envvar(c(RADIAN_VERSION = "0.6"), expect_identical(console_class(), "L"))
  local_mocked_bindings(front_end = function() "positron")
  expect_identical(console_class(), "L")
  local_mocked_bindings(front_end = function() "terminal", stdin_tty = function() FALSE)
  expect_identical(console_class(), "L")
  local_mocked_bindings(gptr_is_interactive = function() FALSE)
  expect_identical(console_class(), "P")
})

# ---- Task 19: a question waits for typing to pause ---------------------------------------------

test_that("a question is asked once no key came for a second (D-243)", {
  expect_true(ask_ready(NULL, 10))
  expect_false(ask_ready(10, 10))
  expect_false(ask_ready(9.5, 10))
  expect_false(ask_ready(9.01, 10))
  expect_true(ask_ready(9, 10))
  expect_true(ask_ready(2, 10))
  # three while the composer holds a draft, so a pause in a sentence is not its end
  expect_true(ask_ready(NULL, 10, "x"))
  expect_false(ask_ready(9, 10, "x"))
  expect_false(ask_ready(8, 10, "x"))
  expect_true(ask_ready(7, 10, "x"))
})

# ---- Task 21: a draft left at a run's end stays in the composer --------------------------------

# The REPL reader's read at `peter> ` of the draft a run left (D-243): fd 0 gives `keys`, one batch
# per read and nothing after the last (a function in place of a batch signals Ctrl-C), and
# readline() answers `answers`: what the read returned and wrote, the prompts readline() showed,
# what went to the history, what stty was told and the draft after
idle_read = function(draft, keys, answers = character()) {
  stty = character()
  local_mocked_bindings(
    tty_modes = function(modes = "-g") {
      stty <<- c(stty, paste(modes, collapse = " "))
      if (identical(modes, "-g")) "SAVED" else character()
    },
    console_typed_chars = function(rd, wait) {
      if (!length(keys)) return("")
      k = keys[[1L]]
      keys <<- keys[-1L]
      if (is.function(k)) k() else k
    })
  rl = local_readline(answers)
  local_gptr_options(history = TRUE)
  rd = console_reader()
  rd$compose = list(draft = draft)
  x = NULL
  out = written(function() x <<- rd$read("peter> "))
  list(x = x, out = out, rows = term_rows(out), prompts = rl$prompts, kept = rl$kept, stty = stty,
       draft = rd$compose$draft)
}

keys_mode = "-icanon -echo -iexten -isig noflsh min 1 time 0 paste"

ctrl_c = function() {
  signalCondition(structure(class = c("interrupt", "condition"), list(message = "", call = NULL)))
}

test_that("a draft a run left is edited at the prompt; Enter returns it as readline would", {
  testthat::local_reproducible_output(unicode = TRUE)
  # Up, Ctrl-D and Tab on plain text do nothing; the row is drawn again after every key
  r = idle_read("and label", list(" it", "\033[A", "\004", "\t", "x\177 the axes", "\r"))
  expect_identical(r$x, "and label it the axes")
  expect_identical(r$rows, c("peter> and label it the axes", ""))
  expect_identical(lengths(regmatches(r$out, gregexpr("\rpeter> and label it\033[K", r$out,
                                                      fixed = TRUE))), 4L)
  expect_identical(r$prompts, character())
  expect_identical(r$kept, character())
  expect_identical(r$stty, c("-g", keys_mode, "SAVED -paste", "-g"))
  expect_identical(r$draft, "")
  # a Tab at a batch's end off a trigger word does nothing here either; Enter sends
  r = idle_read("and label", list(" it\t", "\r"))
  expect_identical(r$x, "and label it")
  # a draft wider than the row shows its tail; Enter writes the whole line
  withr::local_options(cli.width = 30L)
  r = idle_read("and label both of the axes", "\r")
  expect_match(r$out, "\rpeter> …abel both of the axes\033[K", fixed = TRUE)
  expect_identical(r$rows, c("peter> and label both of the axes", ""))
  # the draft is escaped as on the live row (rule C1): a bidi override shows as its code point
  withr::local_options(cli.width = 80L)
  r = idle_read("abc \u202efed", "\r")
  expect_match(r$out, "\rpeter> abc <U+202E>fed\033[K", fixed = TRUE)
  # a leading ! is the shell glyph, bold red, after the prompt; the line is written as typed
  # (D-244)
  withr::local_options(cli.num_colors = 256L)
  local_mocked_bindings(console_background = function() NA)
  r = idle_read("!summ", list("ary(x)", "\r"))
  expect_match(r$out, "\rpeter> \033[1m\033[38;5;167m!\033[39m\033[22msummary(x)\033[K",
               fixed = TRUE)
  expect_identical(r$rows, c("peter> !summary(x)", ""))
  expect_match(r$out, "peter> !summary(x)\n", fixed = TRUE)
  # in a T console the row is on the input band where the background is known, and so is the
  # line Enter writes (IC-82)
  local_mocked_bindings(console_background = function() "dark", console_class = function() "T")
  r = idle_read("x", "\r")
  expect_match(r$out, "\r\033[48;5;237mpeter> x\033[K\033[0m", fixed = TRUE)
  expect_true(endsWith(r$out, "\r\033[K\033[48;5;237mpeter> x\033[K\033[0m\n"))
})

test_that("a draft at the prompt completes a trigger word; several are listed above (IC-81)", {
  withr::local_options(cli.unicode = TRUE, cli.num_colors = 1L, cli.width = 80L)
  withr::local_dir(withr::local_tempdir())
  # a REPL that completes, on two objects
  rs = repl_state(NULL, list2env(list(mtcars_copy = 1, mtcars_two = 2), parent = emptyenv()))
  rs$reader = list(complete = TRUE)
  .gptr_repl = rs
  r = idle_read("use @mt", list("\t", "\t", "c", "\t", "\r"))
  expect_identical(r$x, "use @mtcars_copy")
  # at column 2, as the live row shows them, then the row again under them
  expect_identical(r$rows, c("  @mtcars_copy  @mtcars_two", "peter> use @mtcars_copy", ""))
  expect_match(r$out, "\rpeter> use @mtcars_\033[K", fixed = TRUE)
  # Tab on plain text still does nothing
  r = idle_read("use the mt", list("\t", "\r"))
  expect_identical(r$x, "use the mt")
})

test_that("a bracketed paste at the prompt's editor stays in the draft until Enter (D-263)", {
  r = idle_read("note:", list("\033[200~a\rb\r\033[201~", " c\r"))
  expect_identical(r$x, "note:a\nb\n c")
  expect_identical(r$stty, c("-g", keys_mode, "SAVED -paste", "-g"))
  # one whose end marker never comes keeps Enter adding lines; Ctrl-C hands the draft over
  r = idle_read("x", list("\033[200~a\r", "\r", ctrl_c), "next")
  expect_identical(r$x, "next")
  expect_identical(r$kept, "\"\"\"\nxa\n\n\n\"\"\"")
  expect_null(r$draft)
  # a Tab after a paste, in its read or in a later one, does nothing here (FIX-34)
  r = idle_read("x", list("\033[200~a\rb\033[201~\t", "\r"))
  expect_identical(r$x, "xa\nb")
  r = idle_read("x", list("\033[200~a\r", "b\rc\033[201~\t", "\r"))
  expect_identical(r$x, "xa\nb\nc")
})

test_that("a Ctrl-C or cursor key inside a paste at the prompt's editor is text (review round 6)", {
  # a paste holding a Ctrl-C byte keeps all its text, and Enter sends it as one message
  r = idle_read("a", list("\033[200~b\003c\r!cat(1)\r\033[201~", "\r"), "next")
  expect_identical(r$x, "abc\n!cat(1)\n")
  expect_identical(r$kept, character())
  # a cursor key in it is dropped as a paste's escapes are, also in a later read of the paste
  r = idle_read("a", list("\033[200~b\001c\033[D", "d\005\033[201~", "\r"), "next")
  expect_identical(r$x, "abcd")
  # outside the paste, in its read, the key hands the draft over
  r = idle_read("a", list("\033[200~b\033[201~\003c"), "next")
  expect_identical(r$kept, "ab")
  expect_identical(r$x, "next")
  # in a paste left open, a Ctrl-C read more than 2 s after its last read hands over, as in a run
  now = 0
  local_mocked_bindings(reactor_now = function() now)
  later = function(t, keys) {
    function() {
      now <<- t
      keys
    }
  }
  # (were it dropped, the zz after it would join the draft)
  r = idle_read("a", list("\033[200~b\r", later(1, "\003c"), later(3.5, "\003zz")), "next")
  expect_identical(r$kept, "\"\"\"\nab\nc\n\"\"\"")
  expect_identical(r$x, "next")
})

test_that("readline's read at the prompt starts the composer afresh (FIX-28)", {
  # a run ended with a paste open and no draft: its next run's Enter steers again
  local_readline("next")
  rd = console_reader()
  rd$compose = compose("\033[200~\r", now = 0)$state
  expect_true(rd$compose$bracket)
  written(function() expect_identical(rd$read("peter> "), "next"))
  expect_null(rd$compose)
})

test_that("an emptied draft hands over to readline at the same prompt; Ctrl-C keeps it first", {
  testthat::local_reproducible_output(unicode = TRUE)
  r = idle_read("ab", list("\177", "\025"), "/exit")
  expect_identical(r$x, "/exit")
  expect_identical(r$rows, "")
  expect_identical(r$prompts, "peter> ")
  expect_identical(r$kept, character())
  expect_identical(r$stty, c("-g", keys_mode, "SAVED -paste", "-g"))
  # Ctrl-C adds the draft to the history and lists it, as Codex clears its composer
  r = idle_read("and plot", list(ctrl_c), "next")
  expect_identical(r$x, "next")
  # then a blank row, as above every prompt after a run (review)
  expect_identical(r$rows, c(kept_line("and plot"), "", ""))
  expect_identical(r$prompts, "peter> ")
  expect_identical(r$kept, "and plot")
  expect_null(r$draft)
  expect_identical(r$stty, c("-g", keys_mode, "SAVED -paste", "-g"))
  # in character mode Ctrl-C is a key read like any other; the keys before it count (review)
  r = idle_read("and plot", list(" it\003x"), "next")
  expect_identical(r$rows, c(kept_line("and plot it"), "", ""))
  expect_identical(r$kept, "and plot it")
  # a cursor key, which only readline's editing has, hands the draft over the same way, before
  # the keys after it reach the editor (review)
  for (k in c("\033[D", "\033[C", "\033OH", "\033[4~", "\001", "\005")) {
    r = idle_read("and colour by gear", list(paste0("x", k), "yz\r"), "next")
    expect_identical(r$kept, "and colour by gearx", info = k)
    expect_identical(r$x, "next", info = k)
  }
})

test_that("a hand-over keeps the editor's modes until readline is called, which erases the row", {
  withr::local_options(cli.unicode = TRUE, cli.num_colors = 1L, cli.width = 80L)
  stty = character()
  keys = character()
  at_read = NULL
  local_mocked_bindings(
    tty_modes = function(modes = "-g") {
      stty <<- c(stty, paste(modes, collapse = " "))
      if (identical(modes, "-g")) "SAVED" else character()
    },
    console_typed_chars = function(rd, wait) {
      k = keys[1L]
      keys <<- keys[-1L]
      if (is.na(k)) "" else k
    },
    gptr_readline = function(prompt = "", ...) {
      at_read <<- list(stty = stty, prompt = prompt, tty = the$tty)
      "X"
    },
    console_readline_tty = function() TRUE)
  withr::defer(tty_restore())
  rd = console_reader()
  idle = function(k) {
    stty <<- character()
    keys <<- k
    rd$compose = list(draft = "and colour")
    x = NULL
    written(function() x <<- console_idle(rd, "peter> "))
    x
  }
  # Ctrl-U: the echo stays off until the reader calls readline, after the completer and the band
  expect_null(idle("\025"))
  expect_identical(stty, c("-g", keys_mode))
  expect_false(is.null(the$tty))
  expect_identical(rd$handed, the$tty)
  written(function() expect_identical(rd$read("peter> "), "X"))
  expect_identical(at_read$stty, c("-g", keys_mode, "SAVED -paste", "-g"))
  expect_null(at_read$tty)
  expect_identical(at_read$prompt, "\001\r\033[K\002peter> ")
  expect_null(the$tty)
  expect_null(rd$handed)
  # where R's readline does not read the tty the editor restores at once, and the prompt is plain
  local_mocked_bindings(console_readline_tty = function() FALSE)
  expect_null(idle("\025"))
  expect_identical(stty, c("-g", keys_mode, "SAVED -paste", "-g"))
  expect_null(rd$handed)
  written(function() rd$read("peter> "))
  expect_identical(at_read$prompt, "peter> ")
  # a line sent at the editor restores at once and calls no readline
  local_mocked_bindings(console_readline_tty = function() TRUE)
  at_read = NULL
  expect_identical(idle("x\r"), "and colourx")
  expect_identical(stty, c("-g", keys_mode, "SAVED -paste", "-g"))
  expect_null(rd$handed)
  expect_null(at_read)
})
