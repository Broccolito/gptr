# ckpt-files.R -- the content-addressed file store, its garbage collector, the file tracker and
# the files checkpointer with guarded 3-way restores (P16, layer L4).
#
# Adapted from G7's verified p3/ckpt_files.R (report section 5.4; verification log items 9-11).
# Blobs live in <workspace root>/checkpoints/blobs/<2 hex>/<xxh128>[.gz] (contract 11.14), shared
# and deduplicated by every session of the project: gzip level 1 up to 8 MB, formats that are
# already compressed stored raw, new blobs written to a temporary name and renamed.

#' File names stored raw (already compressed)
#' @noRd
ckpt_no_compress = paste0("[.](gz|bz2|xz|zip|zst|rds|rda|RData|qs2?|parquet|feather|arrow|",
                          "png|jpe?g|gif|pdf|xlsx|docx|pptx)$")

#' The checkpoint store of the project `root`, `<workspace root>/checkpoints`: `.gptr/` when the
#' project has one, else `tempdir()/gptr`; never `.git`, never `R_user_dir()` (contract 11.14).
#' A file tracker passes its own root, so a later setwd() does not move the store.
#' @noRd
ckpt_store_root = function(root = project_root()) {
  ws = file.path(root, ".gptr")
  file.path(if (dir.exists(ws)) ws else file.path(tempdir(), "gptr"), "checkpoints")
}

#' Paths of a blob in `store`, gzip first
#' @noRd
ckpt_blob_path = function(hash, ext = c(".gz", ""), store = ckpt_store_root()) {
  file.path(store, "blobs", substr(hash, 1L, 2L), paste0(hash, ext))
}

#' The stored blob of a hash, or NULL (also for a hash read from a record that is not 32 hex)
#' @noRd
ckpt_blob_find = function(hash, store = ckpt_store_root()) {
  if (!isTRUE(grepl("^[0-9a-f]{32}$", hash))) return(NULL)
  p = ckpt_blob_path(hash, store = store)
  p = p[file.exists(p)]
  if (length(p)) p[[1L]] else NULL
}

#' Store the current content of files (contract 7.16; IC-33 kernel SDK)
#'
#' An existing blob is not rewritten; its modification time, the "last referenced" time the
#' garbage collector reads, is refreshed. A blob that cannot be stored is an error
#' (`gptr_error_workspace`), never a hash without content.
#' @param path Paths of existing regular files.
#' @param store The checkpoint store (`ckpt_store_root()`).
#' @return Their XXH128 hashes (32 hex), in order.
#' @noRd
ckpt_store_put = function(path, store = ckpt_store_root()) {
  src = fs_path(path)
  hashes = hash_file(src)
  for (i in seq_along(path)) {
    have = ckpt_blob_find(hashes[i], store)
    if (!is.null(have)) {
      Sys.setFileTime(have, Sys.time())
      next
    }
    size = file.size(src[i])
    gz = size <= 8e6 && !grepl(ckpt_no_compress, path[i], ignore.case = TRUE)
    dest = ckpt_blob_path(hashes[i], if (gz) ".gz" else "", store)
    dir.create(dirname(dest), recursive = TRUE, showWarnings = FALSE)
    tmp = tempfile(paste0(basename(dest), ".tmp-"), tmpdir = dirname(dest))
    on.exit(if (file.exists(tmp)) unlink(tmp), add = TRUE)
    tryCatch(write_atomic(tmp, raw(), expected_md5 = NA_character_), error = function(e) {
      gptr_abort("Cannot create a private checkpoint blob.", "workspace", path = dest)
    })
    if (gz) {
      con = gzfile(tmp, "wb", compression = 1L)
      tryCatch(writeBin(readBin(src[i], "raw", size), con), finally = close(con))
    } else {
      if (!isTRUE(file.copy(src[i], tmp, overwrite = TRUE, copy.mode = FALSE))) {
        gptr_abort(paste0("Cannot copy checkpoint content from ", path[i], "."),
                   "workspace", path = dest)
      }
    }
    if (!file.rename(tmp, dest)) unlink(tmp)
    if (!file.exists(dest)) {
      gptr_abort(paste0("Cannot store the content of ", path[i], " in ", dirname(dest), "."),
                 "workspace", path = dest)
    }
  }
  hashes
}

#' Write the stored content of `hash` to `dest` atomically (contract 7.16)
#' @return `TRUE`, or `FALSE` when the blob is missing.
#' @noRd
ckpt_store_get = function(hash, dest, store = ckpt_store_root()) {
  p = ckpt_blob_find(hash, store)
  if (is.null(p)) return(FALSE)
  b = readBin(p, "raw", file.size(p))
  dest = fs_path(dest)
  dir.create(dirname(dest), recursive = TRUE, showWarnings = FALSE)
  write_atomic(dest, if (endsWith(p, ".gz")) memDecompress(b, "gzip") else b)
  TRUE
}

#' Does another live process hold a session lock (`<file>.lock/pid`: pid, creation time; P06)?
#' A lock without a pid file is not held. As P06's lock_is_live() reads it, a holder its pid and
#' creation time prove alive holds past a 24 h heartbeat (D-298); one that cannot be checked, or
#' an unreadable pid, holds while the file is younger than 24 h.
#' @noRd
ckpt_foreign_lock = function(session_files) {
  for (f in file.path(paste0(session_files, ".lock"), "pid")) {
    age = as.numeric(Sys.time()) - as.numeric(file.mtime(f))
    if (is.na(age)) next
    x = suppressWarnings(as.numeric(readLines(f, warn = FALSE, encoding = "UTF-8")))
    if (identical(x[1L], as.numeric(Sys.getpid()))) next
    alive = if (is.na(x[1L])) NA else proc_pid_valid(x[1L]) && proc_identity(x[1L], x[2L])$alive
    if (isTRUE(alive) && is.finite(x[2L]) || !isFALSE(alive) && age <= 24 * 3600) return(TRUE)
  }
  FALSE
}

#' Collect the checkpoint garbage of a workspace root (IC-71; G7 section 3.3)
#'
#' Deletes nothing while another live process holds a session lock of the project, or when a
#' lock or a session file it needs cannot be read (the error comes first). Otherwise deletes the
#' blobs that were last referenced more than `days` days ago and that no session file references
#' (every 32-hex token counts; the files are read, oldest first, only while such a blob is left),
#' temporary names older than a day and the old spilled images of sessions without a session file;
#' rewrites index.json and tells the user once when the store is above gptr.checkpoint_disk_bytes.
#' @return `list(deleted, skipped)`, invisibly.
#' @noRd
ckpt_gc = function(root = workspace_root(create = FALSE), days = gptr_opt("checkpoint_days")) {
  store = file.path(root, "checkpoints")
  if (!dir.exists(store)) return(invisible(list(deleted = 0L, skipped = FALSE)))
  session_dir = file.path(root, "sessions")
  blob_dir = file.path(store, "blobs")
  object_dir = file.path(store, "objects")
  if (!all(path_inside(c(store, session_dir), root)) ||
        !all(path_inside(c(blob_dir, object_dir), store))) {
    return(invisible(list(deleted = 0L, skipped = TRUE)))
  }
  sessions = list.files(session_dir, pattern = "[.]jsonl$", full.names = TRUE)
  if (!all(path_inside(sessions, session_dir))) {
    return(invisible(list(deleted = 0L, skipped = TRUE)))
  }
  if (ckpt_foreign_lock(sessions)) return(invisible(list(deleted = 0L, skipped = TRUE)))
  old = function(p, d) (difftime(Sys.time(), file.mtime(p), units = "days") > d) %in% TRUE
  blobs = list.files(blob_dir, recursive = TRUE, full.names = TRUE)
  blobs = blobs[path_inside(blobs, blob_dir)]
  hash = sub("[.]gz$", "", basename(blobs))
  tmp = grepl("[.]tmp-", hash)
  dead = !tmp & old(blobs, days)
  for (f in sessions) {
    if (!any(dead)) break
    x = readLines(f, warn = FALSE, encoding = "UTF-8")
    live = unlist(regmatches(x, gregexpr("(?<![0-9a-f])[0-9a-f]{32}(?![0-9a-f])", x,
                                         perl = TRUE, useBytes = TRUE)))
    dead = dead & !(hash %in% live)
  }
  unlink(blobs[dead | (tmp & old(blobs, 1))])
  ids = sub("^.*_", "", sub("[.]jsonl$", "", basename(sessions)))
  spills = list.dirs(object_dir, recursive = FALSE)
  spills = spills[path_inside(spills, object_dir)]
  unlink(spills[!(basename(spills) %in% ids) & old(spills, days)], recursive = TRUE)
  keep = !tmp & !dead
  idx = stats::setNames(as.list(as.numeric(file.mtime(blobs[keep]))), hash[keep])
  write_atomic(file.path(store, "index.json"), json_encode(list(blobs = idx)))
  objects = list.files(object_dir, recursive = TRUE, full.names = TRUE)
  objects = objects[path_inside(objects, object_dir)]
  bytes = sum(file.size(c(blobs[keep], objects)), na.rm = TRUE)
  if (bytes > gptr_opt("checkpoint_disk_bytes")) {
    gptr_inform(paste0("The checkpoint store ", store, " holds ", env_fmt_bytes(bytes),
                       ", above gptr.checkpoint_disk_bytes; gptr deletes only blobs that no ",
                       "session file references once they are gptr.checkpoint_days days old."),
                "notice", .once = paste0("ckpt-disk:", store))
  }
  invisible(list(deleted = sum(dead), skipped = FALSE))
}

# ---- the walk and the file tracker (G7 sections 2.7, 3.5) ----------------------------------------

#' What the walk of `root` prunes: P10's list, the other VCS directories, `.gptr` and the workspace
#' root wherever it lies inside `root` (`tempdir()/gptr` can), as an anchored, escaped pattern
#' @noRd
ckpt_prune = function(root) {
  ws = workspace_root(create = FALSE)
  rel = gsub("([][*?\\\\])", "\\\\\\1", path_rel(ws, root), perl = TRUE)
  c(walk_default_prune, ".gptr/", ".svn/", ".hg/", if (path_inside(ws, root)) paste0("/", rel, "/"))
}

#' Source-like files go first into the baseline
#' @noRd
ckpt_source_re = "[.](R|r|Rmd|qmd|Rnw|md|ya?ml|json|txt|csv|tsv|ipynb|py|sql|sh|toml|Rprofile)$"

#' Is each path a detected link (or a conservative Windows canonical alias)?
#' @noRd
ckpt_is_link = function(path) {
  path_is_link(fs_path(path))
}

#' The session's file tracker, made on first use at project_root(): `prune`, what its scans prune;
#' `stat`, the inventory of the last scans (relative path, size, mtime, link); `hash` and `mode`,
#' the content hash and mode bits of each captured relative path; `absent`, relative paths proven
#' absent; `complete`, the last scan reached every entry within the tracker's bound;
#' `last_coverage`, the last recording scan's interval was complete at both ends; `explicit` and
#' `explicit_mode`, the state ("" absent, "?" left to the recording scan or not capturable) and
#' mode bits of every predicted absolute path; `turn`, the request (prompt turn) of the last
#' writing call; `spent`, the seconds of that request's scans (`Inf` after an incomplete one);
#' `skipped`, a request whose calls stopped scanning once `spent` passed
#' gptr.checkpoint_scan_budget (D-360); `dirty`, a call or a step outside R that can write files
#' ran since the last sync or end scan
#' @noRd
ckpt_files_tr = function(ck) {
  if (is.null(ck$files)) {
    root = project_root()
    ck$files = list2env(list(root = root, prune = ckpt_prune(root)), parent = emptyenv())
  }
  ck$files
}

#' The relative path of `full` when the walk covers it (inside the root, in no pruned directory),
#' else NA
#' @noRd
ckpt_walked = function(tr, full) {
  if (!path_inside(full, tr$root)) return(NA_character_)
  rel = path_rel(full, tr$root)
  parts = strsplit(rel, "/", fixed = TRUE)[[1L]]
  dirs = as.character(Reduce(function(a, b) paste0(a, "/", b), parts[-length(parts)],
                             accumulate = TRUE))
  ic = fs_case_insensitive(tr$root)
  pruned = ignore_eval(ignore_compile(tr$prune, "", ic), dirs, TRUE, ic) %in% TRUE
  if (any(pruned)) NA_character_ else rel
}

#' Mode bits of files as integers (-1 when unknown)
#' @noRd
ckpt_modes = function(full) {
  m = as.integer(file.mode(fs_path(full)))
  m[is.na(m)] = -1L
  m
}

#' Store the current content of relative paths and note their hashes and modes
#' @noRd
ckpt_ingest = function(tr, rel) {
  full = file.path(tr$root, rel)
  h = ckpt_store_put(full, ckpt_store_root(tr$root))
  tr$hash[rel] = h
  tr$mode[rel] = ckpt_modes(full)
  h
}

#' Is each path a regular file, without following links or reading its contents?
#' @noRd
ckpt_regular = function(full) {
  if (!length(full)) return(logical())
  full = fs_path(full)
  # ps's POSIX stat is unavailable on Windows; named pipes use a separate namespace there.
  if (is_windows()) return(path_info(full)$isdir %in% FALSE & !ckpt_is_link(full))
  type = ps::ps_fs_stat(full, follow = FALSE)$type
  if (!is.character(type) || length(type) != length(full)) return(rep(FALSE, length(full)))
  type %in% "regular file" & !ckpt_is_link(full)
}

#' Can `full` be captured: a readable regular file, no link, within gptr.checkpoint_capture_max,
#' neither protected nor control in the project of `root` (keys, .env and .Renviron are never
#' stored, as writing one is already a level-4 question)?
#' @noRd
ckpt_capturable = function(full, root = project_root()) {
  f = fs_path(full)
  file.exists(f) && !dir.exists(f) && isTRUE(ckpt_regular(f)) && file.access(f, 4L) == 0L &&
    isTRUE(file.size(f) <= gptr_opt("checkpoint_capture_max")) &&
    !path_class(f, root) %in% c("protected", "control")
}

#' A checkpoint notice for the person, once per `key`: a console line, never a message condition,
#' so it enters no tool result (D-188), and none while knitting or in a notebook kernel (D-314)
#' @noRd
ckpt_notice = function(text, key) {
  if (isTRUE(getOption("gptr.quiet")) || is_knitting() || isTRUE(getOption("jupyter.in_kernel")) ||
        !once_first(key, "message")) {
    return(invisible())
  }
  gptr_message_write(paste0(text, "\n"), gptr_message_stream(), margin = TRUE)
}

#' Apply one bounded scan's observations without discarding unvisited paths
#' @noRd
ckpt_files_observe = function(tr, s) {
  w = s$walk
  gone = c(w$path, s$absent, s$not_files)
  retained = tr$stat[!tr$stat$path %in% gone, , drop = FALSE]
  w = rbind(w, retained)
  fits = nrow(w) <= ckpt_entry_max
  # Keep automatic state bounded across turns as well as within an individual scan.
  priority = w$path %in% c(names(s$hash), names(tr$hash))
  w = w[utils::head(order(!priority), ckpt_entry_max), , drop = FALSE]
  drop = c(s$absent, s$not_files, setdiff(s$walk$path, names(s$hash)))
  tr$hash = tr$hash[!names(tr$hash) %in% drop]
  tr$mode = tr$mode[!names(tr$mode) %in% drop]
  tr$hash[names(s$hash)] = s$hash
  tr$mode[names(s$mode)] = s$mode
  tr$hash = tr$hash[names(tr$hash) %in% w$path]
  tr$mode = tr$mode[names(tr$mode) %in% w$path]
  tr$absent = utils::head(setdiff(unique(c(s$absent, tr$absent)), c(w$path, s$not_files)),
                          ckpt_entry_max)
  tr$stat = w
  tr$complete = isTRUE(s$complete) && fits
  tr$last_coverage = s$coverage %||% tr$complete
  # per-call scans of an inventory that stops early would mark every call partial
  tr$spent = if (isTRUE(s$complete)) tr$spent + s$seconds else Inf
  if (!isTRUE(s$complete)) {
    ckpt_notice(paste0("File undo covers only part of the project folder ",
                       encodeString(basename(tr$root), quote = "\""),
                       ": the automatic scan stopped early because ", s$reason, ", so changes to ",
                       "files it did not reach cannot be undone. Files Peter's tools name are ",
                       "backed up before they change."),
                paste0("ckpt-coverage:", tr$root))
  }
}

#' Compare completed observations; missing observations are never evidence of deletion.
#' A newly discovered file is only known to be created when the previous inventory was complete.
#' @return The scan (ckpt_scan_run()) with `coverage`, `created`, `modified` and `deleted`.
#' @noRd
ckpt_files_scan = function(tr) {
  s = ckpt_scan_run(tr$root, tr$prune, old = tr$stat)
  # an interval is covered when the scans at both ends reached every entry
  s$coverage = isTRUE(tr$complete) && isTRUE(s$complete)
  old = tr$stat
  w = s$walk
  both = intersect(w$path, old$path)
  o = old[match(both, old$path), , drop = FALSE]
  n = w[match(both, w$path), , drop = FALSE]
  changed = o$size != n$size | o$mtime != n$mtime | o$link != n$link
  captured = both %in% intersect(names(s$hash), names(tr$hash))
  changed[captured] = changed[captured] |
    s$hash[both[captured]] != tr$hash[both[captured]]
  # a captured file that became a link or another non-regular entry; others changed only by stat
  unsafe = both %in% intersect(names(tr$hash), names(s$uncaptured)[s$uncaptured %in%
    c("not a regular file", "symbolic link")])
  fresh = setdiff(w$path, old$path)
  s$created = if (isTRUE(tr$complete)) fresh else intersect(fresh, tr$absent)
  s$modified = unique(c(both[changed | unsafe], intersect(old$path, s$not_files)))
  s$deleted = intersect(old$path, s$absent)
  s
}

#' A files fragment row (JSON-able: hashes "" when absent, numbers -1 when unknown)
#' @noRd
ckpt_file_row = function(path, abs, status, pre, post, mode, size, mtime, restorable, reason) {
  list(path = path, abs = abs, status = status, pre = pre, post = post,
       mode = ckpt_json_num(mode), post_size = ckpt_json_num(size),
       post_mtime = ckpt_json_num(mtime), restorable = restorable, reason = reason)
}

#' One scan recorded: a row per changed file (new contents stored within
#' gptr.checkpoint_capture_max); the tracker moves to the new walk
#' @noRd
ckpt_files_step = function(tr) {
  s = ckpt_files_scan(tr)
  w = s$walk
  status = rep(c("created", "modified", "deleted"), lengths(s[c("created", "modified", "deleted")]))
  paths = c(s$created, s$modified, s$deleted)
  rows = vector("list", length(paths))
  for (i in seq_along(paths)) {
    p = paths[i]
    j = match(p, w$path)
    link = isTRUE(w$link[j])
    pre = if (status[i] != "created" && p %in% names(tr$hash)) tr$hash[[p]] else ""
    mode = if (p %in% names(tr$mode)) tr$mode[[p]] else -1L
    post = if (p %in% names(s$hash)) s$hash[[p]] else ""
    nonregular = p %in% s$not_files ||
      p %in% names(s$uncaptured)[s$uncaptured == "not a regular file"]
    reason = if (link) {
      "symbolic link"
    } else if (nonregular) {
      "not a regular file"
    } else if (status[i] != "created" && !nzchar(pre)) {
      "no pre-image: over the size cap, protected or outside the baseline"
    } else {
      ""
    }
    rows[[i]] = ckpt_file_row(p, FALSE, status[i], pre, post, mode, w$size[j], w$mtime[j],
                              !nzchar(reason), reason)
  }
  ckpt_files_observe(tr, s)
  rows
}

#' Bring the tracker up to date without recording (the baseline on first use): a scan whose
#' changes (edits made outside gptr) a rewind never undoes. Its observations replace the tracker's,
#' so a path it did not reach has no pre-image or proven absence from before it (D-311). A sync
#' that starts a request (`start`: its first writing call, a CLI child's start) restarts the
#' request's scan time (D-360).
#' @noRd
ckpt_files_sync = function(tr, start = TRUE) {
  s = ckpt_scan_run(tr$root, tr$prune, old = tr$stat %||% ckpt_empty_walk(),
                    baseline = is.null(tr$stat))
  tr$stat = ckpt_empty_walk()
  tr$hash = character()
  tr$mode = integer()
  tr$absent = character()
  tr$dirty = FALSE
  if (start) tr$spent = 0
  ckpt_files_observe(tr, s)
  invisible(tr)
}

#' Absolute paths a call is predicted to write: `input$path` (edit, write) and the literal file
#' paths of R code; URLs and wildcards are left out
#' @noRd
ckpt_call_paths = function(call) {
  inp = call$input
  p = c(if (rlang::is_string(inp$path)) inp$path,
        (call$targets %||% ckpt_predict(inp$code))$files)
  p = p[nzchar(p) & !grepl("^[A-Za-z][A-Za-z0-9+.-]*://|[*?]", p)]
  unique(path_norm(p))
}

#' State of a predicted path: its content hash (stored in the store of `root`), "" when absent,
#' "?" when not capturable
#' @noRd
ckpt_explicit_state = function(full, root) {
  f = fs_path(full)
  if (!file.exists(f) || dir.exists(f)) return("")
  if (!ckpt_capturable(full, root)) return("?")
  ckpt_store_put(full, ckpt_store_root(root))
}

#' Does a walked path still hold what the last scan saw: a tracked file its content (`state`), any
#' other its size and mtime, or its absence?
#' @noRd
ckpt_as_scanned = function(tr, rel, state) {
  if (rel %in% names(tr$hash)) return(identical(state, tr$hash[[rel]]))
  i = match(rel, tr$stat$path)
  info = path_info(fs_path(file.path(tr$root, rel)))
  if (is.na(i)) return(is.na(info$size))
  isTRUE(info$size == tr$stat$size[i] && as.numeric(info$mtime) == tr$stat$mtime[i])
}

#' Bring the stat row of a relative path up to date (after an explicit record, a restore or gptr's
#' own write), so that the next walk does not report it again
#' @noRd
ckpt_stat_refresh = function(tr, rel) {
  if (is.null(tr$stat)) return(invisible())
  full = file.path(tr$root, rel)
  info = path_info(fs_path(full))
  add = data.frame(path = rel, size = info$size, mtime = as.numeric(info$mtime),
                   link = ckpt_is_link(full))
  tr$stat = rbind(tr$stat[tr$stat$path != rel, , drop = FALSE], add[!is.na(add$size), ])
}

#' Files checkpointer, before a mutating call: the baseline, or (`sync`) a scan that absorbs edits
#' made outside gptr, at the first writing call of a request (`turn`) and at later ones while the
#' request's scans took at most gptr.checkpoint_scan_budget seconds (D-360); predicted paths get
#' explicit pre-images. A known path that changed since the tracker's scan is left to the
#' recording scan ("?"), whose pre-image is the content that scan saw. A call served to a CLI
#' route does not `sync`: the edits its child made since the turn's start are recorded, never
#' absorbed (IC-65). On every route a known target must still hold what the last scan saw
#' (ckpt_as_scanned()), and a target no scan observed gets its state just before the call (D-313).
#' @return A token.
#' @noRd
ckpt_files_before = function(ck, call, turn = 1L, sync = TRUE) {
  tr = ckpt_files_tr(ck)
  turn = as.integer(turn)
  first = !identical(tr$turn, turn)
  tr$turn = turn
  if (is.null(tr$stat) || sync && (first || tr$spent <= gptr_opt("checkpoint_scan_budget"))) {
    ckpt_files_sync(tr, first)
  }
  tr$dirty = TRUE
  paths = ckpt_call_paths(call)
  for (p in paths) {
    rel = ckpt_walked(tr, p)
    state = ckpt_explicit_state(p, tr$root)
    # A target no scan observed is backed up immediately before our own call; a known one must
    # still hold what the tracker saw.
    known = !is.na(rel) && (isTRUE(tr$complete) || rel %in% c(tr$stat$path, tr$absent))
    exact = !known || ckpt_as_scanned(tr, rel, state)
    tr$explicit[p] = if (exact) state else "?"
    tr$explicit_mode[p] = ckpt_modes(p)
  }
  exact = length(paths) > 0L && all(tr$explicit[paths] != "?")
  list(frag = ckpt_frag_id(), turn = turn, paths = paths, exact = exact,
       coverage = isTRUE(tr$complete))
}

#' Rows for the explicit paths of a call that changed: relative when the walk covers them, as a
#' scan records them, so that a file is one rewind item; else absolute. A path left to the
#' recording scan or not capturable before the call ("?") is not recorded
#' @noRd
ckpt_files_explicit = function(tr, paths) {
  rows = list()
  for (p in intersect(paths, names(tr$explicit))) {
    before = tr$explicit[[p]]
    now = ckpt_explicit_state(p, tr$root)
    if (identical(now, before) || identical(before, "?")) next
    status = if (!nzchar(before)) "created" else if (!nzchar(now)) "deleted" else "modified"
    link = ckpt_is_link(p)
    reason = if (link) {
      "symbolic link"
    } else if (nzchar(now) && !isTRUE(ckpt_regular(p))) {
      "not a regular file"
    } else {
      ""
    }
    rel = ckpt_walked(tr, p)
    info = path_info(fs_path(p))
    rows[[length(rows) + 1L]] = ckpt_file_row(
      if (is.na(rel)) p else rel, is.na(rel), status, before, if (identical(now, "?")) "" else now,
      tr$explicit_mode[[p]], info$size, as.numeric(info$mtime), !nzchar(reason), reason)
    tr$explicit[p] = now
    if (!is.na(rel)) {
      tr$hash = tr$hash[names(tr$hash) != rel]
      if (!now %in% c("", "?")) tr$hash[rel] = now
      ckpt_stat_refresh(tr, rel)
    }
  }
  rows
}

#' Files checkpointer, after the call: the explicit paths and, while the request's scans took at
#' most gptr.checkpoint_scan_budget seconds, a scan; past it the request's end scan records what
#' the call changed (D-360)
#' @return `list(id, turn, root, files = list(<row>), coverage = "complete"|"partial")`, or NULL
#'   when no row changed and coverage is complete.
#' @noRd
ckpt_files_after = function(ck, call, token) {
  tr = ckpt_files_tr(ck)
  rows = ckpt_files_explicit(tr, token$paths)
  coverage = isTRUE(token$coverage)
  if (tr$spent <= gptr_opt("checkpoint_scan_budget")) {
    rows = c(rows, ckpt_files_step(tr))
    coverage = coverage && isTRUE(tr$last_coverage)
  } else {
    tr$skipped = token$turn
    # an incomplete scan already told the person
    if (is.finite(tr$spent)) {
      ckpt_notice(paste0("Checkpoint scans of the project folder ",
                         encodeString(basename(tr$root), quote = "\""),
                         " take longer than gptr.checkpoint_scan_budget per request; once a ",
                         "request has spent it, gptr backs up the files Peter's tools name and ",
                         "scans the folder once at the end of the request."),
                  paste0("ckpt-scan:", tr$root))
    }
    if (call$name %in% c("write", "edit") && isTRUE(token$exact)) coverage = TRUE
  }
  if (!length(rows) && coverage) return(NULL)
  list(id = token$frag, turn = token$turn, root = tr$root, files = rows,
       coverage = if (coverage) "complete" else "partial")
}

#' One scan recorded as its own fragment: at the end of a request (`turn`) whose calls stopped
#' scanning (D-360), and (`force`) after a turn of a CLI route whose child may have edited files
#' itself (IC-65)
#' @return A fragment (its `files` may be empty when `coverage` is "partial"), or NULL when
#'   nothing changed and coverage is complete.
#' @noRd
ckpt_files_turn_scan = function(ck, turn, force = FALSE) {
  tr = ckpt_files_tr(ck)
  skipped = isTRUE(tr$dirty) && identical(tr$skipped, as.integer(turn))
  if (is.null(tr$stat) || !(skipped || force)) return(NULL)
  tr$dirty = FALSE
  rows = ckpt_files_step(tr)
  if (!length(rows) && isTRUE(tr$last_coverage)) return(NULL)
  list(id = ckpt_frag_id(), turn = as.integer(turn), root = tr$root, files = rows,
       coverage = if (isTRUE(tr$last_coverage)) "complete" else "partial")
}

#' gptr's own write of `full` (a document; P15's doc_own_write()): `write()` runs, and each
#' tracker that saw the file as it was just before takes the new content as a scan would, without
#' recording it, so no turn's undo reverts it (a rewind makes undone blocks inert instead). A
#' tracker that had not seen it (an edit not scanned yet) records the edit and the write together
#' at its next scan; one whose bookkeeping fails is otherwise left to its next scan.
#' @return The value of `write()`.
#' @noRd
ckpt_files_own_write = function(trs, full, write) {
  seen = function(tr) {
    rel = if (is.null(tr$stat)) NA_character_ else ckpt_walked(tr, full)
    same = !is.na(rel) && ckpt_as_scanned(tr, rel, ckpt_explicit_state(full, tr$root))
    if (same) rel else NA_character_
  }
  rels = vapply(trs, function(tr) tryCatch(seen(tr), error = function(e) NA_character_), "")
  value = write()
  for (i in which(!is.na(rels))) {
    tr = trs[[i]]
    rel = rels[[i]]
    tryCatch({
      if (ckpt_capturable(full, tr$root)) {
        ckpt_ingest(tr, rel)
      } else {
        tr$hash = tr$hash[names(tr$hash) != rel]
      }
      ckpt_stat_refresh(tr, rel)
    }, error = function(e) NULL)
  }
  value
}

# ---- restores (G7 section 3.6; IC-52, IC-54) -----------------------------------------------------

#' tempdir(), where restores need no confirmation (a function, so tests can move it)
#' @noRd
ckpt_temp_root = function() tempdir()

#' May a restore write to `full`? Never through a detected symbolic link (the file itself or a
#' directory above it: the resolved path differs from the lexical one), into .git or into
#' gptr's user directories; for control and critical paths (IC-54) and outside the project root and
#' tempdir() (IC-52) only after a human confirms (`ask`). `root` is the current project root, never
#' one read from a session file, so a planted record cannot widen it.
#' Missing Windows link targets cannot be detected by canonicalisation alone.
#' @return `list(ok, ask, reason)`.
#' @noRd
ckpt_restore_guard = function(full, root = project_root()) {
  lex = path_lexical(full)
  if (is_windows() || is_macos()) lex = tolower(lex)
  user = vapply(c("config", "cache", "data"), function(w) path_inside(full, gptr_user_dir(w)), NA)
  no = if (ckpt_is_link(full) || !identical(path_key(full), lex)) {
    "through a symbolic link"
  } else if (grepl("(^|/)[.]git(/|$)", path_key(full))) {
    "inside .git"
  } else if (any(user)) {
    "inside gptr's user directory"
  }
  if (!is.null(no)) return(list(ok = FALSE, ask = FALSE, reason = no))
  ask = if (path_class(full, root) %in% c("control", "critical")) {
    "a control or critical path"
  } else if (!path_inside(full, root) && !path_inside(full, ckpt_temp_root())) {
    "outside the project and tempdir()"
  } else {
    ""
  }
  list(ok = TRUE, ask = nzchar(ask), reason = ask)
}

#' Is a file a restore created listed under its own name? A case-insensitive file system may give
#' it the name of the file just removed (an undone case-only rename): a case-only rename fixes it.
#' @noRd
ckpt_name_restore = function(f) {
  have = list.files(dirname(f), all.files = TRUE, no.. = TRUE)
  if (basename(f) %in% have) return(TRUE)
  other = have[tolower(have) == tolower(basename(f))]
  length(other) == 1L && file_rename(file.path(dirname(f), other), f) &&
    basename(f) %in% list.files(dirname(f), all.files = TRUE, no.. = TRUE)
}

#' Ask a human to confirm one restore the guard marks `ask` (an ask_human: only a UI whose has_ui()
#' is TRUE answers; without one the file is not restored)
#' @noRd
ckpt_confirm_outside = function(full, session) {
  if (!gptr_can_prompt()) return(FALSE)
  ui = tryCatch(ext_service_get("ui.get")(session), error = function(e) NULL)
  if (!isTRUE(tryCatch(ui$has_ui(), error = function(e) FALSE))) return(FALSE)
  ans = tryCatch(
    ui$select(paste0("Restore ", full, "? It lies outside the project and tempdir(), or it ",
                     "configures R or gptr."),
              c("Restore this file", "Leave it as it is"), default = 2L),
    error = function(e) NA)
  identical(suppressWarnings(as.integer(ans)), 1L)
}

#' Undo one files fragment, or with `redo = TRUE` redo it; removals go first (a case-only rename
#' is two rows naming one file on a case-insensitive file system). The 3-way rule: a file is
#' written only while it holds what the call (or the undo) left, so later edits win unless `force`;
#' rows older than gptr.checkpoint_turns turns before `turn_now` are not undone; a file the undo
#' recreates gets its recorded mode bits (write_atomic() keeps those of an existing one). With
#' `dry` nothing is written.
#' @return An item table (`ckpt_items()`).
#' @noRd
ckpt_files_undo = function(ck, fragment, session = NULL, force = FALSE, dry = FALSE,
                           turn_now = NA_integer_, redo = FALSE) {
  tr = ckpt_files_tr(ck)
  store = ckpt_store_root(tr$root)
  verb = if (redo) "redone" else "restored"
  gone = if (redo) "deleted" else "created"
  old = !redo && isTRUE(fragment$turn <= turn_now - gptr_opt("checkpoint_turns"))
  out = ckpt_items()
  if (identical(fragment$coverage, "partial")) {
    out = ckpt_item(out, "file coverage", FALSE,
                    "not restored (automatic scan incomplete; unobserved file changes may remain)")
  }
  rows = fragment$files
  for (r in rows[order(!vapply(rows, function(x) identical(x$status, gone), NA))]) {
    full = if (isTRUE(r$abs)) r$path else file.path(fragment$root, r$path)
    f = fs_path(full)
    item = paste("file", r$path)
    goal = if (redo) r$post else r$pre
    left = if (redo) r$pre else r$post
    remove = identical(r$status, gone)
    g = ckpt_restore_guard(full)
    why = c(if (!isTRUE(r$restorable)) r$reason, if (old) "older than gptr.checkpoint_turns turns",
            if (!g$ok) g$reason,
            if (!remove && is.null(ckpt_blob_find(goal, store))) "no stored copy")
    if (length(why)) {
      out = ckpt_item(out, item, FALSE, paste0("not ", verb, " (", why[1L], ")"))
      next
    }
    exists = file.exists(f) && !dir.exists(f)
    if (exists && !isTRUE(ckpt_regular(full))) {
      out = ckpt_item(out, item, FALSE, paste0("not ", verb, " (not a regular file)"))
      next
    }
    held = if (identical(r$status, if (redo) "created" else "deleted")) {
      !exists
    } else if (nzchar(left)) {
      exists && file.access(f, 4L) == 0L && identical(hash_file(f), left)
    } else {
      # the new content was not stored: its size and mtime stand in
      exists && isTRUE(file.size(f) == r$post_size &&
                         abs(as.numeric(file.mtime(f)) - r$post_mtime) < 1e-3)
    }
    if (!held && !force) {
      since = if (redo) "undo" else "checkpoint"
      out = ckpt_item(out, item, FALSE, paste0("conflict: changed after the ", since,
                                               " (kept current)"))
      next
    }
    if (dry) {
      out = ckpt_item(out, item, if (g$ask) NA else TRUE,
                      if (g$ask) paste0("needs confirmation (", g$reason, ")") else
                        paste("would be", if (remove) "removed" else verb))
      next
    }
    if (g$ask && !ckpt_confirm_outside(full, session)) {
      out = ckpt_item(out, item, FALSE, paste0("not ", verb, " (", g$reason, "; not confirmed)"))
      next
    }
    if (remove) {
      ok = unlink(f) == 0L
    } else {
      ok = tryCatch(ckpt_store_get(goal, full, store), error = function(e) FALSE)
      if (ok && !exists) ok = ckpt_name_restore(f)
      if (ok && !exists && !redo && r$mode >= 0) {
        Sys.chmod(f, as.octmode(r$mode), use_umask = FALSE)
      }
    }
    rel = ckpt_walked(tr, full)
    if (ok && !is.na(rel)) {
      tr$hash = tr$hash[names(tr$hash) != rel]
      if (!remove) tr$hash[rel] = goal
      ckpt_stat_refresh(tr, rel)
    }
    out = ckpt_item(out, item, ok, if (ok && remove) "removed" else if (ok) verb else
      paste0("not ", verb, " (the file could not be changed)"))
  }
  out
}

#' One line per file of a fragment
#' @noRd
ckpt_files_describe = function(fragment) {
  c(if (identical(fragment$coverage, "partial")) "file coverage: automatic scan incomplete",
    vapply(fragment$files, function(r) {
    paste0("file ", r$path, ": ", r$status, if (!isTRUE(r$restorable)) " (not restorable)")
  }, ""))
}
