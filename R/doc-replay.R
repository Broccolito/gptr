# doc-replay.R -- replay (plan P15; contract 6.4, 7.15, 11.9; IC-45..IC-52): write consent, the
# replay decision per mode (report 14 section 4.4.2 table, G7 section 3.8 undone row, IC-45
# args=), the S2 answer cache, the `document` route, replaying fresh blocks (IC-46, IC-47), the
# doc.* services, the agent_end/session_tree hooks, the console:command/console:direct handlers
# and the exports gptr_doc(), gptr_source(), gptr_blocks() and gptr_cache(). The replay mode is
# P08's replay_mode(). Layer L4.

#' Write consent for a document (IC-45): the gptr_doc() binding of this process, `record =
#' "auto"` (option or user setting; `record` only tightens in a project), a remembered answer or
#' transcript target in the user-level project file, or an interactive yes (remembered)
#' @noRd
doc_consent = function(path, ask = TRUE) {
  key = path_key(path)
  b = the$doc_binding
  if (!is.null(b$path) && identical(path_key(b$path), key)) return(TRUE)
  rec = doc_setting("record", "ask")
  if (identical(rec, "off")) return(FALSE)
  if (identical(rec, "auto")) return(TRUE)
  pf = doc_project_get()
  rel = doc_rel(path)
  remembered = doc_project_entry(pf, "record", rel)
  if (identical(remembered, "auto")) return(TRUE)
  if (identical(remembered, "off")) return(FALSE)
  target = doc_remembered_target(pf)
  if (!is.null(target) && identical(path_key(target), key)) return(TRUE)
  if (!ask || !gptr_can_prompt()) return(FALSE)
  yes = isTRUE(gptr_confirm(paste0("Record gptr blocks into ", rel, "?")))
  doc_project_update("record", rel, if (yes) "auto" else "off")
  yes
}

#' Says once per document that gptr did not record into it for want of write consent, and how to
#' give it (the gptr_doc() call names the document as it resolves from the working directory)
#' @noRd
doc_no_consent = function(path) {
  gptr_inform(paste0("gptr did not record into ", doc_rel(path), ": no write consent. Call ",
                     "gptr_doc(", doc_str_literal(path_rel(path, getwd())), ") or set ",
                     "options(gptr.record = \"auto\") to record."), "notice",
              .once = paste0("doc_consent:", path_key(path)))
}

#' Could consent still be given for a document (without asking now)? Consent exists, or a human
#' can answer and nothing refuses it (decides whether the route keeps a site for recording)
#' @noRd
doc_consent_possible = function(path) {
  if (doc_consent(path, ask = FALSE)) return(TRUE)
  rec = doc_setting("record", "ask")
  if (identical(rec, "off") || !gptr_can_prompt()) return(FALSE)
  remembered = doc_project_entry(doc_project_get(), "record", doc_rel(path))
  !identical(remembered, "off")
}

#' One entry of a top-level object (`record` or `transcript`) of the user-level project file
#' `pf`; NULL when that key is absent or is not a JSON object (doc_project_update() replaces
#' such a value, so a reader ignores it)
#' @noRd
doc_project_entry = function(pf, key, name) {
  obj = if (is.list(pf)) pf[[key]] else NULL
  if (!is.list(obj) || is.null(names(obj)) || !rlang::is_string(name)) return(NULL)
  obj[[name]]
}

#' The remembered console transcript target of the user-level project file `pf` as an absolute
#' path; NULL for none, `"off"`, or a target IC-52 does not allow (doc_target_valid(): one
#' outside the project root, without a document extension, or on a control, protected, critical
#' or instructions path)
#' @noRd
doc_remembered_target = function(pf = doc_project_get()) {
  target = doc_project_entry(pf, "transcript", "target")
  if (!rlang::is_string(target) || !nzchar(target) || identical(target, "off")) return(NULL)
  full = tryCatch(doc_abs(target), error = function(e) NULL)
  if (is.null(full) || !doc_target_valid(full)) return(NULL)
  full
}

#' Refuse a control-category export called from model code during a run unless the dispatcher
#' approved exactly this call (IC-53; the one-shot token in `run$signal$control`, as P06's
#' session_control_check() reads it). That check is outside IC-33's kernel SDK, so this L4 copy
#' keeps its token protocol and, like it, names the running tool (else "r") in the refusal.
#' @noRd
doc_control_guard = function(what) {
  run = run_current()
  if (is.null(run)) return(invisible(TRUE))
  sig = run$signal
  ok = if (is.environment(sig)) sig$control %||% character() else character()
  i = match(what, ok)
  if (!is.na(i)) {
    sig$control = ok[-i]
    return(invisible(TRUE))
  }
  gptr_abort(c(paste0(what, "() changes what gptr records and was called from model code ",
                      "during a run."),
               "Only you can make this change: call it yourself outside the run."),
             "permission", action = what, tool = run$tool_call[["name"]] %||% "r", risk = 4L,
             how_to_allow = "call it yourself outside peter(), or approve the r call when asked",
             session = run$session)
}

#' The S2 cache key of contract 11.9 (IC-45, IC-47)
#' @noRd
s2_key = function(doc, block, part = "", prompt = "", args = "") {
  hash_sha256(canonical_json(list(schema = 2L, doc = doc, block = block, part = part %||% "",
                                  prompt = prompt %||% "", args = args %||% "")))
}

#' Where the S2 answers of a document are kept: `rel`, its path relative to its own project, which
#' keys name, and `root`, that project's workspace, so a replay run from another directory finds
#' them; a document in no workspace keeps the working directory's (doc_rel(), doc_root())
#' @noRd
doc_s2_home = function(path) {
  ws = workspace_dir(dirname(path_norm(path)))
  if (is.null(ws)) return(list(rel = doc_rel(path), root = doc_root()))
  list(rel = path_rel(path, dirname(ws)), root = ws)
}

#' The S2 file of a key: `<root>/cache/s2/<2 hex>/<sha256>.json`
#' @noRd
s2_path = function(key, root = doc_root()) {
  file.path(root, "cache", "s2", substr(key, 1L, 2L), paste0(key, ".json"))
}

#' Read an S2 record (NULL on a miss, and for a file that is not a JSON object)
#' @noRd
s2_get = function(key, root = doc_root()) {
  f = s2_path(key, root)
  if (!file.exists(f)) return(NULL)
  x = tryCatch(json_decode(read_utf8(f)$text), error = function(e) NULL)
  if (is.list(x) && !is.null(names(x))) x else NULL
}

#' Write an S2 record: `{block, doc, part, prompt, model, answer, usage, cost, session, turn,
#' date}` plus any provenance the caller adds (IC-74: provider, model digest, locality, image
#' digests), kept as given; the answer is redacted with the persist profile at ingress
#' @noRd
s2_put = function(key, record, root = doc_root()) {
  record$answer = redact(as_utf8(record$answer %||% ""), "persist")
  f = s2_path(key, root)
  dir.create(dirname(f), recursive = TRUE, showWarnings = FALSE)
  write_atomic(f, json_encode(record))
  invisible(f)
}

# ---- replay decisions and replaying fresh blocks (IC-45, IC-46, IC-47) -------------------------

#' The replay decision for a located call (contract 7.15): "replay", "run", "regenerate", "skip"
#' or, for a coaching call, "ask", or signals `not_recorded`/`stale_block`. The table of
#' architecture 6.9.3 and report 14 section 4.4.2 with the undone row of G7 section 3.8: a block
#' is fresh only when its `prompt=` and `args=` both match (IC-45). Regeneration needs a driver
#' that can skip the old block (gptr_source(), knitr, an IDE, Jupyter); under base
#' source()/Rscript it downgrades to replay with the warning `replay_downgraded` in every mode
#' (architecture 6.9.3: "under base source()/Rscript, live and stale regeneration downgrade to
#' replay with a warning"), and a hand-edited block is then not offered for overwriting. An
#' undone block is inert (`#~ `, `eval=FALSE`), so nothing of it can run twice: `record`
#' regenerates it under every driver (G7 section 3.8: "regenerate in place (the block becomes
#' live)").
#' A hand-edited block replays (user code wins) only while its `prompt=` and `args=` match; once
#' either moved it is stale too (IC-45): `replay` errors, and the other modes regenerate only after
#' a yes to overwriting it, else downgrade to replay with `replay_downgraded`.
#' A block is also stale when the coaching of the harness its call runs changed, and a coaching
#' call's block is stale when its starting harness's did (doc_block_status(); 08 section 3.6).
#' Coaching costs many runs and is not deterministic, so under `auto` a stale coach block asks
#' first ("ask": the caller asks, showing the session count) when a person can answer, and is
#' replayed with `replay_downgraded` otherwise.
#' `stale_block` is a child of `not_recorded` (contract 2.2).
#' @noRd
doc_decide = function(site, prompt_hash, args_hash, mode) {
  mode = check_choice(mode, c("auto", "replay", "live", "record"), "mode")
  b = site$block
  rel = doc_rel(site$path)
  status = function(h) {
    doc_block_status(h[setdiff(names(h), "sha")], character(), prompt_hash, args_hash,
                     site$harness, site$coach)
  }
  state = if (is.null(b)) {
    "none"
  } else if ((b$status %||% "") %in% c("undone", "user-edited")) {
    b$status
  } else {
    status(b$header)
  }
  can_regen = !identical(site$driver %||% "base", "base")
  regen = function() {
    if (can_regen) return("regenerate")
    gptr_warn(paste0("Block ", b$id, " of ", rel, " was not regenerated: under source() or ",
                     "Rscript the recorded code runs anyway, so it was replayed. Use ",
                     "gptr_source() or run the call interactively to regenerate it."),
              "replay_downgraded")
    "replay"
  }
  stale_error = function() {
    gptr_abort(c(paste0("Block ", b$id, " of ", rel, " is stale: its prompt or interpolated ",
                        "values changed since it was recorded."),
                 "Run with replay = \"auto\" or \"record\" to regenerate it."),
               c("stale_block", "not_recorded"), document = site$path, block = b$id)
  }
  switch(state,
    none = {
      if (identical(mode, "replay")) {
        gptr_abort(c(paste0("The ", if (isTRUE(site$coach)) "gptr_coach" else "peter",
                            "() call in ", rel, " has no recorded block and replay mode is on."),
                     "Run it once with replay = \"auto\" to record it."),
                   "not_recorded", document = site$path,
                   prompt = substr(site$template %||% "", 1L, 60L))
      }
      "run"
    },
    undone = switch(mode, auto = , replay = "skip", live = "run", record = "regenerate"),
    `user-edited` = {
      moved = !identical(status(b$header), "fresh")
      if (moved && identical(mode, "replay")) stale_error()
      if (!moved && mode %in% c("auto", "replay")) return("replay")
      if (!can_regen) return(regen())
      what = if (moved) {
        " was edited by hand and its prompt or interpolated values changed since it was recorded"
      } else {
        " was edited by hand"
      }
      question = paste0("Block ", b$id, " of ", rel, what, ". Overwrite it?")
      if (gptr_can_prompt() && isTRUE(gptr_confirm(question))) return(regen())
      gptr_warn(paste0("Block ", b$id, " of ", rel, what, "; it was not regenerated, so the ",
                       "edited code ran."), "replay_downgraded")
      "replay"
    },
    stale = {
      if (identical(mode, "replay")) stale_error()
      if (isTRUE(site$coach) && identical(mode, "auto")) {
        if (!can_regen) return(regen())
        if (gptr_can_prompt()) return("ask")
        gptr_warn(paste0("Block ", b$id, " of ", rel, " is stale; it was replayed, because no ",
                         "one can confirm coaching again. Run with replay = \"record\" to coach ",
                         "again."), "replay_downgraded")
        return("replay")
      }
      regen()
    },
    if (identical(mode, "live")) regen() else "replay")
}

#' Regenerate a site's block (`regenerate`, `block_id`) and skip the old block in the running
#' driver: the innermost gptr_source() frame, when it sources this document, skips the block's
#' top-level expressions; knitr (and Quarto) skip its agent chunk for the rest of the knit (the
#' scoped label hook). Returns the site.
#' @noRd
doc_skip_old = function(site) {
  id = site$block$id
  site$regenerate = TRUE
  site$block_id = id
  if (is.null(id)) return(site)
  if (identical(site$driver, "gptr_source")) {
    st = doc_state()
    n = length(st$sources)
    if (n && identical(st$sources[[n]]$key, path_key(site$path))) {
      fr = st$sources[[n]]
      fr$skip = union(fr$skip, id)
      st$sources[[n]] = fr
    }
  } else if (identical(site$driver, "knitr")) {
    doc_knitr_skip(paste0("gptr-", id))
  }
  site
}

#' The answer text of an S2 record, or NULL when it has none: a missing, empty or non-text
#' answer replays without a cached answer instead of failing P06's checks of `text`
#' @noRd
doc_s2_answer = function(rec) {
  a = if (is.list(rec)) rec[["answer"]] else NULL
  if (rlang::is_string(a) && nzchar(a)) a else NULL
}

#' Say once per document and process that a replayed session has no answer (`$text` NA): no S2
#' record, live session or session file held it; outside a `.gptr/` workspace the S2 cache and the
#' session files are in this process's `tempdir()` (IC-46)
#' @noRd
doc_replay_no_answer = function(site, s) {
  if (!is.na(session_data(s)$last_text)) return(invisible(NULL))
  hint = if (is.null(workspace_dir())) {
    " gptr_init(\".\") keeps answers in .gptr/ for later R sessions."
  }
  gptr_inform(paste0("No recorded answer for ", doc_rel(site$path), ": replayed answers ($text) ",
                     "are NA.", hint), "notice",
              .once = paste0("doc_no_answer:", path_key(site$path)))
}

#' Say once per block and process that a replayed block's code designated a value no replay
#' restores: its header names none, its code still calls gptr_return(), which the recorder leaves
#' only inside another expression (IC-48), and the replayed session `s` holds no value of its
#' turn (the live session that recorded it does, as replay_value() reads it)
#' @noRd
doc_replay_no_value = function(site, block, code, s) {
  if (!is.null(block$header$value)) return(invisible(NULL))
  d = session_data(s)
  if (any(vapply(d$values, function(v) !is.null(v$value) && as.integer(v$turn) == d$turns, NA))) {
    return(invisible(NULL))
  }
  ex = tryCatch(doc_parse_text(code, keep_source = FALSE), error = function(e) NULL)
  if (!"gptr_return" %in% all.names(ex)) return(invisible(NULL))
  gptr_inform(paste0("No recorded value for block ", block$id, " of ", doc_rel(site$path), ": a ",
                     "document records gptr_return() only as a top-level call, so $value is not ",
                     "replayed."), "notice",
              .once = paste0("doc_no_value:", path_key(site$path), ":", block$id))
}

#' Say once per block that, in R Markdown, Quarto or a notebook, the lines after its call in the
#' calling chunk or cell use what the block makes: an object of its `created=` key or a name its
#' top-level code assigns. The block's code is in its own chunk or cell after that one, so when the
#' document runs again (its block replays) those lines run before it (D-343). At `replay` while
#' knitting the notice also goes to stderr, the console rendering the document: knitr drops the
#' messages of a chunk that fails, as this one does, unless the chunk has `error = TRUE`
#' @noRd
doc_used_early = function(site, id, body, created, replay = FALSE) {
  if (!isTRUE(site$format %in% c("rmd", "qmd", "ipynb")) || isTRUE(site$console) ||
        !rlang::is_string(id)) {
    return(invisible(NULL))
  }
  used = tryCatch({
    text = doc_read(site$path)$lines
    hit = doc_format_get(site$format)$locate(text, site)$hit
    rest = if (identical(site$format, "ipynb")) {
      utils::tail(nb_cell_lines(nb_parse(text)[["cells"]][[site$stmt[1L]]]), -hit$stmt2)
    } else {
      ch = doc_rmd_chunks(text)[hit$chunk, ]
      doc_rmd_unprefix(doc_lines_between(text, hit$stmt2, ch$end), ch$prefix)
    }
    made = c(created, unlist(lapply(doc_parse_text(body, keep_source = FALSE),
                                    function(e) doc_assign_parts(e)$name)))
    intersect(made, all.names(doc_parse_text(rest, keep_source = FALSE)))
  }, error = function(e) character())
  if (!length(used)) return(invisible(NULL))
  where = if (identical(site$format, "ipynb")) "cell" else "chunk"
  withCallingHandlers(
    gptr_inform(paste0("Block ", id, " of ", doc_rel(site$path), " makes ",
                       paste(used, collapse = ", "), ", which its calling ", where, " uses after ",
                       "the call. The block's code is in the ", where, " after that one, so when ",
                       "the document runs again those lines run before it: use what it makes ",
                       "from a later ", where, "."), "notice",
                .once = paste0("doc_used_early:", path_key(site$path), ":", id)),
    gptr_message_notice = function(m) {
      if (replay && is_knitting()) cat(conditionMessage(m), file = stderr())
    }
  )
}

#' Block `block_id` as the site's document holds it (doc_block_get()), with `sent`, what its
#' prompt was sent with (doc_block_sent()); NULL when unreadable
#' @noRd
doc_site_block = function(site, block_id = site$block$id) {
  if (is.null(block_id)) return(NULL)
  tryCatch({
    text = doc_read(site$path)$lines
    b = doc_block_get(site$format, text, block_id)
    if (!is.null(b)) b$sent = doc_block_sent(site$format, text, b)
    b
  }, error = function(e) NULL)
}

#' What a replayed session reconstructs its history from (IC-46; P06's `doc` argument):
#' list(path, format, template, code, output, text, steps, sent, running); `code` and `output`
#' are those of all the block's runs; `sent` the context blocks its `#< ` lines record (IC-49);
#' `running` is TRUE when the call returns before its run ends (`background = TRUE` or `.run =
#' FALSE`), so the script may still steer it (IC-55)
#' @noRd
doc_replay_doc = function(site, call, block_id, text = NULL) {
  b = doc_site_block(site, block_id)
  steps = doc_replay_steps(b$body %||% character())
  runs = Filter(function(st) identical(st$type, "r"), steps)
  list(path = site$path, format = site$format,
       template = site$template %||% call$template %||% call$prompt,
       code = as.character(unlist(lapply(runs, function(st) st$code))),
       output = as.character(unlist(lapply(runs, function(st) st$output))), text = text,
       steps = steps, sent = b$sent,
       running = isTRUE(call$args$background) || !isTRUE(call$args$run))
}

#' A block body as ordered steps: each run of code with its `#>` output, list(type = "r", code,
#' output), split at the `## Steer:` and `## Follow-up:` lines (doc_steer_lines(): never a line
#' of model code or inside a string), list(type = "steer" or "follow_up", text), so a
#' reconstruction puts each message where it was delivered (IC-46)
#' @noRd
doc_replay_steps = function(body) {
  note = doc_steer_lines(body)
  steps = list()
  for (seg in split(seq_along(body), cumsum(note))) {
    lines = body[seg]
    if (note[seg[1L]]) {
      kind = if (grepl("^[ \t]*## Steer:", lines[1L])) "steer" else "follow_up"
      steps = c(steps, list(list(type = kind, text = sub(doc_re_steer, "", lines[1L]))))
      lines = lines[-1L]
    }
    outs = grepl("^[ \t]*#>", lines)
    code = lines[!outs & !grepl("^[ \t]*#", lines) & nzchar(trimws(lines))]
    if (length(code)) {
      steps = c(steps, list(list(type = "r", code = code,
                                 output = sub("^[ \t]*#> ?", "", lines[outs]))))
    }
  }
  steps
}

#' The header P06's replay functions receive: the block header plus `doc` and `mode`
#' @noRd
doc_replay_header = function(header, site, mode) {
  utils::modifyList(header, list(doc = doc_rel(site$path), mode = mode))
}

#' Replay a fresh block (IC-46): the piped session advanced in place (one reconstructed from its
#' document gains the block's turn; the block's steers become notes), else a replayed session
#' (the live one holding the header's id, the JSONL cut at the recorded turn, or the history
#' reconstructed from the document); a fork block is bound to its id for gptr_resume(block =).
#' No provider is called and no model is discovered (IC-74).
#' @noRd
doc_replay_call = function(call, site, mode = "replay") {
  b = site$block
  h = b$header
  home = doc_s2_home(site$path)
  answer = doc_s2_answer(s2_get(s2_key(home$rel, b$id, "", h$prompt %||% "", h$args %||% ""),
                                home$root))
  header = doc_replay_header(h, site, mode)
  doc = doc_replay_doc(site, call, b$id, answer)
  s = if (!is.null(call$session)) {
    session_replay_apply(call$session, b$id, header, text = answer, doc = doc)
  } else {
    session_replay_new(b$id, header, call$envir, doc = doc)
  }
  if (!is.null(h$fork)) session_replay_bind(b$id, s)
  doc_replay_no_answer(site, s)
  doc_replay_no_value(site, b, doc$code, s)
  doc_used_early(site, b$id, doc$code, doc_created(h$created), replay = TRUE)
  doc_source_log(site$path, b$id, "replayed")
  assign("doc", NULL, envir = call)
  s
}

#' A peter() statement directly inside an agent block (IC-47): replayed from S2 under (document,
#' block, "n<ordinal>") in `auto`, `record` and `replay` (a miss under `replay` errors
#' `not_recorded`), run live otherwise; it is never recorded. A cached answer whose `sent`
#' prompt hash differs from this call's prompt is a miss.
#' @noRd
doc_run_block_nested = function(call, site, mode) {
  assign("doc", NULL, envir = call)
  if (identical(mode, "live")) return(route_pass())
  rel = doc_rel(site$path)
  parent = tryCatch(doc_block_get("r", doc_read(site$path)$lines, site$in_block)$header,
                    error = function(e) NULL) %||% list()
  home = doc_s2_home(site$path)
  rec = s2_get(s2_key(home$rel, site$in_block, paste0("n", site$ordinal), parent$prompt %||% "",
                      parent$args %||% ""), home$root)
  asked = call$prompt %||% call$template %||% site$template
  if (!is.null(rec$sent) && rlang::is_string(asked) && !identical(rec$sent, prompt_hash(asked))) {
    rec = NULL
  }
  if (is.null(rec)) {
    if (identical(mode, "replay")) {
      gptr_abort(c(paste0("The peter() call inside block ", site$in_block, " of ", rel,
                          " has no cached answer and replay mode is on."),
                   "Run the document once with replay = \"auto\" to cache it."), "not_recorded",
                 document = site$path, prompt = substr(site$template %||% "", 1L, 60L))
    }
    return(route_pass())
  }
  answer = doc_s2_answer(rec)
  part = paste0(site$in_block, "/n", site$ordinal)
  header = list(model = rec$model, session = rec$session, turn = as.character(rec$turn %||% 1L),
                doc = rel, mode = mode)
  if (!is.null(call$session)) {
    return(session_replay_apply(call$session, part, header, text = answer))
  }
  doc = list(path = site$path, format = site$format, template = site$template,
             code = character(), output = character(), text = answer)
  session_replay_new(part, header, call$envir, doc = doc)
}

#' Replay a fresh team or fan-out block (IC-47): one replayed child per `children=` entry
#' (`<name>:<session id>`, and the child's `value=` name as an optional third field), with its
#' cached S2 text, in a fresh overlay of the caller's environment, bound to (block, child) for
#' gptr_resume(block =, child =); then the team session itself, bound to the block. Zero
#' requests (IC-74: no provider, no discovery).
#' @noRd
doc_replay_team = function(call, site, mode) {
  b = site$block
  h = b$header
  rel = doc_rel(site$path)
  home = doc_s2_home(site$path)
  pairs = strsplit(strsplit(h$children %||% "", ",", fixed = TRUE)[[1L]], ":", fixed = TRUE)
  texts = character()
  for (kv in pairs) {
    if (!length(kv) %in% 2:3 || !all(nzchar(kv))) next
    rec = s2_get(s2_key(home$rel, b$id, kv[1L], h$prompt %||% "", h$args %||% ""), home$root)
    answer = doc_s2_answer(rec)
    child_header = list(model = rec$model %||% h$model, session = kv[2L],
                        turn = as.character(rec$turn %||% 1L), doc = rel, mode = mode)
    child_header$value = if (length(kv) == 3L) kv[3L]
    overlay = new.env(parent = call$envir)
    child = session_replay_new(paste0(b$id, "/", kv[1L]), child_header, overlay,
                               doc = list(path = site$path, format = site$format,
                                          template = site$template, code = character(),
                                          output = character(), text = answer))
    session_replay_bind(b$id, child, child = kv[1L])
    doc_replay_no_answer(site, child)
    texts = c(texts, paste0("### ", kv[1L], " (", rec$model %||% h$model, ")\n", answer %||% ""))
  }
  text = if (length(texts)) paste(texts, collapse = "\n\n") else NULL
  team = session_replay_new(b$id, doc_replay_header(h, site, mode), call$envir,
                            doc = doc_replay_doc(site, call, b$id, text))
  session_replay_bind(b$id, team)
  doc_source_log(site$path, b$id, "replayed")
  assign("doc", NULL, envir = call)
  team
}

# ---- the `document` route (IC-45..IC-47) --------------------------------------------------------

#' Could a console call be recorded at all? Not with `.opts$record = FALSE`, in replay mode or
#' under `record = "off"`;
#' the route asks the transcript question only then (an answer that cannot take effect would
#' still be remembered)
#' @noRd
doc_console_may_record = function(call) {
  if (isFALSE(call$args$opts$record)) return(FALSE)
  mode = tryCatch(replay_mode(call$args$replay), error = function(e) NA_character_)
  if (!isTRUE(mode %in% c("auto", "live", "record"))) return(FALSE)
  rec = doc_setting("record", "ask")
  !identical(rec, "off")
}

#' Recover a dead process's deferred writes for the document of a located call (IC-51: the next
#' peter() touching that document), as the route and doc.replay both do before they decide. A
#' failing recovery is a diagnostic under `where`, so it never turns a replay into a live call. A
#' recovery written to disk may hold this very call's block, so the call is then located again
#' and that site is returned when `keep(site)` still holds: its recovered block is replayed
#' (IC-45), not run live and recorded a second time. A deferred site's adopted upserts are written
#' at exit, so it is returned unchanged, as is a console site.
#' @noRd
doc_touch = function(call, site, where, keep) {
  deferred = identical(site$backend, "deferred")
  got = tryCatch(doc_recover(site$path, defer = deferred), error = function(e) {
    registry_diagnostic("builtin:documents", where, class(e)[1L], conditionMessage(e))
    FALSE
  })
  if (!isTRUE(got) || deferred || isTRUE(site$console)) return(site)
  again = tryCatch(doc_locate(call), error = function(e) NULL)
  if (!is.null(again$path) && isTRUE(keep(again))) again else site
}

#' The route's match(): a call located in a document (top-level, or directly inside an agent
#' block), or a console call with a transcript target (asked once per project when a human can
#' answer and the call could be recorded); never a call made from model code. Recovers a dead
#' process's deferred writes for that document first (doc_touch()) and keeps the site in
#' `call$doc` for run(); a console site gets `default_model`, TRUE when the call starts a session
#' naming no model by name (D-265). Outside a Jupyter kernel, a call in no document while
#' gptr_doc() binds a notebook, which takes only its own cells' calls (IC-49), says so once.
#' @noRd
doc_route_match = function(call) {
  if (!is.null(run_current())) return(FALSE)
  site = doc_locate(call)
  if (is.null(site) && gptr_can_prompt()) {
    s = call$session
    site = doc_console_site(session_id = if (is.null(s)) NULL else session_data(s)$id,
                            template = call$template %||% call$prompt,
                            context_labels = doc_context_labels(call$context),
                            ask = doc_console_may_record(call),
                            harness = doc_console_harness(call), args = args_hash(call$interp))
    if (!is.null(site)) assign("top_level", TRUE, envir = call)
  }
  b = the$doc_binding$path
  if (is.null(site) && identical(doc_format_of(b), "ipynb") &&
        !isTRUE(getOption("jupyter.in_kernel"))) {
    gptr_inform(paste0("gptr did not record this call: console calls are not recorded into a ",
                       "notebook (", doc_rel(b), "). Bind an .R, .Rmd or .qmd file with ",
                       "gptr_doc() for a transcript."), "notice",
                .once = paste0("doc_console_notebook:", path_key(b)))
  }
  if (is.null(site) || is.null(site$path)) return(FALSE)
  if (!isTRUE(site$top_level) && is.null(site$in_block)) return(FALSE)
  site = doc_touch(call, site, "route", function(s) {
    isTRUE(s$top_level) || !is.null(s$in_block)
  })
  if (isTRUE(site$console)) {
    site$default_model = is.null(call$session) && !rlang::is_string(call$ids$model)
  }
  assign("doc", site, envir = call)
  TRUE
}

#' Skip an undone block (G7 section 3.8 undone row): one notice, zero requests, logged "skipped"
#' in the gptr_source() frame of its document
#' @noRd
doc_skip_undone = function(site) {
  gptr_inform(paste0("Block ", site$block$id, " of ", doc_rel(site$path), " was undone by ",
                     "/rewind; edit or delete the prompt, or run it with replay = \"record\" ",
                     "to regenerate it."), "notice")
  doc_source_log(site$path, site$block$id, "skipped")
  invisible(NULL)
}

#' Keep `site` in `call$doc` for recording when the call may record: not in replay mode and write
#' consent can still be given (IC-45); else NULL. A call that cannot record because gptr_doc()
#' bound another document says so once per document; without a binding it stays silent, except
#' under replay = "record", which asked to record (doc_no_consent()). The gptr_doc() it suggests
#' names the document as gptr_doc() resolves it, from the working directory.
#' @noRd
doc_keep = function(call, site, mode) {
  may = !is.null(site) && !isFALSE(call$args$opts$record) && !identical(mode, "replay")
  ok = may && doc_consent_possible(site$path)
  b = the$doc_binding$path
  if (may && !ok && rlang::is_string(b)) {
    gptr_inform(paste0("gptr did not record this call: it is in ", doc_rel(site$path), ", but ",
                       "gptr_doc() bound ", doc_rel(b), ". Calls are recorded into the document ",
                       "that holds them; run gptr_doc(",
                       doc_str_literal(path_rel(site$path, getwd())), ") to record them there."),
                "notice", .once = paste0("doc_other_binding:", path_key(site$path)))
  } else if (may && !ok && identical(mode, "record")) {
    doc_no_consent(site$path)
  }
  assign("doc", if (ok) site else NULL, envir = call)
}

#' The route's run(): replay a fresh block (no write consent needed), skip an undone one,
#' regenerate a stale one, or pass with `call$doc` set when the call may be recorded (IC-45). A
#' call that asks again for a recorded block gets in `call$sent` what that prompt was sent with
#' (its `#< ` lines, which the console's context blocks send again, IC-49), recorded or not, and
#' a call it passes is asked with the model of gptr_source(model =) when that sources its file.
#' @noRd
doc_route_run = function(call) {
  site = call$doc
  mode = replay_mode(call$args$replay)
  if (!is.null(site$in_block)) return(doc_run_block_nested(call, site, mode))
  decision = if (is.null(site$block)) "record" else
    doc_decide(site, site$prompt_hash, site$args_hash, mode)
  if (identical(decision, "replay")) return(doc_replay_call(call, site, mode))
  if (identical(decision, "skip")) {
    doc_skip_undone(site)
    assign("doc", NULL, envir = call)
    return(invisible(call$session))
  }
  if (identical(decision, "regenerate")) site = doc_skip_old(site)
  assign("sent", doc_site_block(site)$sent, envir = call)
  doc_keep(call, if (decision %in% c("record", "regenerate")) site, mode)
  model = doc_source_model(site$path)
  if (!is.null(model)) call$ids$model = model
  route_pass()
}

#' Does an expression name peter() or gptr_coach(), or call a harness bound where it runs (08
#' section 3.6)?
#' @noRd
doc_names_head = function(expr, envir) {
  nms = all.names(expr)
  if (any(c("peter", "gptr_coach") %in% nms)) return(TRUE)
  heads = setdiff(nms, all.vars(expr))
  any(vapply(heads[make.names(heads) == heads], env_harness_bound, NA, envir = envir))
}

# ---- services (contract 7.0; owned by builtin:documents, IC-34) --------------------------------

#' doc.site: the document a session records into (its replayed block's document, the site of
#' its current run; without a session, as P10's peter$edit() member calls it, the site of the
#' innermost running call), else the process binding of gptr_doc() while its directory exists,
#' else, outside a run where a person can answer, the transcript the project remembers, which the
#' next console call records into (never a new one), as list(path, format), or NULL
#' @noRd
doc_site_service = function(session) {
  d = if (is.null(session)) NULL else session_data(session)$doc
  run = if (is.null(session)) run_current() else session_live(session)$run
  if (is.null(d$path)) d = run$opts$doc
  if (is.null(d$path)) {
    d = the$doc_binding
    if (!is.null(d$path) && !dir.exists(dirname(d$path))) return(NULL)
  }
  if (is.null(d$path) && is.null(run) && gptr_can_prompt() && !is.null(doc_remembered_target())) {
    d = doc_console_site()
  }
  if (is.null(d$path)) NULL else list(path = d$path, format = d$format)
}

#' Ids of the blocks whose lines an edit's old text touches (`oldText`, or `old_text` as P10's
#' edit_normalize_args() also accepts)
#' @noRd
doc_edit_blocks = function(lines, blocks, edits) {
  if (!nrow(blocks) || !is.list(edits)) return(character())
  joined = paste(lines, collapse = "\n")
  starts = cumsum(c(1L, nchar(lines) + 1L))
  hit = character()
  for (e in edits) {
    old = if (is.list(e)) e[["oldText"]] %||% e[["old_text"]] else NULL
    if (!rlang::is_string(old) || !nzchar(old)) next
    pos = regexpr(as_utf8(old), joined, fixed = TRUE)
    if (pos < 0L) next
    first = findInterval(as.integer(pos), starts)
    last = findInterval(as.integer(pos) + nchar(as_utf8(old)) - 1L, starts)
    k = which(blocks$end >= first & blocks$start <= last)
    hit = c(hit, blocks$id[k])
  }
  unique(hit)
}

#' Refresh `date` and `sha` of the blocks whose body an agent edit changed, so the edit is not
#' later taken for a user edit
#' @noRd
doc_refresh_headers = function(lines, old_blocks, old_lines) {
  blocks = doc_find_blocks(lines)
  for (k in seq_len(nrow(blocks))) {
    b = blocks[k, , drop = FALSE]
    body = doc_block_body(lines, b)
    o = which(old_blocks$id == b$id)
    if (length(o) &&
        identical(body, doc_block_body(old_lines, old_blocks[o[1L], , drop = FALSE]))) {
      next
    }
    h = b$header[[1L]]
    h$date = with_calendar_preserved(format(Sys.Date(), "%Y-%m-%d"))
    h$sha = doc_body_sha(body)
    lines[b$start] = paste0(b$indent, "# >>> gptr:", b$id, " ", doc_format_kv(h))
  }
  lines
}

#' Ids of the blocks of a text that the user edited by hand
#' @noRd
doc_hand_edited = function(lines, blocks = doc_find_blocks(lines)) {
  hand = vapply(seq_len(nrow(blocks)), function(k) {
    b = blocks[k, , drop = FALSE]
    identical(doc_block_status(b$header[[1L]], doc_block_body(lines, b)), "user-edited")
  }, NA)
  blocks$id[hand]
}

#' The error result of an edit that would change a hand-edited block
#' @noRd
doc_edit_refused = function(path, id) {
  gptr_tool_result(paste0("Block ", id, " of ", doc_rel(path), " was edited by hand; it was ",
                          "left unchanged. Ask the user before rewriting it."),
                   details = list(path = path, document = TRUE), is_error = TRUE)
}

#' The error result of an edit of a bound document this process must not write now: the script
#' it runs under Rscript (D-109, report 14 section 2.1.2) or the notebook open in its Jupyter
#' kernel (IC-50)
#' @noRd
doc_edit_queued = function(path, kind) {
  why = if (identical(kind, "deferred")) {
    paste0(doc_rel(path), " is the script this R process runs under Rscript; gptr writes it only ",
           "when the run ends, so it cannot be edited now.")
  } else {
    paste0(doc_rel(path), " is the notebook open in this Jupyter kernel; gptr never writes an ",
           "open notebook, so it cannot be edited now.")
  }
  gptr_tool_result(paste(why, "Leave the earlier block as it is."),
                   details = list(path = path, document = TRUE), is_error = TRUE)
}

#' doc.edit: an `edit` of the session's bound document goes through the registered edit tool
#' (the service answers NULL while that tool runs, so it is not re-entered), refuses to change
#' a block the user edited by hand (before the edit when its old text names the block; after it,
#' by restoring the text, when the tool matched loosely), and refreshes the headers of the blocks
#' it changed; NULL for any other file (contract 7.0, 7.10) and for a bound notebook that is not
#' open (the edit tool writes it). A bound script this process runs under Rscript or a bound
#' notebook open in its Jupyter kernel is never edited: an error result, never NULL, which would
#' let the edit tool write it (D-109, IC-50). The notebook of an until loop is edited by its cells'
#' source text, open or not (D-423).
#' @noRd
doc_edit_service = function(path, edits, session) {
  st = doc_state()
  if (isTRUE(st$in_edit)) return(NULL)
  if (!rlang::is_string(path) || !nzchar(path)) return(NULL)
  full = path_norm(path)
  lp = if (!is.null(session)) session_live(session)$run$opts$loop
  if (identical(lp$format, "ipynb") && identical(path_key(lp$path), path_key(full))) {
    return(loop_nb_edit(full, edits))
  }
  site = doc_site_service(session)
  if (is.null(site) || !identical(path_key(site$path), path_key(full)) || !file.exists(full)) {
    return(NULL)
  }
  kind = doc_queue_kind(full)
  if (!is.null(kind)) return(doc_edit_queued(full, kind))
  if (identical(site$format, "ipynb")) return(NULL)
  spec = registry_get("tool", "edit")
  if (is.null(spec) || !is.function(spec$execute)) return(NULL)
  before = tryCatch(doc_read(full), error = function(e) NULL)
  if (is.null(before)) return(NULL)
  blocks = doc_find_blocks(before$lines)
  mine = doc_hand_edited(before$lines, blocks)
  hit = intersect(doc_edit_blocks(before$lines, blocks, edits), mine)
  if (length(hit)) return(doc_edit_refused(full, hit[1L]))
  st$in_edit = TRUE
  on.exit({
    st$in_edit = FALSE
  }, add = TRUE)
  ctx = if (is.null(session)) NULL else session_live(session)$ctx
  res = spec$execute(list(path = path, edits = edits), ctx)
  if (isTRUE(res$is_error)) return(res)
  after = doc_read(full)
  moved = mine[vapply(mine, function(id) {
    !identical(doc_block_get("r", after$lines, id)$body, doc_block_get("r", before$lines, id)$body)
  }, NA)]
  if (length(moved)) {
    doc_write(after, before$lines)
    return(doc_edit_refused(full, moved[1L]))
  }
  new = doc_refresh_headers(after$lines, blocks, before$lines)
  if (!identical(new, after$lines)) doc_write(after, new)
  res
}

#' One-line summary of a System 1 vector (contract 11.5): `gptr_decision: 14 TRUE / 6 FALSE
#' (jev-1.13.0, 2026-09-29)`, `gptr_choice: liver 8, lung 5, other 2 (...)`, `gptr_score: mean
#' 1.4 (...)`
#' @noRd
doc_s1_summary = function(x) {
  meta = attr(x, "meta") %||% list()
  tail = paste0(" (", meta$model %||% "unknown", ", ",
                 meta$date %||% with_calendar_preserved(format(Sys.Date())), ")")
  v = unclass(x)
  attributes(v) = NULL
  if (inherits(x, "gptr_decision")) {
    parts = c(paste(sum(v %in% TRUE), "TRUE"), paste(sum(v %in% FALSE), "FALSE"))
    if (any(is.na(v))) parts = c(parts, paste(sum(is.na(v)), "NA"))
    return(paste0("gptr_decision: ", paste(parts, collapse = " / "), tail))
  }
  if (inherits(x, "gptr_choice")) {
    tab = table(as.character(v), useNA = "ifany")
    ord = order(-as.integer(tab), names(tab), method = "radix")
    items = paste(names(tab)[ord], as.integer(tab)[ord])
    return(paste0("gptr_choice: ", paste(items, collapse = ", "), tail))
  }
  if (inherits(x, "gptr_score")) {
    num = as.numeric(v)
    m = if (all(is.na(num))) "NA" else format(signif(mean(num, na.rm = TRUE), 3L))
    return(paste0("gptr_score: mean ", m, tail))
  }
  paste0(class(x)[1L], ": ", length(v), " values", tail)
}

#' doc.s1_block: the one-line block of a top-level System 1 call (contract 11.5), redacted with
#' the persist profile (free-text choice levels reach it; IC-74); nothing in replay mode, for
#' nested calls, for calls in no document or with `.opts$record = FALSE`. Invisibly TRUE when the
#' block was shown, as a notebook's pending block is in the cell output (doc_pending_add())
#' @noRd
doc_s1_block_service = function(call, summary) {
  if (isFALSE(call$args$opts$record) || !is.null(run_current()) ||
      identical(replay_mode(call$args$replay), "replay")) {
    return(invisible(FALSE))
  }
  site = tryCatch(doc_locate(call), error = function(e) NULL)
  if (is.null(site) || !isTRUE(site$top_level) || is.null(site$stmt) || isTRUE(site$console)) {
    return(invisible(FALSE))
  }
  txt = if (inherits(summary, "gptr_s1")) doc_s1_summary(summary) else as.character(summary)[1L]
  meta = attr(summary, "meta") %||% list()
  header = list(model = meta$model %||% "unknown",
                date = meta$date %||% with_calendar_preserved(format(Sys.Date())),
                prompt = site$prompt_hash, args = site$args_hash)
  if (!is.null(site$block)) {
    site$block_id = site$block$id
    site$regenerate = TRUE
  }
  line = redact(paste0("#> ", doc_one_line(txt)), "persist")
  res = tryCatch(doc_upsert(site, structure(line, header = header)),
                 error = function(e) {
                   registry_diagnostic("builtin:documents", "doc.s1_block", class(e)[1L],
                                       conditionMessage(e))
                   NULL
                 })
  invisible(identical(res$backend, "pending") &&
              isTRUE(res$action %in% c("insert", "replace", "stale-regenerate")))
}

#' doc.replay: the replayed team or fan-out session of a fresh (or undone) block, else NULL with
#' `call$doc` set when the statement may be recorded (IC-47; called by the team and fanout
#' routes, which run before `document`, so the service recovers a dead process's deferred writes
#' for the document first, as the route does: doc_touch(), IC-51). An undone block is skipped as
#' the route skips one (the notice, zero requests, logged "skipped"); its zero-request replayed
#' session is still returned, because NULL would make the team or fan-out route run the
#' statement live.
#' @noRd
doc_replay_service = function(call) {
  if (!is.null(run_current())) return(NULL)
  top = function(s) {
    !is.null(s) && !is.null(s$path) && isTRUE(s$top_level) && !is.null(s$stmt) &&
      !isTRUE(s$console)
  }
  site = tryCatch(doc_locate(call), error = function(e) NULL)
  if (!top(site)) return(NULL)
  site = doc_touch(call, site, "doc.replay", top)
  mode = replay_mode(call$args$replay)
  decision = if (is.null(site$block)) "record" else
    doc_decide(site, site$prompt_hash, site$args_hash, mode)
  if (identical(decision, "replay")) return(doc_replay_team(call, site, mode))
  if (identical(decision, "skip")) {
    team = doc_replay_team(call, site, mode)
    doc_skip_undone(site)
    return(team)
  }
  if (identical(decision, "regenerate")) site = doc_skip_old(site)
  doc_keep(call, if (decision %in% c("record", "regenerate")) site, mode)
  NULL
}

# ---- coaching calls and harness definitions (P29; 08 section 3.6) ------------------------------

#' The items of a plain-data value as R code: text through doc_str_literal() (never a raw
#' string), numbers and logicals as R reads them back, lists through doc_r_code(), each item
#' `name = ` prefixed where named. NULL when the value holds anything else (a function, an
#' environment, a value with attributes other than names).
#' @noRd
doc_r_items = function(x, depth = 0L) {
  nms = names(x)
  if (depth > 32L || length(setdiff(names(attributes(x)), "names")) || anyNA(nms)) return(NULL)
  if (!length(x)) return(character())
  items = if (is.list(x)) {
    lapply(x, doc_r_code, depth = depth + 1L)
  } else if (is.character(x)) {
    as.list(doc_str_literal(x))
  } else if (is.logical(x) || is.numeric(x)) {
    lapply(unname(x), deparse, control = c("keepInteger", "digits17", "keepNA"))
  }
  if (is.null(items) || any(vapply(items, is.null, NA))) return(NULL)
  items = unlist(items)
  if (is.null(nms)) return(items)
  key = ifelse(make.names(nms) == nms, nms, doc_str_literal(nms))
  ifelse(nzchar(nms), paste0(key, " = ", items), items)
}

#' A plain-data value as one R expression (`list(...)`, `c(...)` or a literal; doc_r_items()),
#' or NULL when it is not plain data
#' @noRd
doc_r_code = function(x, depth = 0L) {
  if (is.null(x)) return("NULL")
  items = doc_r_items(x, depth)
  if (is.null(items)) return(NULL)
  if (!is.list(x) && length(x) == 1L && is.null(names(x))) return(items)
  paste0(if (is.list(x)) "list(" else "c(", paste(items, collapse = ", "), ")")
}

#' A value with every text redacted with the persist profile
#' @noRd
doc_redact_text = function(x) {
  rapply(list(x), function(s) redact(s, "persist"), classes = "character", how = "replace")[[1L]]
}

#' The value of a parsed literal (08 section 3.6, replay step 2): NULL, one text, number or
#' logical, and `list()` or `c()` of literals, named or not. Anything else signals an error;
#' nothing is evaluated (as doc_unquote() reads strings) and text passes as_utf8().
#' @noRd
doc_coach_value = function(e, depth = 0L) {
  if (is.null(e)) return(NULL)
  if ((is.character(e) || is.numeric(e) || is.logical(e)) && length(e) == 1L) {
    return(if (is.character(e)) as_utf8(e) else e)
  }
  if (depth > 32L || !is.call(e) || !is.symbol(e[[1L]]) ||
      !as.character(e[[1L]]) %in% c("list", "c")) {
    stop("not a literal")
  }
  args = as.list(e)[-1L]
  vals = lapply(args, doc_coach_value, depth = depth + 1L)
  names(vals) = names(args)
  if (identical(e[[1L]], as.name("list"))) vals else do.call(c, vals)
}

#' The parts of an assignment `<name> = <value>` or `<name> <- <value>`: list(name, value), else
#' NULL
#' @noRd
doc_assign_parts = function(e) {
  ok = is.call(e) && length(e) == 3L && is.symbol(e[[1L]]) &&
    as.character(e[[1L]]) %in% c("=", paste0("<", "-")) && is.symbol(e[[2L]])
  if (ok) list(name = as.character(e[[2L]]), value = e[[3L]])
}

#' A coach block body read without evaluating it (08 section 3.6, replay steps 1 and 2): exactly
#' one `<name> = gptr::gptr_tailor(<start>)` or `<name> = gptr::gptr_tailor(<start>, coaching =
#' <literal>)`, `gptr_tailor` also unqualified (as written before FIX-37), gives list(name, start,
#' coaching) with `start` the starting harness as written: a name or `gptr::peter`; else NULL
#' @noRd
doc_coach_walk = function(body) {
  tryCatch({
    ex = doc_parse_text(body, keep_source = FALSE)
    a = if (length(ex) == 1L) doc_assign_parts(ex[[1L]])
    rhs = a$value
    nms = names(rhs) %||% rep("", length(rhs))
    start = if (is.call(rhs) && length(rhs) %in% 2:3) rhs[[2L]]
    ok = is.call(rhs) && deparse(rhs[[1L]]) %in% c("gptr_tailor", "gptr::gptr_tailor") &&
      ((is.symbol(start) && nzchar(as.character(start))) || identical(start, quote(gptr::peter))) &&
      !nzchar(nms[2L]) && (length(rhs) == 2L || identical(nms[3L], "coaching"))
    if (!ok) NULL else list(name = a$name, start = start,
                            coaching = if (length(rhs) == 3L) doc_coach_value(rhs[[3L]]))
  }, error = function(e) NULL)
}

#' The coaching normalised by coaching_validate() (gptr-tailor.R, a higher layer, so found at
#' call time); an error of class `coaching` when it is invalid
#' @noRd
doc_coach_valid = function(coaching) ns_fun("coaching_validate")(coaching)

#' The coaching hash of coaching_hash() (gptr-tailor.R, found at call time)
#' @noRd
doc_coach_hash = function(coaching) ns_fun("coaching_hash")(coaching)

#' The assignment that rebuilds a harness from its starting harness `start` and `coaching` (NULL:
#' the starting harness's own), every text written by doc_str_literal() and redacted with the
#' persist profile; NULL with a notice unless the text parses back to exactly that assignment and,
#' with coaching, to the coaching hash `hash` (08 section 3.6, safe writing). It calls
#' `gptr::gptr_tailor()`, and `gptr::peter` for the start `peter`, so a script that calls gptr
#' only through `gptr::` runs it.
#' @noRd
doc_coaching_code = function(name, start, coaching, hash) {
  from = if (identical(start, "peter")) quote(gptr::peter) else as.name(start)
  head = paste0(deparse(as.name(name), backtick = TRUE), " = gptr::gptr_tailor(",
                deparse(from, backtick = TRUE))
  items = if (!is.null(coaching)) doc_r_items(doc_redact_text(coaching))
  code = if (is.null(coaching)) {
    paste0(head, ")")
  } else if (length(items)) {
    c(paste0(head, ", coaching = list("),
      paste0("  ", items, c(rep(",", length(items) - 1L), "))")))
  }
  w = if (!is.null(code)) doc_coach_walk(code)
  back = if (!is.null(w$coaching)) {
    tryCatch(doc_coach_hash(doc_coach_valid(w$coaching)), error = function(e) NA_character_)
  }
  if (!is.null(w) && identical(w$name, name) && identical(w$start, from) &&
      (is.null(coaching) || identical(back, hash))) {
    return(code)
  }
  gptr_inform(paste0("gptr did not record the coaching of ", name, ": its text does not read ",
                     "back as the same coaching."), "notice")
  NULL
}

#' The starting harness a coaching call names: "peter" when `harness` is missing, the name it
#' gives, else NULL (such a call is not recorded, 08 section 3.6)
#' @noRd
doc_coach_start = function(call0) {
  args = as.list(call0)[-1L]
  k = match("harness", names(args) %||% character())
  if (is.na(k)) return("peter")
  h = args[[k]]
  if (is.symbol(h) && nzchar(as.character(h))) as.character(h)
}

#' The name a coaching call's statement assigns, when the statement is exactly `<name> =
#' gptr_coach(...)` or `<name> <- gptr_coach(...)` for this call (08 section 3.6); else NULL
#' @noRd
doc_coach_target = function(site, call) {
  text = doc_read(site$path)$lines
  loc = doc_format_get(site$format)$locate(text, site)
  hit = loc$hit
  if (is.null(hit) || !isTRUE(loc$top_level)) return(NULL)
  if (identical(site$format, "ipynb")) {
    text = nb_cell_lines(nb_parse(text)[["cells"]][[loc$stmt[1L]]])
  }
  ex = tryCatch(doc_parse_text(text[hit$stmt1:hit$stmt2], keep_source = FALSE),
                error = function(e) NULL)
  a = if (length(ex) == 1L) doc_assign_parts(ex[[1L]])
  if (!is.null(a) && identical(doc_call_norm(a$value), doc_call_norm(call$sys_call))) a$name
}

#' The harness a coach block defines (08 section 3.6, replay), with no model, key or process: its
#' body read by doc_coach_walk(), the coaching validated, and the starting harness it names found
#' as R finds it from the caller's frame. A body that is not literal coaching gives the call's
#' starting harness with a notice; the body's own code then defines the result when it runs, as
#' all recorded code does.
#' @noRd
doc_coach_replay = function(site, call) {
  id = site$block$id
  w = doc_coach_walk(doc_block_get(site$format, doc_read(site$path)$lines, id)$body)
  coaching = tryCatch(if (!is.null(w$coaching)) doc_coach_valid(w$coaching),
                      gptr_error = function(e) e)
  doc_source_log(site$path, id, "replayed")
  if (is.null(w) || inherits(coaching, "error")) {
    gptr_inform(paste0("Block ", id, " of ", doc_rel(site$path), " is not literal coaching: ",
                       "gptr_coach() returned the starting harness, and the block's code defines ",
                       "the result."), "notice")
    return(get(sub(":[^:]*$", "", site$harness), envir = call$envir, mode = "function"))
  }
  start = if (is.symbol(w$start)) {
    get(as.character(w$start), envir = call$envir, mode = "function")
  } else {
    eval(w$start, baseenv())
  }
  tailor = ns_fun("gptr_tailor")
  if (is.null(coaching)) tailor(start) else tailor(start, coaching = coaching)
}

#' doc.coach (contract IC-87; 08 section 3.6): the document decision for a coaching call, which
#' gptr_coach() asks before anything else. `call` is a call record built as the gateway builds
#' peter()'s (call_new()): `prompt`, `template` (the literal as written, NULL when computed),
#' `interp`, `context`, `sys_call` and `nframe` (gptr_coach()'s own sys.call() and sys.nframe()),
#' `envir` (the caller's frame, where the starting harness is found), `args` with `replay` and
#' `opts` (`.opts`, of which `record` is read), `start_hash`, the coaching hash of the starting
#' harness, and `offline`, TRUE when every model of the call is offline. Returns
#' list(action, site, harness) with action:
#' - "replay": a fresh block; `harness` is the harness it builds;
#' - "ask": a stale block under auto while a person can answer: coach again (then record at
#'   `site`) only after a yes, else return `harness`, the block's;
#' - "record": coach, then pass `site` to doc.coach_block;
#' - "none": coach without recording (a statement of another shape says why, once).
#' Under replay, a recordable call without a fresh block signals not_recorded or stale_block, except
#' an offline call without a block, which runs, as offline models answer peter() under replay.
#' @noRd
doc_coach_service = function(call) {
  out = function(action, site = NULL, harness = NULL) {
    list(action = action, site = site, harness = harness)
  }
  if (!is.null(run_current())) return(out("none"))
  mode = replay_mode(call$args$replay)
  start = doc_coach_start(doc_call_norm(call$sys_call))
  call$start = paste0(start %||% "", ":", call$start_hash %||% "")
  site = tryCatch(doc_locate(call), error = function(e) NULL)
  if (is.null(site$path)) return(out("none"))
  if (isTRUE(site$console)) {
    if (!doc_console_may_record(call) || !doc_consent_possible(site$path)) return(out("none"))
    return(out("record", site))
  }
  top = function(s) isTRUE(s$top_level) && !is.null(s$stmt)
  if (!top(site)) return(out("none"))
  site = doc_touch(call, site, "doc.coach", top)
  site$name = doc_coach_target(site, call)
  if (is.null(site$name) || is.null(start)) {
    gptr_inform(paste0("gptr did not record a gptr_coach() call in ", doc_rel(site$path), ": a ",
                       "coaching call is recorded only as `<name> = gptr_coach(...)`, with ",
                       "`harness` missing or a name."), "notice",
                .once = paste0("doc_coach_shape:", path_key(site$path)))
    return(out("none"))
  }
  if (is.null(site$block) && identical(mode, "replay") && isTRUE(call$offline)) return(out("none"))
  decision = doc_decide(site, site$prompt_hash, site$args_hash, mode)
  if (decision %in% c("replay", "ask")) {
    if (identical(decision, "ask")) site = doc_skip_old(site)
    return(out(decision, site, doc_coach_replay(site, call)))
  }
  if (identical(decision, "skip")) return(out("none"))
  if (identical(decision, "regenerate")) site = doc_skip_old(site)
  doc_keep(call, site, mode)
  if (is.null(call$doc)) out("none") else out("record", call$doc)
}

#' doc.coach_block (contract IC-87; 08 section 3.6): record the result `harness` of a coaching
#' call at doc.coach's `site` and return the harness the recorded text defines (the one given,
#' unless a process-wide `document_write` hook patched the block). `record` holds what the block
#' shows besides the coaching: `model` and `coach` (the run and coach models), `tokens` (input and
#' output), `cost`, `runs` (one line per run, as gptr_coach() prints them) and `decision` (one
#' line). A document gets a block of kind `coach` (no session, so no S2 answer) whose body is the
#' one assignment of doc_coaching_code(), then `## Run` lines and a `## Decision:` line; a console
#' transcript gets the harness's definition (doc_harness_def()).
#' @noRd
doc_coach_block_service = function(site, harness, record) {
  spec = attr(harness, "gptr_harness", exact = TRUE)
  if (isTRUE(site$console)) {
    def = doc_harness_def(spec)
    if (!is.null(def)) doc_transcript_define(site$path, def)
    return(harness)
  }
  hash = doc_coach_hash(spec$coaching)
  start = sub(":[^:]*$", "", site$harness)
  kept = !identical(hash, doc_coaching_of(site$harness))
  code = doc_coaching_code(site$name, start, if (kept) spec$coaching, hash)
  if (is.null(code)) return(harness)
  runs = vapply(as.character(record$runs), doc_one_line, "", USE.NAMES = FALSE)
  body = c(code, redact(c(paste0("## Run ", runs),
                          paste0("## Decision: ", doc_one_line(record$decision))), "persist"))
  header = doc_header_common(site, 1L, record$model)
  tokens = record$tokens
  if (is.numeric(tokens) && length(tokens) == 2L && !anyNA(tokens)) {
    header$tokens = sprintf("%.0f/%.0f", tokens[1L], tokens[2L])
  }
  if (is.numeric(record$cost) && length(record$cost) == 1L && !is.na(record$cost)) {
    header$cost = format(round(record$cost, 4L), scientific = FALSE)
  }
  header = c(header, list(kind = "coach", harness = paste0(site$name, ":", hash),
                          start = site$harness, coach = record$coach,
                          gptr = as.character(utils::packageVersion("gptr"))))
  res = doc_upsert(site, structure(body, header = header))
  if (is.null(res$sha) || identical(res$sha, doc_body_sha(body))) return(harness)
  queued = doc_state()$docs[[path_key(site$path)]]$upserts
  ids = vapply(queued, function(u) u$block_id, "")
  written = if (res$block_id %in% ids) {
    as.character(queued[[match(res$block_id, ids)]]$lines)
  } else {
    doc_block_get(site$format, doc_read(site$path)$lines, res$block_id)$body
  }
  w = doc_coach_walk(written)
  if (is.null(w$coaching)) return(harness)
  ns_fun("gptr_tailor")(harness, coaching = doc_coach_valid(w$coaching))
}

#' The definition a console transcript gives a harness the first time it is coached or called (08
#' section 3.6): `h_<id> = gptr_tailor(peter, <fixed arguments>, rules = list(...),
#' coaching = list(...))` through doc_r_code(), its text redacted with the persist profile; fixed
#' arguments that are not plain data (functions) are named by a flag line instead. list(head,
#' define), NULL when the person's rules or the coaching are not plain data.
#' @noRd
doc_harness_def = function(spec) {
  head = paste0("h_", gsub("[^0-9A-Za-z]", "", spec$id %||% ""))
  args = lapply(as.list(spec$args), doc_redact_text)
  plain = !vapply(args, function(a) is.null(doc_r_code(a)), NA)
  data = Filter(Negate(is.null), list(rules = spec$rules, coaching = spec$coaching))
  code = lapply(data, function(x) doc_r_code(doc_redact_text(x)))
  if (any(vapply(code, is.null, NA))) return(NULL)
  flag = if (!all(plain)) {
    paste0("# gptr: ", head, " needs fixed arguments that are not recorded: ",
           paste(names(args)[!plain], collapse = ", "))
  }
  items = c("peter", doc_r_items(args[plain]),
            if (length(code)) paste0(names(code), " = ", unlist(code)))
  list(head = head, define = c(flag, paste0(head, " = gptr_tailor(",
                                            paste(items, collapse = ", "), ")")))
}

#' The definition of the harness a call ran (its `gptr_harness` attribute's name, looked up where
#' the call was made) for a console transcript, with the `harness=` its blocks carry (`key`, under
#' the definition's name); NULL for a peter() call
#' @noRd
doc_console_harness = function(call) {
  h = doc_harness_attr(call)
  if (is.null(h) || !is.environment(call$envir)) return(NULL)
  f = tryCatch(get0(h$fn, envir = call$envir, mode = "function"), error = function(e) NULL)
  def = if (inherits(f, "gptr_harness")) doc_harness_def(attr(f, "gptr_harness", exact = TRUE))
  if (!is.null(def)) def$key = paste0(def$head, ":", h$hash)
  def
}

#' Append a harness's definition `def` (doc_harness_def()) to a console transcript, once: not
#' when the transcript already defines its `h_<id>`
#' @noRd
doc_transcript_define = function(path, def, session = NULL) {
  text = tryCatch(doc_read(path)$lines, error = function(e) character())
  if (any(startsWith(text, paste0(def$head, " = ")))) return(invisible(FALSE))
  doc_transcript_append(path, c("", def$define), session)
}

# ---- hooks --------------------------------------------------------------------------------------

#' agent_end: write the block of a settled top-level run whose run options carry a document site
#' (contract 7.15). A script document records only runs that ended `idle`; a console transcript,
#' the history of what happened, records every settled run, one that did not end `idle` with a
#' last `## Run: <status>` line and no cached answer (IC-49), after the definition of the harness
#' a harness call ran, the first time (08 section 3.6)
#' @noRd
doc_on_agent_end = function(event, ctx) {
  site = event$doc
  s = ctx$session
  on.exit(doc_console_held(s), add = TRUE)
  if (is.null(site) || is.null(site$path) || is.null(s)) return(NULL)
  status = event$status %||% "idle"
  if (!identical(status, "idle") && !isTRUE(site$console)) return(NULL)
  d = session_data(s)
  if (isTRUE(site$console)) {
    site$session_id = d$id
    site$session_file = if (doc_kept(d$file)) doc_rel(d$file)
    site = doc_console_ran(s, site)
  }
  turn = if (d$kind %in% c("team", "fanout")) 1L else as.integer(event$turns %||% d$turns)
  if (!is.null(site$define)) doc_transcript_define(site$path, site, s)
  lines = doc_block_lines(s, turn, site, site$ordinal %||% 1L)
  if (!identical(status, "idle")) {
    lines[length(lines) + 1L] = paste0("## Run: ", status)
    attr(lines, "answer") = NA_character_
  }
  res = doc_upsert(site, lines, block_id = site$block_id)
  doc_used_early(site, res$block_id, lines, doc_created(attr(lines, "header")$created))
  NULL
}

#' The model reference (`provider/id[:thinking]`, a router without its level) and mode a console
#' turn ended with (`ran_with`), and those its session's previous turn in the same transcript
#' recorded on its `gptr.doc_block` entry (`ran_before`, NULL when none), which
#' doc_console_statement() compares (D-265)
#' @noRd
doc_console_ran = function(s, site) {
  d = session_data(s)
  th = d$thinking
  site$ran_with = c(model = if (is.null(th) || startsWith(d$model, "router:")) d$model else
    paste0(d$model, ":", th), mode = d$mode)
  rel = doc_rel(site$path)
  prev = Find(function(e) {
    identical(e$custom_type, "gptr.doc_block") && identical(e$data[["doc"]], rel) &&
      rlang::is_string(e$data[["model"]]) && rlang::is_string(e$data[["mode"]])
  }, doc_path_entries(s), right = TRUE)
  site$ran_before = if (!is.null(prev)) c(model = prev$data[["model"]], mode = prev$data[["mode"]])
  site
}

#' Ancestors (inclusive) of an entry id in a list of entries
#' @noRd
doc_ancestors = function(ents, id) {
  ids = vapply(ents, function(e) as.character(e$id %||% NA_character_), "")
  parents = vapply(ents, function(e) as.character(e$parent_id %||% NA_character_), "")
  out = character()
  cur = id
  while (length(cur) == 1L && !is.na(cur) && nzchar(cur) && !(cur %in% out)) {
    k = match(cur, ids)
    if (is.na(k)) break
    out = c(out, cur)
    cur = parents[k]
  }
  out
}

#' session_tree: the blocks of turns a rewind abandoned become inert, the blocks of turns a redo
#' brings back become live again, and console transcripts get a `# /rewind` line (G7 3.8, 4.4)
#' and switch their direct R lines off or back on (doc_transcript_rescan()).
#' Only records that wrote a live block choose blocks: the hook's own `undone` entries sit under
#' the rewind target (P16 appends there), so a later branch from that target holds them, and
#' entering that branch must not revive the block its turn never wrote. A block that such a record
#' on the target's path still holds stays live: the hook's own `replace` entries of a redo sit
#' under its target too, so the next /redo, which leaves that branch for one that holds the
#' block's own record, must not make it inert.
#' The `gptr.doc_block` entries it appends keep the format the block was recorded with; their
#' backend is `transcript` for a console transcript block, `deferred` or `pending` for the script
#' this process runs under Rscript or the notebook open in its Jupyter kernel (doc_set_inert()
#' changes their queued blocks, written at exit or by gptr_doc(path, sync = TRUE)), else `file`
#' (doc_set_inert() writes the file itself).
#' @noRd
doc_on_session_tree = function(event, ctx) {
  s = ctx$session
  if (is.null(s)) return(NULL)
  ents = session_data(s)$entries
  from = doc_ancestors(ents, event$from)
  to = doc_ancestors(ents, event$to)
  recs = Filter(function(e) {
    identical(e$type, "custom") && identical(e$custom_type, "gptr.doc_block") &&
      is.list(e$data)
  }, ents)
  field = function(e, name) {
    v = e$data[[name]]
    if (rlang::is_string(v)) v else ""
  }
  pick = function(ids) {
    Filter(function(e) e$id %in% ids && !identical(field(e, "action"), "undone"), recs)
  }
  mark = function(chosen, inert) {
    docs = unique(vapply(chosen, field, "", name = "doc"))
    for (doc in docs[nzchar(docs)]) {
      mine = Filter(function(e) identical(field(e, "doc"), doc), chosen)
      blocks = unique(vapply(mine, field, "", name = "block"))
      blocks = blocks[nzchar(blocks)]
      tr = any(vapply(mine, function(e) identical(field(e, "backend"), "transcript"), NA))
      fmt = field(mine[[1L]], "format")
      if (!nzchar(fmt)) fmt = doc_format_of(doc) %||% "r"
      path = doc_abs(doc)
      backend = if (tr) "transcript" else doc_queue_kind(path) %||% "file"
      if (length(blocks) &&
          doc_set_inert(path, blocks, inert = inert, session = s,
                        transcript = if (tr) TRUE else NULL)) {
        for (b in blocks) {
          session_append(s, list(type = "custom", custom_type = "gptr.doc_block", data = list(
            doc = doc, format = fmt, block = b, action = if (inert) "undone" else "replace",
            backend = backend)))
        }
      }
    }
  }
  key = function(es) vapply(es, function(e) paste0(field(e, "doc"), "\n", field(e, "block")), "")
  gone = pick(setdiff(from, to))
  mark(gone[!key(gone) %in% key(pick(to))], TRUE)
  mark(pick(setdiff(to, from)), FALSE)
  rep = as.character(event$report %||% character())
  bad = sum(grepl(": (not |conflict|failed)", rep))
  n = length(rep) - bad
  # a console line (doc_re_entry), so it ends a direct R line's section
  note = paste0("# /rewind: ", n, if (n == 1L) " item" else " items", " restored or removed, ",
                bad, " not restored")
  tdocs = unique(vapply(Filter(function(e) identical(field(e, "backend"), "transcript"), recs),
                        field, "", name = "doc"))
  for (doc in tdocs[nzchar(tdocs)]) {
    doc_transcript_append(doc_abs(doc), note, session = s)
    doc_transcript_rescan(doc_abs(doc), s)
  }
  NULL
}

#' console:direct (P14, after the line ran): a direct R line (`!expr`) of the console enters the
#' transcript under `# direct R (no model)` with its printed output as `#>` lines (IC-49,
#' contract 11.5 transcript row), the header naming what it created (`created=`) and its code as
#' doc_direct_code() records it, its lines as the evaluator reads them, without carriage returns
#' (doc_split_lines()). A line whose `status` is not "ok" (an error, interrupt or
#' timeout; no status is a line that ran) is kept inert (`#~ `, no output) under
#' `# direct R (no model; <status>)`, so the transcript still re-sources as one session (IC-49)
#' and an interrupted computation does not run again; one that says how many expressions ran
#' (`n_done`, served R, D-373) records those as a line that ran (doc_ran_part())
#' @noRd
doc_on_console_direct = function(event, ctx) {
  data = event$data %||% list()
  code = as_utf8(paste(as.character(data$code %||% character()), collapse = "\n"))
  if (!length(code) || !nzchar(trimws(code))) return(NULL)
  st = data$status
  part = if (!is.null(data$n_done)) doc_ran_part(list(code = code, n_done = data$n_done))
  if (!is.null(part)) {
    code = part$code
    st = part$status
  }
  code = doc_direct_code(doc_split_lines(code))
  created = as_utf8(as.character(data$created %||% character()))
  ok = is.null(st) || identical(st, "ok")
  lines = if (ok) {
    c("", doc_direct_header(NULL, created), code)
  } else {
    named = rlang::is_string(st) && grepl("^[a-z_]{1,20}\\z", st, perl = TRUE)
    c("", doc_direct_header(if (named) st else "failed", created), paste0("#~ ", code))
  }
  doc_console_append(lines, ctx$session,
                     if (ok) doc_output_lines(as.character(data$output %||% character())))
}

# a direct R line's header (doc_direct_header()): its reason and its key=value pairs
doc_re_direct = "^# direct R \\(no model(?:; (.*?))?\\)(?: (.*))?$"
# the first line of what the console appends after a direct R line (another one, a command
# `# /<name> ...`, a session header, a turn's statement or block, a harness's definition or its
# flag line, doc_harness_def()), which ends that line's section
doc_re_entry = paste0("^(# (direct R \\(|/[^[:space:]/]+( |$)|gptr session |machine log: |",
                      ">>> gptr:|gptr: h_[0-9A-Za-z]+ )|h_[0-9A-Za-z]+ = gptr_tailor\\(|",
                      substring(doc_re_console, 2L), ")")

#' The lines of a direct R line's code as a transcript records them: a comment line that reads as
#' the first line of another entry (doc_re_entry), such as `# /tmp is scratch`, so the line's
#' section runs on past it (doc_direct_switch()), or as a block marker, so the markers stay well
#' formed, gets one more `#` (doc_comment_escape()). R reads the same code; a line inside a string
#' is kept as it is.
#' @noRd
doc_direct_code = function(code) {
  doc_comment_escape(code, c(doc_re_entry, doc_re_open, doc_re_close))
}

#' The header of a direct R line: `# direct R (no model)`, `; <reason>` inside the parentheses (a
#' status, `uses undone <names>` with control, bidi and zero-width characters written `<U+XXXX>`),
#' then `created=<names>` when it created any
#' @noRd
doc_direct_header = function(reason = NULL, created = character()) {
  # a name holding a comma would read back as two (doc_created()): it is left out
  created = created[!grepl(",", created, fixed = TRUE)]
  kv = if (length(created)) {
    paste0(" ", doc_format_kv(list(created = paste(created, collapse = ","))))
  }
  paste0("# direct R (no model", if (length(reason)) paste0("; ", reason), ")", kv)
}

#' The names of a `created=` value
#' @noRd
doc_created = function(value) {
  if (!rlang::is_string(value)) return(character())
  x = strsplit(value, ",", fixed = TRUE)[[1L]]
  x[nzchar(x)]
}

#' A console transcript's direct R lines switched off or back on (IC-49, D-264): read top to
#' bottom, each block and direct R line makes the names of its `created=` key, on or off (an
#' undone block; a line that failed or is switched off), and a direct R line also the names its
#' top-level `name = value` expressions assign; a direct R line that uses a name (by all.names(),
#' of such an expression its value only) whose last maker is off, other than one it made before
#' in the line, is switched off, every line under its header prefixed `#~ `, and comes back on when
#' no such name is left. Returns list(lines, changed), `changed` holding list(line, on, names) per
#' header switched.
#' @noRd
doc_direct_switch = function(lines) {
  blocks = doc_find_blocks(lines)
  inside = logical(length(lines))
  for (k in seq_len(nrow(blocks))) inside[blocks$start[k]:blocks$end[k]] = TRUE
  m = regmatches(lines, regexec(doc_re_direct, lines, perl = TRUE))
  heads = which(lengths(m) > 0L & !inside)
  entry = inside | grepl(doc_re_entry, lines, perl = TRUE)
  made = logical()
  changed = list()
  for (i in sort(c(blocks$start, heads))) {
    k = match(i, blocks$start)
    if (!is.na(k)) {
      h = blocks$header[[k]]
      made[doc_created(h$created)] = !identical(h$status, "undone")
      next
    }
    created = doc_created(doc_parse_kv(m[[i]][3L])$created)
    reason = m[[i]][2L]
    off = startsWith(reason, "uses undone ")
    if (nzchar(reason) && !off) {
      made[created] = FALSE
      next
    }
    end = i
    while (end < length(lines) && !entry[end + 1L]) end = end + 1L
    while (end > i && !nzchar(trimws(lines[end]))) end = end - 1L
    seg = seq_len(end - i) + i
    raw = if (off) sub("^#~ ", "", lines[seg]) else lines[seg]
    exprs = tryCatch(doc_parse_text(raw[!startsWith(raw, "#>")], keep_source = FALSE),
                     error = function(e) NULL)
    # a top-level `name = value` makes `name` and reads only its value
    mine = created
    uses = character()
    for (ex in as.list(exprs)) {
      set = is.call(ex) && length(ex) == 3L && is.symbol(ex[[2L]]) &&
        (identical(ex[[1L]], as.name("=")) || identical(ex[[1L]], as.name("<-")))
      uses = c(uses, setdiff(as_utf8(all.names(if (set) ex[[3L]] else ex)), mine))
      if (set) mine = c(mine, as_utf8(as.character(ex[[2L]])))
    }
    bad = intersect(uses, names(made)[!made])
    on = !length(bad)
    # a `)` in a name would end the reason early, so the rest would read as the header's keys
    shown = gsub(")", "<U+0029>", ui_escape(bad), fixed = TRUE)
    new = c(doc_direct_header(if (!on) paste("uses undone", paste(shown, collapse = ", ")),
                              created),
            if (on) raw else ifelse(nzchar(raw), paste0("#~ ", raw), raw))
    if (!identical(new, lines[c(i, seg)])) {
      lines[c(i, seg)] = new
      changed[[length(changed) + 1L]] = list(line = i, on = on, names = bad)
    }
    made[mine] = on
  }
  list(lines = lines, changed = changed)
}

#' Rescan a console transcript after an undo, redo or retry and after each direct R line it gets
#' (doc_direct_switch()), under write consent and the `document_write` event (kind "inert"), and
#' say which lines it switched; invisibly the switches, NULL when none
#' @noRd
doc_transcript_rescan = function(path, session = NULL) {
  if (!file.exists(path) || !identical(doc_format_of(path), "r") ||
      !doc_consent(path, ask = FALSE)) {
    return(invisible(NULL))
  }
  changed = doc_rewrite(path, function(doc) {
    res = doc_direct_switch(doc$lines)
    if (!length(res$changed)) return(list(value = NULL))
    ev = doc_event(path, "r", "inert", NULL, res$lines, session)
    if (isTRUE(ev$block)) return(list(value = NULL))
    list(lines = ev$lines %||% res$lines, value = res$changed)
  })
  if (!is.list(changed) || !length(changed)) return(invisible(NULL))
  said = vapply(changed, function(ch) {
    if (ch$on) return(paste0("line ", ch$line, " back on"))
    paste0("line ", ch$line, " off (uses undone ", paste(ui_escape(ch$names), collapse = ", "), ")")
  }, "")
  gptr_inform(paste0("Direct R in ", doc_rel(path), ": ", paste(said, collapse = ", "), "."),
              "notice")
  invisible(changed)
}

#' console:command (P14): a slash command of the console enters the transcript as a comment
#' (`# /model opus`, contract 11.5 transcript row)
#' @noRd
doc_on_console_command = function(event, ctx) {
  txt = as_utf8(as.character(event$data$text %||% ""))
  if (!length(txt) || is.na(txt[1L]) || !nzchar(trimws(txt[1L]))) return(NULL)
  doc_console_append(paste0("# ", doc_one_line(txt[1L])), ctx$session)
}

#' Append console lines to the console transcript target (the writer redacts them with the
#' persist profile under write consent): an .R transcript, then rescanned
#' (doc_transcript_rescan()), gets `out`, a direct R line's `#>` output, after them; an R Markdown
#' or Quarto one gets them as a chunk without it, as knitr prints the output itself (D-342).
#' Always NULL (notify channels). While `session` runs in the background (the pause menu's `[b]`),
#' whose block is written when the run ends, they wait in its live handle until
#' doc_on_agent_end() has written that block, so the record keeps the order typed
#' @noRd
doc_console_append = function(lines, session = NULL, out = NULL) {
  live = if (inherits(session, "gptr_session")) session_live(session)
  if (!is.null(live$background) && !is.null(live$run)) {
    live$held = c(live$held, list(list(lines, out)))
    return(NULL)
  }
  target = doc_transcript_target(ask = FALSE)
  fmt = doc_format_of(target)
  if (identical(fmt, "r")) {
    doc_transcript_append(target, c(lines, out), session = session)
    doc_transcript_rescan(target, session)
  } else if (isTRUE(fmt %in% c("rmd", "qmd"))) {
    doc_transcript_append(target, lines, session = session)
  }
  NULL
}

#' The console lines held while session `s` ran in the background (doc_console_append()), appended
#' after its block
#' @noRd
doc_console_held = function(s) {
  live = if (inherits(s, "gptr_session")) session_live(s)
  held = live$held
  if (!length(held)) return(invisible(NULL))
  live$held = NULL
  for (h in held) doc_console_append(h[[1L]], s, h[[2L]])
  invisible(NULL)
}

# ---- exports: gptr_doc(), gptr_blocks(), gptr_cache() (contract 6.4) ---------------------------

#' Bind this R process to a history document
#'
#' `gptr_doc(path)` binds a history document to this R process and is your explicit consent that
#' gptr writes agent blocks into it. Calls written in that document (run with `source()`,
#' [gptr_source()], `Rscript`, knitr or Jupyter) get their blocks below them. Calls in no
#' document (the console, `Rscript -e`, standard input) are appended to it, except to a notebook,
#' as `s_<id> = peter("prompt", <context names>)` (later turns of that session as
#' `s_<id> |> peter(...)`). The statement ends with `model = "<provider/model>"` or
#' `mode = "<mode>"` when its turn ran with a model or mode the statement would not get without
#' them, as after `/model`, `/mode`, the plan menu or in a console started as `peter(mode = plan)`:
#' for `=`, one other than the `model` and `mode` settings (the model is left out when the call
#' started the session without naming one); for `|>`, one other than the session's previous turn
#' in the transcript. A model is written as its full reference (`model = opus` is recorded as
#' `"anthropic/..."`). A model given as a provider object is not recorded on a session's first
#' statement. Your variable name and the other arguments are not recorded. A call in
#' another document is recorded only into that document, with its own consent; a run that cannot
#' ask for it records nothing and says so once per document.
#' Nothing is written until a block is recorded. `gptr_doc(FALSE)` removes the binding and
#' `gptr_doc()` shows it. `sync = TRUE` writes the blocks that were recorded while the document
#' could not be written, and says how many: a Jupyter notebook that was open (run it from another
#' R session after closing the notebook), or the deferred writes of an `Rscript` run that was
#' killed. Such blocks wait in the `.gptr/` of the document's project, else in
#' `tools::R_user_dir("gptr", "cache")`, so any R process of the same user can apply them.
#'
#' Eligible top-level calls and pipe chains own document blocks; calls nested inside loops or
#' functions do not. In R Markdown, Quarto and notebooks a call's blocks are a chunk or cell after
#' its calling one, so when the document runs again, code after the call in that chunk or cell runs
#' before them: use what the agent made from a later chunk or cell (gptr says so once when a calling
#' chunk or cell does). Only blank lines may separate a call's statement from its blocks: after a
#' comment or code line between them the blocks belong to no call, so the call is asked again and
#' gets a new block while the old block's code still runs. A block records the R code the agent ran:
#' of a call that stopped part-way,
#' the expressions that ran, and code that changed your objects even where the model passed
#' `record = false`, which leaves out only inspection. Binding supplies recording consent even
#' when automatic recording is off, but `.opts = list(record = FALSE)` suppresses recording for
#' that call. Binding does not reconstruct earlier unrecorded turns. A narrative summary or
#' model-generated script draft needs review and execution checks before it can serve as a
#' reproducible workflow.
#'
#' In a console transcript (an `.R` file) a turn's block opens with `#< ` comment lines holding what
#' the console sent with the prompt: the head of each `@file` (at most 40 lines, redacted) and the
#' notes of earlier `!` lines. Only that run, under the turn's `s_<hex>` statement, is sent again,
#' and none from a transcript whose gptr markers are malformed; a line of recorded code that would
#' continue the run gets one more `#` (`##< `). In every format a whole comment line of recorded
#' code that reads as a `## Steer:` or `## Follow-up:` line or as a block marker gets one more `#`
#' too, so code the model wrote is never sent as your context or your steer and never ends its
#' block. The block's header names the objects the turn created (`created=`), as the header of
#' each direct R line does (`# direct R (no model) created=p`), and a comment line of `!` code that
#' reads as a console line, such as `# /tmp is scratch`, or as a block marker gets one more `#`. A
#' block whose code holds a marker line inside a string is not written, and gptr says so. After
#' each `/undo`, `/redo`, `/retry` and `!` line the transcript is read again from the top: a direct
#' R line that uses an object last created above it by an undone turn or by a line that is off is
#' turned off (`#~ ` before each line, `# direct R (no model; uses undone fit)`) and back on when
#' that turn returns, so `source()` does not stop there; a whole `fit = <value>` makes `fit` and
#' uses only what `<value>` names. The console names the lines it turned off. Your own objects
#' stay in your session: an undo removes what the turn created and restores what it changed. So a
#' later turn that uses an object of a line that is off still stops `source()`, as turn blocks are
#' never turned off, and a direct R line that read an object the turn changed, such as
#' `n = nrow(dat)` after the turn cut `dat`, stays on and replays with the restored value. Names
#' are found with [all.names()]: a column or formula term with the same name can turn a line off,
#' and a name reached through a string, as in `get("fit")`, is not seen.
#'
#' @param path `NULL` to return the current binding, `FALSE` to remove it, or the path of an
#'   `.R`, `.Rmd`, `.qmd` or `.ipynb` document.
#' @param format `NULL` (from the file extension) or the format of that extension: `"r"`,
#'   `"rmd"`, `"qmd"` or `"ipynb"`; `"transcript"` records console turns into an `.R` file as
#'   one steered session.
#' @param sync `TRUE` applies the pending blocks of the document now and reports how many it
#'   wrote.
#' @return With `path = NULL`, the binding `list(path, format)` or `NULL`, visibly. Otherwise the
#'   previous binding, invisibly.
#' @section Options:
#' Options of history documents (`?gptr_options` collects every option):
#' `gptr.record` (settings, `"ask"`): `"auto"` records into documents without asking, `"off"`
#' prevents automatic recording; an explicit binding supplies consent. Also the settings key
#' `record`, which a project can only tighten. A call's `.opts = list(record = FALSE)` opts out
#' even when bound; `.opts = list(record = TRUE)` retains the usual consent checks.
#' `gptr.replay` (settings, `"auto"`): the replay mode `"auto"`, `"replay"`, `"live"` or
#' `"record"` (also the `GPTR_REPLAY` environment variable); a call's `replay =` argument wins.
#' `gptr.doc_output_lines` (`12`): `#>` output lines recorded per execution.
#' `gptr.doc_source_frames` (`TRUE`): `FALSE` stops gptr from reading `source()` frames to find
#' calls in scripts sourced without srcrefs.
#' `gptr.spill_days` (`7`): `gptr_cache("prune")` removes temporary files older than this.
#' @export
#' @examples
#' f = tempfile(fileext = ".R")
#' writeLines("library(gptr)", f)
#' gptr_doc(f)
#' gptr_doc()
#' gptr_doc(FALSE)
gptr_doc = function(path = NULL, format = NULL, sync = FALSE) {
  check_flag(sync, "sync")
  if (is.null(path)) return(the$doc_binding)
  old = the$doc_binding
  doc_control_guard("gptr_doc")
  if (isFALSE(path)) {
    the$doc_binding = NULL
    return(invisible(old))
  }
  check_string(path, "path")
  full = path_norm(path)
  fmt = doc_bind_format(full, format)
  cls = path_class(c(path, full))
  bad = cls[cls %in% c("control", "critical", "protected", "instructions", "url", "wildcard")]
  if (length(bad)) {
    gptr_abort(paste0("gptr_doc() cannot bind a ", bad[1L], " path."), "invalid_argument",
               arg = "path", expected = "a document outside control and protected paths")
  }
  if (dir.exists(full) || !dir.exists(dirname(full))) {
    gptr_abort("The document must be a file in an existing directory.", "invalid_argument",
               arg = "path", expected = "a path in an existing directory")
  }
  the$doc_binding = list(path = full, format = fmt)
  if (sync) doc_sync(full) else if (file.exists(full)) doc_recover(full)
  invisible(old)
}

#' The format gptr_doc() binds a document in: that of its extension (`.R`, `.Rmd`, `.qmd`,
#' `.ipynb`), or `format` when it is that format or `"transcript"` for an `.R` file (the only
#' format a console transcript appends to; contract 11.5 ties every other format to its
#' extension, so markers never go into a notebook's JSON or a chunk of the wrong syntax)
#' @noRd
doc_bind_format = function(full, format) {
  ext = doc_format_of(full)
  if (is.null(ext)) {
    gptr_abort("gptr_doc() binds .R, .Rmd, .qmd or .ipynb documents.", "invalid_argument",
               arg = "path", expected = "a .R, .Rmd, .qmd or .ipynb file")
  }
  if (is.null(format)) return(ext)
  check_choice(format, c("r", "rmd", "qmd", "ipynb", "transcript"), "format")
  if (identical(format, ext) || (identical(format, "transcript") && identical(ext, "r"))) {
    return(format)
  }
  gptr_abort(paste0("format = \"", format, "\" does not fit a .", path_ext(full), " document."),
             "invalid_argument", arg = "format",
             expected = paste0("NULL or \"", ext, "\"",
                               if (identical(ext, "r")) " or \"transcript\"" else ""))
}

#' List the agent blocks of a document
#'
#' Reads an `.R`, `.Rmd`, `.qmd` or `.ipynb` document and lists its gptr blocks with their
#' status: `fresh` (the owning call's prompt matches), `stale` (the prompt changed, or no call
#' owns the block), `user-edited` (the body no longer matches its `sha`) or `undone` (made inert
#' by a rewind). Interpolated values are only known when the call runs, so they are not checked
#' here, nor are the answer caches: a fresh System 1 block replays from its cached answers, which
#' outside a `.gptr/` workspace last only for the R session that made them ([gptr_init()] keeps
#' them). It reads the document; the only write is that blocks an `Rscript` run queued before it
#' was killed are applied first (never over your edits).
#'
#' @param file Path of the document.
#' @return A `gptr_blocks` data frame with columns `id`, `lines`, `prompt`, `status`, `model`,
#'   `date`, `tokens`, `cost`, `session`. `cost` is in USD: `0` for a known free route (a local
#'   model), `NA` when unknown or not recorded.
#' @export
#' @examples
#' f = tempfile(fileext = ".R")
#' writeLines(c('peter("add one")',
#'              "# >>> gptr:7f3a21 model=fake/fake-1 date=2026-09-29 prompt=3b1c9a0e77d2",
#'              "x = 1 + 1", "# <<< gptr:7f3a21"), f)
#' gptr_blocks(f)
gptr_blocks = function(file) {
  path = doc_file_arg(file, c("r", "rmd", "qmd", "ipynb"), "an .R, .Rmd, .qmd or .ipynb file")
  fmt = doc_format_of(path)
  doc_recover(path)
  text = doc_read(path)$lines
  rows = if (identical(fmt, "ipynb")) doc_blocks_ipynb(text) else doc_blocks_text(text, fmt)
  new_listing(doc_blocks_frame(rows), "gptr_blocks")
}

#' The normalised path of `file` when it is an existing document of one of `formats`; anything
#' else is `invalid_argument` (gptr_blocks(), gptr_source(), gptr_export()): "Not <expected>" for
#' another format, "No such file" for a missing file or a directory of a fitting name
#' @noRd
doc_file_arg = function(file, formats, expected) {
  check_string(file, "file")
  path = path_norm(file)
  fits = isTRUE(doc_format_of(path) %in% formats)
  if (!fits || !path_info(path)$isdir %in% FALSE) {
    gptr_abort(paste0(if (fits) "No such file" else paste("Not", expected), ": ", path),
               "invalid_argument", arg = "file", expected = expected)
  }
  path
}

#' One row of a gptr_blocks listing; header fields are read by their exact key and kept only
#' when they are one string or number
#' @noRd
doc_block_row = function(id, lines, prompt, status, h) {
  val = function(key) {
    v = if (is.list(h)) h[[key]] else NULL
    ok = (is.character(v) || is.numeric(v)) && length(v) == 1L && !is.na(v)
    if (ok) as_utf8(as.character(v)) else NA_character_
  }
  list(id = id, lines = lines,
       prompt = if (is.na(prompt)) NA_character_ else substr(doc_one_line(prompt), 1L, 60L),
       status = status, model = val("model"), date = val("date"), tokens = val("tokens"),
       cost = suppressWarnings(as.numeric(val("cost"))), session = val("session"))
}

#' The gptr_blocks columns (04 section 5.12) of a list of doc_block_row() rows
#' @noRd
doc_blocks_frame = function(rows) {
  col = function(key, type) vapply(rows, function(r) r[[key]], type, USE.NAMES = FALSE)
  data.frame(id = col("id", ""), lines = col("lines", ""), prompt = col("prompt", ""),
             status = col("status", ""), model = col("model", ""), date = col("date", ""),
             tokens = col("tokens", ""), cost = col("cost", 0), session = col("session", ""),
             stringsAsFactors = FALSE)
}

#' Rows of gptr_blocks() for R, Rmd and qmd texts. Each top-level call owns the block the
#' format's own locator gives it (contract 11.5: the block of its run whose `prompt=` matches,
#' else the one with its `call=` ordinal), so every step of a pipeline owns its own block; a block
#' no call owns is stale. A computed prompt cannot be checked without running the call, so its
#' block reads stale, and the args and coaching hashes of a header are taken as they are (a
#' harness is an object of the session); a gptr_coach() call owns a coach block, any other call
#' another block.
#' @noRd
doc_blocks_text = function(text, fmt) {
  blocks = doc_find_blocks(text)
  if (!nrow(blocks)) return(list())
  styled = fmt %in% c("rmd", "qmd")
  calls = if (styled) doc_rmd_calls(text) else doc_calls(text, blocks)
  owner = rep(NA_integer_, nrow(blocks))
  for (k in which(is.na(calls$block) & !calls$nested)) {
    t = calls[k, , drop = FALSE]
    site = list(anchor = doc_anchor_of(calls, t), prompt_hash = t$ph, args_hash = NULL)
    loc = if (styled) doc_rmd_locate(text, site) else doc_text_locate(text, site, calls)
    i = match(loc$owned$id %||% NA_character_, blocks$id)
    if (!is.na(i) && is.na(owner[i])) owner[i] = k
  }
  lapply(seq_len(nrow(blocks)), function(i) {
    b = blocks[i, , drop = FALSE]
    h = b$header[[1L]]
    k = owner[i]
    ph = if (is.na(k)) "" else calls$ph[k]
    coach = !is.na(k) && identical(calls$head[k], "gptr_coach")
    status = doc_block_status(h, doc_block_body(text, b), ph, h[["args"]],
                              if (coach) h[["start"]] else doc_head_harness(h, calls$head[k]),
                              coach)
    doc_block_row(b$id, paste0(b$start, "-", b$end),
                  if (is.na(k)) NA_character_ else calls$prompt[k], status, h)
  })
}

#' Rows of gptr_blocks() for a notebook: the top-level calls of a calling cell own the run of
#' agent cells right after it one to one, as the ipynb format's locator assigns them
#' (doc_owner()); an agent cell no call owns is stale. The harness calls counted are those
#' named in the `harness` metadata of the agent cells, and statuses are read as
#' doc_blocks_text() reads them.
#' @noRd
doc_blocks_ipynb = function(text) {
  nb = nb_parse(text)
  cells = nb[["cells"]]
  ids = nb_cell_ids(nb)
  agent = nb_is_agent(ids)
  owned = rep(FALSE, length(cells))
  prompt = rep(NA_character_, length(cells))
  ph = rep("", length(cells))
  called = rep(NA_character_, length(cells))
  coach = rep(FALSE, length(cells))
  declared = vapply(cells[agent], function(cell) {
    h = nb_cell_meta(cell)[["harness"]]
    if (rlang::is_string(h)) sub(":[^:]*$", "", h) else ""
  }, "", USE.NAMES = FALSE)
  for (i in seq_along(cells)) {
    run = nb_agent_run(agent, i)
    if (agent[i] || !identical(cells[[i]][["cell_type"]], "code") || !length(run)) next
    calls = doc_calls(nb_cell_lines(cells[[i]]), heads = declared)
    top = calls[is.na(calls$block) & !calls$nested, , drop = FALSE]
    metas = lapply(cells[run], nb_cell_meta)
    for (j in seq_len(nrow(top))) {
      own = doc_owner(metas, top, top[j, , drop = FALSE], top$ph[j])
      if (is.null(own) || owned[run[own$index]]) next
      at = run[own$index]
      owned[at] = TRUE
      prompt[at] = top$prompt[j]
      ph[at] = top$ph[j]
      called[at] = top$head[j]
      coach[at] = identical(top$head[j], "gptr_coach")
    }
  }
  lapply(which(agent), function(i) {
    meta = nb_cell_meta(cells[[i]])
    status = doc_block_status(meta, nb_cell_lines(cells[[i]]), ph[i], meta[["args"]],
                              if (coach[i]) meta[["start"]] else doc_head_harness(meta, called[i]),
                              coach[i])
    doc_block_row(sub("^gptr-", "", ids[i]), paste0("cell ", i), prompt[i], status, meta)
  })
}

#' Inspect, prune or clear gptr's caches
#'
#' `info` lists the System 1 answer cache (held in memory for the R session while there is no
#' `.gptr/`), the System 2 answer cache used for replay, temporary files (spill files and the
#' records of finished `until` loops, also those of documents outside any `.gptr/`) and unapplied
#' document sidecars (deferred or pending blocks; a second row lists
#' those of documents outside any `.gptr/`, kept in the user cache; they are never removed here:
#' apply them with `gptr_doc(path, sync = TRUE)`). `prune` removes System 2 answers
#' whose block is neither in its document nor queued for it in a sidecar, System 1 answers unused
#' for 90 days, temporary files older than `getOption("gptr.spill_days", 7)` days and older
#' refreshed model catalogs; `clear` removes a kind entirely.
#'
#' Clearing the System 2 answer cache does not remove the R code of document blocks, but
#' saved answers needed to reconstruct a replayed call may no longer be available.
#'
#' @param action `"info"`, `"prune"` or `"clear"`.
#' @param kind `"all"`, `"s1"`, `"s2"` or `"tmp"`.
#' @return `info`: a `gptr_cache_info` data frame with columns `kind`, `entries`, `bytes`,
#'   `oldest`, `path` (`"memory"` for System 1 answers held without a `.gptr/` workspace).
#'   `prune` and `clear`: the number of entries removed, invisibly.
#' @export
#' @examples
#' proj = tempfile("proj")
#' dir.create(file.path(proj, ".gptr"), recursive = TRUE)
#' old = options(gptr.project_root = proj)
#' gptr_cache()
#' gptr_cache("prune", "tmp")
#' options(old)
#' unlink(proj, recursive = TRUE)
gptr_cache = function(action = c("info", "prune", "clear"), kind = c("all", "s1", "s2", "tmp")) {
  action = check_choice(action, c("info", "prune", "clear"), "action")
  kind = check_choice(kind, c("all", "s1", "s2", "tmp"), "kind")
  kinds = if (identical(kind, "all")) c("s1", "s2", "tmp") else kind
  if (identical(action, "info")) return(doc_cache_info(kinds))
  doc_control_guard("gptr_cache")
  prune = identical(action, "prune")
  n = 0L
  for (k in kinds) n = n + doc_cache_remove(k, prune = prune)
  if (identical(kind, "all") && prune) n = n + doc_catalog_prune()
  invisible(n)
}

#' Files of one cache kind under the workspace root (`sidecar`: the unapplied document sidecars,
#' which are never removed, IC-51; `sidecar` and `tmp` with those of documents outside any
#' `.gptr/` in doc_pending_dir(), the sidecars and the records of `until` loops; the S1 cache's
#' `salt` file is not an entry)
#' @noRd
doc_cache_files = function(kind) {
  if (!kind %in% c("s1", "s2", "tmp", "sidecar")) return(character())
  side = "^pending-.*[.](json|rds)$"
  pending = character()
  away = switch(kind, sidecar = side, tmp = "^loop-.*[.]json$")
  if (!is.null(away)) {
    p = doc_pending_dir()
    pending = list.files(p, pattern = away, full.names = TRUE)
    pending = pending[path_inside(pending, p) & path_info(pending)$isdir %in% FALSE]
  }
  root = doc_root()
  cache = file.path(root, "cache")
  dir = file.path(cache, if (identical(kind, "sidecar")) "tmp" else kind)
  if (!all(path_inside(c(cache, dir), root))) return(pending)
  answers = kind %in% c("s1", "s2")
  f = list.files(dir, pattern = if (answers) "[.]json$" else NULL, recursive = answers,
                 full.names = TRUE)
  f = f[path_inside(f, dir)]
  sidecars = grepl(side, basename(f))
  if (identical(kind, "tmp")) f = f[!sidecars]
  if (identical(kind, "sidecar")) f = f[sidecars]
  c(f[path_info(f)$isdir %in% FALSE], pending)
}

#' The gptr_cache_info listing: one row per kind, then the sidecars under the workspace root and
#' those in doc_pending_dir()
#' @noRd
doc_cache_info = function(kinds) {
  cache = file.path(doc_root(), "cache")
  pend = doc_pending_dir()
  side = doc_cache_files("sidecar")
  away = path_inside(side, pend)
  row = function(k, f, path) {
    info = file.info(f, extra_cols = FALSE)
    mtime = info$mtime[!is.na(info$mtime)]
    mem = if (identical(k, "s1")) length(doc_s1_memory()) else 0L
    # answers held only in memory (no .gptr/) have no directory to show
    if (mem && !length(f)) path = "memory"
    data.frame(kind = k, entries = length(f) + mem, bytes = sum(info$size, na.rm = TRUE),
               oldest = if (length(mtime)) min(mtime) else with_calendar_preserved(as.POSIXct(NA)),
               path = path, stringsAsFactors = FALSE)
  }
  rows = c(lapply(kinds, function(k) row(k, doc_cache_files(k), file.path(cache, k))),
           list(row("sidecar", side[!away], file.path(cache, "tmp")),
                row("sidecar", side[away], pend)))
  new_listing(do.call(rbind, rows), "gptr_cache_info")
}

#' The age in days after which gptr_cache("prune") removes temporary files: `gptr.spill_days`
#' when it is one non-negative number, else its default 7
#' @noRd
doc_spill_days = function() {
  d = gptr_opt("spill_days")
  if (is.numeric(d) && length(d) == 1L && !is.na(d) && d >= 0) as.numeric(d) else 7
}

#' Remove the files of a cache kind, and on a clear the System 1 answers held in memory
#' (doc_s1_memory()); `prune = TRUE` keeps what is still in use (S1 answers used within 90 days,
#' S2 answers of existing blocks, temporary files younger than spill_days). The number removed.
#' @noRd
doc_cache_remove = function(kind, prune = TRUE) {
  mem = if (identical(kind, "s1") && !prune) length(doc_s1_memory()) else 0L
  if (mem) the$s1_cache = NULL
  f = doc_cache_files(kind)
  if (!length(f)) return(mem)
  if (prune) {
    age = as.numeric(difftime(Sys.time(), file.info(f, extra_cols = FALSE)$mtime, units = "days"))
    memo = new.env(parent = emptyenv())
    keep = switch(kind,
                  s1 = is.na(age) | age <= 90,
                  tmp = is.na(age) | age <= doc_spill_days(),
                  s2 = vapply(f, doc_s2_live, NA, memo = memo, USE.NAMES = FALSE),
                  rep(TRUE, length(f)))
    f = f[!keep]
  }
  mem + as.integer(sum(suppressWarnings(file.remove(f))))
}

#' The keys of the System 1 answers s1-cache.R holds in memory (`the$s1_cache`) while there is no
#' workspace
#' @noRd
doc_s1_memory = function() {
  m = if (is.null(workspace_dir())) the$s1_cache
  if (is.environment(m)) ls(m, all.names = TRUE) else character()
}

#' Does an S2 record still belong to a block of a document? A record that cannot be read, or that
#' names no document and block, is dead. A block queued for its document is live: a deferred
#' (Rscript, IC-51) or pending (Jupyter, IC-50) upsert reaches the file only at exit, at
#' gptr_doc(path, sync = TRUE) or at recovery, and doc_after_write() cached its answers when it
#' was queued. Otherwise the block must be in the existing document; a document that exists but
#' cannot be read or parsed keeps its records (only an answer whose block is known to be gone is
#' pruned). The ids of each document are read once per prune (`memo`).
#' @noRd
doc_s2_live = function(file, memo = new.env(parent = emptyenv())) {
  rec = tryCatch(json_decode(read_utf8(file)$text), error = function(e) NULL)
  doc = if (is.list(rec)) rec[["doc"]]
  block = if (is.list(rec)) rec[["block"]]
  if (!rlang::is_string(doc) || !nzchar(doc) || !rlang::is_string(block) || !nzchar(block)) {
    return(FALSE)
  }
  path = tryCatch(doc_abs(doc), error = function(e) NULL)
  if (is.null(path) || dir.exists(path)) return(FALSE)
  key = path_key(path)
  known = get0(key, envir = memo, inherits = FALSE)
  if (is.null(known)) {
    known = doc_s2_known(path)
    assign(key, known, envir = memo)
  }
  block %in% known$queued || (known$exists && (is.null(known$ids) || block %in% known$ids))
}

#' The block ids an S2 prune checks for one document: `queued`, those of its sidecar (a dead or
#' live process's deferred or pending upserts) and of this process's own queue (a pending record
#' keeps only what its sidecar still holds, doc_pending_reconcile()); `exists`; and `ids`, the
#' blocks in the file, NULL when it cannot be read or parsed
#' @noRd
doc_s2_known = function(path) {
  ids_of = function(r) {
    tryCatch(as.character(unlist(lapply(r$upserts, function(u) u$block_id))),
             error = function(e) character())
  }
  own = doc_state()$docs[[path_key(path)]]
  if (identical(own$kind, "pending")) {
    own = tryCatch(doc_pending_reconcile(own), error = function(e) own)
  }
  disk = tryCatch(doc_sidecar_read(path), error = function(e) NULL)
  exists = file.exists(path)
  ids = if (exists) {
    tryCatch(doc_existing_ids(doc_format_of(path) %||% "r", doc_read(path)$lines),
             error = function(e) NULL)
  }
  list(queued = unique(c(ids_of(disk), ids_of(own))), exists = exists, ids = ids)
}

#' Remove refreshed model catalogs other than the newest from the user cache directory
#' @noRd
doc_catalog_prune = function() {
  dir = gptr_user_dir("cache")
  f = list.files(dir, pattern = "^models.*[.]json$", full.names = TRUE)
  if (length(f) < 2L) return(0L)
  old = f[order(file.info(f, extra_cols = FALSE)$mtime, decreasing = TRUE)][-1L]
  as.integer(sum(suppressWarnings(file.remove(old))))
}

# ---- gptr_source() (contract 6.4; report 14 section 4.4.2) -------------------------------------

#' Source a history document, regenerating stale blocks without running the old code
#'
#' Evaluates `file` top-level expression by expression in `envir`, like [source()]. An expression
#' that names `peter()` or `gptr_coach()`, or calls a harness bound in `envir`, keeps its source
#' references, which locate the call; the others run without them, so the functions and calls
#' they make hold no part of the document, as at the console. A
#' `peter()` call whose block is fresh replays without calling a model and the block's code then
#' runs as ordinary R. A call whose block is stale (its prompt or the values interpolated into it
#' changed), or every call under `replay = "live"` (an undone block runs without being rewritten;
#' `replay = "record"` regenerates it), asks the model again and rewrites its block in place, and
#' the old block is skipped, which base `source()` cannot do. Only that block is regenerated: a
#' later turn of the same session keeps its block, answered in the old turn's context, so re-ask
#' it with `replay = "live"` on that call when it depends on the turn that changed. Only blank
#' lines may separate a call from its blocks (see [gptr_doc()]). A console turn is asked again with
#' what the console sent with it, from its block's `#< ` lines (the `@file` heads and `!` notes;
#' see [gptr_doc()]): the request is the same even when the file changed or is gone. It is asked
#' with the model and in the mode its statement names, else those its session has from the turns
#' before, else the `model` and `mode` settings of the session that re-asks: a statement names
#' them only where they differed from what it gets without them (see [gptr_doc()]). A named model
#' must be available there; `model` asks a `peter()` or harness call with another one. A re-ask
#' does not send the `## Steer:` and `## Follow-up:` lines of a turn or the text of an approval
#' answered `n <text>`, and the new block does not keep them. Direct R lines a transcript turned
#' off are comments and do not run. A block is written only with write consent (see
#' [gptr_doc()]); a call that cannot be recorded still runs, and under `replay = "record"` a
#' notice says that gptr did not record it.
#'
#' Replay executes the recorded R code, including its ordinary side effects. It does not
#' freeze package versions, supply external inputs or validate the analysis. This function
#' accepts `.R` scripts; render `.Rmd` and `.qmd` with their report tools, and execute
#' `.ipynb` through its R kernel. Use [gptr_blocks()] to inspect any supported format.
#'
#' @param file Path of an `.R` document.
#' @param replay Replay mode for the calls in the file: `"auto"`, `"replay"`, `"live"` or
#'   `"record"`. A call's own `replay =` argument wins. Left missing, each call resolves its
#'   mode as `peter()` does: the `gptr.replay` option, then the `GPTR_REPLAY` environment
#'   variable, then the `replay` setting, then `"auto"`.
#' @param envir Environment in which the expressions are evaluated.
#' @param echo `TRUE` prints each expression before it is evaluated.
#' @param model `NULL`, or a model name or reference string (`"sonnet"`,
#'   `"anthropic/claude-sonnet-5-5"`, or one of a provider you registered), not a provider spec
#'   object: every `peter()` or harness call the file asks again (each one under
#'   `replay = "live"`) uses it instead of the model it names or its session has, so a recorded
#'   analysis can be re-asked with your own model. A `gptr_coach()` call and a team or fan-out call
#'   (`agents =`, `parallel =`) keep the models they name. A block that replays asks no model.
#' @return Invisibly, the `gptr_blocks` listing of the file after the run with an extra column
#'   `action`: `replayed`, `regenerated`, `ran`, `skipped`, or `NA` for blocks no call touched.
#'   A stale block whose call ran but could not be rewritten (for example without write consent)
#'   is `ran` and keeps its status.
#' @export
#' @examples
#' f = tempfile(fileext = ".R")
#' writeLines(c("x = 1", "y = x + 1"), f)
#' gptr_source(f, replay = "replay", envir = new.env())
gptr_source = function(file, replay = getOption("gptr.replay", "auto"), envir = parent.frame(),
                       echo = FALSE, model = NULL) {
  scoped = !missing(replay)
  path = doc_file_arg(file, "r", "an .R file (render .Rmd and .qmd documents)")
  replay = check_choice(replay, c("auto", "replay", "live", "record"), "replay")
  check_env(envir, "envir")
  check_flag(echo, "echo")
  check_string(model, "model", null = TRUE)
  doc_recover(path)
  # A file that cannot be read, or is not valid UTF-8, is a bad `file` argument, not a failed
  # document write (contract 6.4 lists no doc_write here)
  doc = tryCatch(doc_read(path), gptr_error_doc_write = function(e) {
    gptr_abort(conditionMessage(e), "invalid_argument", arg = "file",
               expected = "a readable UTF-8 .R file")
  })
  srcfile = srcfilecopy(path, doc$lines, file.mtime(path), isFile = TRUE)
  # The lines are marked UTF-8; `encoding = "UTF-8"` keeps the parser from translating them to
  # the native encoding, which in a non-UTF-8 locale turns every non-ASCII character of a
  # string literal (a prompt included) into "<U+00E9>" text (IC-62)
  exprs = parse(text = doc$lines, keep.source = TRUE, srcfile = srcfile, encoding = "UTF-8")
  srcs = attr(exprs, "srcref")
  # srcrefs only locate peter(), gptr_coach() and harness calls (contract 7.15): the other
  # expressions run from `bare`, so a closure or a call captured with sys.call() holds no part of
  # the document
  bare = parse(text = doc$lines, keep.source = FALSE, encoding = "UTF-8")
  blocks = doc_find_blocks(doc$lines)
  # The block of each expression, by its parsed lines (srcref fields 7 and 8, as the locator's
  # doc_site_srcref() reads them): fields 1 and 3 follow `#line` directives, and R's parser
  # reads any comment that starts with "#line <digits>" as one
  owner = vapply(srcs, function(sr) {
    k = which(sr[7L] > blocks$start & sr[8L] < blocks$end)
    if (length(k)) blocks$id[k[1L]] else NA_character_
  }, "")
  st = doc_state()
  depth = doc_source_push(path, model)
  on.exit(doc_source_pop(depth), add = TRUE)
  # Only a given `replay` is scoped over the file: left missing, each call resolves its mode
  # through replay_mode() (gptr.replay > GPTR_REPLAY > settings > "auto"), so GPTR_REPLAY=replay
  # still proves the file makes no model call (contract 7.8)
  if (scoped) {
    old = options(gptr.replay = replay)
    on.exit(options(old), add = TRUE)
  }
  for (i in seq_along(exprs)) {
    if (!is.na(owner[i]) && owner[i] %in% st$sources[[depth]]$skip) next
    if (echo) msg_verbatim(paste0("> ", as.character(srcs[[i]])))
    eval(if (doc_names_head(bare[[i]], envir)) exprs[i] else bare[i], envir)
  }
  acts = st$sources[[depth]]$log
  # A stale block whose call ran live but was not rewritten (no write consent, a locked or
  # conflicting document) logged nothing: its old code was skipped and the call ran
  for (id in setdiff(st$sources[[depth]]$skip, names(acts))) acts[[id]] = "ran"
  out = gptr_blocks(path)
  out$action = vapply(out$id, function(id) acts[[id]] %||% NA_character_, "", USE.NAMES = FALSE)
  invisible(out)
}
