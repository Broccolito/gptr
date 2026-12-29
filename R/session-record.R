# session-record.R -- the R Markdown record of a session (P06, layer L3; D-452).
# `<workspace>/transcripts/<stamp>_<id>.Rmd` is the session file `sessions/<stamp>_<id>.jsonl`
# rendered: prompts as quotes, the R code that ran as chunks with its output, answers as prose. It
# holds R code, not peter() calls, so it runs again without a model. Entries are redacted before
# they reach the store, so the record is too. The session file wins: opening a stored session and a
# rewind of the workspace write the record anew, everything else is appended.

#' The record of a session file, or NULL for a file outside a `sessions/` folder
#' @noRd
record_path = function(file) {
  if (!identical(basename(dirname(file)), "sessions")) return(NULL)
  file.path(dirname(dirname(file)), "transcripts", sub("[.]jsonl$", ".Rmd", basename(file)))
}

#' The full path of a session's record, which holds after setwd() too, also before its first entry
#' is stored; NULL when none is kept or it could not be written
#' @noRd
record_of = function(s) {
  if (identical(setting_get("transcript"), "off")) return(NULL)
  d = session_data(s)
  store = session_live(s)$store
  file = if (is.null(store)) record_path(d$file %||% store_new_path(d)) else store$record
  if (!is.null(file)) path_norm(file)
}

#' The id of the session a text is the record of, or NULL when it is no record
#' @noRd
record_id = function(lines) {
  id = grep("^<!-- gptr session s[0-9a-f]{10}, ", utils::head(lines, 5L), value = TRUE)
  if (length(id)) substr(id[1L], 19L, 29L)
}

#' The session a peter() call in the code of record `parent` had started: the k-th of its
#' sub-agents first asked `prompt`, in order of age and round again after the last. It is rebuilt
#' from a copy of its file, which may be open in another process, and `run` is the record that makes
#' its objects; a session of this process is given as it is. NULL when there is none
#' @noRd
record_child = function(parent, prompt, k, home, overlay) {
  head = function(f) json_decode(readLines(f, n = 1L, encoding = "UTF-8", warn = FALSE))
  # a fork holds the calls its source made before it: whose sub-agents count, and until when
  until = character()
  id = parent
  time = "9"
  while (!is.null(id)) {
    until[id] = time
    f = store_find(id)
    h = if (!is.null(f)) head(f)
    id = h$gptr$forkOf$id
    time = h$timestamp
  }
  begun = function(f) {
    h = head(f)
    if (!isTRUE(h$timestamp < until[h$gptr$parent])) return(NA)
    first = Find(function(e) identical(e$message$role, "user"), store_read(f)$entries)
    if (identical(text_norm(msg_text(first$message)), text_norm(prompt))) h$timestamp else NA
  }
  files = list.files(sessions_dir(), "[.]jsonl$", full.names = TRUE)
  age = vapply(files, function(f) as.character(tryCatch(begun(f), error = function(e) NA)), "")
  files = files[order(age, na.last = NA, method = "radix")]
  if (!length(files)) return(NULL)
  file = files[(k - 1L) %% length(files) + 1L]
  copy = file.path(tempfile("gptr-record-"), "sessions", basename(file))
  dir.create(dirname(copy), recursive = TRUE)
  file.copy(file, copy)
  s = store_rebuild(copy, if (overlay) overlay_new(home, parent) else home)
  mine = identical(session_data(s)$file, normalizePath(copy, winslash = "/"))
  list(session = s, run = if (mine && file.exists(record_path(file))) record_path(file))
}

#' Write the whole record of an opened store, unless the `transcript` setting is "off";
#' `store$record` is its path once it stands
#' @noRd
record_open = function(store) {
  store$record = NULL
  file = if (!identical(setting_get("transcript"), "off")) record_path(store$path)
  if (is.null(file)) return(invisible(NULL))
  record_try(store, {
    dir.create(dirname(file), showWarnings = FALSE)
    store$seen = new.env(parent = emptyenv())
    store_write_lines(file, record_lines(store$path, store$seen), append = FALSE)
    store$record = file
  })
}

#' Append entries to the record of a store. record_open() takes over after a rewind that restored
#' the workspace, when there is no record yet and when the setting is "off", which ends it
#' @noRd
record_append = function(store, entries) {
  if (is.null(store$record) || identical(setting_get("transcript"), "off") ||
      any(vapply(entries, record_restores, NA))) {
    return(record_open(store))
  }
  record_try(store, {
    lines = unlist(lapply(entries, record_entry, seen = store$seen))
    if (length(lines)) store_write_lines(store$record, lines)
  })
}

#' A record that cannot be written never stops a session; the next entry writes it whole
#' @noRd
record_try = function(store, expr) {
  tryCatch(suppressWarnings(expr), error = function(e) {
    store$record = NULL
    registry_diagnostic("session", "record", class(e)[1L], conditionMessage(e))
  })
  invisible(NULL)
}

#' The lines of the record of session file `path`; `seen` collects what later entries need
#' @noRd
record_lines = function(path, seen = new.env(parent = emptyenv())) {
  x = store_read(path)
  c("Reruns what gptr ran. Objects you made yourself are not rebuilt.", "",
    paste0("<!-- gptr session ", x$header$id, ", ../sessions/", basename(path),
           ". gptr rewrites this file: edit a copy. -->"),
    # without the pattern knitr puts the code of a chunk in place of a line `<<its label>>`
    "", "```{r, include=FALSE}", "library(gptr)", "knitr::knit_patterns$set(ref.chunk = NULL)",
    paste0("knitr::opts_knit$set(root.dir = ", encodeString(x$header$cwd, quote = "\""), ")"),
    "```",
    unlist(Map(record_entry, x$entries, record_live(x$entries), MoreArgs = list(seen = seen))))
}

#' Is an entry a rewind that restored objects or files? Not one of the conversation alone, nor one
#' without checkpoints
#' @noRd
record_restores = function(e) {
  identical(e$custom_type, "gptr.rewind") && length(c(e$data$undone, e$data$redone)) > 0L
}

#' Did an entry run R code?
#' @noRd
record_ran = function(e) {
  identical(e$message$tool_name, "r") || isTRUE(e$custom_type %in% c("gptr.direct", "gptr.mcp_r"))
}

#' For each entry, does its work count? It does after the last rewind that restored the workspace,
#' and before it on the path to its target, as in gptr_rewind(). Code that counts may need what the
#' workspace held when it ran, so that counts too: a rewind of the conversation alone left it there,
#' and a later one may have undone it
#' @noRd
record_live = function(entries) {
  at = seq_along(entries)
  restores = vapply(entries, record_restores, NA)
  ran = vapply(entries, record_ran, NA)
  back = vapply(entries, function(e) {
    (if (record_restores(e)) e$data$to else e$parent_id) %||% ""
  }, "")
  back = match(back, vapply(entries, function(e) e$id, ""), nomatch = 0L)
  live = logical(length(at))
  # from the last rewind to the first, the entries between two up to the last one that counts
  end = length(at)
  for (start in rev(c(0L, which(restores)))) {
    if (end >= start) {
      live[at > start & at <= end] = TRUE
      i = start
      while (i > 0L) {
        i = if (back[i] < i) back[i] else 0L
        live[i] = TRUE
      }
    }
    end = max(0L, which(live & ran & at < start))
  }
  live
}

#' The lines of one entry (none for what the record leaves out); `live = FALSE`: a rewind undid it
#' @noRd
record_entry = function(e, live = TRUE, seen) {
  m = e$message
  data = e$data
  switch(e$custom_type %||% e$type,
    message = switch(m$role,
      user = {
        turn = e$gptr$turn
        opens = is.null(turn) || !identical(as.integer(turn), seen$turn)
        seen$turn = as.integer(turn)
        c(if (opens) c("", paste0("## ", turn, " \u00b7 ", record_time(e))),
          record_quote(msg_text(m)))
      },
      assistant = {
        for (b in msg_calls(m)) seen[[paste0("call:", b$id)]] = b$arguments
        record_prose(msg_text(m))
      },
      tool_result = record_result(m, seen[[paste0("call:", m$tool_call_id)]], live)),
    gptr.operator = record_quote(m$origin_text),
    compaction = c("", paste0("## Compaction \u00b7 ", record_time(e)), record_prose(e$summary)),
    gptr.mcp_r = record_code(data$code, data$text, data$status, data$n_done,
                             live && !isFALSE(data$record)),
    # a rewind does not undo the person's own line, which may need what it did undo
    gptr.direct = record_code(data$code, data$output, if (live) data$status else "error",
                              data$n_done),
    gptr.subagent = if (!is.null(data$file)) {
      record_prose(paste0("Sub-agent: ", basename(record_path(data$file) %||% data$file)))
    },
    gptr.rewind = {
      seen$turn = NULL
      record_prose(paste0(switch(data$restore %||% "all", conversation = "Rewound the conversation",
                                 workspace = "Rewound the workspace", "Rewound"),
                          if (!is.null(data$keep)) paste0(" to turn ", data$keep), "."))
    })
}

#' A tool result: an `r` call as its code, any other tool as one line with its path
#' @noRd
record_result = function(m, args, live) {
  det = m$details
  if (!identical(m$tool_name, "r")) {
    path = args$path %||% det$path
    return(record_prose(paste0(m$tool_name, if (rlang::is_string(path)) paste0(": ", path),
                               if (isTRUE(m$is_error)) " (failed)" else if (!live) " (undone)")))
  }
  status = det$status %||% if (isTRUE(m$is_error)) "refused" else "ok"
  record_code(det$code %||% args$code, msg_text(m), status, det$n_done,
              live && !isFALSE(det$record))
}

#' R code as a chunk that does what it did: code that failed fails again, and of code that was
#' stopped the expressions that completed run. Code that was refused or undone is shown only, as is
#' an inspection (`record = false`), which in plan mode ran in an environment of its own. So is code
#' that changes gptr or held a secret: it would put back an old setting, or a marker as the key.
#' @noRd
record_code = function(code, output, status, n_done = NULL, live = TRUE) {
  text = paste(code, collapse = "\n")
  live = live && !grepl("[secret:", text, fixed = TRUE) && !(grepl("gptr", text, fixed = TRUE) &&
    "control" %in% ext_service_get("risk.classify")(text)$flagged$category)
  ran = live && isTRUE(n_done > 0L) && status %in% c("timeout", "interrupt")
  output = record_output(code, output)
  c(record_chunk(code, output, if (!live || !status %in% c("ok", "error")) {
    ", eval=FALSE"
  } else if (status == "error") {
    # knitr's error=TRUE would go on to the code after the failure, which never ran
    ", error=1"
  }), if (ran) {
    refs = attr(parse(text = record_split(code), keep.source = TRUE), "srcref")
    record_chunk(unlist(lapply(refs[seq_len(n_done)], as.character)))
  })
}

#' The output of R code without what only the model needs: the object changes, the traceback, the
#' status and the notes on plots. Code that searched or read the records shows none, or each search
#' would find the hits of the earlier ones
#' @noRd
record_output = function(code, output) {
  if (any(grepl("gptr/transcripts", code, fixed = TRUE))) return(NULL)
  out = record_split(output)
  out = out[cumsum(out == "Traceback (outermost first):") == 0L]
  out[!grepl(paste0("^([+~] \\S+ <.*>( modified.*)?|- \\S+ removed|[(][+] [0-9]+ more object ",
                    "changes[)]|\\[(status: .*|plot [0-9]+ attached|no output)\\])$"), out)]
}

#' A chunk; its fence is longer than any run of backticks in the code, and a first line that
#' starts with `#|` is no chunk option
#' @noRd
record_chunk = function(code, output = NULL, options = NULL) {
  code = record_split(code)
  if (any(grepl("^\\s*#[|]", code[1L]))) code = c("", code)
  runs = unlist(lapply(gregexpr("`+", code), attr, "match.length"))
  fence = strrep("`", max(2L, runs) + 1L)
  c("", paste0(fence, "{r", options, "}"), code, if (length(output)) paste0("#> ", output), fence)
}

#' @noRd
record_quote = function(text) {
  lines = record_split(text)
  if (length(lines)) c("", record_escape(paste0("> ", lines)))
}

#' @noRd
record_prose = function(text) {
  lines = record_split(text)
  if (length(lines)) c("", record_escape(lines))
}

#' Lines of prose that hold no chunk and no inline code for knitr, which finds both by pattern
#' wherever they stand: a fence's `{r` becomes `{.r` and an opening `` `r `` gets a space
#' @noRd
record_escape = function(lines) {
  lines = gsub("^([\t >]*`{3,}\\s*)\\{(?=[A-Za-z0-9_])", "\\1{.", lines, perl = TRUE)
  gsub("(?<!^``)`(?=\\{?r\\}?[ \t#])", "` ", lines, perl = TRUE)
}

#' @noRd
record_split = function(x) {
  unlist(strsplit(gsub("\r\n?", "\n", as_utf8(as.character(x))), "\n", fixed = TRUE))
}

#' @noRd
record_time = function(e) {
  sub("^(.{10})T(.{5}).*$", "\\1 \\2 UTC", as.character(e$timestamp %||% ""))
}
