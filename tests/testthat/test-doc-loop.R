# Until loops (P39; D-420 to D-425): rounds of edits to the code above the call, re-runs from the
# file, the gate on `until`, the record of a finished loop and the permission gate of a re-run

loop_rmd = function(k = 1, call = "peter(\"Raise score.\", until = score >= 0.3)") {
  c("```{r model}", paste0("k = ", k), "```", "", "```{r evaluate}", "score = k / 10", "```", "",
    "```{r peter}", call, "```")
}

loop_edit = function(path, old, new) {
  fake_tool("edit", path = path, edits = list(list(oldText = old, newText = new)))
}

loop_knit = function(rmd, envir = new.env(parent = globalenv())) {
  md = sub("[.]Rmd$", ".md", rmd)
  knitr::knit(rmd, output = md, envir = envir, quiet = TRUE)
  list(envir = envir, md = paste(readLines(md), collapse = "\n"))
}

# Run the three chunks of loop.Rmd from a mocked RStudio editor of document "ed1", its text in
# ed$buffer (RStudio's R runs no script; the test runner may); `...` replaces editor functions
loop_rstudio = function(ed, ..., call = loop_rmd()[10L], .env = parent.frame(),
                        steps = list(loop_edit("loop.Rmd", "k = 1", "k = 2"), "k is 2.",
                                     loop_edit("loop.Rmd", "k = 2", "k = 3"), "k is 3.")) {
  local_doc_e2e(steps, .env = .env)
  rmd = file.path(getwd(), "loop.Rmd")
  lines = loop_rmd(call = call)
  writeLines(lines, rmd)
  ed$buffer = c(lines, "")
  mocks = utils::modifyList(list(
    doc_rscript_running = function() NULL,
    doc_site_ide = function(call, ph, call0) {
      list(kind = "ide", path = path_norm(rmd), ide_id = "ed1", contents = ed$buffer,
           cursor = NA_integer_, backend = "rstudio")
    },
    doc_ide_context = function(id = NULL) list(id = "ed1", path = rmd, contents = ed$buffer),
    doc_ide_modify = function(edit, id) ed$buffer = c(readLines(rmd), ""),
    doc_ide_save = function(id) invisible(NULL)
  ), list(...))
  do.call(testthat::local_mocked_bindings, c(mocks, .env = .env))
  e = new.env(parent = globalenv())
  for (x in lines[c(2L, 6L, 10L)]) eval(str2lang(x), e)
  e
}

loop_user_texts = function(fake) {
  unique(unlist(lapply(fake_requests(fake), function(req) {
    vapply(Filter(function(m) identical(m$role, "user"), req$messages), msg_text, "")
  })))
}

test_that("an until loop edits the chunks above its call until the rule holds", {
  skip_if_not_installed("knitr")
  env = local_doc_e2e(list(loop_edit("loop.Rmd", "k = 1", "k = 2"), "k is 2.",
                           loop_edit("loop.Rmd", "k = 2", "k = 3"), "k is 3."))
  local_gptr_options(quiet = FALSE)
  rmd = file.path(getwd(), "loop.Rmd")
  writeLines(loop_rmd(), rmd)
  res = loop_knit(rmd)
  expect_identical(res$envir$score, 0.3)
  expect_identical(readLines(rmd), loop_rmd(k = 3))
  expect_length(fake_requests(env$fake), 4L)
  first = loop_user_texts(env$fake)[1L]
  expect_match(first, "loop.Rmd", fixed = TRUE)
  expect_match(first, "chunk `peter`", fixed = TRUE)
  expect_match(first, "score >= 0.3", fixed = TRUE)
  expect_match(first, "k = 1", fixed = TRUE)
  expect_match(res$md, "`until` holds after 2 rounds; best score = 0.3. The file changed",
               fixed = TRUE)
})

test_that("a round that does not improve the score is undone, and two in a row end the loop", {
  skip_if_not_installed("knitr")
  env = local_doc_e2e(list(loop_edit("loop.Rmd", "k = 1", "k = 0"), "Lowered.",
                           loop_edit("loop.Rmd", "k = 1", "k = 1 # same"), "Same."))
  rmd = file.path(getwd(), "loop.Rmd")
  writeLines(loop_rmd(), rmd)
  res = loop_knit(rmd)
  expect_identical(readLines(rmd), loop_rmd())
  expect_identical(res$envir$score, 0.1)
  expect_length(fake_requests(env$fake), 4L)
  expect_match(loop_user_texts(env$fake)[2L], "restored the best version", fixed = TRUE)
})

test_that("budget$runs caps the rounds, and the next run of the unchanged document asks no model", {
  skip_if_not_installed("knitr")
  env = local_doc_e2e(list(loop_edit("loop.Rmd", "k = 1", "k = 2"), "k is 2.",
                           loop_edit("loop.Rmd", "k = 2", "k = 3"), "k is 3."))
  local_gptr_options(quiet = FALSE)
  rmd = file.path(getwd(), "loop.Rmd")
  call = "peter(\"Raise score.\", until = score >= 0.3, budget = list(runs = 1))"
  writeLines(loop_rmd(call = call), rmd)
  loop_knit(rmd)
  expect_identical(readLines(rmd), loop_rmd(k = 2, call = call))
  expect_length(fake_requests(env$fake), 2L)
  res = loop_knit(rmd)
  expect_length(fake_requests(env$fake), 2L)
  expect_identical(res$envir$score, 0.2)
  expect_match(res$md, "ended earlier (it ran 1 round;", fixed = TRUE)
  local_gptr_options(replay = "live")
  loop_knit(rmd)
  expect_length(fake_requests(env$fake), 4L)
  expect_identical(readLines(rmd), loop_rmd(k = 3, call = call))
})

test_that("a round that leaves the file unchanged ends the loop", {
  skip_if_not_installed("knitr")
  env = local_doc_e2e(list("Nothing to change."))
  rmd = file.path(getwd(), "loop.Rmd")
  writeLines(loop_rmd(), rmd)
  loop_knit(rmd)
  expect_length(fake_requests(env$fake), 1L)
  expect_identical(readLines(rmd), loop_rmd())
})

test_that("a change to the calling chunk is undone and reported", {
  skip_if_not_installed("knitr")
  env = local_doc_e2e(list(loop_edit("loop.Rmd", "Raise score.", "Raise it."), "Changed it.",
                           "Nothing more."))
  rmd = file.path(getwd(), "loop.Rmd")
  writeLines(loop_rmd(), rmd)
  res = loop_knit(rmd)
  expect_identical(readLines(rmd), loop_rmd())
  expect_identical(res$envir$score, 0.1)
  expect_length(fake_requests(env$fake), 3L)
  expect_match(loop_user_texts(env$fake)[2L], "calling chunk", fixed = TRUE)
})

test_that("a round whose code fails is undone and its error reported", {
  skip_if_not_installed("knitr")
  env = local_doc_e2e(list(loop_edit("loop.Rmd", "k = 1", "k = stop(\"boom\")"), "Broke it.",
                           "Nothing more."))
  rmd = file.path(getwd(), "loop.Rmd")
  writeLines(loop_rmd(), rmd)
  res = loop_knit(rmd)
  expect_identical(readLines(rmd), loop_rmd())
  expect_identical(res$envir$score, 0.1)
  expect_match(loop_user_texts(env$fake)[2L], "boom", fixed = TRUE)
})

test_that("an until that holds on entry, or replay mode, asks no model", {
  skip_if_not_installed("knitr")
  env = local_doc_e2e(list())
  rmd = file.path(getwd(), "loop.Rmd")
  writeLines(loop_rmd(call = "s = peter(\"Raise score.\", until = score >= 0.1)"), rmd)
  res = loop_knit(rmd)
  expect_null(res$envir$s)
  writeLines(loop_rmd(), rmd)
  local_gptr_options(replay = "replay")
  loop_knit(rmd)
  expect_length(fake_requests(env$fake), 0L)
  expect_identical(readLines(rmd), loop_rmd())
})

test_that("a peter() call above the loop and its block are left out of the brief and re-runs", {
  skip_if_not_installed("knitr")
  env = local_doc_e2e(list("Hello.", loop_edit("loop.Rmd", "k = 1", "k = 2"), "k is 2.",
                           loop_edit("loop.Rmd", "k = 2", "k = 3"), "k is 3."))
  rmd = file.path(getwd(), "loop.Rmd")
  lines = loop_rmd()
  writeLines(c(lines[1:4], "```{r ask}", "note = peter(\"Say hello.\")", "```", "", lines[5:11]),
             rmd)
  res = loop_knit(rmd)
  expect_identical(res$envir$score, 0.3)
  expect_length(fake_requests(env$fake), 5L)
  brief = loop_user_texts(env$fake)[2L]
  expect_match(brief, "k = 1", fixed = TRUE)
  expect_false(grepl("Say hello", brief, fixed = TRUE))
})

test_that("a second loop in a document runs, leaving the first loop's call out", {
  skip_if_not_installed("knitr")
  env = local_doc_e2e(list(loop_edit("loop.Rmd", "k = 1", "k = 2"), "k is 2.",
                           loop_edit("loop.Rmd", "k = 2", "k = 3"), "k is 3."))
  rmd = file.path(getwd(), "loop.Rmd")
  writeLines(c(loop_rmd(call = "peter(\"Raise score.\", until = score >= 0.2)"), "",
               "```{r more}", "peter(\"Raise it more.\", until = score >= 0.3)", "```"), rmd)
  res = loop_knit(rmd)
  expect_identical(res$envir$score, 0.3)
  expect_identical(readLines(rmd)[2L], "k = 3")
  expect_length(fake_requests(env$fake), 4L)
})

test_that("two identical loop calls in a document keep a record each", {
  skip_if_not_installed("knitr")
  env = local_doc_e2e(list(loop_edit("loop.Rmd", "k = 1", "k = 2"), "k is 2.",
                           loop_edit("loop.Rmd", "k = 2", "k = 3"), "k is 3."))
  rmd = file.path(getwd(), "loop.Rmd")
  call = "peter(\"Raise score.\", until = score >= 0.3, budget = list(runs = 1))"
  writeLines(c(loop_rmd(call = call), "", "```{r again}", call, "```"), rmd)
  res = loop_knit(rmd)
  expect_identical(res$envir$score, 0.3)
  expect_length(fake_requests(env$fake), 4L)
})

test_that("gptr_cache() prunes and clears the loop records of documents outside any .gptr/", {
  local_project()
  dir = withr::local_tempdir()
  testthat::local_mocked_bindings(doc_pending_dir = function() dir)
  old = file.path(dir, "loop-aaaa.json")
  writeLines("{}", old)
  Sys.setFileTime(old, Sys.time() - 30 * 86400)
  for (f in c("loop-bbbb.json", "pending-cccc.json")) writeLines("{}", file.path(dir, f))
  expect_identical(gptr_cache("prune", "tmp"), 1L)
  expect_identical(gptr_cache("clear", "tmp"), 1L)
  expect_identical(list.files(dir), "pending-cccc.json")
})

test_that("a sourced script loops over the lines above its call", {
  env = local_doc_e2e(list(loop_edit("loop.R", "k = 1", "k = 2"), "k is 2."))
  path = file.path(getwd(), "loop.R")
  lines = c("k = 1", "score = k / 10", "peter(\"Raise score.\", until = score >= 0.2)")
  writeLines(lines, path)
  local_gptr_options(quiet = FALSE)
  # the loop prints its lines: RStudio's inline chunk output takes messages, and drops them once
  # code in the chunk drew on an off-screen device, as a re-run does
  out = utils::capture.output({
    e = withCallingHandlers(doc_e2e_source(path),
                            message = function(m) invokeRestart("muffleMessage"))
  })
  expect_identical(e$score, 0.2)
  expect_identical(readLines(path)[1L], "k = 2")
  expect_match(loop_user_texts(env$fake)[1L], "line 3", fixed = TRUE)
  expect_true(any(grepl("peter(until =): Round 1 of 5: score = 0.2, kept.", out, fixed = TRUE)))
})

test_that("a notebook loop edits code cells by their source text while the kernel has it open", {
  env = local_doc_e2e(list(loop_edit("loop.ipynb", "k = 1", "k = 2"), "k is 2."))
  nb = file.path(getwd(), "loop.ipynb")
  srcs = c("k = 1", "score = k / 10", "peter(\"Raise score.\", until = score >= 0.2)")
  cells = lapply(seq_along(srcs), function(i) {
    list(cell_type = "code", execution_count = NULL, id = paste0("c", i), metadata = json_obj(),
         outputs = list(), source = list(srcs[i]))
  })
  head = list(cell_type = "markdown", id = "m0", metadata = json_obj(), source = list("# Loop"))
  writeLines(json_encode(list(cells = c(list(head), cells), metadata = json_obj(), nbformat = 4L,
                              nbformat_minor = 5L)), nb)
  withr::local_options(jupyter.in_kernel = TRUE,
                       jupyter.base_display_func = function(...) invisible(TRUE))
  withr::local_envvar(JPY_SESSION_NAME = nb)
  e = new.env(parent = globalenv())
  for (s in srcs) eval(str2lang(s), e)
  expect_identical(e$score, 0.2)
  got = nb_parse(readLines(nb))$cells
  expect_identical(nb_cell_lines(got[[2L]]), "k = 2")
  expect_identical(nb_cell_lines(got[[4L]]), srcs[3L])
  first = loop_user_texts(env$fake)[1L]
  expect_match(first, "cell 4", fixed = TRUE)
  expect_match(first, "score = k / 10", fixed = TRUE)
  expect_match(first, "source text", fixed = TRUE)
})

test_that("outputs a notebook front end saves are not a change of the code", {
  env = local_doc_e2e(list(fake_tool("save_outputs"), "Saved."))
  nb = file.path(getwd(), "loop.ipynb")
  srcs = c("k = 1", "score = k / 10", "peter(\"Raise score.\", until = score >= 0.2)")
  cells = lapply(srcs, function(x) {
    list(cell_type = "code", execution_count = NULL, metadata = json_obj(), outputs = list(),
         source = list(x))
  })
  writeLines(json_encode(list(cells = cells, metadata = json_obj(), nbformat = 4L,
                              nbformat_minor = 4L)), nb)
  off = gptr_register(test_tool("save_outputs", function(ctx) {
    x = nb_parse(readLines(nb))
    x$cells[[1L]]$outputs = list(list(output_type = "stream", name = "stdout",
                                      text = list(format(Sys.time(), "%OS6"))))
    writeLines(nb_serialize(x), nb)
    "saved"
  }))
  withr::defer(off())
  withr::local_options(jupyter.in_kernel = TRUE,
                       jupyter.base_display_func = function(...) invisible(TRUE))
  withr::local_envvar(JPY_SESSION_NAME = nb)
  e = new.env(parent = globalenv())
  for (s in srcs) eval(str2lang(s), e)
  expect_length(fake_requests(env$fake), 2L)
  expect_length(nb_parse(readLines(nb))$cells[[1L]]$outputs, 1L)
  for (s in srcs) eval(str2lang(s), e)
  expect_length(fake_requests(env$fake), 2L)
})

test_that("a loop run from RStudio writes each change into the editor buffer", {
  ed = new.env()
  ed$texts = character()
  call = "peter(\"Raise score.\", until = score >= 0.2)"
  e = loop_rstudio(ed, call = call,
                   steps = list(loop_edit("loop.Rmd", "k = 1", "k = 0"), "Lowered.",
                                loop_edit("loop.Rmd", "k = 1", "k = 2"), "k is 2."),
                   doc_ide_modify = function(edit, id) {
                     ed$texts = c(ed$texts, edit$text)
                     ed$buffer = c(readLines("loop.Rmd"), "")
                   })
  expect_identical(e$score, 0.2)
  expect_identical(readLines("loop.Rmd"), loop_rmd(k = 2, call = call))
  expect_identical(ed$texts, c("k = 0\n", "k = 1\n", "k = 2\n"))
})

test_that("a loop keeps the RStudio buffer in step after RStudio reloads the file itself", {
  # RStudio reloads a clean buffer on its own triggers (focus, a watched folder): here in round 1
  # before gptr's write, and not in round 2
  ed = new.env()
  loop_rstudio(ed, doc_ide_context = function(id = NULL) {
    if (identical(readLines("loop.Rmd")[2L], "k = 2")) ed$buffer = c(readLines("loop.Rmd"), "")
    list(id = "ed1", path = "loop.Rmd", contents = ed$buffer)
  })
  expect_identical(ed$buffer, c(loop_rmd(k = 3), ""))
})

test_that("a loop keeps the RStudio buffer in step after a reload between two edits of a round", {
  # the buffer then holds neither the text before the round nor the file after it (G16)
  ed = new.env()
  off = gptr_register(test_tool("reload", function(ctx) {
    ed$buffer = c(readLines("loop.Rmd"), "")
    "reloaded"
  }))
  withr::defer(off())
  loop_rstudio(ed, steps = list(loop_edit("loop.Rmd", "k = 1", "k = 2"), fake_tool("reload"),
                                loop_edit("loop.Rmd", "k = 2", "k = 3"), "k is 3."))
  expect_identical(ed$buffer, c(loop_rmd(k = 3), ""))
})

test_that("text typed in RStudio during a loop is saved over its result only on a second run", {
  # G17: the editor keeps the person's unsaved text, older than the file; Run All saves it first
  ed = new.env()
  mine = c("# mine", loop_rmd(), "")
  off = gptr_register(test_tool("type", function(ctx) {
    ed$buffer = mine
    "typed"
  }))
  withr::defer(off())
  local_gptr_options(quiet = FALSE)
  steps = list(fake_tool("type"), loop_edit("loop.Rmd", "k = 1", "k = 2"), "k is 2.",
               loop_edit("loop.Rmd", "k = 2", "k = 3"), "k is 3.")
  save = function(id) writeLines(ed$buffer[-length(ed$buffer)], "loop.Rmd")
  out = utils::capture.output({
    e = loop_rstudio(ed, steps = steps, doc_ide_save = save)
  })
  expect_identical(ed$buffer, mine)
  expect_true(any(grepl("reopen the file", out, fixed = TRUE)))
  again = str2lang(loop_rmd()[10L])
  expect_error(eval(again, e), "loop.Rmd holds the last loop's result",
               class = "gptr_error_doc_write")
  expect_identical(readLines("loop.Rmd"), loop_rmd(k = 3))
  eval(again, e)
  expect_identical(readLines("loop.Rmd"), mine[-length(mine)])
})

test_that("text typed in RStudio during a loop that changed nothing is saved by the next run", {
  ed = new.env()
  mine = c("# mine", loop_rmd(), "")
  off = gptr_register(test_tool("type", function(ctx) {
    ed$buffer = mine
    "typed"
  }))
  withr::defer(off())
  save = function(id) writeLines(ed$buffer[-length(ed$buffer)], "loop.Rmd")
  e = loop_rstudio(ed, steps = list(fake_tool("type"), "No change."), doc_ide_save = save)
  expect_identical(readLines("loop.Rmd"), loop_rmd())
  eval(str2lang(loop_rmd()[10L]), e)
  expect_identical(readLines("loop.Rmd"), mine[-length(mine)])
})

test_that("a save that strips trailing whitespace, or another active editor, keeps the writes", {
  ed = new.env()
  loop_rstudio(ed, steps = list(loop_edit("loop.Rmd", "k = 1", "k = 2  "), "k is 2.",
                                loop_edit("loop.Rmd", "k = 2", "k = 3"), "k is 3."),
               doc_ide_context = function(id = NULL) {
                 if (!identical(id, "ed1")) return(list(id = "ed2", contents = "x = 1"))
                 list(id = "ed1", path = "loop.Rmd", contents = ed$buffer)
               },
               doc_ide_save = function(id) {
                 ed$buffer = sub("[ \t]+$", "", ed$buffer)
                 writeLines(ed$buffer[-length(ed$buffer)], "loop.Rmd")
               })
  expect_identical(readLines("loop.Rmd"), loop_rmd(k = 3))
  expect_identical(ed$buffer, c(loop_rmd(k = 3), ""))
})

test_that("a write the RStudio editor did not apply is not saved", {
  ed = new.env()
  ed$saved = character()
  loop_rstudio(ed, doc_ide_modify = function(edit, id) ed$buffer = c("x", ed$buffer),
               doc_ide_save = function(id) ed$saved = c(ed$saved, readLines("loop.Rmd")[2L]))
  expect_identical(readLines("loop.Rmd"), loop_rmd(k = 3))
  expect_identical(ed$saved, "k = 1")
})

test_that("a re-run that would need approval ends the loop with the best text kept", {
  skip_if_not_installed("knitr")
  env = local_doc_e2e(list(loop_edit("loop.Rmd", "k = 1", "k = 2"), "k is 2."))
  local_gptr_options(unsafe_no_permissions = FALSE, mode = "edits", quiet = FALSE)
  rmd = file.path(getwd(), "loop.Rmd")
  lines = loop_rmd()
  lines[6L] = "score = k / 10; writeLines(\"x\", \"out.txt\")"
  writeLines(lines, rmd)
  res = loop_knit(rmd)
  expect_identical(readLines(rmd), lines)
  expect_match(res$md, "approval", fixed = TRUE)
})

test_that("a loop with a decision-only model is refused before any round", {
  skip_if_not_installed("knitr")
  local_doc_e2e(list())
  judge = local_fake_provider(list(0.9), name = "judge", type = "classifier")
  rmd = file.path(getwd(), "loop.Rmd")
  lines = loop_rmd(call = paste("peter(\"Raise score.\", model = \"judge/judge-s1\",",
                                "until = score >= 0.3)"))
  writeLines(lines, rmd)
  res = loop_knit(rmd)
  expect_match(res$md, "decision-only (classifier) model", fixed = TRUE)
  expect_identical(readLines(rmd), lines)
  expect_length(fake_requests(judge), 0L)
})

test_that("until is refused outside a document and with arguments a loop cannot honour", {
  local_doc_e2e(list())
  e = new.env(parent = globalenv())
  expect_error(eval(str2lang("peter(\"x\", until = FALSE)"), e),
               class = "gptr_error_invalid_argument")
  expect_error(eval(str2lang("peter(\"x\", until = FALSE, background = TRUE)"), e),
               class = "gptr_error_invalid_argument")
  expect_error(peter("x", budget = list(runs = 2)), class = "gptr_error_invalid_argument")
  expect_error(peter("x", until = FALSE, budget = list(runs = 0)),
               class = "gptr_error_invalid_argument")
  testthat::local_mocked_bindings(front_end = function() "rstudio",
                                  doc_ide_available = function() FALSE)
  expect_error(eval(str2lang("peter(\"x\", until = FALSE)"), e), "rstudioapi",
               class = "gptr_error_invalid_argument")
})
