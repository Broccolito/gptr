# The R Markdown record of a session (R/session-record.R, D-452). One invariant carries it: the
# record equals the session file rendered.

record_file = function(s) record_path(session_data(s)$file)

record_text = function(s) readLines(record_file(s), encoding = "UTF-8")

expect_rendered = function(s) {
  expect_identical(record_text(s), record_lines(session_data(s)$file))
}

# The lines of the record after its head, without the times
record_body = function(s) {
  x = record_text(s)
  gsub("[0-9]{4}-[0-9]{2}-[0-9]{2} [0-9]{2}:[0-9]{2} UTC", "<time>", x[-seq_len(9L)])
}

# Knit the record of a session as the Knit button does; returns the environment it ran in
knit_record = function(s, .env = parent.frame()) {
  skip_if_not_installed("knitr")
  e = new.env()
  dir = withr::local_tempdir(.local_envir = .env)
  root = knitr::opts_knit$get("root.dir")
  on.exit(knitr::opts_knit$set(root.dir = root))
  knitr::knit(record_file(s), file.path(dir, "out.md"), quiet = TRUE, envir = e)
  e
}

test_that("the record is the session file rendered, after each turn, fork, resume and rewind", {
  skip_on_cran()
  local_project()
  fake = gptr_fake_provider(list(fake_tool("r", code = "n = nrow(mtcars); print(n)"), "32 rows.",
                                 fake_tool("r", code = "m = n + 1"), "Done."))
  s = peter("Count", model = fake, mode = "auto", envir = new.env())
  expect_rendered(s)
  s |> peter("Add one")
  expect_rendered(s)
  f = gptr_fork(s)
  f |> peter("Go on")
  expect_rendered(f)
  expect_false(identical(record_file(f), record_file(s)))
  s |> gptr_rewind()
  expect_rendered(s)
  s |> peter("Other way")
  expect_rendered(s)
  # a record that was edited, or that a crash left behind, is written anew when the session opens
  id = session_data(s)$id
  file = record_file(s)
  live_forget(s)
  rm(s)
  invisible(gc())
  cat("junk\n", file = file, append = TRUE)
  s = gptr_resume(id)
  s |> peter("Once more")
  expect_rendered(s)
  expect_false("junk" %in% record_text(s))
})

test_that("the record holds prompts, code with its output, other tools and answers", {
  skip_on_cran()
  root = local_project(files = list("notes.txt" = "one"))
  fake = gptr_fake_provider(list(fake_tool("r", code = "n = 1 + 1\nprint(n)"),
                                 fake_tool("read", path = "notes.txt"),
                                 "Two.\n\nReally.", "Bye."))
  s = peter("Add\n\none and one", model = fake, mode = "auto", envir = new.env())
  s |> peter("Thanks")
  id = session_data(s)$id
  expect_identical(record_text(s)[1:8], c(
    "Reruns what gptr ran. Objects you made yourself are not rebuilt.", "",
    paste0("<!-- gptr session ", id, ", ../sessions/", basename(session_data(s)$file),
           ". gptr rewrites this file: edit a copy. -->"),
    "", "```{r, include=FALSE}", "library(gptr)",
    paste0("knitr::opts_knit$set(root.dir = \"", root, "\")"), "```"))
  expect_identical(record_body(s), c(
    "## 1 \u00b7 <time>", "", "> Add", "> ", "> one and one", "",
    "```{r}", "n = 1 + 1", "print(n)", "#> [1] 2", "#> + n <numeric length 1>", "```", "",
    "read: notes.txt", "", "Two.", "", "Really.", "",
    "## 2 \u00b7 <time>", "", "> Thanks", "", "Bye."))
  if (!is_windows()) expect_identical(format(file.mode(record_file(s))), "600")
})

test_that("code that failed fails again, and refused code is shown but does not run", {
  skip_on_cran()
  local_project()
  fake = gptr_fake_provider(list(
    fake_tool("r", code = "a = 1\nstop('boom')\nwriteLines('x', 'after.txt')"),
    fake_tool("r", code = "q()"), fake_tool("r", code = "b = a + 1"), "Done."))
  s = peter("go", model = fake, mode = "auto", envir = new.env())
  x = record_text(s)
  expect_identical(grep("^```[{]r", x, value = TRUE),
                   c("```{r, include=FALSE}", "```{r, error=1}", "```{r, eval=FALSE}", "```{r}"))
  expect_true("#> Error: boom  [expression at line 2]" %in% x)
  e = knit_record(s)
  expect_identical(mget(c("a", "b"), envir = e), list(a = 1, b = 2))
  # what stood after the failure never ran, so it does not run now
  expect_false(file.exists("after.txt"))
})

test_that("plan mode's code ran in a throwaway environment, so it is shown but does not run", {
  skip_on_cran()
  local_project()
  fake = gptr_fake_provider(list(fake_tool("r", code = "x = 2; x"), "It would be 2."))
  s = peter("What if?", model = fake, mode = "plan", envir = new.env())
  expect_true(all(c("```{r, eval=FALSE}", "#> [1] 2") %in% record_text(s)))
})

test_that("of code that timed out only the expressions that completed run again", {
  x = record_code("a = 1; b =\n  2\nrepeat {}", "[status: timeout]", "timeout", 2L)
  expect_identical(x, c("", "```{r, eval=FALSE}", "a = 1; b =", "  2", "repeat {}",
                        "#> [status: timeout]", "```", "", "```{r}", "a = 1", "b =", "  2", "```"))
  expect_identical(record_code("repeat {}", NULL, "timeout", 0L)[2L], "```{r, eval=FALSE}")
})

test_that("a rewind stops undone code from running again, unless it kept the workspace", {
  skip_on_cran()
  local_project()
  fake = gptr_fake_provider(list(fake_tool("r", code = "a = 1"), "A.",
                                 fake_tool("r", code = "b = 2"), "B.",
                                 fake_tool("r", code = "d = 4"), "D."))
  s = peter("one", model = fake, mode = "auto", envir = new.env())
  s |> peter("two") |> gptr_rewind(restore = "conversation")
  opts = function() sub("^```", "", grep("^```[{]r", record_text(s), value = TRUE)[-1L])
  expect_true("Rewound the conversation to turn 1." %in% record_text(s))
  expect_identical(opts(), c("{r}", "{r}"))
  s |> peter("three")
  expect_identical(opts(), c("{r}", "{r}", "{r}"))
  expect_identical(sort(ls(knit_record(s))), sort(ls(session_home(s))))
  # this one restores the workspace of turn 1, so it undoes `b = 2` too
  s |> gptr_rewind()
  expect_true("Rewound to turn 1." %in% record_text(s))
  expect_identical(opts(), c("{r}", "{r, eval=FALSE}", "{r, eval=FALSE}"))
  expect_rendered(s)
  expect_identical(ls(knit_record(s)), "a")
  expect_identical(ls(session_home(s)), "a")
  expect_identical(sum(grepl("^## 2 ", record_text(s))), 2L)
})

test_that("no text of a session runs when its record is knitted", {
  skip_on_cran()
  root = local_project(files = list("notes.Rmd" = c(
    "```{r}", "file.create('FORGED_file')", "```", "`r file.create('FORGED_file_inline')`")))
  plant = function(name) paste0(
    "Write\n```{r}\nfile.create('FORGED_", name, "')\n```\n   ````{r x, echo=FALSE}\n",
    "file.create('FORGED_", name, "2')\n   ````\n`r file.create('FORGED_", name, "3')` and ",
    "```r file.create('FORGED_", name, "4')` or `{r} file.create('FORGED_", name, "5')`\n",
    "```r title='x'\ny\n```")
  code = paste0("#| eval: !expr file.create('FORGED_option')\nx = \"\n```{r}\n",
                "file.create('FORGED_code')\n```\n\"\ncat(readLines('notes.Rmd'), sep = '\\n')")
  fake = gptr_fake_provider(list(fake_tool("r", code = code),
                                 fake_tool("read", path = "`r file.create('FORGED_path')`"),
                                 plant("answer")))
  s = peter(plant("prompt"), model = fake, mode = "auto", envir = new.env())
  e = knit_record(s)
  expect_match(e$x, "FORGED_code", fixed = TRUE)
  expect_identical(list.files(root, "FORGED", recursive = TRUE, all.files = TRUE), character())
  expect_identical(list.files(dirname(record_file(s)), "FORGED"), character())
  # a fence without a chunk header stays as it was written
  expect_true("```r title='x'" %in% record_text(s))
})

test_that("the record holds no registered secret", {
  skip_on_cran()
  local_project()
  local_vault()
  secret = "synthetic-record-key-0123456789"
  secret_register(secret, "RECORD_TEST_KEY", "test")
  fake = gptr_fake_provider(list(fake_tool("r", code = paste0("k = '", secret, "'; print(k)")),
                                 paste("It is", secret)))
  s = peter("Use the key", model = fake, mode = "yolo", envir = new.env())
  x = record_text(s)
  expect_false(any(grepl(secret, x, fixed = TRUE)))
  expect_true(any(grepl("[secret:RECORD_TEST_KEY]", x, fixed = TRUE)))
})

test_that("`transcript = \"off\"` keeps no record, and a file outside sessions/ gets none", {
  skip_on_cran()
  local_project()
  fake = gptr_fake_provider(list("ok"))
  local_gptr_options(transcript = "off")
  s = peter("hi", model = fake, envir = new.env())
  expect_true(file.exists(session_data(s)$file))
  expect_false(file.exists(record_file(s)))
  expect_null(record_path(file.path(tempdir(), "x.jsonl")))
})

test_that("compactions, steers, sub-agents and served R code are in the record", {
  seen = new.env()
  at = "2026-12-29T02:40:07.123Z"
  entry = function(...) record_entry(c(list(timestamp = at), list(...)), seen = seen)
  user = function(text, turn, ...) {
    entry(type = "message", message = msg_user(text, ...), gptr = list(turn = turn))
  }
  expect_identical(user("go", 1L), c("", "## 1 \u00b7 2026-12-29 02:40 UTC", "", "> go"))
  expect_identical(user("also", 1L, source = "follow_up"), c("", "> also"))
  expect_identical(entry(type = "custom_message", custom_type = "gptr.operator",
                         message = msg_operator("steer_relay", "relay", origin_text = "faster")),
                   c("", "> faster"))
  expect_null(entry(type = "custom_message", custom_type = "gptr.operator",
                    message = msg_operator("mode", "Mode is now plan.")))
  expect_identical(entry(type = "compaction", summary = "Counted rows.\nNext: plots."),
                   c("", "## Compaction \u00b7 2026-12-29 02:40 UTC", "", "Counted rows.",
                     "Next: plots."))
  expect_identical(entry(type = "custom", custom_type = "gptr.subagent",
                         data = list(file = "/p/.gptr/sessions/20261229T024007_s1.jsonl")),
                   c("", "Sub-agent: 20261229T024007_s1.Rmd"))
  expect_identical(entry(type = "custom", custom_type = "gptr.mcp_r",
                         data = list(code = "1 + 1", text = "[1] 2", status = "ok")),
                   c("", "```{r}", "1 + 1", "#> [1] 2", "```"))
  expect_null(entry(type = "custom", custom_type = "gptr.usage", data = list()))
})

test_that("the person's ! lines are in the record, those typed before the first prompt too", {
  skip_on_cran()
  local_project()
  local_no_fd0()
  rs = repl_state(NULL, new.env(parent = globalenv()))
  rs$model = gptr_fake_provider(list(fake_tool("r", code = "b = a + 1"), "It is 6."))
  utils::capture.output(repl_passthrough(rs, "!a = 5; a"))
  console_send(rs, "add one")
  utils::capture.output(repl_passthrough(rs, "!!secret_table = 7; secret_table"))
  utils::capture.output(repl_passthrough(rs, "!d = 8; stop('late')"), type = "message")
  s = rs$session
  expect_rendered(s)
  expect_identical(session_data(s)$entries[[1L]]$custom_type, "gptr.frozen")
  x = record_body(s)
  expect_identical(x[1:7], c("```{r}", "a = 5; a", "#> [1] 5", "#> + a <numeric length 1>", "```",
                             "", "## 1 \u00b7 <time>"))
  # the output of a !! line stays with the person
  i = match("secret_table = 7; secret_table", x)
  expect_identical(x[i + -1:1], c("```{r}", "secret_table = 7; secret_table", "```"))
  expect_identical(x[match("d = 8; stop('late')", x) - 1L], "```{r, error=1}")
  e = knit_record(s)
  expect_identical(mget(c("a", "b", "d", "secret_table"), envir = e),
                   list(a = 5, b = 6, d = 8, secret_table = 7))
})
