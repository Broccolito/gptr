# doc-loop.R -- peter(until =): the improvement loop of a document (P39; D-420 to D-425). Each
# round the model edits the code above the calling chunk, cell or line; gptr runs that code again
# from the file in `envir` and evaluates `until`. Only a round that improves the score is kept, and
# a finished loop is remembered, so the next run of the same document asks no model.

#' Comparison operators whose left side is an `until` rule's score, and the better direction
#' @noRd
loop_ops = c(">" = 1, ">=" = 1, "<" = -1, "<=" = -1)

#' Refuse an `until` call: why, and where a loop runs
#' @noRd
loop_refuse = function(why) {
  gptr_abort(c(paste0("`until` ", why, "."),
               paste0("Call peter(\"...\", until = ...) at the top level of an R Markdown or ",
                      "Quarto chunk, a Jupyter notebook cell or a script run with source().")),
             "invalid_argument", arg = "until", expected = "a top-level call in a document")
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

#' Run the code above the call in `envir`, chunk by chunk: NULL, or list(error, stop), where
#' `stop` ends the loop (the gate refused the code, or the person interrupted it)
#' @noRd
loop_rerun = function(code, envir, s = NULL) {
  why = if (!is.null(s)) loop_gate(s, paste(code, collapse = "\n"), envir)
  if (!is.null(why)) {
    return(list(error = paste0("running the edited code again needs approval (", why, "), ",
                               "which nobody can give during the loop"), stop = TRUE))
  }
  for (nm in names(code)) {
    res = eval_r(code[[nm]], envir, plots = "capture", tee = FALSE, guard = FALSE,
                 max_images = 0L)
    if (identical(res$status, "interrupted")) {
      return(list(error = "the run of the edited code was interrupted", stop = TRUE))
    }
    if (identical(res$status, "ok")) next
    err = Filter(function(e) identical(e$type, "error"), res$events %||% list())
    return(list(error = paste0(nm, ": ", if (length(err)) err[[1L]]$message else res$status)))
  }
  NULL
}

#' The score, or the state of `until` when its rule has no score
#' @noRd
loop_now = function(name, chk) {
  if (is.null(name)) return("`until` is FALSE")
  paste0(name, " = ", if (is.na(chk$score)) "NA" else format(chk$score, digits = 4L))
}

#' The first message of a loop: the person's prompt and the loop's terms
#' @noRd
loop_brief = function(prompt, lp, until, name, chk, runs, code) {
  dir = loop_dir(until)
  keep = if (is.null(name)) "gptr keeps every round whose code runs." else
    paste0("The score is `", name, "` (", if (dir > 0) "higher" else "lower", " is better): ",
           "gptr keeps an edit only when it improves the score and otherwise restores the ",
           "best version.")
  above = paste0("### ", names(code), "\n", code, collapse = "\n")
  paste0(prompt, "\n\n<until_loop>\n",
         "This peter() call is in ", lp$rel, ", ", lp$where, ". gptr improves the document in ",
         "rounds: edit the code above the call in place in that file; when your turn ends, gptr ",
         "runs that code again from the file in this R session and evaluates `until`: ",
         paste(deparse(until), collapse = " "), ".\n",
         "The loop stops when `until` is TRUE, after ", runs, " rounds, after two rounds in a ",
         "row without improvement, or after a round that leaves the file unchanged. ", keep, "\n",
         "Do not change the calling ", lp$unit, " or anything after it, and do not run the ",
         "document yourself (try code with the r tool if you need to).\n",
         if (identical(lp$format, "ipynb")) paste0("gptr's edit tool matches a cell's source text ",
                                                   "as below, not the notebook's JSON.\n"),
         "Now: ", loop_now(name, chk), " (round 1 of ", runs, ").\n",
         "The code above the call:\n", above, "\n</until_loop>")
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
#' with `until` runs rounds over the document that holds it (D-420)
#' @noRd
loop_run = function(call) {
  a = call$args
  bad = c(agents = length(call$ids$agents) > 0L, parallel = !is.null(a$parallel),
          background = isTRUE(a$background), .run = !isTRUE(a$run))
  if (any(bad)) {
    loop_refuse(paste0("runs its rounds in this R session, so it does not combine with `",
                       names(bad)[bad][1L], " =`"))
  }
  if (!is.null(run_current())) loop_refuse("works only in a top-level call, not inside a run")
  site = doc_locate(call)
  if (is.null(site$path) || isTRUE(site$console) || !isTRUE(site$top_level) ||
        !isTRUE(site$format %in% c("r", "rmd", "qmd", "ipynb"))) {
    ide = front_end() %in% c("rstudio", "positron") && !doc_ide_available()
    loop_refuse(if (ide) "needs the rstudioapi package to find the document in this IDE" else
      "needs a call in a document")
  }
  if (identical(site$kind, "rscript")) {
    loop_refuse("cannot edit a script that Rscript runs, as R reads it while it runs")
  }
  if (identical(site$kind, "ide")) {
    # the last loop changed the file and left the person's unsaved text in the editor (G17):
    # saving that text, which may be older, could undo the loop, so the first run after refuses
    mark = loop_record_path(site$path)
    behind = loop_read(mark)$behind
    unlink(mark)
    disk = if (!is.null(behind)) doc_read(site$path)$lines
    if (identical(behind, loop_sha(disk)) && !loop_holds(loop_ide_buffer(site$ide_id), disk)) {
      gptr_abort(c(paste0("`until` did not run: ", doc_rel(site$path), " holds the last loop's ",
                          "result, and the editor holds unsaved text that may be older."),
                   paste0("Reopen the file to keep the loop's result, or run the document ",
                          "again to save the editor's text over it.")), "doc_write")
    }
    doc_ide_save(site$ide_id)
  }
  until = a$until
  envir = call$envir
  dir = loop_dir(until)
  name = if (!is.na(dir)) paste(deparse(until[[2L]]), collapse = " ")
  # printed, not signalled: RStudio's inline chunk output drops a chunk's messages once its code
  # drew on an off-screen device, as each re-run does
  say = function(x) {
    if (isTRUE(getOption("gptr.quiet"))) return(invisible(NULL))
    gptr_message_write(paste0("peter(until =): ", x, "\n"), gptr_message_stream(), margin = TRUE)
  }
  chk = loop_check(until, envir, dir)
  if (chk$met) {
    say(paste0("`until` holds already (", loop_now(name, chk), "), so no model was asked."))
    return(invisible(NULL))
  }
  mode = replay_mode(a$replay)
  if (identical(mode, "replay")) {
    say(paste0("replay mode asks no model; ", loop_now(name, chk), "."))
    return(invisible(NULL))
  }
  lp = loop_start(site)
  units = function() {
    tryCatch(loop_units(lp$format, doc_read(lp$path)$lines), error = function(e) NULL)
  }
  best = list(doc = doc_read(lp$path), units = units(), score = chk$score, code = loop_code(lp))
  units0 = best$units
  rec_file = loop_record_path(lp$path, call$template %||% call$prompt %||% "", deparse(until),
                              length(lp$tail))
  rec = loop_read(rec_file)
  if (!identical(mode, "live") && identical(rec$sha, loop_sha(best$units))) {
    say(paste0("this loop ended earlier (", rec$end, ") and the document has not changed ",
               "since, so no model was asked. Run it with replay = \"live\" to start again."))
    return(invisible(NULL))
  }
  runs = as.integer(a$budget$runs %||% 5L)
  rstudio = identical(site$backend, "rstudio")
  seen = list(doc_read(lp$path)$lines)
  if (rstudio) {
    # each version of the file after a tool call, on every route: RStudio may reload one into
    # the editor between two edits of a round (G16)
    hook = hook_add("tool_execution_end", function(event, ctx) {
      x = tryCatch(doc_read(lp$path)$lines, error = function(e) NULL)
      if (!is.null(x)) seen <<- unique(c(seen, list(x)))
      NULL
    })
    on.exit(hook_remove(hook), add = TRUE)
  }
  show = function() if (rstudio) seen <<- loop_ide_show(site$ide_id, lp$path, seen)
  restore = function() {
    if (!identical(units(), best$units)) doc_write(best$doc, best$doc$lines, check = FALSE)
    show()
  }
  on.exit(restore(), add = TRUE)
  s = call$session
  msg = loop_brief(call$prompt, lp, until, name, chk, runs, best$code)
  stall = 0L
  end = NULL
  for (r in seq_len(runs)) {
    s = loop_round(call, s, msg, lp)
    if (identical(units(), best$units)) {
      end = paste0("round ", r, " left the code unchanged")
      break
    }
    show()
    code = loop_code(lp)
    res = if (is.null(code)) {
      list(error = paste0("it changed the calling ", lp$unit, " or what follows it"))
    } else {
      loop_rerun(code, envir, s)
    }
    if (isTRUE(res$stop)) {
      restore()
      say(paste0(res$error, "; the best version is kept, ", loop_now(name, best), "."))
      return(invisible(s))
    }
    chk = if (is.null(res$error)) loop_check(until, envir, dir) else res
    gain = if (is.na(dir)) 1 else dir * (chk$score - best$score)
    better = is.null(chk$error) && (is.na(dir) || !is.na(chk$score)) &&
      (is.na(gain) || gain > 0)
    head = paste0("Round ", r, " of ", runs, ": ")
    if (better) {
      best = list(doc = doc_read(lp$path), units = units(), score = chk$score, code = code)
      stall = 0L
      say(paste0(head, loop_now(name, chk), ", kept."))
      if (chk$met) {
        end = paste0("`until` holds after ", r, if (r == 1L) " round" else " rounds")
        break
      }
      msg = paste0(head, loop_now(name, chk), ", kept. Improve it further (round ", r + 1L,
                   " of ", runs, ").")
    } else {
      why = chk$error %||% paste0(loop_now(name, chk), ", not better than ",
                                  format(best$score, digits = 4L))
      restore()
      loop_rerun(best$code, envir)
      stall = stall + 1L
      say(paste0(head, why, "; restored the best version."))
      msg = paste0(head, why, "; gptr restored the best version (", loop_now(name, best),
                   "). Try another change (round ", r + 1L, " of ", runs, ").")
      if (stall >= 2L) {
        end = "two rounds in a row did not improve"
        break
      }
    }
  }
  end = end %||% paste0("it ran ", runs, if (runs == 1L) " round" else " rounds")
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

#' An `edit` of a notebook in an until loop (D-423): each `oldText` must occur once in the source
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
