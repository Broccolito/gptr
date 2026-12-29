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
  gsub("[0-9]{4}-[0-9]{2}-[0-9]{2} [0-9]{2}:[0-9]{2} UTC", "<time>", x[-seq_len(10L)])
}

# Run the record of a session with gptr_source(), and as the Knit button does, which must leave the
# same objects; returns the environment gptr_source() ran in
rerun_record = function(s, .env = parent.frame()) {
  e = new.env()
  utils::capture.output(gptr_source(record_file(s), envir = e))
  if (requireNamespace("knitr", quietly = TRUE)) {
    k = new.env()
    dir = withr::local_tempdir(.local_envir = .env)
    root = knitr::opts_knit$get("root.dir")
    on.exit(knitr::opts_knit$set(root.dir = root))
    knitr::knit(record_file(s), file.path(dir, "out.md"), quiet = TRUE, envir = k)
    expect_identical(as.list(k, sorted = TRUE), as.list(e, sorted = TRUE))
  }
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
  expect_identical(record_text(s)[1:9], c(
    "Reruns what gptr ran. Objects you made yourself are not rebuilt.", "",
    paste0("<!-- gptr session ", id, ", ../sessions/", basename(session_data(s)$file),
           ". gptr rewrites this file: edit a copy. -->"),
    "", "```{r, include=FALSE}", "library(gptr)", "knitr::knit_patterns$set(ref.chunk = NULL)",
    paste0("knitr::opts_knit$set(root.dir = \"", root, "\")"), "```"))
  expect_identical(record_body(s), c(
    "## 1 \u00b7 <time>", "", "> Add", "> ", "> one and one", "",
    "```{r}", "n = 1 + 1", "print(n)", "#> [1] 2", "```", "",
    "read: notes.txt", "", "Two.", "", "Really.", "",
    "## 2 \u00b7 <time>", "", "> Thanks", "", "Bye."))
  if (!is_windows()) expect_identical(format(file.mode(record_file(s))), "600")
})

test_that("the output in the record has no line meant for the model alone", {
  skip_on_cran()
  local_project()
  fake = gptr_fake_provider(list(
    fake_tool("r", code = paste("x = 1:5", "f = function() stop('boom')", "plot(1)",
                                "warning('careful')", "cat('+ x\\n')", "f()", sep = "\n")),
    fake_tool("r", code = "x[1] = 2L\nrm(f)"), "Done."))
  s = peter("go", model = fake, mode = "auto", envir = new.env())
  expect_identical(grep("^#>", record_text(s), value = TRUE), c(
    "#> Warning: careful", "#> + x", "#> Error in f(): boom  [expression at line 6]"))
})

test_that("a search of the records leaves its hits out of the record of the session it ran in", {
  skip_on_cran()
  local_project()
  fake = gptr_fake_provider(function(req) {
    if (length(req$last_results)) return("Found it.")
    fake_tool("r", code = "peter$grep('batch 7731', '.gptr/transcripts')")
  })
  first = peter("Remember batch 7731", model = fake, mode = "auto", envir = new.env())
  s = peter("Look it up", model = fake, mode = "auto", envir = new.env())
  result = Find(function(e) identical(e$message$role, "tool_result"), session_data(s)$entries)
  expect_match(msg_text(result$message), "Remember batch 7731", fixed = TRUE)
  expect_false(any(grepl("Remember batch 7731", record_text(s), fixed = TRUE)))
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
  e = rerun_record(s)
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
  x = record_code("a = 1; b =\n  2\nrepeat {}", "Error: Timed out after 1s", "timeout", 2L)
  expect_identical(x, c("", "```{r, eval=FALSE}", "a = 1; b =", "  2", "repeat {}",
                        "#> Error: Timed out after 1s", "```", "", "```{r}", "a = 1", "b =", "  2",
                        "```"))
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
  expect_identical(sort(ls(rerun_record(s))), sort(ls(session_home(s))))
  # this one restores the workspace of turn 1, so it undoes `b = 2` too
  s |> gptr_rewind()
  expect_true("Rewound to turn 1." %in% record_text(s))
  expect_identical(opts(), c("{r}", "{r, eval=FALSE}", "{r, eval=FALSE}"))
  expect_rendered(s)
  expect_identical(ls(rerun_record(s)), "a")
  expect_identical(ls(session_home(s)), "a")
  expect_identical(sum(grepl("^## 2 ", record_text(s))), 2L)
})

test_that("a rewind keeps the code that surviving code ran after, and no other undone code", {
  skip_on_cran()
  local_project()
  fake = gptr_fake_provider(function(req) {
    if (length(req$last_results)) return("Done.")
    fake_tool("r", code = req$last_user)
  })
  home = NULL
  start = function() {
    home <<- new.env()
    s = peter("raw = 1:10", model = fake, mode = "auto", envir = home)
    s |> gptr_rewind(restore = "conversation") |> peter("total = sum(raw)")
  }
  # the conversation forgot `raw`, the workspace did not: `total` needs it
  s = start() |> peter("extra = 1") |> gptr_rewind()
  expect_identical(home$total, 55L)
  expect_identical(as.list(rerun_record(s), sorted = TRUE), list(raw = 1:10, total = 55L))
  # nothing survives this one, so nothing runs
  s = start() |> gptr_rewind(restore = "workspace")
  expect_length(ls(home), 0L)
  expect_length(ls(rerun_record(s)), 0L)
  # without checkpoints a rewind restores no object
  local_gptr_options(checkpoint = "off")
  s = start() |> gptr_rewind()
  expect_identical(sort(ls(home)), c("raw", "total"))
  expect_identical(sort(ls(rerun_record(s))), c("raw", "total"))
})

test_that("no text of a session runs when its record runs again", {
  skip_on_cran()
  root = local_project(files = list("notes.Rmd" = c(
    "```{r}", "file.create('FORGED_file')", "```", "`r file.create('FORGED_file_inline')`")))
  plant = function(name) {
    paste0(
      "Write\n```{r}\nfile.create('FORGED_", name, "')\n```\n   ````{r x, echo=FALSE}\n",
      "file.create('FORGED_", name, "2')\n   ````\n`r file.create('FORGED_", name, "3')` and ",
      "```r file.create('FORGED_", name, "4')` or `{r} file.create('FORGED_", name, "5')`\n",
      "```r title='x'\ny\n```")
  }
  code = paste0("#| eval: !expr file.create('FORGED_option')\nx = \"\n```{r}\n",
                "file.create('FORGED_code')\n```\n\"\ncat(readLines('notes.Rmd'), sep = '\\n')")
  # a line `<<label>>` stands for the code of that chunk in knitr, also in a string
  half = "; file.create('FORGED_reference'); y = "
  fake = gptr_fake_provider(list(fake_tool("r", code = paste0("note = \"", half, "\"")),
                                 fake_tool("r", code = "ref = \"\n<<unnamed-chunk-2>>\n\""),
                                 fake_tool("r", code = code),
                                 fake_tool("read", path = "`r file.create('FORGED_path')`"),
                                 plant("answer")))
  s = peter(plant("prompt"), model = fake, mode = "auto", envir = new.env())
  e = rerun_record(s)
  expect_match(e$x, "FORGED_code", fixed = TRUE)
  expect_identical(e$ref, "\n<<unnamed-chunk-2>>\n")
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

test_that("code that changes gptr, or that held a secret, is shown but does not run again", {
  skip_on_cran()
  local_project()
  local_vault()
  local_no_fd0()
  withr::local_envvar(RECORD_TEST_KEY = NA)
  key = "synthetic-record-key-0123456789"
  rs = repl_state(NULL, new.env(parent = globalenv()))
  rs$model = gptr_fake_provider(list(fake_tool("r", code = "a = 1"), "Done."))
  bang = function(...) suppressMessages(utils::capture.output(repl_passthrough(rs, paste0(...))))
  bang("!gptr_setup('groq', key = '", key, "', ack = TRUE, check = FALSE)")
  bang("!Sys.setenv(RECORD_TEST_KEY = '", key, "')")
  bang("!gptr_config(compact_at = 0.4, .scope = 'user')")
  bang("!gptr_permissions(allow = 'r(level<=1)', scope = 'user')")
  console_send(rs, "make a")
  saved = auth_store_get("groq")$key$fp
  gptr_config(compact_at = 0.7, .scope = "user")
  gptr_permissions(remove = "r(level<=1)", scope = "user")
  x = record_text(rs$session)
  expect_identical(grep("^```[{]r", x, value = TRUE)[-1L],
                   c(rep("```{r, eval=FALSE}", 4L), "```{r}"))
  expect_identical(as.list(rerun_record(rs$session)), list(a = 1))
  expect_identical(auth_store_get("groq")$key$fp, saved)
  expect_identical(Sys.getenv("RECORD_TEST_KEY"), key)
  expect_identical(settings_read("user")$compact_at, 0.7)
  expect_length(settings_read("user")$permissions$allow, 0L)
  # nor does the part of stopped code that completed
  expect_identical(grep("^```[{]r", record_code("gptr_reload(); repeat {}", NULL, "timeout", 1L),
                        value = TRUE), "```{r, eval=FALSE}")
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

test_that("a record that could not be written is written whole with the next entry", {
  skip_on_cran()
  local_project()
  fake = gptr_fake_provider(function(req) {
    if (length(req$last_results)) return("Done.")
    fake_tool("r", code = req$last_user)
  })
  s = peter("a = 1", model = fake, mode = "auto", envir = new.env())
  file = record_file(s)
  # a folder in its place cannot be appended to, on any system and as any user
  unlink(file)
  dir.create(file)
  expect_no_warning(s |> peter("b = a + 1"))
  expect_null(record_of(s))
  unlink(file, recursive = TRUE)
  s |> peter("d = b + 1")
  expect_rendered(s)
  expect_identical(as.list(rerun_record(s), sorted = TRUE), list(a = 1, b = 2, d = 3))
  # a project where none can be written
  local_project(files = list(".gptr/transcripts" = "a file"))
  s = peter("a = 1", model = fake, mode = "auto", envir = new.env())
  expect_null(record_of(s))
})

test_that("the `transcript` setting counts from the next entry on", {
  skip_on_cran()
  local_project()
  fake = gptr_fake_provider(function(req) "ok")
  s = peter("one", model = fake, envir = new.env())
  old = record_text(s)
  local_gptr_options(transcript = "off")
  s |> peter("two")
  expect_identical(record_text(s), old)
  local_gptr_options(transcript = "file")
  s |> peter("three")
  expect_rendered(s)
  expect_true("> two" %in% record_text(s))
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
  expect_identical(x[1:6], c("```{r}", "a = 5; a", "#> [1] 5", "```", "", "## 1 \u00b7 <time>"))
  # the output of a !! line stays with the person
  i = match("secret_table = 7; secret_table", x)
  expect_identical(x[i + -1:1], c("```{r}", "secret_table = 7; secret_table", "```"))
  expect_identical(x[match("d = 8; stop('late')", x) - 1L], "```{r, error=1}")
  e = rerun_record(s)
  expect_identical(mget(c("a", "b", "d", "secret_table"), envir = e),
                   list(a = 5, b = 6, d = 8, secret_table = 7))
})

test_that("gptr_source() runs a record in its session's folder and names the files it leaves", {
  skip_on_cran()
  root = local_project(files = list("d.csv" = c("v", "1", "2")))
  fake = gptr_fake_provider(list(
    fake_tool("write", path = "out/notes.txt", content = "one"),
    fake_tool("edit", path = "d.csv", edits = list(list(oldText = "2", newText = "5"))),
    fake_tool("edit", path = "d.csv", edits = list(list(oldText = "absent", newText = "5"))),
    fake_tool("r", code = "d = read.csv('d.csv')\nhere = basename(getwd())"), "Done.",
    fake_tool("write", path = "undone.txt", content = "x"), "Written."))
  s = peter("go", model = fake, mode = "auto", envir = new.env())
  s |> peter("more") |> gptr_rewind()
  file = record_file(s)
  old = readLines(file)
  e = new.env()
  said = NULL
  local_gptr_options(quiet = FALSE)
  read = local_calls("doc_read")
  withr::with_dir(tempdir(), {
    here = getwd()
    withCallingHandlers(
      out <- withVisible(gptr_source(file, envir = e)),
      gptr_message_notice = function(m) said <<- c(said, trimws(conditionMessage(m))))
    expect_identical(getwd(), here)
  })
  expect_identical(read(), c(doc_read = 1L))
  expect_identical(said, paste("Files the agent wrote with its file tools are not rebuilt:",
                               "out/notes.txt, d.csv."))
  expect_identical(e$here, basename(root))
  expect_identical(e$d, session_home(s)$d)
  expect_false(out$visible)
  expect_identical(readLines(file), old)
  expect_true("write: undone.txt (undone)" %in% old)
})

test_that("gptr_source() stops at the first chunk that fails and names it", {
  skip_on_cran()
  local_project()
  fake = gptr_fake_provider(list(fake_tool("r", code = "a = mine + 1"),
                                 fake_tool("r", code = "b = 2"), "Done."))
  home = list2env(list(mine = 1))
  s = peter("go", model = fake, mode = "auto", envir = home)
  file = record_file(s)
  e = new.env()
  err = expect_error(gptr_source(file, envir = e), class = "gptr_error_record_chunk")
  expect_identical(err$line, match("a = mine + 1", readLines(file)) - 1L)
  expect_match(conditionMessage(err), paste0("line ", err$line, ".*object 'mine' not found"))
  expect_length(ls(e), 0L)
  e$mine = 1
  gptr_source(file, envir = e)
  expect_identical(mget(c("a", "b"), envir = e), list(a = 2, b = 2))
  # a project that moved: the code runs in the current one
  local_gptr_options(quiet = FALSE)
  writeLines(sub("root.dir = .*$", "root.dir = \"/no/such/folder\")", readLines(file)), "copy.Rmd")
  expect_message(out <- utils::capture.output(gptr_source("copy.Rmd", envir = e, echo = TRUE)),
                 "/no/such/folder", class = "gptr_message_notice")
  expect_true("> b = 2" %in% out)
  writeLines(c("```{r}", "1", "```"), "report.Rmd")
  expect_error(gptr_source("report.Rmd"), class = "gptr_error_invalid_argument")
})

test_that("the agent that runs a record gets its objects, not its compactions", {
  skip_on_cran()
  local_project()
  fake = gptr_fake_provider(list(fake_tool("r", code = "a = 1; peter$compact()"), "## Goal\n- a",
                                 "Done."))
  s = peter("make a", model = fake, mode = "auto", envir = new.env())
  expect_true("## Goal" %in% record_text(s))
  fake = gptr_fake_provider(list(
    fake_tool("r", code = paste0("gptr_source('", record_file(s), "')")), "Rebuilt."))
  s2 = peter("rebuild it", model = fake, mode = "auto", envir = new.env())
  expect_identical(session_home(s2)$a, 1)
  expect_identical(s2$text, "Rebuilt.")
  expect_length(fake_requests(fake), 2L)
})

test_that("a record that runs itself again runs once", {
  skip_on_cran()
  local_project()
  local_no_fd0()
  rs = repl_state(NULL, new.env(parent = globalenv()))
  rs$model = gptr_fake_provider(list(fake_tool("r", code = "a = 1"), "Done.",
                                     fake_tool("r", code = "a = a + 1"), "Done."))
  console_send(rs, "make a")
  repl_passthrough(rs, paste0("!gptr_source('", record_file(rs$session), "')"))
  console_send(rs, "add one")
  expect_identical(as.list(rerun_record(rs$session)), list(a = 2))
})

test_that("sub-agents of a record answer from their own sessions, and rebuild their objects", {
  skip_on_cran()
  root = local_project()
  fake = gptr_fake_provider(function(req) {
    if (length(req$last_results)) return(paste("did:", req$last_user))
    fake_tool("r", code = switch(req$last_user,
      go = "n = 2\nr = peter('double n')\nsaid = r$text\nk = r$value",
      "j = n * 2\ngptr_return(j)"))
  })
  s = peter("go", model = fake, mode = "auto", envir = new.env())
  kid = session_data(s)$children[[1L]]
  files = list.files(root, recursive = TRUE, all.files = TRUE)
  live_forget(kid)
  asked = length(fake$log$requests)
  e = new.env()
  gptr_source(record_file(s), envir = e)
  expect_identical(mget(c("n", "k", "said"), envir = e), list(n = 2, k = 4, said = "did: double n"))
  expect_false(exists("j", envir = e))
  expect_identical(list.files(root, recursive = TRUE, all.files = TRUE), files)
  # without its session the call stops: a record asks no model
  unlink(session_data(kid)$file)
  err = expect_error(gptr_source(record_file(s), envir = new.env()),
                     class = "gptr_error_record_chunk")
  expect_s3_class(err$parent, "gptr_error_not_recorded")
  # neither does a team have a recorded answer
  x = readLines(record_file(s))
  writeLines(sub("^r = peter.*", "peter('x', agents = list(a = gptr_agent(system = 'S')))", x),
             "t.Rmd")
  err = expect_error(gptr_source("t.Rmd", envir = new.env()), class = "gptr_error_record_chunk")
  expect_s3_class(err$parent, "gptr_error_not_recorded")
  expect_identical(length(fake$log$requests), asked)
})

test_that("the record of a fork finds the sub-agents its source had started", {
  skip_on_cran()
  local_project()
  n = 0
  fake = gptr_fake_provider(function(req) {
    if (length(req$last_results)) return("Done.")
    if (identical(req$last_user, "kid")) return(paste("kid", n <<- n + 1))
    fake_tool("r", code = req$last_user)
  })
  s = peter("a = peter('kid')$text", model = fake, mode = "auto", envir = new.env())
  f = gptr_fork(s) |> peter("b = peter('kid')$text")
  # one that the source starts after the fork is not the fork's
  s |> peter("d = peter('kid')$text")
  f |> peter("e = peter('kid')$text")
  kids = function(s) as.list(rerun_record(s), sorted = TRUE)
  expect_identical(kids(f), list(a = "kid 1", b = "kid 2", e = "kid 4"))
  expect_identical(kids(s), list(a = "kid 1", d = "kid 3"))
  f2 = gptr_fork(f) |> peter("g = 5")
  expect_identical(kids(f2), list(a = "kid 1", b = "kid 2", e = "kid 4", g = 5))
})

test_that("a System 1 call in a record asks no model, also when the record is knitted", {
  skip_on_cran()
  skip_if_not_installed("knitr")
  local_project()
  judge = local_fake_provider(list(0.9), name = "judge", type = "classifier")
  fake = gptr_fake_provider(list(
    fake_tool("r", code = "ok = peter('Is it even?', c(a = 2), model = 'judge/judge-s1')"), "Yes."))
  s = peter("go", model = fake, mode = "auto", envir = new.env())
  expect_true(rerun_record(s)$ok[["a"]])
  expect_length(fake_requests(judge), 1L)
  # a model that is not offline, and no answer in the cache
  judge$offline = FALSE
  off = gptr_register(judge)
  withr::defer(off())
  unlink(".gptr/cache", recursive = TRUE)
  said = "Replay mode.*Run gptr_source[(][)] with replay = \"live\""
  expect_error(gptr_source(record_file(s), envir = new.env()), said)
  out = file.path(withr::local_tempdir(), "out.md")
  withr::local_options(gptr.replay = "auto")
  knitr::knit(record_file(s), out, quiet = TRUE, envir = new.env())
  expect_match(paste(readLines(out), collapse = " "), said)
})

test_that("the agent finds in the record what a checkpoint left out, and a new session does", {
  skip_on_cran()
  for (place in c("root", "folder", "temporary")) {
    local_project(gptr = place != "temporary")
    if (place == "folder") {
      dir.create("analysis")
      withr::local_dir("analysis")
    }
    fake = gptr_fake_provider(function(req) {
      if (length(req$last_results)) return(msg_text(req$last_results[[1L]]))
      if (grepl("^move", req$last_user)) return(fake_tool("r", code = "setwd(tempdir())"))
      if (grepl("^<compaction_request>", req$last_user)) return("The data were read.")
      if (!grepl("^recall", req$last_user)) return("The batch effect was 0.731.")
      expect_no_match(paste(rapply(req$messages, as.character, how = "unlist"), collapse = " "),
                      "0.731", fixed = TRUE)
      env = Filter(function(b) identical(b$kind, "environment"), req$messages[[1L]]$content)
      path = sub("(?s)^.*\nHistory: (\\S+) \\(earlier sessions beside it\\)\n.*$", "\\1",
                 env[[1L]]$text, perl = TRUE)
      if (grepl("folder", req$last_user)) path = dirname(path)
      fake_tool("r", code = paste0("peter$grep('batch effect', '", path, "')"))
    })
    s = peter("how large is the effect?", model = fake, mode = "auto", envir = new.env())
    compact_run(s, "manual")
    withr::with_dir(getwd(), {
      s |> peter("move to another folder")
      s |> peter("recall it", mode = "plan")
    })
    expect_match(s$text, "0.731", fixed = TRUE)
    new = peter("recall it from the folder", model = fake, mode = "plan", envir = new.env())
    expect_match(new$text, "0.731", fixed = TRUE)
  }
  # the checkpoint of a fork names its own record
  f = gptr_fork(s) |> peter("go on")
  compact_run(f, "manual")
  last = Filter(function(e) identical(e$type, "compaction"), session_data(f)$entries)
  expect_match(utils::tail(last, 1L)[[1L]]$gptr$blocks[[2L]]$text,
               paste("Search", record_of(f), "when you need"), fixed = TRUE)
})

test_that("a session resumed in a new R process says once that its objects may be gone", {
  skip_on_cran()
  local_project()
  local_gptr_options(quiet = FALSE)
  fake = gptr_fake_provider(function(req) {
    if (length(req$last_results) || !grepl("^make", req$last_user)) return("Done.")
    fake_tool("r", code = "x = 1")
  })
  restart = function(s) {
    file = session_data(s)$file
    live_forget(s)
    lock_release(lock_path(file))
    file
  }
  notes = function() {
    sent = utils::tail(fake$log$requests, 1L)[[1L]]$messages
    ops = Filter(function(m) identical(m$role, "operator"), sent)
    grep("^R was restarted", vapply(ops, prompt_operator_text, ""), value = TRUE)
  }
  file = restart(peter("make x", model = fake, mode = "auto", envir = new.env()))
  rec = path_norm(file.path(".gptr/transcripts", sub("jsonl$", "Rmd", basename(file))))
  expect_message(s <- gptr_resume(file, envir = new.env()), class = "gptr_message_notice",
                 paste0("Objects are not restored. gptr_source(\"", rec, "\") rebuilds them."),
                 fixed = TRUE)
  s |> peter("go on")
  s |> peter("and on")
  expect_identical(notes(), paste0("R was restarted since this conversation: objects it made may ",
                                   "be gone. The {r} chunks of ", rec, " made them."))
  expect_no_message(gptr_resume(s$id), class = "gptr_message_notice")
  # a second restart says it again; a session that ran no R code has nothing to say
  suppressMessages(gptr_resume(restart(s), envir = new.env())) |> peter("go on")
  expect_length(notes(), 2L)
  plain = restart(peter("hello", model = fake, mode = "auto", envir = new.env()))
  expect_no_message(gptr_resume(plain, envir = new.env()), class = "gptr_message_notice")
})
