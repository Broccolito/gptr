# doc-blocks.R -- history-document blocks (plan P15; contract 7.15, 11.5; IC-45..IC-49): the block
# grammar, prompt and args hashes, the peter() call scanner, block ownership, stale and user-edited
# detection, the recorded block content and the writer doc_upsert(). Layer L4: it calls L0
# helpers, the record constructors, the kernel SDK (session_data(), session_append()) and its
# own area only. Adapted from report 14 section 5.0 (proto/gptrdoc.R: doc_find_blocks,
# doc_scan_calls, doc_blocks_after, doc_owned_block, doc_render_block, prompt_hash, parse_kv,
# format_kv) with the verification-log fixes (radix ordering; sys.source frames) and G3 (11).

doc_re_open = "^([ \t]*)# >>> gptr:([0-9a-z]{6,16})(?:[ \t]+(.*))?$"
doc_re_close = "^([ \t]*)# <<< gptr:([0-9a-z]{6,16})[ \t]*$"
doc_re_kv = "([A-Za-z_][A-Za-z0-9_.]*)=(\"([^\"\\\\]|\\\\.)*\"|[^ \t]+)"
doc_re_steer = "^[ \t]*## (Steer|Follow-up):( |$)"
doc_block_token = "@@GPTR_BLOCK@@"
# what a recorded gptr_return(<expression>) assigns, and value= names (doc_rewrite_return())
doc_value_name = paste0(".gptr_value_", doc_block_token)
doc_header_keys = c("model", "date", "prompt", "sha", "call", "tokens", "cost", "session", "turn",
                    "value", "created", "files", "fork", "plan", "status", "args", "kind",
                    "children", "harness", "start", "coach", "gptr")
doc_quoted_keys = "children"
# the context blocks the console sends with a typed prompt (its !code notes and @file heads),
# which a block records as `#< ` lines (IC-49)
doc_sent_kinds = c("user_ran", "user_files")
# a console turn's statement in a transcript, live or undone, of peter or a harness (IC-49)
doc_re_console = "^(#~ )?s_[0-9a-f]{6} (=|[|]>) (peter|h_[0-9A-Za-z]+)\\("
# a control character, as ui_escape() counts them: C0, DEL and C1, which holds the 8-bit CSI and
# OSC that a terminal may honour as ESC [ and ESC ]
doc_re_ctl = "[\u0001-\u001f\u007f-\u009f]"

#' A `## Steer:` or `## Follow-up:` line; a blank text leaves no trailing space for an editor to
#' trim
#' @noRd
doc_steer_line = function(kind, text) sub(" $", "", paste0("## ", kind, ": ", doc_one_line(text)))

#' Which `lines` are whole comment lines by R's parse data (a COMMENT token with only blanks before
#' it on its line); none when the lines do not parse. A line inside a string is not one.
#' @noRd
doc_comment_lines = function(lines) {
  pd = tryCatch(utils::getParseData(doc_parse_text(lines)), error = function(e) NULL)
  if (is.null(pd)) return(logical(length(lines)))
  pd = pd[pd$token == "COMMENT", , drop = FALSE]
  whole = as_utf8(pd$text) == sub("^[ \t]+", "", lines[pd$line1])
  seq_along(lines) %in% pd$line1[whole]
}

#' The `## Steer:` and `## Follow-up:` lines of a block body (doc_steer_line()): whole comment
#' lines matching doc_re_steer, as recorded code gets one more `#` on such a line
#' (doc_comment_escape()), so model code cannot write one
#' @noRd
doc_steer_lines = function(body) {
  hit = grepl(doc_re_steer, body)
  if (any(hit)) hit = hit & doc_comment_lines(body)
  hit
}

#' The lines of `text`, which `\r\n` or a lone `\r` ends as `\n` does, as R's evaluator reads
#' them (eval_parse())
#' @noRd
doc_split_lines = function(text) {
  strsplit(gsub("\r\n?", "\n", as_utf8(text)), "\n", fixed = TRUE)[[1L]]
}

#' `lines` of code with one more `#` where each whole comment line matching a pattern of `re`
#' starts (doc_comment_lines()), so R reads the same code and the line no longer reads as one that
#' gptr writes
#' @noRd
doc_comment_escape = function(lines, re) {
  hit = Reduce(`|`, lapply(re, function(p) grepl(p, lines, perl = TRUE)), logical(length(lines)))
  if (any(hit)) hit = hit & doc_comment_lines(lines)
  lines[hit] = sub("#", "##", lines[hit], fixed = TRUE)
  lines
}

#' The `#< ` lines of the context blocks a prompt was sent with (IC-49): each line of each block's
#' text, as R reads them (doc_split_lines()), an empty one as `#<`
#' @noRd
doc_sent_lines = function(texts) {
  x = unlist(lapply(as.character(texts), doc_split_lines))
  out = paste0("#< ", x, recycle0 = TRUE)
  out[!nzchar(x)] = "#<"
  out
}

#' The number of lines starting `#<` that open `body`: the same lines as written and as read back,
#' which drops a line's trailing carriage return
#' @noRd
doc_sent_n = function(body) {
  match(FALSE, startsWith(body, "#<"), nomatch = length(body) + 1L) - 1L
}

#' The line of the console statement that owns the block starting at line `start`: the nearest
#' non-blank line above it, when that is one (doc_re_console); else NA
#' @noRd
doc_console_stmt = function(lines, start) {
  p = start - 1L
  while (p >= 1L && !nzchar(trimws(lines[p]))) p = p - 1L
  if (p >= 1L && grepl(doc_re_console, lines[p])) p else NA_integer_
}

#' What block `b` (doc_block_get()) of a document's `text` records its prompt was sent with
#' (IC-49), as list(<kind> = <text inside its tags>): only in an .R document whose markers are well
#' formed (gptr markers in recorded code leave them malformed), only for a block a console
#' statement owns (doc_console_stmt()), and only from the run of lines that opens its body
#' (doc_sent_n()), under `#~ ` when it is undone. doc_block_lines() writes that run and gives
#' recorded code that would read as part of it one more `#`, so model code cannot extend or forge
#' it, also in a block a format error moved into the console transcript (doc_upsert_fallback()).
#' The run is the doc_sent_kinds blocks in that order, each optional, each from its opening tag to
#' the first line holding its closing tag that ends the run or comes before a later kind's opening
#' tag (a file's lines may hold any tag; each line of a `!` note starts `> ` or `#> `); any other
#' run, as an edit can leave, gives list().
#' @noRd
doc_block_sent = function(format, text, b) {
  if (!isTRUE(format %in% c("r", "transcript")) || is.null(b) ||
      is.na(doc_console_stmt(text, b$start)) ||
      isTRUE(attr(doc_find_blocks(text), "malformed"))) {
    return(list())
  }
  x = as_utf8(as.character(b$body))
  if (identical(b$header[["status"]], "undone")) x = sub("^#~ ", "", x)
  x = sub("^#< ?", "", x[seq_len(doc_sent_n(x))])
  out = list()
  for (k in seq_along(doc_sent_kinds)) {
    kind = doc_sent_kinds[k]
    if (!identical(x[1L], paste0("<", kind, ">"))) next
    nxt = c(x[-1L], NA)
    end = which(x == paste0("</", kind, ">") &
                  (is.na(nxt) | nxt %in% paste0("<", doc_sent_kinds[-seq_len(k)], ">")))[1L]
    if (is.na(end)) return(list())
    out[[kind]] = paste(x[seq_len(end - 2L) + 1L], collapse = "\n")
    x = x[-seq_len(end)]
  }
  if (length(x)) list() else out
}

#' A string literal that both R and JSON read back as `x` (Python's json.dumps(ensure_ascii =
#' False)); non-ASCII characters are kept, which encodeString() escapes in a C locale. A character
#' matching `ctl` (by default a C0 control, as json.dumps() escapes) is written as a Unicode escape.
#' @noRd
doc_str_literal = function(x, ctl = "[\001-\037]") {
  x = as_utf8(as.character(x))
  x = gsub("\\", "\\\\", x, fixed = TRUE)
  x = gsub("\"", "\\\"", x, fixed = TRUE)
  x = gsub("\n", "\\n", x, fixed = TRUE)
  x = gsub("\r", "\\r", x, fixed = TRUE)
  x = gsub("\t", "\\t", x, fixed = TRUE)
  x = gsub("\b", "\\b", x, fixed = TRUE)
  x = gsub("\f", "\\f", x, fixed = TRUE)
  hit = gregexpr(ctl, x, perl = TRUE)
  regmatches(x, hit) = lapply(regmatches(x, hit), function(ch) {
    vapply(ch, function(c) sprintf("\\u%04x", utf8ToInt(c)), "", USE.NAMES = FALSE)
  })
  paste0("\"", x, "\"")
}

#' The string an R string literal stands for; NULL when `text` is not one string literal.
#' Raw UTF-8 plus Unicode escapes pass through R's native wide-character path in a C locale.
#' Spell the raw code points as Unicode escapes first, leaving raw and byte-only literals alone.
#' The R parser still validates the complete input; no expression is evaluated (IC-62).
#' @noRd
doc_unquote = function(text) {
  val = tryCatch({
    text = os_bytes(text)
    if (!is.character(text) || length(text) != 1L || is.na(text)) return(NULL)
    quoted = regmatches(trimws(text), regexpr(
      "(?s)^(\"(?:[^\"\\\\]|\\\\.)*\"|'(?:[^'\\\\]|\\\\.)*')", trimws(text), perl = TRUE))
    escapes = if (length(quoted)) {
      regmatches(quoted, gregexpr("\\\\+[uU]", quoted, perl = TRUE))[[1L]]
    } else {
      character()
    }
    if (any(nchar(escapes, type = "bytes") %% 2L == 0L)) {
      codes = utf8ToInt(as_utf8(text))
      text = paste0(vapply(codes, function(code) {
        if (code > 127L) sprintf("\\U%08x", code) else intToUtf8(code)
      }, "", USE.NAMES = FALSE), collapse = "")
    }
    str2lang(text)
  }, error = function(e) NULL)
  if (is.character(val)) as_utf8(val) else NULL
}

#' Parse the key=value pairs of a block header into a named list of strings
#' @noRd
doc_parse_kv = function(s) {
  if (is.null(s) || !length(s) || is.na(s) || !nzchar(trimws(s))) return(list())
  kv = regmatches(s, gregexpr(doc_re_kv, s, perl = TRUE))[[1L]]
  if (!length(kv)) return(list())
  keys = sub("=.*$", "", kv)
  vals = sub("^[^=]*=", "", kv)
  quoted = startsWith(vals, "\"")
  vals[quoted] = vapply(vals[quoted], function(v) doc_unquote(v) %||% v, "", USE.NAMES = FALSE)
  stats::setNames(as.list(as_utf8(vals)), keys)
}

#' Format header fields in the key order of contract 11.5 (unknown keys last); values that hold
#' a blank, a control character (doc_re_ctl: C0, a line break among them, DEL or C1), a quote, `=`
#' or a backslash are quoted, which escapes each control character (doc_str_literal()), so the
#' header is one line without them and starts no terminal sequence
#' @noRd
doc_format_kv = function(x) {
  x = x[!vapply(x, function(v) is.null(v) || !length(v), NA)]
  if (!length(x)) return("")
  known = intersect(doc_header_keys, names(x))
  x = x[c(known, setdiff(names(x), known))]
  vals = vapply(names(x), function(k) {
    v = as_utf8(as.character(x[[k]])[1L])
    if (is.na(v)) v = "NA"
    quote = k %in% doc_quoted_keys || !nzchar(v) || grepl("[ \"=\\\\]", v) ||
      grepl(doc_re_ctl, v, perl = TRUE)
    if (quote) doc_str_literal(v, doc_re_ctl) else v
  }, "")
  paste0(names(x), "=", vals, collapse = " ")
}

#' The agent blocks of a text: df(id, start, end, indent, header (list column)); attribute
#' `malformed` flags unterminated, nested or orphan markers. Only lines holding "gptr:" are
#' matched against the marker patterns.
#' @noRd
doc_find_blocks = function(lines) {
  lines = as_utf8(as.character(lines))
  hit = which(grepl("gptr:", lines, fixed = TRUE))
  om = regmatches(lines[hit], regexec(doc_re_open, lines[hit], perl = TRUE))
  cm = regmatches(lines[hit], regexec(doc_re_close, lines[hit], perl = TRUE))
  is_open = lengths(om) > 0L
  is_close = lengths(cm) > 0L
  opens = hit[is_open]
  open_m = om[is_open]
  closes = hit[is_close]
  close_ids = vapply(cm[is_close], function(m) m[3L], "")
  ids = character()
  starts = integer()
  ends = integer()
  indents = character()
  headers = list()
  bad = FALSE
  for (k in seq_along(opens)) {
    i = opens[k]
    m = open_m[[k]]
    id = m[3L]
    j = closes[closes > i & close_ids == id]
    nxt = opens[opens > i]
    if (!length(j) || (length(nxt) && nxt[1L] < j[1L])) {
      bad = TRUE
      next
    }
    ids = c(ids, id)
    starts = c(starts, i)
    ends = c(ends, j[1L])
    indents = c(indents, m[2L])
    headers[[length(headers) + 1L]] = doc_parse_kv(m[4L])
  }
  if (anyDuplicated(ids) || length(setdiff(closes, ends))) bad = TRUE
  res = data.frame(id = ids, start = starts, end = ends, indent = indents,
                   stringsAsFactors = FALSE)
  res$header = headers
  attr(res, "malformed") = bad
  res
}

#' Body lines of one row of doc_find_blocks(), without the block's indentation
#' @noRd
doc_block_body = function(lines, block) {
  if (block$end - block$start < 2L) return(character())
  doc_dedent(lines[(block$start + 1L):(block$end - 1L)], block$indent)
}

#' Lines without their leading `indent` (lines that do not start with it are kept)
#' @noRd
doc_dedent = function(lines, indent) {
  hit = nzchar(indent) & startsWith(lines, indent)
  lines[hit] = substring(lines[hit], nchar(indent) + 1L)
  lines
}

#' First 8 hex of sha256 of the body as written, without steering lines (IC-49, doc_steer_lines())
#' and without the trailing blanks of a line, which an editor may trim, or its carriage return,
#' which a read drops. `legacy = TRUE` gives the hash written before FIX-33 (D-268): without each
#' line matching doc_re_steer, nothing trimmed
#' @noRd
doc_body_sha = function(body, legacy = FALSE) {
  body = as_utf8(as.character(body))
  body = if (legacy) body[!grepl(doc_re_steer, body)] else
    sub("[ \t\r]+$", "", body[!doc_steer_lines(body)])
  substr(hash_sha256(paste(body, collapse = "\n")), 1L, 8L)
}

#' 12 hex of sha256 of the normalised prompt template (contract 7.15): trimws, CRLF -> LF,
#' whitespace around newlines removed
#' @noRd
prompt_hash = function(template) {
  p = text_norm(paste(as.character(template), collapse = "\n"))
  substr(hash_sha256(p), 1L, 12L)
}

#' 8 hex of sha256 of the sorted interpolated `name=value` pairs, NULL without interpolation
#' (IC-45). `interp` is P08's character vector of pairs or a named list of values.
#' @noRd
args_hash = function(interp) {
  if (is.null(interp) || !length(interp)) return(NULL)
  if (is.list(interp) || (!is.null(names(interp)) && all(nzchar(names(interp))))) {
    vals = vapply(interp, function(v) paste(as.character(v), collapse = ", "), "")
    interp = paste0(names(interp), "=", vals)
  }
  x = sort(as_utf8(as.character(interp)), method = "radix")
  substr(hash_sha256(paste(x, collapse = "\n")), 1L, 8L)
}

#' Status of a block: undone > user-edited (sha, also as written before FIX-33) > stale (prompt,
#' args, kind or coaching) > fresh. With `ph = NULL` only undone and user-edited are detected.
#' Header keys are matched exactly. `hh` is the `<name>:<hash>` of the harness the call runs
#' (NULL: peter) and `coach` tells a coaching call: its block must be of kind `coach` and its
#' `start=` must have that coaching hash, any other block's `harness=` (08 section 3.6).
#' @noRd
doc_block_status = function(header, body, ph = NULL, ah = NULL, hh = NULL, coach = FALSE) {
  if (identical(header[["status"]], "undone")) return("undone")
  sha = header[["sha"]]
  if (!is.null(sha) && !identical(sha, doc_body_sha(body)) &&
      !identical(sha, doc_body_sha(body, legacy = TRUE))) {
    return("user-edited")
  }
  if (!is.null(ph)) {
    if (!identical(header[["prompt"]], ph)) return("stale")
    if (!identical(header[["args"]] %||% "", ah %||% "")) return("stale")
    if (!identical(identical(header[["kind"]], "coach"), isTRUE(coach))) return("stale")
    key = if (isTRUE(coach)) "start" else "harness"
    if (!identical(doc_coaching_of(header[[key]]), doc_coaching_of(hh))) return("stale")
  }
  "fresh"
}

#' The coaching hash of a `<name>:<hash>` header value; none (peter, whose coaching is empty)
#' reads as the hash of empty coaching, so `peter(` and an uncoached harness read alike
#' @noRd
doc_coaching_of = function(v) {
  if (rlang::is_string(v) && grepl(":", v, fixed = TRUE)) return(sub("^.*:", "", v))
  doc_coach_hash(NULL)
}

#' The harness a reader that runs nothing takes a call of `head` to run (doc_block_status()'s
#' `hh`): the block header's `harness=` when it names that head, else none (peter), so a block a
#' coached harness recorded reads stale under `peter(`
#' @noRd
doc_head_harness = function(header, head) {
  hh = header[["harness"]]
  if (rlang::is_string(hh) && identical(sub(":[^:]*$", "", hh), head)) hh
}

#' Render a marker block (contract 11.5): header, indented non-empty body lines, footer
#' @noRd
doc_render_block = function(id, header = list(), body = character(), indent = "") {
  kv = doc_format_kv(header)
  head = paste0(indent, "# >>> gptr:", id, if (nzchar(kv)) paste0(" ", kv) else "")
  c(head, doc_indent_lines(as.character(body), indent), paste0(indent, "# <<< gptr:", id))
}

#' Prefix the non-empty lines with an indentation string
#' @noRd
doc_indent_lines = function(x, indent = "") {
  if (!nzchar(indent %||% "")) return(x)
  x[nzchar(x)] = paste0(indent, x[nzchar(x)])
  x
}

#' Replace lines from..to of a text by `new`
#' @noRd
doc_splice = function(lines, from, to, new) {
  c(lines[seq_len(from - 1L)], new, if (to < length(lines)) lines[(to + 1L):length(lines)])
}

# ---- the peter() call scanner, anchors and block ownership (report 14 sections 3.1 and 4.2) ----

#' The call heads a reader of a text counts (08 section 3.6): `peter`, `gptr_coach`, every name
#' a `harness=` header of the text declares, and `extra` (the head of the call being located)
#' @noRd
doc_heads = function(lines, extra = NULL) {
  hit = lines[grepl("harness=", lines, fixed = TRUE)]
  m = regmatches(hit, regexec(doc_re_open, hit, perl = TRUE))
  vals = vapply(m[lengths(m) > 0L], function(x) doc_parse_kv(x[4L])[["harness"]] %||% "", "")
  names = sub(":[^:]*$", "", vals)
  unique(c("peter", "gptr_coach", names[make.names(names) == names], extra))
}

#' The heads a format's locate() counts for a site: its own (doc_site_base()) and the head of
#' its anchored call, which an upsert recovered from a sidecar keeps (`head`, or a notebook
#' anchor's call identity, doc_sidecar_call())
#' @noRd
doc_site_heads = function(site) {
  call0 = site[["anchor"]][["call0"]]
  c(site[["heads"]], site[["anchor"]][["head"]],
    if (is.call(call0) && is.symbol(call0[[1L]])) as.character(call0[[1L]]))
}

#' P15's process state `the$doc_pending` (contract 7.0): deferred and pending upserts by
#' document key (`docs`), document locks held until exit (`held`), whether the exit finalizer is
#' registered, gptr_source() frames, the knitr chunks to skip, Rscript call counters, the
#' doc.edit re-entrancy flag and the parse memo of doc_scan_calls() (`scan`, `scan_keys`)
#' @noRd
doc_state = function() {
  st = the$doc_pending
  if (is.null(st)) {
    st = new.env(parent = emptyenv())
    st$docs = list()
    st$held = list()
    st$finalizer = FALSE
    st$sources = list()
    st$knitr_skip = character()
    st$knitr_hooked = FALSE
    st$counters = list()
    st$in_edit = FALSE
    st$scan = new.env(parent = emptyenv())
    st$scan_keys = character()
    the$doc_pending = st
  }
  st
}

#' A setting of P08's settings service, `default` when it is unset, NULL or cannot be read
#' @noRd
doc_setting = function(key, default) {
  tryCatch(setting_get(key, default = default), error = function(e) default) %||% default
}

#' An empty call table (the columns of doc_scan_calls())
#' @noRd
doc_calls_empty = function() {
  data.frame(line1 = integer(), col1 = integer(), line2 = integer(), col2 = integer(),
             stmt1 = integer(), stmt2 = integer(), nested = logical(), prompt = character(),
             n_in_stmt = integer(), text = character(), ident = character(), head = character(),
             stringsAsFactors = FALSE)
}

#' The calls of an R text whose head is one of `heads` (peter() and harness calls): positions,
#' statement range, nesting, prompt literal, ordinal within the statement (report 14
#' doc_scan_calls, with `prompt =` and named-argument handling), the call's text, its identity
#' text (`ident`: the text that parses to the call R evaluates, the whole pipe for the right-hand
#' side of `|>`, the call with `.` inserted as magrittr calls it for the right-hand side of a
#' magrittr pipe, else the call's text) and its head. A text that does not parse gives no calls
#' and the attribute `parse_error`. Texts of 20 lines or more are remembered (the 16 most
#' recently used, keyed by the heads too), so every call of a long script locates through one
#' parse.
#' @noRd
doc_scan_calls = function(lines, line_offset = 0L, heads = doc_heads(lines)) {
  lines = as_utf8(as.character(lines))
  if (!length(lines)) return(doc_calls_empty())
  if (length(lines) < 20L) return(doc_scan_parse(lines, line_offset, heads))
  st = doc_state()
  key = hash_sha256(paste(c(line_offset, paste(sort(heads), collapse = " "), lines),
                          collapse = "\n"))
  res = get0(key, envir = st$scan, inherits = FALSE)
  if (is.null(res)) {
    res = doc_scan_parse(lines, line_offset, heads)
    assign(key, res, envir = st$scan)
  }
  st$scan_keys = c(setdiff(st$scan_keys, key), key)
  if (length(st$scan_keys) > 16L) {
    rm(list = st$scan_keys[1L], envir = st$scan)
    st$scan_keys = st$scan_keys[-1L]
  }
  res
}

#' The parse behind doc_scan_calls(): ids are looked up through vectors indexed by parse-data id.
#' Parse data carries the text of terminal tokens only (the default); getParseText() reads the
#' text of a call back from the source, which keeps a long script's parse cheap. The parser
#' rewrites `lhs |> peter(q)` into `peter(lhs, q)`, which is what sys.call() reports, so a call
#' that is the right-hand operand of a pipe takes the pipe's text as its identity and its
#' left-hand side as an argument (doc_call_prompt()). magrittr (not a dependency, but users pipe
#' into peter() with it: contract 6.1, research 12 D3) runs `lhs %>% peter(q)` as `peter(., q)`
#' with `.` bound to the left-hand side (doc_dot_ident()).
#' @noRd
doc_scan_parse = function(lines, line_offset, heads = doc_heads(lines)) {
  empty = doc_calls_empty()
  exprs = tryCatch(doc_parse_text(lines), error = function(e) e)
  if (inherits(exprs, "error")) {
    attr(empty, "parse_error") = conditionMessage(exprs)
    return(empty)
  }
  pd = utils::getParseData(exprs)
  if (is.null(pd) || !nrow(pd)) return(empty)
  sym = which(pd$token == "SYMBOL_FUNCTION_CALL" & pd$text %in% heads)
  if (!length(sym)) return(empty)
  parent = integer(max(pd$id))
  parent[pd$id] = pd$parent
  row = integer(max(pd$id))
  row[pd$id] = seq_len(nrow(pd))
  nest = c("FUNCTION", "'\\\\'", "FOR", "WHILE", "REPEAT", "IF", "'{'")
  nesting = unique(pd$parent[pd$token %in% nest])
  # magrittr's pipes that call their right-hand side with `.` (its %$% calls it as written)
  dot_pipes = c("%>%", "%T>%", "%!>%", "%<>%")
  pipes = which(pd$token == "PIPE" | (pd$token == "SPECIAL" & pd$text %in% dot_pipes))
  rows = vector("list", length(sym))
  for (i in seq_along(sym)) {
    call_id = parent[parent[pd$id[sym[i]]]]
    pipe = doc_pipe_operands(pd, pipes, parent[call_id], row[call_id])
    magrittr = isTRUE(pipe[["magrittr"]])
    anc = call_id
    nested = FALSE
    repeat {
      p = parent[anc]
      if (p <= 0L) break
      if (p %in% nesting) nested = TRUE
      anc = p
    }
    top = row[anc]
    cl = row[call_id]
    text = as_utf8(utils::getParseText(pd, call_id))
    ident = if (is.null(pipe)) {
      text
    } else if (magrittr) {
      doc_dot_ident(pd, call_id, text)
    } else {
      as_utf8(utils::getParseText(pd, parent[call_id]))
    }
    prompt = doc_call_prompt(pd, call_id, pipe[["lhs"]] %||% NA_integer_, magrittr)
    rows[[i]] = data.frame(line1 = pd$line1[cl], col1 = pd$col1[cl], line2 = pd$line2[cl],
                           col2 = pd$col2[cl], stmt1 = pd$line1[top], stmt2 = pd$line2[top],
                           nested = nested, prompt = prompt, n_in_stmt = NA_integer_,
                           text = text, ident = ident, head = pd$text[sym[i]],
                           stringsAsFactors = FALSE)
  }
  res = do.call(rbind, rows)
  res = res[order(res$line1, res$col1, method = "radix"), , drop = FALSE]
  shift = as.integer(line_offset)
  res$line1 = res$line1 + shift
  res$line2 = res$line2 + shift
  res$stmt1 = res$stmt1 + shift
  res$stmt2 = res$stmt2 + shift
  res$n_in_stmt = as.integer(stats::ave(res$line1, res$stmt1, FUN = seq_along))
  rownames(res) = NULL
  res
}

#' The pipe whose right-hand operand is the call at parse-data row `cl` (parent id `p`; `pipes`
#' are the rows of PIPE tokens and of magrittr's SPECIAL pipe tokens): list(lhs = parse-data id
#' of the left-hand expression, magrittr = whether the pipe is magrittr's), or NULL when the
#' call is not the right-hand side of a pipe (the left-hand call of a pipe has the same parent
#' but starts before the operator)
#' @noRd
doc_pipe_operands = function(pd, pipes, p, cl) {
  if (p <= 0L) return(NULL)
  op = pipes[pd$parent[pipes] == p]
  if (!length(op)) return(NULL)
  op = op[1L]
  if (pd$line1[cl] < pd$line1[op] || (pd$line1[cl] == pd$line1[op] && pd$col1[cl] < pd$col1[op])) {
    return(NULL)
  }
  lhs = pd$id[pd$parent == p & pd$token == "expr" & pd$id != pd$id[cl]]
  list(lhs = lhs[1L], magrittr = identical(pd$token[op], "SPECIAL"))
}

#' Is a parse-data argument (its child rows `arg`) the bare symbol `.` (magrittr's placeholder)
#' @noRd
doc_is_dot = function(arg) {
  nrow(arg) == 1L && identical(arg$token, "SYMBOL") && arg$text %in% c(".", "`.`")
}

#' The identity text of the right-hand call of a magrittr pipe (call text `text`): magrittr
#' calls it with `.` as its first argument unless an argument (named or not) is `.` itself, so
#' `x %>% peter(q)` runs `peter(., q)` and `x %>% peter(q, .)` runs `peter(q, .)`. The first `(` of
#' the text opens the argument list (the function part is `peter` or `pkg::peter`).
#' @noRd
doc_dot_ident = function(pd, call_id, text) {
  ch = pd[pd$parent == call_id & !(pd$token %in% c("'('", "')'", "COMMENT")), , drop = FALSE]
  if (any(vapply(ch$id, function(id) doc_is_dot(pd[pd$parent == id, , drop = FALSE]), NA))) {
    return(text)
  }
  sub("(", if (nrow(ch) > 1L) "(., " else "(.", text, fixed = TRUE)
}

#' The value of a parse-data argument (its child rows `arg`) when it is one string literal, else
#' NULL. A literal over 1000 bytes is read back from the source by getParseText().
#' @noRd
doc_str_const = function(pd, arg) {
  if (nrow(arg) != 1L || !identical(arg$token, "STR_CONST")) return(NULL)
  doc_unquote(utils::getParseText(pd, arg$id))
}

#' The prompt literal of a call (contract 6.1.1 step 2): a given `prompt =` is the prompt, so a
#' computed one gives NA (the call is then found by its text), never a later unnamed literal;
#' else the first unnamed string literal. `prompt = NULL` and an empty `prompt =` are not given
#' (the default is NULL). Argument names are read as R binds them: `prompt`, `` `prompt` `` or
#' `"prompt"` (a name token is a direct child of the call; a value is wrapped in an `expr`). The
#' left-hand side `lhs_id` of a native pipe is the call's first unnamed argument, or the value of
#' the argument holding the placeholder `_` (`"Summarise" |> peter()` and
#' `"Summarise" |> peter(prompt = _)` both prompt "Summarise"). Under a magrittr pipe
#' (`magrittr = TRUE`) the left-hand side is the value of `.`, a symbol and never a literal: a
#' string-literal left side is the prompt as `prompt = .`, or when no unnamed literal is given
#' and `.` is the first unnamed argument (inserted or written), as the first length-1 character
#' value (`"S" %>% peter(q)` prompts "S", `"S" %>% peter("more")` prompts "more").
#' @noRd
doc_call_prompt = function(pd, call_id, lhs_id = NA_integer_, magrittr = FALSE) {
  ch = pd[pd$parent == call_id, , drop = FALSE]
  ch = ch[order(ch$line1, ch$col1, method = "radix"), , drop = FALSE]
  lhs = if (is.na(lhs_id)) NULL else doc_str_const(pd, pd[pd$parent == lhs_id, , drop = FALSE])
  named = NULL
  given = FALSE
  positional = NULL
  pending = NULL
  seen_fun = FALSE
  placeholder = FALSE
  dot_first = FALSE
  n_unnamed = 0L
  for (k in seq_len(nrow(ch))) {
    tok = ch$token[k]
    if (tok %in% c("SYMBOL_SUB", "STR_CONST")) {
      pending = doc_unquote(ch$text[k]) %||% sub("^`(.*)`$", "\\1", ch$text[k])
      next
    }
    if (identical(tok, "','")) {
      pending = NULL
      next
    }
    if (!identical(tok, "expr")) next
    if (!seen_fun) {
      seen_fun = TRUE
      next
    }
    arg = pd[pd$parent == ch$id[k], , drop = FALSE]
    hole = if (magrittr) doc_is_dot(arg) else
      nrow(arg) == 1L && identical(arg$token, "PLACEHOLDER")
    if (hole) {
      placeholder = TRUE
      if (identical(pending, "prompt")) {
        given = TRUE
        named = lhs
      } else if (is.null(pending)) {
        if (n_unnamed == 0L) dot_first = TRUE
        n_unnamed = n_unnamed + 1L
      }
      pending = NULL
      next
    }
    val = doc_str_const(pd, arg)
    if (is.null(pending)) {
      n_unnamed = n_unnamed + 1L
      if (is.null(positional) && !is.null(val)) positional = val
    } else if (identical(pending, "prompt") &&
               !(nrow(arg) == 1L && identical(arg$token, "NULL_CONST"))) {
      given = TRUE
      named = val
    }
    pending = NULL
  }
  if (given) return(as_utf8(named %||% NA_character_))
  if (magrittr) {
    if (is.null(positional) && (!placeholder || dot_first)) positional = lhs
  } else if (!placeholder && !is.null(lhs)) {
    positional = lhs
  }
  as_utf8(positional %||% NA_character_)
}

#' All peter() and harness calls of an R text (doc_heads() with `heads`) with their block,
#' ordinal inside the block, prompt hash (`ph`) and identity hash (`th`, of the identity text
#' `ident`: the identity of calls with a computed prompt)
#' @noRd
doc_calls = function(lines, blocks = doc_find_blocks(lines), heads = NULL) {
  calls = doc_scan_calls(lines, heads = doc_heads(lines, heads))
  n = nrow(calls)
  calls$block = rep(NA_character_, n)
  calls$n_in_block = rep(NA_integer_, n)
  calls$ph = rep(NA_character_, n)
  calls$th = rep(NA_character_, n)
  if (n) {
    lit = !is.na(calls$prompt)
    calls$ph[lit] = vapply(calls$prompt[lit], prompt_hash, "", USE.NAMES = FALSE)
    calls$th = substr(hash_sha256(calls$ident), 1L, 12L)
    if (nrow(blocks)) {
      calls$block = vapply(calls$line1, function(l) {
        k = which(l > blocks$start & l < blocks$end)
        if (length(k)) blocks$id[k[1L]] else NA_character_
      }, "")
    }
    inb = !is.na(calls$block) & !calls$nested
    if (any(inb)) {
      calls$n_in_block[inb] = as.integer(stats::ave(seq_len(sum(inb)), calls$block[inb],
                                                    FUN = seq_along))
    }
  }
  attr(calls, "blocks") = blocks
  calls
}

#' The rows of a call table that may hold a call: those with its prompt hash `ph`, narrowed to
#' the rows that are the call R evaluated (`call0`, as sys.call() reports it; identity texts
#' parsed, source references ignored) when any is; rows that are `call0` also win when no
#' prompt-hash row is (a computed prompt, also one equal to a literal prompt; D-103 items 1, 8)
#' @noRd
doc_call_cands = function(calls, ph, call0) {
  lit = !is.na(calls$ph) & calls$ph %in% ph
  if (!nrow(calls) || is.null(call0)) return(calls[lit, , drop = FALSE])
  call0 = doc_call_norm(call0)
  same = vapply(calls$ident, function(t) {
    identical(doc_call_norm(tryCatch(str2lang(os_bytes(t)), error = function(e) NULL)), call0)
  }, NA, USE.NAMES = FALSE)
  keep = if (any(same & lit)) same & lit else if (any(same)) same else lit
  calls[keep, , drop = FALSE]
}

#' A call without source references at any depth, for identity tests. Under keep.source = TRUE
#' a call carries a srcref attribute, each `{` carries srcref, srcfile and wholeSrcref attributes
#' and each `function` (or `\(x)`) call holds a srcref as its fourth element; a call parsed from
#' its text without them has NULL there. Done here rather than by utils::removeSource(), which
#' only handles language objects thoroughly from R 4.4.0 (the package supports R >= 4.2.0).
#' @noRd
doc_call_norm = function(x) {
  if (is.null(x) || is.symbol(x)) return(x)
  if (inherits(x, "srcref")) return(NULL)
  if (!is.call(x) && !is.pairlist(x)) return(x)
  attr(x, "srcref") = NULL
  attr(x, "srcfile") = NULL
  attr(x, "wholeSrcref") = NULL
  pl = is.pairlist(x)
  for (i in seq_along(x)) x[i] = list(doc_call_norm(x[[i]]))
  if (pl) as.pairlist(x) else x
}

#' Calls that share an anchor's identity: its head, when known, and prompt hash, else call-text
#' hash. The head keeps the ordinal of a deferred anchor from counting calls of a harness whose
#' `harness=` header was written after the anchor was taken.
#' @noRd
doc_same_calls = function(calls, ph, th = NA_character_, head = NULL) {
  keep = if (!is.na(ph)) calls$ph %in% ph else calls$th %in% th
  if (!is.null(head)) keep = keep & calls$head %in% head
  calls[keep, , drop = FALSE]
}

#' The calls of a table in the scope of an anchor: the same agent block (or outside blocks) and,
#' when the table has a `label` column (knitr chunks), the same label. Columns and fields are
#' matched exactly.
#' @noRd
doc_anchor_scope = function(calls, block, label) {
  cls = if (is.na(block)) calls[is.na(calls$block), , drop = FALSE] else
    calls[calls$block %in% block, , drop = FALSE]
  if (!is.na(label) && !is.null(cls[["label"]])) {
    cls = cls[cls[["label"]] %in% label, , drop = FALSE]
  }
  cls
}

#' The anchor of call row `t` (IC-51: calls are re-located by content and ordinal, never by line)
#' @noRd
doc_anchor_of = function(calls, t) {
  label = t[["label"]] %||% NA_character_
  same = doc_same_calls(doc_anchor_scope(calls, t$block, label), t$ph, t$th, t$head)
  j = which(same$line1 == t$line1 & same$col1 == t$col1)
  list(ph = t$ph, th = t$th, j = if (length(j)) j[1L] else 1L, block = t$block, label = label,
       head = t$head)
}

#' Re-locate an anchored call in a (possibly edited) text; NULL when it is gone
#' @noRd
doc_match_anchor = function(calls, anchor) {
  if (is.null(anchor) || !nrow(calls)) return(NULL)
  cls = doc_anchor_scope(calls, anchor[["block"]], anchor[["label"]] %||% NA_character_)
  same = doc_same_calls(cls, anchor[["ph"]], anchor[["th"]], anchor[["head"]])
  if (nrow(same) < anchor[["j"]]) return(NULL)
  same[anchor[["j"]], , drop = FALSE]
}

#' The run of blocks directly after a statement (blank lines allowed between blocks)
#' @noRd
doc_blocks_after = function(lines, stmt_end, blocks) {
  out = integer()
  pos = stmt_end
  repeat {
    k = pos + 1L
    while (k <= length(lines) && !nzchar(trimws(lines[k]))) k = k + 1L
    b = which(blocks$start == k)
    if (!length(b)) break
    out = c(out, b[1L])
    pos = blocks$end[b[1L]]
  }
  blocks[out, , drop = FALSE]
}

#' The `call=` ordinals of a list of block headers (1 when absent or not a number)
#' @noRd
doc_header_ordinals = function(headers) {
  ord = suppressWarnings(as.integer(vapply(headers, function(h) {
    as.character(h[["call"]] %||% NA_character_)
  }, "")))
  ord[is.na(ord)] = 1L
  ord
}

#' Which block of a run (`headers`, in document order) the located call `hit` owns, running with
#' prompt hash `ph` (contract 11.5). The calls sharing the run (`top`: the top-level calls of the
#' statement, chunk or cell; the others' prompts are their literals) own its blocks one to one in
#' document order: by prompt and `call=` ordinal, then by prompt (never a block whose ordinal is
#' another same-prompt call's of the statement), then by ordinal (stale). list(index, stale) or NULL
#' @noRd
doc_owner = function(headers, top, hit, ph) {
  me = which(top$line1 == hit$line1 & top$col1 == hit$col1)
  if (!length(headers) || !length(me)) return(NULL)
  phs = top$ph
  phs[me] = ph %||% NA_character_
  prompts = vapply(headers, function(h) as.character(h[["prompt"]] %||% NA_character_), "")
  ord = doc_header_ordinals(headers)
  owner = rep(NA_integer_, length(headers))
  stale = rep(FALSE, length(headers))
  for (pass in 1:3) {
    for (i in seq_len(nrow(top))) {
      if (i %in% owner) next
      free = is.na(owner)
      same = free & !is.na(prompts) & !is.na(phs[i]) & prompts == phs[i]
      k = top$n_in_stmt[i]
      cand = switch(pass,
                    which(same & ord == k),
                    which(same & !(ord %in% doc_same_ordinals(top, top[i, , drop = FALSE]))),
                    which(free & ord == k))
      if (length(cand)) {
        owner[cand[1L]] = i
        stale[cand[1L]] = pass == 3L
      }
    }
  }
  b = which(owner == me)
  if (length(b)) list(index = b[1L], stale = stale[b[1L]]) else NULL
}

#' Ordinals of the other calls of a hit's statement that share its prompt hash (doc_owner())
#' @noRd
doc_same_ordinals = function(calls, hit) {
  if (is.na(hit$ph)) return(integer())
  keep = calls$stmt1 == hit$stmt1 & calls$ph %in% hit$ph & is.na(calls$block) &
    !calls$nested & calls$n_in_stmt != hit$n_in_stmt
  as.integer(calls$n_in_stmt[keep])
}

#' A format's locate() result (contract 10.2 row 18) for the located call row `hit` (NULL: not
#' found) in statement `stmt`: list(stmt, blocks, hit, owned, insert_after, top_level, in_block,
#' ordinal, indent). A nested or block-nested call owns nothing; `top(out)` adds a top-level
#' call's run, owned block (doc_owned()) and insertion point.
#' @noRd
doc_located = function(hit, stmt, top) {
  out = list(stmt = NULL, blocks = NULL, hit = NULL, owned = NULL, insert_after = NULL,
             top_level = FALSE, in_block = NULL, ordinal = 1L, indent = "")
  if (is.null(hit)) return(out)
  out$hit = hit
  out$stmt = stmt
  if (isTRUE(hit$nested)) return(out)
  if (!is.na(hit$block)) {
    out$in_block = hit$block
    out$ordinal = hit$n_in_block
    return(out)
  }
  out$ordinal = hit$n_in_stmt
  out$top_level = TRUE
  top(out)
}

#' The owned block `b` (id, header list column, start, end) of a locate() result, with its status
#' under the site's prompt and args hashes; stale when only its `call=` ordinal matched
#' @noRd
doc_owned = function(b, body, stale, site) {
  h = b$header[[1L]]
  status = doc_block_status(h, body, site[["prompt_hash"]], site[["args_hash"]], site[["harness"]],
                            site[["coach"]])
  if (stale && identical(status, "fresh")) status = "stale"
  list(id = b$id, header = h, status = status, start = b$start, end = b$end)
}

#' The `r` and `transcript` formats' locate(): the run of blocks after the call's statement, and a
#' new block after the run or after the blocks of earlier calls of a pipeline
#' @noRd
doc_text_locate = function(text, site, calls = doc_calls(text, heads = doc_site_heads(site))) {
  hit = doc_match_anchor(calls, site[["anchor"]])
  doc_located(hit, c(hit$stmt1, hit$stmt2), function(out) {
    run = doc_blocks_after(text, hit$stmt2, attr(calls, "blocks") %||% doc_find_blocks(text))
    top = calls[calls$stmt1 == hit$stmt1 & is.na(calls$block) & !calls$nested, , drop = FALSE]
    own = doc_owner(run$header, top, hit, site[["prompt_hash"]])
    before = which(doc_header_ordinals(run$header) < hit$n_in_stmt)
    out$blocks = run
    out$indent = sub("^([ \t]*).*$", "\\1", text[hit$stmt1])
    out$insert_after = if (length(before)) run$end[max(before)] else hit$stmt2
    if (!is.null(own)) {
      out$insert_after = run$end[nrow(run)]
      b = run[own$index, , drop = FALSE]
      out$owned = doc_owned(b, doc_block_body(text, b), own$stale, site)
    }
    out
  })
}

#' Line range of the k-th top-level expression identical to `expr` (source() frames)
#' @noRd
doc_stmt_by_expr = function(lines, expr, k = 1L) {
  p_src = tryCatch(doc_parse_text(lines), error = function(e) NULL)
  if (is.null(p_src)) return(NULL)
  p_val = doc_parse_text(lines, keep_source = FALSE)
  srs = attr(p_src, "srcref")
  hits = which(vapply(seq_along(p_val), function(j) identical(p_val[[j]], expr), NA))
  if (length(hits) < k) return(NULL)
  sr = srs[[hits[k]]]
  c(sr[1L], sr[3L])
}

# ---- recorded block content (contract 11.5 body; IC-47, IC-48, IC-49) --------------------------

# peter$ members that are never recorded when no tool spec says otherwise (IC-48)
doc_unrecorded_members = c("out", "plot", "help", "search", "describe", "compact")

#' Is a peter$ member recorded? The tool spec's `record` field, else the IC-48 default list
#' @noRd
doc_member_recorded = function(name) {
  spec = tryCatch(registry_get("tool", name), error = function(e) NULL)
  if (!is.null(spec)) return(!isFALSE(spec[["record"]]))
  !name %in% doc_unrecorded_members
}

#' Is `e` a gptr_return() call, bare or `gptr::`-qualified?
#' @noRd
doc_is_return = function(e) {
  is.call(e) && (identical(e[[1L]], quote(gptr_return)) ||
                   identical(e[[1L]], quote(gptr::gptr_return)))
}

#' Does a gptr_return() call designate an expression (one argument, unnamed or `x`, not a bare
#' name)? Recorded code keeps it as an assignment to the block's hidden name (doc_rewrite_return()).
#' @noRd
doc_return_value = function(e) {
  doc_is_return(e) && length(e) == 2L && (is.null(names(e)) || names(e)[2L] %in% c("", "x")) &&
    !is.symbol(e[[2L]])
}

#' Should a top-level expression of recorded code be dropped: gptr_return() of a name (another
#' argument is kept, doc_return_value()) or a call of a `record = FALSE` peter$ member (IC-48),
#' bare or `gptr::`-qualified
#' @noRd
doc_drop_expr = function(e) {
  if (!is.call(e)) return(FALSE)
  head = e[[1L]]
  if (doc_is_return(e)) return(!doc_return_value(e))
  if (is.call(head) && length(head) == 3L &&
      (identical(head[[1L]], as.name("$")) || identical(head[[1L]], as.name("[["))) &&
      (identical(head[[2L]], quote(peter)) || identical(head[[2L]], quote(gptr::peter)))) {
    return(!doc_member_recorded(as.character(head[[3L]])))
  }
  FALSE
}

#' The parse-data column of each byte of one line of a text parsed by doc_parse_text() (IC-62).
#' R's parser starts a line at column 0, advances one column per character when it reads the text
#' as UTF-8 (doc_parse_text() in a UTF-8 locale) and one per byte otherwise, and moves a tab to the
#' next multiple of 8. srcref byte fields are not used: in a UTF-8 locale R (4.5.0) reports them
#' shifted after a multi-byte character.
#' @noRd
doc_byte_cols = function(line, utf8 = isTRUE(l10n_info()[["UTF-8"]])) {
  b = as.integer(charToRaw(line))
  step = if (utf8) as.integer(b < 128L | b > 191L) else rep(1L, length(b))
  if (!any(b == 9L)) return(cumsum(step))
  col = integer(length(b))
  k = 0L
  for (i in seq_along(b)) {
    k = k + step[i]
    if (b[i] == 9L) k = bitwAnd(k + 7L, bitwNot(7L))
    col[i] = k
  }
  col
}

#' Join what is left of a line around a cut expression: the `;` that separated the expression
#' from the next one goes with it, else the one before it (it was the last on its line). Only the
#' edges of the cut are touched, never a string literal elsewhere on the line.
#' @noRd
doc_join_cut = function(left, right) {
  after = sub("^[ \t]*;[ \t]*", "", right)
  if (identical(after, right)) {
    left = sub("[ \t]*;[ \t]*$", "", left)
    if (!nzchar(trimws(left))) after = sub("^[ \t]+", "", right)
  }
  sub("[ \t]+$", "", paste0(left, after))
}

#' Remove dropped top-level expressions (srcrefs `drop`) from the lines. What is cut: the exact
#' text of each dropped expression, and every whole line that a dropped expression touches and no
#' kept expression (srcrefs `keep`) does, its comments included. Overlapping cuts are merged, so
#' expressions that share lines with each other go together. A cut that covers whole lines removes
#' them; any other cut joins the text before it to the text after it (doc_join_cut()) and removes
#' the lines in between, and the joined line too when nothing is left on it. Positions are srcref
#' lines and columns mapped to bytes by doc_byte_cols(). NULL when a position does not map.
#' @noRd
doc_drop_ranges = function(lines, drop, keep) {
  span = function(sr) seq(sr[1L], sr[3L])
  keep_lines = unique(unlist(lapply(keep, span), use.names = FALSE))
  drop_lines = setdiff(unique(unlist(lapply(drop, span), use.names = FALSE)), keep_lines)
  nb = nchar(lines, type = "bytes")
  cuts = lapply(drop, function(sr) {
    c(sr[1L], match(sr[5L], doc_byte_cols(lines[sr[1L]])), sr[3L],
      findInterval(sr[6L], doc_byte_cols(lines[sr[3L]])))
  })
  for (cut in cuts) {
    if (is.na(cut[2L]) || cut[4L] < 1L || (cut[1L] == cut[3L] && cut[4L] < cut[2L])) return(NULL)
  }
  cuts = c(cuts, lapply(drop_lines, function(l) c(l, 1L, l, nb[l])))
  starts = vapply(cuts, function(cut) cut[1L], 0L)
  cuts = cuts[order(starts, vapply(cuts, function(cut) cut[2L], 0L), method = "radix")]
  merged = list(cuts[[1L]])
  for (cut in cuts[-1L]) {
    cur = merged[[length(merged)]]
    if (cut[1L] > cur[3L] || (cut[1L] == cur[3L] && cut[2L] > cur[4L])) {
      merged[[length(merged) + 1L]] = cut
    } else if (cut[3L] > cur[3L] || (cut[3L] == cur[3L] && cut[4L] > cur[4L])) {
      merged[[length(merged)]][3:4] = cut[3:4]
    }
  }
  remove = logical(length(lines))
  for (cut in rev(merged)) {
    l1 = cut[1L]
    l2 = cut[3L]
    if (cut[2L] == 1L && cut[4L] >= nb[l2]) {
      remove[l1:l2] = TRUE
      next
    }
    first = charToRaw(lines[l1])
    last = charToRaw(lines[l2])
    left = as_utf8(rawToChar(first[seq_len(cut[2L] - 1L)]))
    right = as_utf8(rawToChar(last[seq_along(last) > cut[4L]]))
    lines[l1] = doc_join_cut(left, right)
    if (l2 > l1) remove[(l1 + 1L):l2] = TRUE
    if (!nzchar(trimws(lines[l1]))) remove[l1] = TRUE
  }
  lines[!remove]
}

#' Do the lines parse to exactly the expressions `ref` (source references ignored)?
#' @noRd
doc_same_exprs = function(lines, ref) {
  ex = tryCatch(doc_parse_text(lines, keep_source = FALSE), error = function(e) NULL)
  if (is.null(ex) || length(ex) != length(ref)) return(FALSE)
  identical(lapply(ex, doc_call_norm), lapply(ref, doc_call_norm))
}

#' Best-effort S-9 rewrite of the left arrow to `=` (IC-48): LEFT_ASSIGN tokens whose assignment
#' is a top-level expression or a direct child of a `{` list (itself top level or such a child),
#' never inside call arguments; `->`, the superassignment and pipes are left alone. Token columns
#' are mapped to bytes (doc_byte_cols()); a line whose mapped bytes are not the arrow is kept.
#' @noRd
doc_rewrite_assign = function(lines) {
  exprs = tryCatch(doc_parse_text(lines), error = function(e) NULL)
  if (is.null(exprs) || !length(exprs)) return(lines)
  pd = utils::getParseData(exprs)
  if (is.null(pd) || !nrow(pd)) return(lines)
  la = which(pd$token == "LEFT_ASSIGN" & pd$text == paste0("<", "-"))
  if (!length(la)) return(lines)
  parent = integer(max(pd$id))
  parent[pd$id] = pd$parent
  brace = logical(max(pd$id))
  ob = pd$parent[pd$token == "'{'"]
  brace[ob[ob > 0L]] = TRUE
  allowed = function(p) {
    while (p > 0L) {
      if (!brace[p]) return(FALSE)
      p = parent[p]
    }
    TRUE
  }
  la = la[vapply(la, function(i) allowed(parent[pd$parent[i]]), NA)]
  for (l in unique(pd$line1[la])) {
    b = charToRaw(lines[l])
    at = match(pd$col1[la[pd$line1[la] == l]], doc_byte_cols(lines[l]))
    if (anyNA(at) || any(at >= length(b)) ||
        !all(b[at] == as.raw(60L) & b[at + 1L] == as.raw(45L))) {
      next
    }
    for (h in sort(at, decreasing = TRUE)) {
      b = c(b[seq_len(h - 1L)], as.raw(61L), b[seq_along(b) > h + 1L])
    }
    lines[l] = as_utf8(rawToChar(b))
  }
  lines
}

#' Rewrite each top-level gptr_return(<expression>) (doc_return_value()), called or piped and on
#' any number of lines, as an assignment of its argument to the block's hidden name, so replay
#' recomputes what value= names: `gptr_return(coef(fit))` and `coef(fit) |> gptr_return()` become
#' `.gptr_value_<block id> = (coef(fit))`. The call's text around its argument (comments
#' included) goes. The name stays backquoted until doc_prepare() fills in the block id, so the text
#' parses meanwhile. Lines whose rewrite does not parse to the rewritten expressions are kept as
#' written. Attribute `returned`: a call was rewritten and no gptr_return() left in the code can
#' run after the last one (in a later expression, or in a function, which may be called later), so
#' the hidden name holds the code's latest designated value.
#' @noRd
doc_rewrite_return = function(lines) {
  none = structure(lines, returned = FALSE)
  if (!any(grepl("gptr_return", lines, fixed = TRUE))) return(none)
  exprs = tryCatch(doc_parse_text(lines), error = function(e) NULL)
  hit = which(vapply(seq_along(exprs), function(i) doc_return_value(exprs[[i]]), NA))
  pd = if (length(hit)) utils::getParseData(exprs)
  if (is.null(pd)) return(none)
  pd = pd[order(pd$line1, pd$col1, method = "radix"), , drop = FALSE]
  byte = function(l, col, last) {
    cols = doc_byte_cols(lines[l])
    if (last) findInterval(col, cols) else match(col, cols)
  }
  cut = function(l, from, to = Inf) {
    b = charToRaw(lines[l])
    as_utf8(rawToChar(b[seq_along(b) >= from & seq_along(b) <= to]))
  }
  want = as.list(exprs)
  for (i in rev(hit)) {
    sr = attr(exprs, "srcref")[[i]]
    top = pd$id[pd$parent == 0L & pd$line1 == sr[1L] & pd$col1 == sr[5L] & pd$token == "expr"]
    if (length(top) != 1L) return(none)
    kids = pd[pd$parent == top, , drop = FALSE]
    # the argument: the left side of a pipe, else the call's last expression
    arg = kids[kids$token == "expr", , drop = FALSE]
    arg = arg[if (any(kids$token == "PIPE")) 1L else nrow(arg), ]
    at = c(byte(sr[1L], sr[5L], FALSE), byte(sr[3L], sr[6L], TRUE),
           byte(arg$line1, arg$col1, FALSE), byte(arg$line2, arg$col2, TRUE))
    if (anyNA(at)) return(none)
    n = arg$line2 - arg$line1 + 1L
    body = lines[arg$line1:arg$line2]
    body[n] = cut(arg$line2, 1L, at[4L])
    body[1L] = cut(arg$line1, at[3L], if (n == 1L) at[4L] else Inf)
    body[1L] = paste0(cut(sr[1L], 1L, at[1L] - 1L), "`", doc_value_name, "` = (", body[1L])
    body[n] = paste0(body[n], ")", cut(sr[3L], at[2L] + 1L))
    lines = c(lines[seq_len(sr[1L] - 1L)], body, lines[seq_along(lines) > sr[3L]])
    want[[i]] = call("=", as.name(doc_value_name), call("(", exprs[[i]][[2L]]))
  }
  if (!doc_same_exprs(lines, want)) return(none)
  left = vapply(want, function(e) "gptr_return" %in% all.names(e), NA)
  fn = vapply(want, function(e) "function" %in% all.names(e), NA)
  structure(lines, returned = !any(left & (seq_along(want) > max(hit) | fn)))
}

#' Recorded code of one r call: drop gptr_return() of a name and record = FALSE members, rewrite
#' the left arrow and gptr_return(<expression>), trim blank edges (IC-48). The text is parsed as
#' doc_parse_text() parses it (IC-62; parse data kept under sys.source()); a cut whose result does
#' not parse to the kept expressions leaves the code as written. Attributes `kept`: one logical
#' per top-level expression (NULL when the code does not parse; such code is kept as written);
#' `returned`: the hidden name holds the code's designated value (doc_rewrite_return()). Lines
#' end where the evaluator's do (doc_split_lines()), without carriage returns.
#' @noRd
doc_code_clean = function(code) {
  lines = doc_split_lines(paste(code, collapse = "\n"))
  if (!length(lines)) return(character())
  exprs = tryCatch(doc_parse_text(lines), error = function(e) NULL)
  kept = NULL
  returned = FALSE
  if (!is.null(exprs) && length(exprs)) {
    drop = vapply(seq_along(exprs), function(i) doc_drop_expr(exprs[[i]]), NA)
    if (any(drop)) {
      srcs = attr(exprs, "srcref")
      cut = doc_drop_ranges(lines, srcs[drop], srcs[!drop])
      if (!is.null(cut) && doc_same_exprs(cut, exprs[!drop])) lines = cut else drop[] = FALSE
    }
    lines = doc_rewrite_return(doc_rewrite_assign(lines))
    returned = attr(lines, "returned")
    kept = !drop
  }
  lines = as.character(lines)
  while (length(lines) && !nzchar(trimws(lines[1L]))) lines = lines[-1L]
  while (length(lines) && !nzchar(trimws(lines[length(lines)]))) lines = lines[-length(lines)]
  structure(lines, kept = kept, returned = returned)
}

#' The flag line of a block whose code holds a secret that cannot be replayed (contract 11.5)
#' @noRd
doc_secret_flag = "# gptr: block needs secrets that are not recorded"

#' Markers that redaction rules write (the built-in rules' and the registered rules' fixed
#' markers, P03's redact_known_markers() without registered secrets). Such a marker stands for a
#' value a rule matched, never for an environment variable.
#' @noRd
doc_rule_markers = function() {
  rules = tryCatch(rules_current(), error = function(e) list())
  redact_known_markers(list(rules = rules))
}

#' String literals that are exactly a secret marker of an environment variable become
#' Sys.getenv("NAME") (entries are redacted at ingress, so recorded code holds markers; G6 5.6).
#' A marker that a redaction rule writes (doc_rule_markers(), for example `[secret:jwt]`), a
#' marker inside a longer literal and one in a comment stay, and code_for_history() flags them.
#' Text that does not parse is returned as it is.
#' @noRd
doc_secret_literals = function(lines) {
  if (!any(grepl("[secret:", lines, fixed = TRUE))) return(lines)
  exprs = tryCatch(doc_parse_text(lines), error = function(e) NULL)
  pd = if (is.null(exprs)) NULL else utils::getParseData(exprs)
  if (is.null(pd) || !nrow(pd)) return(lines)
  re = "^([\"'])\\[secret:([A-Za-z_][A-Za-z0-9_]*)\\]\\1$"
  hit = which(pd$token == "STR_CONST" & pd$line1 == pd$line2 & grepl(re, pd$text, perl = TRUE))
  marker = substr(pd$text[hit], 2L, nchar(pd$text[hit]) - 1L)
  hit = hit[!marker %in% doc_rule_markers()]
  for (l in unique(pd$line1[hit])) {
    h = hit[pd$line1[hit] == l]
    h = h[order(pd$col1[h], decreasing = TRUE)]
    cols = doc_byte_cols(lines[l])
    b = charToRaw(lines[l])
    for (i in h) {
      from = match(pd$col1[i], cols)
      to = findInterval(pd$col2[i], cols)
      if (is.na(from) || to < from || !identical(b[from:to], charToRaw(pd$text[i]))) next
      name = sub(re, "\\2", pd$text[i], perl = TRUE)
      b = c(b[seq_len(from - 1L)], charToRaw(paste0("Sys.getenv(\"", name, "\")")),
            b[seq_along(b) > to])
    }
    lines[l] = as_utf8(rawToChar(b))
  }
  lines
}

#' Recorded code made safe for a document (G6 5.6): marker literals become Sys.getenv("NAME")
#' (doc_secret_literals()), then P03's code_for_history() rewrites literal values and flags what
#' stays a marker. Returns list(lines, secrets) where `secrets` tells that the flag is needed.
#' @noRd
doc_history_code = function(lines) {
  if (!length(lines)) return(list(lines = character(), secrets = FALSE))
  code = paste(doc_secret_literals(lines), collapse = "\n")
  out = strsplit(as.character(code_for_history(code)), "\n", fixed = TRUE)[[1L]]
  secrets = length(out) > 0L && identical(out[1L], doc_secret_flag)
  if (secrets) out = out[-1L]
  list(lines = out, secrets = secrets)
}

#' Printed output as `#> ` lines of at most 76 characters, then `#> ... (N more lines)` counting
#' every line not shown. `outputs` is a character vector or a list of output per top-level
#' expression, each its lines or r_doc_outputs()'s list(lines, n); no line follows a cut one.
#' Lines end where R reads a line end (doc_split_lines()), whichever evaluator printed them, and
#' control, bidi and zero-width characters are written `<U+XXXX>` (ui_escape()), as doc_one_line()
#' writes them; a byte that is not valid UTF-8 is written `<xx>` (console_utf8()).
#' @noRd
doc_output_lines = function(outputs, max_lines = NULL, width = 76L) {
  out = character()
  total = 0L
  for (o in if (is.list(outputs)) outputs else list(outputs)) {
    held = is.list(o) && !is.null(o$n)
    n = if (held) as.integer(o$n) else 0L
    o = as.character(unlist(if (held) o$lines else o, use.names = FALSE))
    o = unlist(lapply(console_utf8(o), doc_split_lines), use.names = FALSE)
    if (length(out) == total) out = c(out, o)
    total = total + max(n, length(o))
  }
  if (!total) return(character())
  out = utils::head(out, max_lines %||% doc_max_output_lines())
  extra = total - length(out)
  out = if (length(out)) paste0("#> ", substr(ui_escape(out), 1L, width)) else character()
  if (extra > 0L) out = c(out, paste0("#> ... (", extra, " more lines)"))
  out
}

#' Lines that continue a multi-line string literal (indenting them would change the string)
#' @noRd
doc_string_tails = function(lines) {
  out = logical(length(lines))
  exprs = tryCatch(doc_parse_text(lines), error = function(e) NULL)
  pd = if (is.null(exprs)) NULL else utils::getParseData(exprs)
  if (is.null(pd) || !nrow(pd)) return(out)
  for (i in which(pd$token == "STR_CONST" & pd$line2 > pd$line1)) {
    out[(pd$line1[i] + 1L):pd$line2[i]] = TRUE
  }
  out
}

#' Wrap body lines for an overlay fork or a team child (IC-46, IC-47); the block id is filled in
#' when the block is written (doc_block_token). Lines inside a multi-line string keep their text.
#' The home is `gptr::gptr_resume()`, so a script that calls gptr only through `gptr::` replays.
#' @noRd
doc_wrap_local = function(body, child = NULL) {
  if (!length(body)) return(character())
  target = if (is.null(child)) {
    paste0("gptr::gptr_resume(block = \"", doc_block_token, "\")")
  } else {
    paste0("gptr::gptr_resume(block = \"", doc_block_token, "\", child = ",
           doc_str_literal(child), ")")
  }
  pad = nzchar(body) & !doc_string_tails(body)
  body[pad] = paste0("  ", body[pad])
  c("local({", body, paste0("}, envir = ", target, "$envir)"))
}

#' Entries on the active branch of a session, root first (the leaf's parent chain; P06's id index
#' when it agrees with the entries)
#' @noRd
doc_path_entries = function(session) {
  d = session_data(session)
  ents = d$entries
  if (!length(ents)) return(list())
  ids = vapply(ents, function(e) as.character(e$id %||% NA_character_), "")
  parents = vapply(ents, function(e) as.character(e$parent_id %||% NA_character_), "")
  index = if (is.environment(d$index)) d$index else emptyenv()
  at = function(id) {
    k = get0(id, envir = index, inherits = FALSE)
    if (is.numeric(k) && length(k) == 1L && k >= 1L && k <= length(ids) &&
        identical(ids[k], id)) {
      return(as.integer(k))
    }
    match(id, ids)
  }
  cur = d$leaf %||% ids[length(ids)]
  idx = integer()
  seen = logical(length(ents))
  while (length(cur) == 1L && !is.na(cur) && nzchar(cur)) {
    k = at(cur)
    if (is.na(k) || seen[k]) break
    seen[k] = TRUE
    idx = c(idx, k)
    cur = parents[k]
  }
  ents[rev(idx)]
}

#' The prompt turn of a user-message entry: P06's `gptr$turn` stamp, else counted
#' @noRd
doc_entry_turn = function(e, previous) {
  t = suppressWarnings(as.integer(e$gptr$turn %||% NA_integer_))
  if (!is.na(t)) return(t)
  src = e$message$source %||% "prompt"
  if (src %in% c("steer", "follow_up", "extension", "agent")) previous else previous + 1L
}

#' Entries of prompt turn `turn` on the active branch (from its first user message to the entry
#' before the next turn's first user message)
#' @noRd
doc_turn_entries = function(session, turn) {
  ents = doc_path_entries(session)
  start = NA_integer_
  end = length(ents)
  prev = 0L
  for (i in seq_along(ents)) {
    e = ents[[i]]
    if (!identical(e$type, "message") || !identical(e$message$role, "user")) next
    t = doc_entry_turn(e, prev)
    if (is.na(start) && identical(t, as.integer(turn))) start = i
    if (!is.na(start) && t > turn) {
      end = i - 1L
      break
    }
    prev = t
  }
  if (is.na(start)) return(list())
  ents[start:end]
}

#' Child sessions created during a turn (after the turn's first message), in creation order
#' (block-nested replay, IC-47)
#' @noRd
doc_turn_children = function(session, ents) {
  kids = session_data(session)$children
  if (!length(kids) || !length(ents)) return(list())
  first = ents[[1L]]$message$timestamp
  t0 = if (is.numeric(first)) first / 1000 - 0.001 else -Inf
  created = vapply(kids, function(k) as.numeric(session_data(k)$created %||% 0), 0)
  keep = which(created >= t0)
  kids[keep[order(created[keep], method = "radix")]]
}

#' S2 parts of the children a turn created (IC-47): the k-th direct peter() or harness call
#' (`heads`, those of the document) of the block body (not inside a loop, function or braces)
#' owns part "n<k>" and the first unused child whose first prompt has that call's prompt hash; a
#' computed or interpolated prompt takes the next unused child that no literal call claims.
#' Children of deeper calls get no part (those calls run live on re-source). `sent` (the child's
#' prompt hash) lets replay check the call it answers.
#' @noRd
doc_nested_parts = function(body, kids, heads = NULL) {
  out = list()
  if (!length(kids) || !length(body)) return(out)
  calls = doc_calls(as.character(body), heads = heads)
  direct = calls[!calls$nested, , drop = FALSE]
  if (!nrow(direct)) return(out)
  sent = vapply(kids, function(k) {
    for (e in doc_path_entries(k)) {
      if (identical(e$type, "message") && identical(e$message$role, "user")) {
        return(prompt_hash(msg_text(e$message)))
      }
    }
    NA_character_
  }, "", USE.NAMES = FALSE)
  literal = direct$ph[!is.na(direct$ph)]
  used = logical(length(kids))
  for (k in seq_len(nrow(direct))) {
    ph = direct$ph[k]
    hit = if (is.na(ph)) integer() else which(!used & sent %in% ph)
    if (!length(hit)) hit = which(!used & !is.na(sent) & !(sent %in% literal))
    if (!length(hit)) next
    i = hit[1L]
    used[i] = TRUE
    cd = session_data(kids[[i]])
    out[[paste0("n", k)]] = list(text = cd$last_text %||% NA_character_, session = cd$id,
                                 model = cd$model, turn = cd$turns %||% 1L, sent = sent[i])
  }
  out
}

#' Body lines, recorded code, value, plan facts, last assistant message, tokens and cost of one
#' turn (tokens and cost are known only when every assistant message of the turn reports them,
#' IC-74: missing usage stays unknown), the texts of the console's context blocks its prompt was
#' sent with (`sent`), the objects its r calls created (`created`, what a rewind removes) and the
#' files its write and edit calls made (`files`)
#' @noRd
doc_turn_body = function(ents, with_out = TRUE, plan_mode = FALSE) {
  results = list()
  for (e in ents) {
    m = if (identical(e$type, "message")) e$message else NULL
    if (!is.null(m) && identical(m$role, "tool_result")) results[[m$tool_call_id]] = m
  }
  out = list(body = character(), code = character(), secrets = FALSE, value = NULL,
             plan_path = NULL, plan_from = NULL, last = NULL, tokens = c(0, 0),
             tokens_known = TRUE, cost = 0, cost_known = TRUE, sent = character(),
             created = character(), files = character())
  for (i in seq_along(ents)) {
    e = ents[[i]]
    m = e$message
    if (identical(e$type, "custom_message") && identical(m$kind, "steer_relay")) {
      out$body = c(out$body, doc_steer_line("Steer", m$origin_text %||% ""))
    } else if (identical(e$type, "message") && identical(m$role, "user")) {
      for (blk in m$content) {
        if (!identical(blk$type, "context")) next
        if (identical(blk$kind, "plan")) out$plan_from = blk$attrs$from %||% out$plan_from
        if (i == 1L && isTRUE(blk$kind %in% doc_sent_kinds)) out$sent = c(out$sent, blk$text)
      }
      if (i == 1L) next
      src = m$source %||% "prompt"
      if (identical(src, "follow_up")) {
        out$body = c(out$body, doc_steer_line("Follow-up", msg_text(m)))
      } else if (identical(src, "steer")) {
        out$body = c(out$body, doc_steer_line("Steer", msg_text(m)))
      }
    } else if (identical(e$type, "message") && identical(m$role, "assistant")) {
      out = doc_turn_assistant(out, m, results, with_out, plan_mode)
    } else if (identical(e$type, "custom")) {
      ct = e$custom_type %||% ""
      if (identical(ct, "gptr.value") && !is.null(e$data$name) &&
          !identical(e$data$mode, "box")) {
        out$value = e$data$name
      }
      if (identical(ct, "gptr.plan")) out$plan_path = e$data$path %||% out$plan_path
      if (identical(ct, "gptr.checkpoint")) {
        rows = e$data$fragments$objects$objects
        made = vapply(rows, function(r) {
          if (identical(r$status, "created") && rlang::is_string(r$name)) r$name else ""
        }, "")
        # a name holding a comma would read back as two (doc_created()): it is left out
        out$created = union(out$created, made[nzchar(made) & !grepl(",", made, fixed = TRUE)])
      }
      if (identical(ct, "gptr.mcp_r")) {
        det = e$data
        if (!identical(det$status %||% "ok", "ok")) det = doc_ran_part(det)
        if (!is.null(det)) out = doc_turn_r(out, det, list(), with_out, plan_mode)
      }
    }
  }
  out
}

#' Add the usage of one assistant message to a turn body: an unknown (NA) or missing count makes
#' the turn's total unknown (IC-74)
#' @noRd
doc_turn_usage = function(out, u) {
  known = is.list(u) && !is.null(u[["input"]]) && !is.null(u[["output"]])
  tin = NA_real_
  tout = NA_real_
  if (known) {
    tin = unlist(u[c("input", "cache_read", "cache_write_5m", "cache_write_1h")], use.names = FALSE)
    tout = u[["output"]]
  }
  if (!known || !is.numeric(tin) || !is.numeric(tout) || anyNA(c(tin, tout))) {
    out$tokens_known = FALSE
  } else {
    out$tokens = out$tokens + c(sum(tin), sum(tout))
  }
  cost = if (is.list(u) && is.list(u[["cost"]])) u[["cost"]][["total"]] else NULL
  if (!is.numeric(cost) || length(cost) != 1L || is.na(cost)) {
    out$cost_known = FALSE
  } else {
    out$cost = out$cost + cost
  }
  out
}

#' Add one assistant message (its recorded r calls; of a call that stopped part-way the
#' expressions that ran, doc_ran_part()) to a turn body. When every expression of a call was
#' dropped, all its printed output belongs to dropped expressions and is dropped too, even from
#' P10's flat output vector (IC-48)
#' @noRd
doc_turn_assistant = function(out, m, results, with_out, plan_mode) {
  out$last = m
  out = doc_turn_usage(out, m$usage)
  for (b in m$content) {
    if (!identical(b$type, "tool_call")) next
    res = results[[b$id]]
    if (is.null(res)) next
    det = res$details %||% list()
    if (b$name %in% c("write", "edit") && !isTRUE(res$is_error)) {
      out$files = union(out$files, b$arguments$path %||% det$path)
    }
    if (!identical(b$name, "r")) next
    if (isTRUE(res$is_error)) det = doc_ran_part(det)
    if (!is.null(det)) out = doc_turn_r(out, det, b$arguments, with_out, plan_mode)
  }
  out
}

#' The details of an r call that stopped part-way (an error, interrupt or timeout) as those of a
#' call that ran its first `n_done` top-level expressions, whose bindings stay: the code without
#' the expressions after them (doc_drop_ranges()); NULL when none ran
#' @noRd
doc_ran_part = function(det) {
  n = as.integer(det$n_done %||% 0L)
  lines = doc_split_lines(paste(det$code %||% "", collapse = "\n"))
  exprs = tryCatch(doc_parse_text(lines), error = function(e) NULL)
  if (length(n) != 1L || is.na(n) || n < 1L || n > length(exprs)) return(NULL)
  srcs = attr(exprs, "srcref")
  ran = seq_along(exprs) <= n
  if (!all(ran)) lines = doc_drop_ranges(lines, srcs[!ran], srcs[ran])
  if (is.null(lines)) return(NULL)
  det$code = paste(lines, collapse = "\n")
  det$status = "ok"
  det
}

#' Serialize successful canonical or locally served R with the same code, secret and output
#' rules; a comment line shaped like a steer or a block marker gets one more `#`
#' (doc_comment_escape()), and a bridge digest is escaped as output is (ui_escape()). A local MCP
#' trace does not create or alter the provider's assistant/tool messages.
#' @noRd
doc_turn_r = function(out, det, args, with_out, plan_mode) {
  if (!identical(det$status %||% "ok", "ok")) return(out)
  # value= is one name (11.5): an expression's label is not; its recorded assignment names one
  named = rlang::is_string(det$value) && identical(make.names(det$value), det$value)
  if (!is.null(det$value)) out$value = if (named) det$value
  if (plan_mode || isFALSE(det$record %||% args$record)) return(out)
  chunk = doc_code_clean(det$code %||% args$code %||% "")
  if (!is.null(det$value) && !named && isTRUE(attr(chunk, "returned"))) {
    out$value = doc_value_name
  }
  kept = attr(chunk, "kept")
  chunk = as.character(chunk)
  safe = doc_history_code(chunk)
  hist = doc_comment_escape(safe$lines, c(doc_re_steer, doc_re_open, doc_re_close))
  if (safe$secrets) out$secrets = TRUE
  outs = det$outputs
  if (!length(chunk)) {
    outs = NULL
  } else if (is.list(outs) && length(kept) && length(outs) == length(kept)) {
    outs = outs[kept]
  }
  lines = hist
  if (with_out) lines = c(lines, doc_output_lines(outs))
  if (length(det$bridge)) {
    dig = ui_escape(det$bridge)
    lines = c(lines, ifelse(startsWith(dig, "#>"), dig, paste0("#> ", dig)))
  }
  if (length(det$artifacts)) {
    art = as_utf8(as.character(det$artifacts))
    tag = ifelse(basename(art) == "app.R", "#> [app] ", "#> [plot] ")
    lines = c(lines, paste0(tag, art))
  }
  # a note that repeats the marker keeps one (D-320)
  note = det$note %||% args$note
  note = if (length(note)) sub("^#*\\s*decision:\\s*", "", doc_one_line(note), ignore.case = TRUE)
  if (length(note) && nzchar(note)) lines = c(lines, paste0("## Decision: ", note))
  out$body = c(out$body, lines)
  out$code = c(out$code, hist)
  out
}

#' Recorded code of every turn of a (child) session, without outputs or comment lines (team
#' blocks); attribute `secrets` when a marker stays in it, `value` the name the latest turn that
#' designated one gave (as a block's `value=`), else none, and `usage` its turns' tokens and cost
#' (doc_usage_add())
#' @noRd
doc_session_code = function(session) {
  d = session_data(session)
  code = character()
  secrets = FALSE
  value = NULL
  usage = doc_usage_none
  for (k in seq_len(d$turns %||% 0L)) {
    tb = doc_turn_body(doc_turn_entries(session, k), with_out = FALSE,
                       plan_mode = identical(d$mode, "plan"))
    code = c(code, tb$code)
    secrets = secrets || tb$secrets
    value = tb$value %||% value
    usage = doc_usage_add(usage, tb)
  }
  structure(code, secrets = secrets, value = value, usage = usage)
}

# no usage yet (doc_usage_add())
doc_usage_none = list(tokens = c(0, 0), tokens_known = TRUE, cost = 0, cost_known = TRUE)

#' The tokens and cost of two usages (doc_turn_body()'s fields: `tokens`, `tokens_known`, `cost`,
#' `cost_known`); a total is known only when both are
#' @noRd
doc_usage_add = function(a, b) {
  list(tokens = a$tokens + b$tokens, tokens_known = a$tokens_known && b$tokens_known,
       cost = a$cost + b$cost, cost_known = a$cost_known && b$cost_known)
}

#' A block header with the `tokens=` and `cost=` of a usage (doc_usage_add()): tokens when known
#' and not zero, cost when known
#' @noRd
doc_usage_header = function(header, usage) {
  if (usage$tokens_known && any(usage$tokens > 0)) {
    header$tokens = sprintf("%.0f/%.0f", usage$tokens[1L], usage$tokens[2L])
  }
  if (usage$cost_known) header$cost = format(round(usage$cost, 4L), scientific = FALSE)
  header
}

#' Header facts common to every block; a harness call's block names the harness it ran
#' (`harness=<name>:<coaching hash>`, 08 section 3.6)
#' @noRd
doc_header_common = function(site, call_ordinal, model) {
  list(model = model, date = with_calendar_preserved(format(Sys.Date(), "%Y-%m-%d")),
       prompt = site$prompt_hash %||% prompt_hash(site$template %||% ""),
       call = if (isTRUE(call_ordinal > 1L)) as.integer(call_ordinal) else NULL,
       args = site$args_hash, harness = if (!isTRUE(site$coach)) site$harness)
}

#' Does `path`, a session log or plan, outlast this R process? Without .gptr/ they are in
#' tempdir()/gptr, which R deletes at exit, so a document must not name them
#' @noRd
doc_kept = function(path) {
  !is.null(path) && !path_inside(doc_abs(path), file.path(tempdir(), "gptr"))
}

#' The lines of the block of a session turn (contract 7.15): chr with attributes `header` (named
#' list of 11.5 keys), `session`, `answer` (final text) and `children` (S2 parts to cache). The
#' header's `model` is the provider and model of the turn's last answer as recorded, so a local
#' model keeps its tag (IC-74). In an .R document the body opens with the `#< ` lines of the
#' console's context blocks the prompt was sent with; in every format recorded code that would read
#' as part of that run gets one more `#` (doc_block_sent()). `created=` names the objects the turn
#' created (IC-49), `files=` the files a replay does not make again (D-457).
#' @noRd
doc_block_lines = function(session, turn, site, call_ordinal) {
  d = session_data(session)
  if (d$kind %in% c("team", "fanout")) return(doc_team_block_lines(session, site, call_ordinal))
  ents = doc_turn_entries(session, turn)
  fmt = site$format %||% "r"
  doc_set = doc_setting("doc", list())
  with_out = !fmt %in% c("rmd", "qmd") && !isFALSE(if (is.list(doc_set)) doc_set$outputs)
  plan_mode = identical(d$mode, "plan")
  tb = doc_turn_body(ents, with_out = with_out, plan_mode = plan_mode)
  body = tb$body
  if (plan_mode) {
    plan = if (is.null(tb$plan_path) || doc_kept(tb$plan_path)) tb$plan_path else
      "none kept (gptr_init() keeps plans in .gptr/)"
    body = paste0("## Plan: ", plan %||% "none")
  }
  if (tb$secrets) body = c(doc_secret_flag, body)
  fork = NULL
  if (!is.null(d$fork_of)) {
    fork = paste0(d$fork_of$id, ":", d$fork_of$turn %||% 0L)
    if (startsWith(d$home_label %||% "", "overlay of")) body = doc_wrap_local(body)
  }
  lead = seq_len(doc_sent_n(body))
  body[lead] = paste0("#", body[lead])
  if (fmt %in% c("r", "transcript")) body = c(doc_sent_lines(tb$sent), body)
  body = redact(body, "persist")
  last = tb$last
  model = if (!is.null(last)) paste0(last$provider, "/", last$model) else d$model
  header = doc_usage_header(doc_header_common(site, call_ordinal, model), tb)
  header$session = d$id
  header$turn = as.integer(turn)
  header$value = tb$value
  header$created = if (length(tb$created)) paste(tb$created, collapse = ",")
  header$files = if (length(tb$files)) doc_one_line(paste(tb$files, collapse = ", "))
  header$fork = fork
  header$plan = tb$plan_from
  children = doc_nested_parts(body, doc_turn_children(session, ents), site$heads)
  answer = if (!is.null(last)) msg_text(last) else NA_character_
  structure(as.character(body), header = header, session = session, answer = answer,
            children = children)
}

#' The lines of a team or fan-out block (IC-47): one `## Agent` line per child in name order;
#' children with exports or a designated value get their code in a child overlay, plus one
#' assignment per export; `children=` holds `<name>:<session id>[:<value name>]` per child, and
#' `tokens=` and `cost=` the children's sums
#' @noRd
doc_team_block_lines = function(team, site, call_ordinal) {
  d = session_data(team)
  kids = d$children
  nms = sort(names(kids), method = "radix")
  body = character()
  children = list()
  ids = character()
  secrets = FALSE
  usage = doc_usage_none
  for (nm in nms) {
    cd = session_data(kids[[nm]])
    txt = cd$last_text
    txt = if (length(txt) && !is.na(txt[1L])) {
      as_utf8(paste(txt, collapse = "\n"))
    } else {
      NA_character_
    }
    first = if (is.na(txt) || !nzchar(txt)) "" else strsplit(txt, "\n", fixed = TRUE)[[1L]][1L]
    body = c(body, sub("[ \t]+$", "", paste0("## Agent ", nm, " (", cd$model, "): ",
                                             doc_one_line(first))))
    exports = as.character(cd$exports %||% character())
    code = doc_session_code(kids[[nm]])
    usage = doc_usage_add(usage, attr(code, "usage"))
    value = attr(code, "value")
    if (length(exports) || !is.null(value)) {
      secrets = secrets || isTRUE(attr(code, "secrets"))
      body = c(body, doc_wrap_local(as.character(code), child = nm))
    }
    if (length(exports)) {
      body = c(body, paste0(exports, " = gptr::gptr_resume(block = \"", doc_block_token,
                            "\", child = ", doc_str_literal(nm), ")$envir$", exports))
    }
    children[[nm]] = list(text = txt, session = cd$id, model = cd$model,
                          turn = cd$turns %||% 1L)
    ids = c(ids, paste0(cd$id, if (!is.null(value)) paste0(":", value)))
  }
  if (secrets) body = c(doc_secret_flag, body)
  model = if (length(nms)) session_data(kids[[nms[1L]]])$model else d$model
  header = doc_usage_header(doc_header_common(site, call_ordinal, model), usage)
  header$session = d$id
  header$turn = 1L
  header$kind = d$kind
  header$children = paste0(nms, ":", ids, collapse = ",")
  structure(as.character(redact(body, "persist")), header = header, session = team,
            answer = d$last_text %||% NA_character_, children = children)
}

# ---- the writer (contract 7.15 doc_upsert(); IC-45, IC-47, IC-50, IC-51) ------------------------

#' Pass the fail-closed, patchable `document_write` event (contract 10.4); returns
#' list(block, reason, lines) with `lines` NULL when no handler changed them
#' @noRd
doc_event = function(path, format, kind, block_id, lines, session = NULL) {
  res = ev_dispatch("document_write", list(path = path, format = format, kind = kind,
                                           block_id = block_id, lines = as.character(lines)),
                    session = session)
  if (is.null(res)) return(list(block = FALSE, reason = NULL, lines = NULL))
  if (identical(as.character(res$lines), as.character(lines))) res$lines = NULL
  res
}

#' Ids of the agent blocks in a text of any format
#' @noRd
doc_existing_ids = function(format, text) {
  if (identical(format, "ipynb")) {
    ids = nb_cell_ids(nb_parse(text))
    return(sub("^gptr-", "", ids[!is.na(ids) & startsWith(ids, "gptr-")]))
  }
  doc_find_blocks(text)$id
}

#' Block `id` of a text: list(header, body, start, end, indent); a notebook's agent cell gives its
#' metadata.gptr, source lines and cell index. NULL when the text holds no such block.
#' @noRd
doc_block_get = function(format, text, id) {
  if (identical(format, "ipynb")) {
    nb = nb_parse(text)
    k = match(paste0("gptr-", id), nb_cell_ids(nb))
    if (is.na(k)) return(NULL)
    cell = nb[["cells"]][[k]]
    return(list(header = nb_cell_meta(cell), body = nb_cell_lines(cell), start = k, end = k,
                indent = ""))
  }
  b = doc_find_blocks(text)
  k = which(b$id == id)[1L]
  if (is.na(k)) return(NULL)
  list(header = b$header[[k]], body = doc_block_body(text, b[k, , drop = FALSE]),
       start = b$start[k], end = b$end[k], indent = b$indent[k])
}

#' Status of an existing block by id, ignoring prompts (user-edited or undone detection)
#' @noRd
doc_existing_status = function(format, text, id) {
  b = doc_block_get(format, text, id)
  if (is.null(b)) NA_character_ else doc_block_status(b$header, b$body)
}

#' The sha of a block that a document_write hook patched is that of its body as written (contract
#' 11.5: "of the body lines as last written"), so gptr's own write never reads as a hand edit: in
#' a notebook cell's metadata (`meta` attribute), else in the header of the one marker block with
#' this id that the lines hold. Returns list(lines, sha); `sha` is NULL (lines unchanged) when the
#' patched lines hold no such block.
#' @noRd
doc_patch_sha = function(lines, id) {
  meta = attr(lines, "meta", exact = TRUE)
  if (is.list(meta)) {
    sha = doc_body_sha(lines)
    attr(lines, "meta") = nb_put(meta, "sha", sha)
    return(list(lines = lines, sha = sha))
  }
  b = doc_find_blocks(lines)
  if (nrow(b) != 1L || !identical(b$id, id) || isTRUE(attr(b, "malformed"))) {
    return(list(lines = lines, sha = NULL))
  }
  sha = doc_body_sha(doc_block_body(lines, b))
  lines[b$start] = doc_header_set_sha(lines[b$start], sha)
  list(lines = lines, sha = sha)
}

#' Set the sha of a block header line and leave the rest of its text as written (a hook's free
#' text, key spelling, order and quoting): each `sha=` pair that doc_parse_kv() reads gets the
#' new value; without one, `sha=` goes after the last model/date/prompt pair (the order of
#' contract 11.5), else at the end of the line
#' @noRd
doc_header_set_sha = function(line, sha) {
  line = as_utf8(line)
  kv = regmatches(line, regexec(doc_re_open, line, perl = TRUE))[[1L]][4L]
  if (is.na(kv)) kv = ""
  lead = substr(line, 1L, nchar(line) - nchar(kv))
  at = gregexpr(doc_re_kv, kv, perl = TRUE)
  pairs = regmatches(kv, at)[[1L]]
  keys = sub("=.*$", "", pairs)
  new = paste0("sha=", sha)
  if (any(keys == "sha")) {
    pairs[keys == "sha"] = new
  } else {
    before = which(keys %in% doc_header_keys[seq_len(match("sha", doc_header_keys) - 1L)])
    if (!length(before)) return(paste0(sub("[ \t]+\\z", "", line, perl = TRUE), " ", new))
    k = max(before)
    pairs[k] = paste0(pairs[k], " ", new)
  }
  regmatches(kv, at) = list(pairs)
  paste0(lead, kv)
}

#' Recorded lines with the block id filled in only where gptr wrote the token: the hidden value
#' name, which loses its backquotes, and `gptr_resume(block = ` homes (a steer or model code may
#' hold the token too). Without an id (no block written yet) that assignment reads as the
#' gptr_return() call it records.
#' @noRd
doc_fill_id = function(lines, id = NULL) {
  hidden = paste0("`", doc_value_name, "`")
  if (is.null(id)) return(sub(paste0(hidden, " = "), "gptr_return", lines, fixed = TRUE))
  home = "gptr_resume(block = \""
  lines = gsub(hidden, paste0(".gptr_value_", id), lines, fixed = TRUE)
  gsub(paste0(home, doc_block_token, "\""), paste0(home, id, "\""), lines, fixed = TRUE)
}

#' Choose the block id, fill it into the body and header, render, and pass the document_write event:
#' list(id, rendered, action, sha, prompt) or list(skip = <reason>, id)
#' @noRd
doc_prepare = function(fmt, site, up, text, taken = character()) {
  loc = fmt$locate(text, site)
  existing = doc_existing_ids(site$format, text)
  id = up$block_id
  replace = !is.null(id) && id %in% existing
  if (is.null(id) && !is.null(loc$owned) && isTRUE(site$regenerate)) {
    id = loc$owned$id
    replace = TRUE
  }
  if (!replace && (is.null(loc$stmt) || !isTRUE(loc$top_level)) && !isTRUE(site$console)) {
    return(list(skip = "not-found", id = id))
  }
  if (replace && !isTRUE(site$regenerate) &&
      identical(doc_existing_status(site$format, text, id), "user-edited")) {
    return(list(skip = "user-edited", id = id))
  }
  if (!replace) id = id_block(c(existing, taken))
  body = doc_fill_id(as.character(up$lines), id)
  header = lapply(up$header, function(v) {
    if (is.character(v)) gsub(doc_block_token, id, v, fixed = TRUE) else v
  })
  header$sha = doc_body_sha(body)
  rendered = fmt$render(list(id = id, header = header, body = body), site)
  kind = if (isTRUE(site$console)) "transcript" else "block"
  ev = doc_event(site$path, site$format, kind, id, rendered, up$session)
  if (isTRUE(ev$block)) return(list(skip = "blocked", id = id, reason = ev$reason))
  sha = header$sha
  if (!is.null(ev$lines)) {
    patched = as.character(ev$lines)
    attributes(patched) = attributes(rendered)
    fixed = doc_patch_sha(patched, id)
    rendered = fixed$lines
    sha = fixed$sha %||% sha
  }
  status = if (replace && !is.null(loc$owned) && identical(loc$owned$id, id)) loc$owned$status
  action = if (!replace) "insert" else if (identical(status, "stale")) "stale-regenerate" else
    "replace"
  list(id = id, rendered = rendered, action = action, sha = sha, prompt = header$prompt)
}

#' Insert or replace a call's block through the site's backend (contract 7.15): checks write
#' consent first (IC-45; otherwise nothing is written), passes `document_write` (fail closed,
#' patchable), md5 conflict checks with re-locate and retry; a block that could not be written
#' anywhere is named once per document. `file` and `transcript` sites are
#' written on disk here, `deferred` (Rscript) and `pending` (Jupyter) sites are queued by
#' doc_pending_add() (IC-50, IC-51), the IDE backends go through the editor buffer
#' (doc_ide_upsert()). Returns list(action, block_id, lines, backend) invisibly.
#' @noRd
doc_upsert = function(site, block_lines, block_id = NULL) {
  none = list(action = "none", block_id = NULL, lines = NULL, backend = NULL)
  if (is.null(site) || is.null(site$path)) return(invisible(none))
  fmt = doc_format_get(site$format %||% doc_format_of(site$path))
  if (is.null(fmt)) return(invisible(none))
  if (!doc_consent(site$path)) {
    doc_no_consent(site$path)
    return(invisible(none))
  }
  up = list(block_id = block_id %||% site$block_id, lines = as.character(block_lines),
            header = attr(block_lines, "header") %||% list(),
            session = attr(block_lines, "session"))
  backend = site$backend %||% "file"
  res = tryCatch(switch(backend,
    file = , transcript = doc_file_upsert(fmt, site, up),
    pending = , deferred = doc_pending_add(fmt, site, up, backend),
    doc_ide_upsert(fmt, site, up)
  ), error = function(e) {
    registry_diagnostic("builtin:documents", "document_write", class(e)[1L],
                        conditionMessage(e))
    res = doc_upsert_fallback(site, up, backend)
    if (identical(res$action, "failed")) {
      gptr_inform(paste0("gptr did not record this block into ", doc_rel(site$path), ": ",
                         conditionMessage(e)), "notice",
                  .once = paste0("doc_failed:", path_key(site$path)))
    }
    res
  })
  written = res$site %||% site
  res$site = NULL
  if (!is.null(res$block_id) && res$action %in% c("insert", "replace", "stale-regenerate")) {
    doc_after_write(written, res, block_lines)
  }
  invisible(res)
}

#' A format error writes nothing to the document and records the block in the console
#' transcript instead, when there is one (contract 10.2 row 18). A block written there carries
#' the transcript's site (`site`), so its `gptr.doc_block` entry, S2 answers and source log name
#' the document that holds it.
#' @noRd
doc_upsert_fallback = function(site, up, backend) {
  failed = list(action = "failed", block_id = NULL, lines = NULL, backend = backend)
  if (isTRUE(site$console)) return(failed)
  target = tryCatch(doc_transcript_target(), error = function(e) NULL)
  if (is.null(target) || identical(path_key(target), path_key(site$path)) ||
      !identical(doc_format_of(target), "r")) {
    return(failed)
  }
  s = up$session
  tsite = doc_console_site(session_id = if (is.null(s)) NULL else session_data(s)$id,
                           template = site$template, args = site$args_hash)
  if (is.null(tsite)) return(failed)
  up$block_id = NULL
  res = tryCatch(doc_file_upsert(doc_format_get("transcript"), tsite, up),
                 error = function(e) failed)
  if (!is.null(res$block_id)) res$site = tsite
  res
}

#' Disk upsert through doc_rewrite() (the document lock, md5 conflict checks, three attempts;
#' IC-51); a block whose text would leave the markers malformed is a doc_write error
#' @noRd
doc_file_upsert = function(fmt, site, up) {
  path = site$path
  backend = if (isTRUE(site$console)) "transcript" else "file"
  res = function(action, id = NULL) {
    list(action = action, block_id = id, lines = NULL, backend = backend)
  }
  id = NULL
  out = doc_rewrite(path, function(doc) {
    prep = doc_prepare(fmt, site, up, doc$lines)
    id <<- prep$id
    if (!is.null(prep$skip)) return(list(value = res(prep$skip, prep$id)))
    new = fmt$upsert(doc$lines, site, prep$rendered, prep$id)
    if (identical(new, doc$lines)) return(list(value = res("unchanged", prep$id)))
    # a marker line inside a string of the code would leave the markers malformed
    if (isTRUE(attr(doc_find_blocks(new), "malformed"))) {
      gptr_abort("The block would leave the document's gptr markers malformed.", "doc_write",
                 path = path, reason = "malformed")
    }
    b = doc_block_get(site$format, new, prep$id)
    list(lines = new, value = list(action = prep$action, block_id = prep$id, backend = backend,
                                   lines = c(b$start, b$end), sha = prep$sha,
                                   prompt = prep$prompt))
  })
  if (is.null(out)) {
    gptr_inform(paste0("Another R process is writing ", doc_rel(path),
                       "; this block was not recorded."), "notice")
    return(res("locked"))
  }
  if (isFALSE(out)) {
    gptr_warn(paste0("The document ", doc_rel(path), " kept changing on disk; block ", id,
                     " was not written (the session log has it)."), "doc_conflict")
    return(res("conflict"))
  }
  out
}

#' After a write: the `gptr.doc_block` entry, the S2 answers (the block's and those of its
#' children that answered, IC-47) and the gptr_source() log. A child without an answer is not
#' cached, as the block's own answer is not: a replay of its call is then a miss.
#' @noRd
doc_after_write = function(site, res, block_lines) {
  header = attr(block_lines, "header") %||% list()
  s = attr(block_lines, "session")
  rel = doc_rel(site$path)
  if (!is.null(s)) {
    data = list(doc = rel, format = site$format, block = res$block_id, action = res$action,
                prompt = header$prompt, sha = res$sha,
                lines = if (length(res$lines)) I(as.integer(res$lines)) else NULL,
                backend = res$backend, model = site[["ran_with"]][["model"]],
                mode = site[["ran_with"]][["mode"]])
    tryCatch(session_append(s, list(type = "custom", custom_type = "gptr.doc_block",
                                    data = data[!vapply(data, is.null, NA)])),
             error = function(e) NULL)
  }
  ph = header$prompt %||% ""
  ah = header$args %||% ""
  home = doc_s2_home(site$path)
  answer = attr(block_lines, "answer")
  if (length(answer) && !is.na(answer[1L])) {
    s2_put(s2_key(home$rel, res$block_id, "", ph, ah),
           list(block = res$block_id, doc = home$rel, part = "", prompt = ph,
                model = header$model, answer = answer[1L], usage = header$tokens,
                cost = header$cost, session = header$session, turn = header$turn,
                date = header$date), home$root)
  }
  kids = attr(block_lines, "children") %||% list()
  for (nm in names(kids)) {
    k = kids[[nm]]
    text = k[["text"]]
    if (!length(text) || is.na(text[1L])) next
    rec = list(block = res$block_id, doc = home$rel, part = nm, prompt = ph, model = k$model,
               answer = text[1L], session = k$session, turn = k$turn %||% 1L,
               date = header$date, sent = k$sent)
    s2_put(s2_key(home$rel, res$block_id, nm, ph, ah), rec[!vapply(rec, is.null, NA)],
           home$root)
  }
  doc_source_log(site$path, res$block_id, if (isTRUE(site$regenerate)) "regenerated" else "ran")
  invisible(NULL)
}
