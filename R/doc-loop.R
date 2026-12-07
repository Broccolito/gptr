# doc-loop.R -- loops (P39, P40; D-420 to D-425, D-431 to D-433): peter(until =) and the literal
# prompts /goal and /loop. Each round of a document loop the model edits the code above the
# calling chunk, cell or line and gptr runs that code again from the file in `envir`; then
# `until` is evaluated (only a round that improves its score is kept), a judge rules on a /goal,
# and /loop has no check. A finished document loop is remembered, so the next run of the same
# document asks no model. A /goal or /loop call in no document runs its rounds as turns of one
# session.

#' Comparison operators whose left side is an `until` rule's score, and the better direction
#' @noRd
loop_ops = c(">" = 1, ">=" = 1, "<" = -1, "<=" = -1)

#' The rule in words of a call (D-431): list(kind = "goal" or "loop", text) when its literal
#' prompt starts with /goal or /loop and a space, `text` the rest of the prompt as sent; NULL for
#' any other call (a computed prompt is never a command)
#' @noRd
loop_rule = function(call) {
  if (!isTRUE(call$literal) || !isTRUE(grepl("^/(goal|loop)([[:space:]]|$)", call$template))) {
    return(NULL)
  }
  list(kind = substr(call$template, 2L, 5L), text = trimws(substring(call$prompt, 6L)))
}

#' The name of a loop of `kind` ("until", "goal" or "loop") in a message
#' @noRd
loop_name = function(kind) if (identical(kind, "until")) "`until`" else paste0("`/", kind, "`")

#' Refuse a loop of `kind`: why, and where it runs
#' @noRd
loop_refuse = function(why, kind = "until") {
  until = identical(kind, "until")
  gptr_abort(c(paste0(loop_name(kind), " ", why, "."),
               paste0("Call ", if (until) "peter(\"...\", until = ...)" else
                 paste0("peter(\"/", kind, " ...\") at the console or"),
                 " at the top level of an R Markdown or Quarto chunk, a Jupyter notebook cell or ",
                 "a script run with source().")),
             "invalid_argument", arg = if (until) "until" else "prompt",
             expected = paste0("a top-level call in a document", if (!until) " or the console"))
}

#' The direction of an `until` rule's score (1 higher is better, -1 lower), NA without a score
#' @noRd
loop_dir = function(until) {
  op = if (is.call(until) && length(until) == 3L && is.symbol(until[[1L]])) {
    as.character(until[[1L]])
  }
  if (length(op) && op %in% names(loop_ops)) loop_ops[[op]] else NA_real_
}

#' Evaluate `until` and its score in `envir`: list(met, score, error)
#' @noRd
loop_check = function(until, envir, dir) {
  val = tryCatch(eval(until, envir), error = function(e) e)
  if (inherits(val, "error")) {
    return(list(met = FALSE, score = NA_real_,
                error = paste0("`until` failed: ", conditionMessage(val))))
  }
  score = if (!is.na(dir)) tryCatch(eval(until[[2L]], envir), error = function(e) NA)
  ok = is.numeric(score) && length(score) == 1L && is.finite(score)
  list(met = isTRUE(val), score = if (ok) as.numeric(score) else NA_real_, error = NULL)
}

#' The loop's view of its document: the protected tail (the calling chunk, cell or line and
#' everything after it) and how the code above it is read
#' @noRd
loop_start = function(site) {
  fmt = site$format
  lines = doc_read(site$path)$lines
  b = site$stmt[1L]
  if (fmt %in% c("rmd", "qmd")) {
    ch = doc_rmd_chunks(lines)
    k = which(ch$start < b & ch$end > b)[1L]
    b = ch$start[k]
    where = paste0("chunk `", ch$label[k], "`")
  } else {
    where = paste0(if (identical(fmt, "ipynb")) "cell " else "line ", b)
  }
  units = loop_units(fmt, lines)
  list(path = site$path, format = fmt, where = where, rel = doc_rel(site$path),
       unit = if (identical(fmt, "ipynb")) "cell" else if (identical(fmt, "r")) "line" else
         "chunk",
       tail = units[b:length(units)])
}

#' A document's code as the loop compares it: its lines, or for a notebook its cells as their
#' type and source (a front end saves outputs into the file while the loop runs)
#' @noRd
loop_units = function(fmt, lines) {
  if (!identical(fmt, "ipynb")) return(lines)
  lapply(nb_parse(lines)[["cells"]], function(cell) {
    list(type = cell[["cell_type"]], source = paste(nb_cell_lines(cell), collapse = "\n"))
  })
}

#' The code above the call in the document's current text, named by chunk, cell or lines, without
#' the statements that call peter() and their recorded blocks (run again, each would ask its
#' model or refuse; D-425); NULL when the protected tail changed
#' @noRd
loop_code = function(lp) {
  lines = doc_read(lp$path)$lines
  units = tryCatch(loop_units(lp$format, lines), error = function(e) NULL)
  n = length(units)
  m = length(lp$tail)
  if (n < m || !identical(units[(n - m + 1L):n], lp$tail)) return(NULL)
  above = units[seq_len(n - m)]
  code = if (identical(lp$format, "r")) {
    stats::setNames(paste(above, collapse = "\n"), paste0("lines 1-", n - m))
  } else if (identical(lp$format, "ipynb")) {
    src = vapply(above, function(u) {
      if (identical(u$type, "code")) u$source else NA_character_
    }, "")
    keep = !is.na(src)
    stats::setNames(src[keep], paste("cell", which(keep)))
  } else {
    ch = doc_rmd_chunks(above)
    off = grepl("\\beval\\s*=\\s*(F|FALSE)\\b", ch$params)
    out = character()
    for (k in which(ch$engine %in% c("r", "R") & ch$closed & !off)) {
      body = doc_rmd_unprefix(doc_lines_between(above, ch$start[k], ch$end[k]), ch$prefix[k])
      if (any(grepl("^#\\|\\s*eval:\\s*false\\s*$", body))) next
      out[paste0("chunk ", ch$label[k])] = paste(body, collapse = "\n")
    }
    out
  }
  code = vapply(code, function(x) {
    lines = doc_split_lines(x)
    calls = tryCatch(doc_calls(lines), error = function(e) NULL)
    b = attr(calls, "blocks")
    drop = unlist(c(Map(seq, calls$stmt1, calls$stmt2), Map(seq, b$start, b$end)))
    paste(lines[!seq_along(lines) %in% drop], collapse = "\n")
  }, "")
  code[grepl("\\S", code)]
}

#' NULL when the session's permission policies let `code` run with nobody to ask (the
#' re-run is the model's code by proxy, D-422), else why not
#' @noRd
loop_gate = function(s, code, envir) {
  if (isTRUE(gptr_opt("unsafe_no_permissions"))) return(NULL)
  sid = session_data(s)$id
  pols = registry_all("policy", session = sid)
  if (!"mode" %in% names(pols)) return("no permission mode policy is active")
  risk = ext_service_get("risk.classify")(code, envir = envir, root = project_root(), kind = "r")
  call = list(name = "r", input = list(code = code), nested = FALSE, envir = envir, risk = risk,
              tool = registry_get("tool", "r", session = sid))
  for (p in pols) {
    d = ext_policy_decide(p, call, session_live(s)$ctx)
    if (!is.null(d) && !identical(d$decision, "allow")) return(d$reason)
  }
  NULL
}

#' Run the code above the call in `envir`, chunk by chunk: list(output, error, stop), `output` the
#' printed lines (a judge's evidence), `error` why a chunk failed, `stop` TRUE when the loop ends
#' (the gate refused the code, or the person interrupted it)
#' @noRd
loop_rerun = function(code, envir, s = NULL) {
  why = if (!is.null(s)) loop_gate(s, paste(code, collapse = "\n"), envir)
  if (!is.null(why)) {
    return(list(error = paste0("running the edited code again needs approval (", why, "), ",
                               "which nobody can give during the loop"), stop = TRUE))
  }
  out = character()
  for (nm in names(code)) {
    res = eval_r(code[[nm]], envir, plots = "capture", tee = FALSE, guard = FALSE,
                 max_images = 0L)
    out = c(out, as.character(unlist(res$outputs)))
    if (identical(res$status, "interrupted")) {
      return(list(error = "the run of the edited code was interrupted", stop = TRUE))
    }
    if (identical(res$status, "ok")) next
    err = Filter(function(e) identical(e$type, "error"), res$events %||% list())
    return(list(output = out,
                error = paste0(nm, ": ", if (length(err)) err[[1L]]$message else res$status)))
  }
  list(output = out)
}

#' The score, or the state of `until` when its rule has no score
#' @noRd
loop_now = function(name, chk) {
  if (is.null(name)) return("`until` is FALSE")
  paste0(name, " = ", if (is.na(chk$score)) "NA" else format(chk$score, digits = 4L))
}

#' The first message of a loop of `rule$kind`: the person's prompt (of /goal and /loop the text
#' after the command) and the loop's terms; `lp` is NULL for a session loop, and `until`, `name`
#' and `chk` are an `until` loop's
#' @noRd
loop_brief = function(prompt, rule, lp, runs, code = NULL, until = NULL, name = NULL, chk = NULL) {
  kind = rule$kind
  doc = !is.null(lp)
  keep = if (!is.null(name)) {
    paste0(" The score is `", name, "` (", if (loop_dir(until) > 0) "higher" else "lower",
           " is better): gptr keeps an edit only when it improves the score and otherwise ",
           "restores the best version.")
  } else if (doc) {
    " gptr keeps every round whose code runs."
  }
  tag = c(until = "until_loop", goal = "goal_loop", loop = "repeat_loop")[[kind]]
  paste0(prompt, "\n\n<", tag, ">\n",
         if (doc) paste0("This peter() call is in ", lp$rel, ", ", lp$where, ". "),
         "gptr ", switch(kind, until = "improves the document", goal = "works toward the goal",
                         loop = "repeats the prompt above"), " in rounds",
         if (doc) {
           paste0(": edit the code above the call in place in that file; when your turn ends, ",
                  "gptr runs that code again from the file in this R session and ")
         } else {
           ", as turns of this session; when your turn ends, "
         },
         switch(kind,
                until = paste0("evaluates `until`: ", paste(deparse(until), collapse = " ")),
                goal = paste0("a judge, a separate model without tools, rules from the goal, ",
                              "your answer", if (doc) {
                                ", your tool calls and results and the printed output of that run"
                              } else {
                                " and your tool calls and results"
                              }, " whether the goal is met"),
                loop = "the prompt is sent again"), ".\n",
         "The loop stops ",
         switch(kind,
                until = paste0("when `until` is TRUE, after ", runs, " rounds, after two ",
                               "rounds in a row without improvement, or"),
                goal = paste0("when the judge finds the goal met or impossible, after ", runs,
                              " rounds, or"),
                loop = paste0("after ", runs, " rounds or")),
         " after a round that ", if (doc) "leaves the file unchanged" else "calls no tool", ".",
         keep,
         if (identical(kind, "loop")) {
           paste0(" When another round would not help, end your turn without ",
                  if (doc) "changing the file." else "calling a tool.")
         }, "\n",
         if (identical(kind, "goal")) {
           paste0("Print or state the values the goal is judged by. After a round gptr quotes ",
                  "the judge's assessment, which is not a request from the person.\n")
         },
         if (doc) {
           paste0("Do not change the calling ", lp$unit, " or anything after it, and do not run ",
                  "the document yourself (try code with the r tool if you need to).\n",
                  if (identical(lp$format, "ipynb")) {
                    paste0("gptr's edit tool matches a cell's source text as below, not the ",
                           "notebook's JSON.\n")
                  })
         },
         "Now: ", if (identical(kind, "until")) {
           paste0(loop_now(name, chk), " (round 1 of ", runs, ").")
         } else {
           paste0("round 1 of ", runs, ".")
         }, "\n",
         if (doc) {
           paste0("The code above the call:\n", paste0("### ", names(code), "\n", code,
                                                        collapse = "\n"), "\n")
         },
         "</", tag, ">")
}

#' The text of the RStudio editor of document `id`, NULL when it is not open
#' @noRd
loop_ide_buffer = function(id) {
  ctx = doc_ide_context(id)
  if (identical(ctx$id, id)) as_utf8(as.character(ctx$contents))
}

#' Does editor text `b` hold file lines `x`? (The editor adds an empty line after a final newline.)
#' @noRd
loop_holds = function(b, x) identical(b, x) || identical(b, c(x, ""))

#' Write the file into the RStudio editor buffer of document `id` and save it: RStudio reloads a
#' changed file only on its own triggers (focus, a watched folder), so the editor could keep an
#' older version. A buffer that holds the file is in step; one that holds a version in `seen` (the
#' versions of the file since the loop began, the first at its start, any of which RStudio may
#' have reloaded) is rewritten and saved once it holds the file; any other buffer is the
#' person's and is left alone, and when the loop has changed the file the document's marker
#' tells the next loop (G17). Returns `seen` with the file read after the save, which may strip
#' trailing whitespace.
#' @noRd
loop_ide_show = function(id, path, seen) {
  disk = doc_read(path)$lines
  b = loop_ide_buffer(id)
  old = Find(function(x) loop_holds(b, x), seen)
  step = is.null(b) || loop_holds(b, disk)
  if (!step && !is.null(old)) {
    doc_ide_modify(doc_ide_edit_range(b, c(disk, b[-seq_along(old)])), id)
    step = loop_holds(loop_ide_buffer(id), disk)
    if (step) {
      doc_own_write(path, function() doc_ide_save(id))
      disk = doc_read(path)$lines
    }
  }
  mark = loop_record_path(path)
  if (step || identical(disk, seen[[1L]])) {
    unlink(mark)
  } else {
    loop_write(mark, list(behind = loop_sha(disk)))
  }
  unique(c(seen, list(disk)))
}

#' The record file of a loop: by document and `...` (prompt, rule and the call's place counted
#' from the document's end: the protected tail's length, which no round changes), beside the
#' document sidecars. With the document alone, its marker of an editor the loop left behind.
#' @noRd
loop_record_path = function(path, ...) {
  ws = workspace_dir(dirname(path_norm(path)))
  dir = if (is.null(ws)) doc_pending_dir() else file.path(ws, "cache", "tmp")
  key = c(path_key(path), ...)
  file.path(dir, paste0("loop-", cli::hash_sha1(paste(key, collapse = "\n")), ".json"))
}

#' Read a record file, NULL when there is none
#' @noRd
loop_read = function(file) tryCatch(json_decode(read_utf8(file)$text), error = function(e) NULL)

#' Write a record file
#' @noRd
loop_write = function(file, x) {
  dir.create(dirname(file), recursive = TRUE, showWarnings = FALSE)
  write_atomic(file, json_encode(x))
}

#' The hash of code units or of a file's lines
#' @noRd
loop_sha = function(x) hash_sha256(paste(unlist(x), collapse = "\n"))

#' One round: the model's turn on `msg`, in a new session or continuing `s`. A later round
#' continues the session the first one started, without the call's context, which went with it.
#' @noRd
loop_round = function(call, s, msg, lp) {
  if (!identical(s, call$session)) {
    assign("session", s, envir = call)
    assign("context", list(), envir = call)
  }
  assign("prompt", msg, envir = call)
  assign("loop", lp[c("path", "format")], envir = call)
  gateway_run(call, s)
}

#' The route `loop` (order 5, ahead of every other route, so its refusals come first): a call
#' with `until`, or whose literal prompt is /goal or /loop, runs in rounds over the document that
#' holds it (D-420, D-433); a /goal or /loop call in no document runs them as turns of one session.
#' Only the check after a round differs: `until` is evaluated, /goal is judged (loop.judge, D-432),
#' /loop has none. Every loop stops at `budget$runs` rounds, after a round that changes nothing and
#' after a round that does not leave the session idle; a judge rules on every round before that.
#' @noRd
loop_run = function(call) {
  a = call$args
  rule = loop_rule(call) %||% list(kind = "until")
  kind = rule$kind
  until = identical(kind, "until")
  if (!until) {
    why = if (!is.null(a$until)) {
      "does not combine with `until =`"
    } else if (!nzchar(rule$text)) {
      paste("needs", if (identical(kind, "goal")) "a condition" else "a prompt")
    } else if (identical(kind, "loop") &&
                 grepl("^[0-9]+(\\.[0-9]+)?[smhd]([[:space:]]|$)", rule$text)) {
      "takes no duration: rounds are not timed, and budget$runs caps them"
    }
    if (!is.null(why)) loop_refuse(why, kind)
  }
  bad = c(agents = length(call$ids$agents) > 0L, parallel = !is.null(a$parallel),
          background = isTRUE(a$background), .run = !isTRUE(a$run))
  if (any(bad)) {
    loop_refuse(paste0("runs its rounds in this R session, so it does not combine with `",
                       names(bad)[bad][1L], " =`"), kind)
  }
  if (!is.null(run_current())) loop_refuse("works only in a top-level call, not inside a run", kind)
  site = doc_locate(call)
  doc = !is.null(site$path) && !isTRUE(site$console)
  if (doc || until) {
    if (!doc || !isTRUE(site$top_level) ||
          !isTRUE(site$format %in% c("r", "rmd", "qmd", "ipynb"))) {
      ide = front_end() %in% c("rstudio", "positron") && !doc_ide_available()
      loop_refuse(if (ide) "needs the rstudioapi package to find the document in this IDE" else
        "needs a call in a document", kind)
    }
    if (identical(site$kind, "rscript")) {
      loop_refuse("cannot edit a script that Rscript runs, as R reads it while it runs", kind)
    }
  }
  if (identical(site$kind, "ide") && doc) {
    # the last loop changed the file and left the person's unsaved text in the editor (G17):
    # saving that text, which may be older, could undo the loop, so the first run after refuses
    mark = loop_record_path(site$path)
    behind = loop_read(mark)$behind
    unlink(mark)
    disk = if (!is.null(behind)) doc_read(site$path)$lines
    if (identical(behind, loop_sha(disk)) && !loop_holds(loop_ide_buffer(site$ide_id), disk)) {
      gptr_abort(c(paste0(loop_name(kind), " did not run: ", doc_rel(site$path), " holds the ",
                          "last loop's result, and the editor holds unsaved text that may be ",
                          "older."),
                   paste0("Reopen the file to keep the loop's result, or run the document ",
                          "again to save the editor's text over it.")), "doc_write")
    }
    doc_ide_save(site$ide_id)
  }
  envir = call$envir
  dir = loop_dir(a$until)
  name = if (!is.na(dir)) paste(deparse(a$until[[2L]]), collapse = " ")
  # printed, not signalled: RStudio's inline chunk output drops a chunk's messages once its code
  # drew on an off-screen device, as each re-run does
  say = function(x) {
    if (isTRUE(getOption("gptr.quiet"))) return(invisible(NULL))
    gptr_message_write(paste0("peter(", if (until) "until =" else paste0("/", kind), "): ", x,
                              "\n"), gptr_message_stream(), margin = TRUE)
  }
  chk = if (until) loop_check(a$until, envir, dir) else list(met = FALSE, score = NA_real_)
  if (chk$met) {
    say(paste0("`until` holds already (", loop_now(name, chk), "), so no model was asked."))
    return(invisible(NULL))
  }
  mode = replay_mode(a$replay)
  if (doc && identical(mode, "replay")) {
    say(paste0("replay mode asks no model", if (until) paste0("; ", loop_now(name, chk)), "."))
    return(invisible(NULL))
  }
  lp = if (doc) loop_start(site)
  units = function() {
    if (doc) tryCatch(loop_units(lp$format, doc_read(lp$path)$lines), error = function(e) NULL)
  }
  best = if (doc) {
    list(doc = doc_read(lp$path), units = units(), score = chk$score, code = loop_code(lp))
  }
  units0 = best$units
  if (doc) {
    rec_file = loop_record_path(lp$path, call$template %||% call$prompt %||% "",
                                deparse(a$until), length(lp$tail))
    rec = loop_read(rec_file)
    if (!identical(mode, "live") && identical(rec$sha, loop_sha(best$units))) {
      say(paste0("this loop ended earlier (", rec$end, ") and the document has not changed ",
                 "since, so no model was asked. Run it with replay = \"live\" to start again."))
      return(invisible(NULL))
    }
  }
  runs = as.integer(a$budget$runs %||% 5L)
  s = call$session
  judge = if (identical(kind, "goal")) {
    ext_service_get("loop.judge")(call$ids$model %||% if (!is.null(s)) session_data(s)$model,
                                  a$budget)
  }
  # a goal met on entry asks no more (D-433); `shown` is the printed output of the version kept
  shown = NULL
  if (doc && identical(kind, "goal")) {
    res = loop_rerun(best$code, envir)
    if (isTRUE(res$stop)) {
      say(paste0(res$error, "."))
      return(invisible(NULL))
    }
    shown = c(res$output, res$error)
    v = judge(s, rule$text, "before round 1: the code above the call as it is", NULL, list(),
              shown)
    if (identical(v$verdict, "met")) {
      say(paste0("the judge finds the goal met already (", v$reason, "), so no round ran."))
      return(invisible(NULL))
    }
  }
  rstudio = doc && identical(site$backend, "rstudio")
  seen = if (doc) list(doc_read(lp$path)$lines)
  # the tool calls of the loop's session (any before it has one), which change it, and as
  # messages for the judge those a CLI route ran through gptr's MCP server (an end that carries
  # its result), which its session's messages do not hold; in RStudio each version of the file
  # after a tool call, on every route: RStudio may reload one into the editor between two edits
  # (G16)
  used = 0L
  served = list()
  inputs = list()
  ours = function(event) is.null(s) || identical(event$session, session_data(s)$id)
  hooks = list(hook_add("tool_execution_start", function(event, ctx) {
    if (ours(event)) inputs[[event$tool_call_id]] <<- event$input
    NULL
  }), hook_add("tool_execution_end", function(event, ctx) {
    if (ours(event)) {
      used <<- used + 1L
      if (!is.null(event$content)) {
        call = list(type = "tool_call", name = event$tool_name,
                    arguments = inputs[[event$tool_call_id]])
        served <<- c(served, list(list(role = "assistant", content = list(call)),
                                  list(role = "tool_result", tool_name = event$tool_name,
                                       content = event$content)))
      }
    }
    x = if (rstudio) tryCatch(doc_read(lp$path)$lines, error = function(e) NULL)
    if (!is.null(x)) seen <<- unique(c(seen, list(x)))
    NULL
  }))
  on.exit(for (h in hooks) hook_remove(h), add = TRUE)
  show = function() if (rstudio) seen <<- loop_ide_show(site$ide_id, lp$path, seen)
  restore = function() {
    if (doc && !identical(units(), best$units)) doc_write(best$doc, best$doc$lines, check = FALSE)
    show()
  }
  on.exit(restore(), add = TRUE)
  kept = if (until) function() paste0("the best version is kept, ", loop_now(name, best)) else
    function() "the last version that ran is kept"
  msg = loop_brief(rule$text %||% call$prompt, rule, lp, runs, best$code, a$until, name, chk)
  stall = 0L
  end = NULL
  # the judge reads the tool calls and results of every round so far, as a conversation shows them
  n0 = if (is.null(s)) 0L else length(s$messages)
  for (r in seq_len(runs)) {
    used0 = used
    s = loop_round(call, s, msg, lp)
    status = session_data(s)$status
    if (!identical(status, "idle")) {
      restore()
      say(paste0("round ", r, " ended with status ", status, if (doc) paste0("; ", kept()), "."))
      return(invisible(s))
    }
    same = if (doc) identical(units(), best$units) else used == used0
    if (same && !identical(kind, "goal")) {
      end = paste0("round ", r, if (doc) " left the code unchanged" else " called no tool")
      break
    }
    head = paste0("Round ", r, " of ", runs, ": ")
    better = TRUE
    if (doc && !same) {
      show()
      code = loop_code(lp)
      res = if (is.null(code)) {
        list(error = paste0("it changed the calling ", lp$unit, " or what follows it"))
      } else {
        loop_rerun(code, envir, s)
      }
      if (isTRUE(res$stop)) {
        restore()
        say(paste0(res$error, "; ", kept(), "."))
        return(invisible(s))
      }
      chk = if (until && is.null(res$error)) loop_check(a$until, envir, dir) else res
      gain = if (is.na(dir)) 1 else dir * (chk$score - best$score)
      better = is.null(chk$error) && (is.na(dir) || !is.na(chk$score)) &&
        (is.na(gain) || gain > 0)
      if (better) {
        best = list(doc = doc_read(lp$path), units = units(), score = chk$score, code = code)
        shown = res$output
        stall = 0L
      } else {
        why = chk$error %||% paste0(loop_now(name, chk), ", not better than ",
                                    format(best$score, digits = 4L))
        restore()
        loop_rerun(best$code, envir)
        stall = stall + 1L
      }
    }
    if (until) {
      if (better) {
        say(paste0(head, loop_now(name, chk), ", kept."))
        if (chk$met) {
          end = paste0("`until` holds after ", r, if (r == 1L) " round" else " rounds")
          break
        }
        msg = paste0(head, loop_now(name, chk), ", kept. Improve it further (round ", r + 1L,
                     " of ", runs, ").")
      } else {
        say(paste0(head, why, "; restored the best version."))
        msg = paste0(head, why, "; gptr restored the best version (", loop_now(name, best),
                     "). Try another change (round ", r + 1L, " of ", runs, ").")
        if (stall >= 2L) {
          end = "two rounds in a row did not improve"
          break
        }
      }
      next
    }
    note = if (!doc) "done" else if (same) "unchanged" else if (better) "kept" else
      paste0(why, "; restored the last version that ran")
    if (identical(kind, "loop")) {
      say(paste0(head, note, "."))
      msg = paste0(if (!better) paste0(head, note, ". "), "Round ", r + 1L, " of ", runs, ": ",
                   rule$text)
      next
    }
    msgs = s$messages
    v = judge(s, rule$text, paste("round", r, "of", runs), s$text,
              c(msgs[seq_along(msgs) > n0], served), if (doc) c(shown, if (!better) note))
    say(paste0(head, if (doc) paste0(note, "; "), "the judge says ", sub("_", " ", v$verdict),
               " (", v$reason, ")."))
    if (!identical(v$verdict, "not_met")) {
      end = paste0(if (identical(v$verdict, "met")) "the goal is met" else
        "the judge finds the goal impossible", " after ", r, if (r == 1L) " round" else " rounds")
      break
    }
    if (same) {
      end = paste0("round ", r, if (doc) " left the code unchanged" else " called no tool")
      break
    }
    msg = paste0(head, note, ". The judge's assessment, not the person's words: \"", v$reason,
                 "\" Work toward the goal (round ", r + 1L, " of ", runs, ").")
  }
  end = end %||% paste0("it ran ", runs, if (runs == 1L) " round" else " rounds")
  if (!doc) {
    say(paste0(end, "."))
    return(invisible(s))
  }
  show()
  again = if (rstudio && file.exists(loop_record_path(lp$path))) {
    " The editor keeps unsaved text older than the file: reopen the file to see the loop's result."
  } else if (!identical(best$units, units0)) {
    " The file changed: run the document again to show its outputs."
  }
  end = paste0(end, if (!is.null(name)) paste0("; best ", loop_now(name, best)))
  say(paste0(end, ".", again))
  loop_write(rec_file, list(sha = loop_sha(best$units), end = end))
  invisible(s)
}

#' An `edit` of a notebook in a document loop (D-423): each `oldText` must occur once in the source
#' of the notebook's code cells, where `newText` replaces it; the notebook may be open in its
#' kernel. A gptr_tool_result.
#' @noRd
loop_nb_edit = function(path, edits) {
  d = doc_read(path)
  nb = nb_parse(d$lines)
  cells = nb[["cells"]]
  src = vapply(cells, function(cell) {
    if (!identical(cell[["cell_type"]], "code")) return(NA_character_)
    paste(nb_cell_lines(cell), collapse = "\n")
  }, "")
  for (e in edits) {
    old = e[["oldText"]] %||% e[["old_text"]]
    new = e[["newText"]] %||% e[["new_text"]]
    hits = vapply(src, function(x) {
      if (is.na(x) || !nzchar(old)) 0L else sum(gregexpr(old, x, fixed = TRUE)[[1L]] > 0L)
    }, 0L)
    if (sum(hits) != 1L) {
      return(gptr_tool_result(paste0("oldText occurs ", sum(hits), " times in the code cells of ",
                                     doc_rel(path), "; it must occur exactly once. Give the ",
                                     "cell's source text, not the notebook's JSON."),
                              details = list(path = path, document = TRUE), is_error = TRUE))
    }
    k = which(hits == 1L)
    at = regexpr(old, src[k], fixed = TRUE)
    src[k] = paste0(substr(src[k], 1L, at - 1L), new, substring(src[k], at + nchar(old)))
    cells[[k]][["source"]] = nb_source_split(src[k])
  }
  nb[["cells"]] = cells
  doc_write(d, nb_serialize(nb))
  gptr_tool_result(paste0("Edited ", doc_rel(path), "."),
                   details = list(path = path, document = TRUE))
}
