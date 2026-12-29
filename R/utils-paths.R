# Paths, workspace locations, homes, atomic writes and the serialisation leaves
# (contract section 7.1; IC-51, IC-54, IC-60, IC-63; copy-safety rule R7).

#' Write bytes to a file through a binary connection (no CRLF translation on Windows)
#' @noRd
write_bytes = function(path, bytes) {
  con = file(path, "wb")
  on.exit(close(con), add = TRUE)
  writeBin(bytes, con)
  invisible(path)
}

#' Mockable file.rename() without warnings
#' @noRd
file_rename = function(from, to) {
  suppressWarnings(file.rename(from, to))
}

#' Write a file atomically (IC-51)
#'
#' `content` is a character vector (written as UTF-8 lines, each ending in LF) or a raw vector.
#' The bytes go to a temporary file in the same directory (with the permission bits of an
#' existing `path`, else `mode`), which is renamed over `path`; the rename is retried 3 times with
#' 100 ms pauses, then the file is written in place after an md5 check that nobody else changed it
#' meanwhile. `expected_md5` additionally checks before each replacement: NULL means no document
#' expectation, NA means an absent target; a mismatch is a document conflict.
#' @noRd
write_atomic = function(path, content, mode = "0600", expected_md5 = NULL) {
  check_string(path, "path")
  if (is.character(content)) {
    lines = as_utf8(content)
    bytes = if (length(lines)) charToRaw(paste0(paste(lines, collapse = "\n"), "\n")) else raw(0)
  } else if (is.raw(content)) {
    bytes = content
  } else {
    arg_abort(content, "content", "a character or raw vector")
  }
  dir = dirname(path)
  if (!dir.exists(dir)) {
    gptr_abort(
      paste0("Cannot write '", path, "': its directory does not exist."),
      "invalid_argument",
      arg = "path",
      expected = "a path in an existing directory"
    )
  }
  present = file.exists(path)
  before = if (present) unname(tools::md5sum(path)) else NA_character_
  old = path_info(path)$mode
  if (!is.na(old)) mode = old
  tmp = tempfile(".gptr-write-", tmpdir = dir)
  on.exit(if (file.exists(tmp)) unlink(tmp), add = TRUE)
  # Create an empty private file before writing any content; changing permissions after
  # write_bytes() would expose a private target's new content under an ordinary umask.
  if (!file.create(tmp, showWarnings = FALSE) ||
        !isTRUE(Sys.chmod(tmp, "0600", use_umask = FALSE))) {
    gptr_abort("Cannot create a private temporary file.", "doc_write", path = path,
               reason = "temporary permissions")
  }
  write_bytes(tmp, bytes)
  if (!isTRUE(Sys.chmod(tmp, mode, use_umask = FALSE))) {
    gptr_abort("Cannot preserve destination permissions.", "doc_write", path = path,
               reason = "destination permissions")
  }
  for (attempt in 1:4) {
    if (!is.null(expected_md5)) {
      now = if (file.exists(path)) unname(tools::md5sum(path)) else NA_character_
      if ((is.na(expected_md5) && file.exists(path)) || !identical(expected_md5, now)) {
        gptr_abort(paste0("The document changed on disk since it was read: ", path),
                   "doc_write", path = path, reason = "conflict")
      }
    }
    if (file_rename(tmp, path)) return(invisible(path))
    if (attempt < 4L) Sys.sleep(0.1)
  }
  now = if (file.exists(path)) unname(tools::md5sum(path)) else NA_character_
  if (!identical(present, file.exists(path)) || !identical(before, now)) {
    gptr_abort(
      paste0("Cannot write '", path, "': the file changed while gptr was writing it."),
      "doc_write",
      path = path,
      reason = if (is.null(expected_md5)) "concurrent change" else "conflict"
    )
  }
  if (!present) {
    # The rename fallback must establish privacy before writing any payload too.
    if (!file.create(path, showWarnings = FALSE) ||
          !isTRUE(Sys.chmod(path, "0600", use_umask = FALSE))) {
      # A failed permission callback may have coincided with a foreign write.
      if (file.exists(path) && isTRUE(file.size(path) == 0)) unlink(path)
      gptr_abort("Cannot create a private destination file.", "doc_write", path = path,
                 reason = "destination permissions")
    }
  }
  write_bytes(path, bytes)
  if (!isTRUE(Sys.chmod(path, mode, use_umask = FALSE))) {
    gptr_abort("Cannot preserve destination permissions.", "doc_write", path = path,
               reason = "destination permissions")
  }
  invisible(path)
}

#' Mockable platform predicates
#' @noRd
is_windows = function() {
  identical(.Platform$OS.type, "windows")
}

#' @noRd
is_macos = function() {
  startsWith(R.version$os, "darwin")
}

#' The Rscript binary of the running R, never a PATH lookup (IC-60)
#' @noRd
rscript_path = function() {
  file.path(R.home("bin"), if (is_windows()) "Rscript.exe" else "Rscript")
}

#' The user's home: USERPROFILE on Windows, else HOME, else path.expand("~") (IC-63)
#' @noRd
user_home = function() {
  home = if (is_windows()) Sys.getenv("USERPROFILE", unset = "") else ""
  if (!nzchar(home)) home = Sys.getenv("HOME", unset = "")
  if (!nzchar(home)) home = path.expand("~")
  gsub("\\", "/", home, fixed = TRUE)
}

#' An application's configuration directory (%APPDATA%, ~/Library/Application Support,
#' $XDG_CONFIG_HOME or ~/.config)
#' @noRd
app_config_dir = function(app) {
  check_string(app, "app")
  if (is_windows()) {
    base = Sys.getenv("APPDATA", unset = "")
    if (!nzchar(base)) base = file.path(user_home(), "AppData", "Roaming")
  } else if (is_macos()) {
    base = file.path(user_home(), "Library", "Application Support")
  } else {
    base = Sys.getenv("XDG_CONFIG_HOME", unset = "")
    if (!nzchar(base)) base = file.path(user_home(), ".config")
  }
  file.path(gsub("\\", "/", base, fixed = TRUE), app)
}

#' gptr's R_user_dir() folder; created only when `create = TRUE`. R_user_dir() resolves "~" on
#' each call, so its answer is kept until a variable it reads changes.
#' @noRd
gptr_user_dir = function(which = c("config", "cache", "data"), create = FALSE) {
  which = check_choice(which, c("config", "cache", "data"), "which")
  check_flag(create, "create")
  key = c(path.expand("~"), Sys.getenv(c("R_USER_CONFIG_DIR", "R_USER_CACHE_DIR",
                                         "R_USER_DATA_DIR", "XDG_CONFIG_HOME", "XDG_CACHE_HOME",
                                         "XDG_DATA_HOME", "APPDATA", "LOCALAPPDATA")))
  kept = the$user_dir[[which]]
  if (!identical(kept$key, key)) {
    kept = list(key = key, dir = suppressWarnings(tools::R_user_dir("gptr", which)))
    the$user_dir[[which]] = kept
  }
  dir = kept$dir
  if (create) dir.create(dir, recursive = TRUE, showWarnings = FALSE)
  dir
}

#' Is each path absolute ("/x", "C:/x", "C:\\x", UNC)?
#' @noRd
is_abs_path = function(path) {
  grepl("^([/\\\\]|[A-Za-z]:[/\\\\])", path)
}

#' Is each path drive-relative ("D:x", "D:"), under drive D's own current directory on Windows?
#' The classifier joins it to no directory and cannot place it: on every OS it is outside.
#' @noRd
is_drive_rel = function(path) {
  grepl("^[A-Za-z]:(?![/\\\\])", path, perl = TRUE)
}

#' A command (an argv, or one command line) as run in the directory `wd`, as the command
#' classifier reads it: `cd <wd> && <command>`, an argv quoted into one line; the command itself
#' when `wd` is absent or "."
#' @noRd
cmd_in_wd = function(cmd, wd = NULL) {
  if (!rlang::is_string(wd) || identical(wd, ".")) return(cmd)
  if (length(cmd) > 1L) cmd = paste(shQuote(cmd, "sh"), collapse = " ")
  paste("cd", shQuote(wd, "sh"), "&&", cmd)
}

#' The literal `peter$` call a nested sh or bg call (its command, cmd_in_wd()'s line in its `wd`)
#' or script call (its path) is read as by the nested gates (dispatch_nested(), mcp_nested_gate())
#' @noRd
nested_literal = function(name, input) {
  arg = if (identical(name, "script")) input$path else cmd_in_wd(unlist(input$cmd), input$wd)
  paste0("peter$", name, "(", deparse1(arg), ")")
}

#' Normalise one path: absolute, forward slashes, symlinks resolved on the deepest existing
#' ancestor (macOS /var -> /private/var), "." and ".." removed from the rest
#' @noRd
path_norm_one = function(path) {
  path = fs_path(path)
  # "~" is expanded before backslashes become slashes, so the result has forward slashes whatever
  # user_home() returns (CI-5, D-111); "~name" is that user's home, as R's file functions expand it
  if (identical(path, "~") || grepl("^~[/\\\\]", path)) {
    path = paste0(user_home(), substring(path, 2L))
  } else if (startsWith(path, "~")) {
    path = path.expand(path)
  }
  path = gsub("\\", "/", path, fixed = TRUE)
  if (!is_abs_path(path)) path = file.path(getwd(), path)
  rest = character()
  current = path
  while (!file.exists(current)) {
    # on Windows a UNC path climbs no higher than its share: R < 4.4's dirname("//host") is "."
    if (is_windows() && grepl("^//[^/]*(/[^/]*)?/?$", current)) break
    parent = sub("^\\\\\\\\", "//", dirname(current))
    if (identical(parent, current)) break
    rest = c(basename(current), rest)
    current = parent
  }
  out = normalizePath(current, winslash = "/", mustWork = FALSE)
  for (part in rest) {
    if (part %in% c("", ".")) next
    if (identical(part, "..")) {
      out = dirname(out)
      next
    }
    out = if (endsWith(out, "/")) paste0(out, part) else paste0(out, "/", part)
  }
  if (nchar(out) > 1L && endsWith(out, "/") && !grepl("^[A-Za-z]:/$", out)) {
    out = substr(out, 1L, nchar(out) - 1L)
  }
  as_utf8(out)
}

#' Does the last component of each path end in an extension? (R 4.6's rule, without basename())
#'
#' The extension is the ASCII alphanumeric run after the last dot, with at least one character
#' that is not a dot before that dot, so ".Rprofile" and "x." have none. "/" and "\\" separate
#' components. base R's `basename()` translates to the native encoding and stops on a marked
#' UTF-8 non-ASCII path in a non-UTF-8 locale; R >= 4.6's `tools::file_ext()` and
#' `tools::file_path_sans_ext()` call it (CI-5, D-111; IC-62).
#' @noRd
path_has_ext = function(path) {
  last = sub("(?s)^.*[/\\\\]", "", path, perl = TRUE)
  grepl("(?s)^(.*[^.].*)[.][[:alnum:]]+\\z", last, perl = TRUE)
}

#' File extensions without the dot ("" for none), in every locale (see `path_has_ext()`)
#' @noRd
path_ext = function(path) {
  out = rep("", length(path))
  has = path_has_ext(path)
  out[has] = sub("(?s)^.*[.]([[:alnum:]]+)\\z", "\\1", path[has], perl = TRUE)
  out
}

#' Paths without their extension, in every locale (see `path_has_ext()`)
#' @noRd
path_sans_ext = function(path) {
  has = path_has_ext(path)
  path[has] = sub("[.][[:alnum:]]+\\z", "", path[has], perl = TRUE)
  path
}

#' Normalised absolute paths (vectorised): an existing absolute path climbs no ancestor in
#' path_norm_one(), so one normalizePath() call resolves them all; a result ending in "/" is
#' left to path_norm_one(), which trims it
#' @noRd
path_norm = function(path) {
  check_strings(path, "path")
  p = gsub("\\", "/", fs_path(path), fixed = TRUE)
  out = rep(NA_character_, length(p))
  fast = is_abs_path(p) & file.exists(p)
  out[fast] = normalizePath(p[fast], winslash = "/", mustWork = FALSE)
  slow = is.na(out) | endsWith(out, "/")
  out[slow] = vapply(path[slow], path_norm_one, "", USE.NAMES = FALSE)
  as_utf8(out)
}

#' Key for comparing paths: normalised, lower-cased on Windows and macOS (IC-51)
#' @noRd
path_key = function(path) {
  key = path_norm(path)
  if (is_windows() || is_macos()) tolower(key) else key
}

#' Is each existing path itself a link or canonical alias? Windows readlink has no target.
#' Compare the canonical path with its canonical parent plus the requested final component.
#' Resolving only the parent avoids labelling ordinary descendants of a directory link as links.
#' A final-component short spelling can be conservatively flagged too; missing Windows targets
#' cannot be classified by canonicalisation alone.
#' @noRd
path_is_link = function(path) {
  link = Sys.readlink(path)
  out = !is.na(link) & nzchar(link)
  if (!is_windows()) return(out)
  existing = which(!out & file.exists(path))
  if (!length(existing)) return(out)
  requested = path[existing]
  parent = path_norm(dirname(requested))
  lexical = vapply(file.path(parent, basename(requested)), path_lexical, "")
  out[existing] = tolower(path_norm(requested)) != tolower(lexical)
  out
}

#' Is a path's final component an entry of its directory (case folded)? On Windows a short (8.3)
#' or trailing-dot alias is not, while a link is, even a dangling one that stat cannot see.
#' @noRd
path_listed = function(path) {
  tolower(basename(path)) %in% tolower(list.files(dirname(path), all.files = TRUE, no.. = TRUE))
}

#' File metadata as file.info() without extra columns, where a link to nothing has none on every
#' OS. POSIX stat() fails on such a link; Windows stat() succeeds on it, and file.info() warns
#' when it cannot open the path for its times. That warning is muffled and the row made NA, so
#' `isdir %in% FALSE` asks for an existing file that is not a directory.
#' @noRd
path_info = function(path) {
  info = suppressWarnings(file.info(path, extra_cols = FALSE))
  info[is.na(info$mtime), ] = NA
  info
}

#' Is a path a dangling link: one without followed metadata that is a link? POSIX readlink names
#' its target exactly; Windows readlink has none, so there it is an entry of its directory, whose
#' names fold case (path_listed()).
#' @noRd
path_dangling = function(path) {
  is.na(path_info(path)$mtime) && (if (is_windows()) path_listed(path) else path_is_link(path))
}

#' Is each path equal to or inside `root`? (compares path keys)
#' @noRd
path_inside = function(path, root) {
  p = path_key(path)
  r = path_key(root)
  p == r | startsWith(p, if (endsWith(r, "/")) r else paste0(r, "/"))
}

#' Project root (contract section 1.2; IC-63)
#'
#' `options(gptr.project_root)` or the environment variable `GPTR_PROJECT_ROOT` override the
#' search; otherwise the nearest ancestor of `path` holding `.gptr/`, `DESCRIPTION`, `.git`,
#' `*.Rproj` or `_quarto.yml`, else `path` itself.
#' @noRd
project_root = function(path = getwd()) {
  override = getOption("gptr.project_root")
  if (is.null(override) || !nzchar(override)) override = Sys.getenv("GPTR_PROJECT_ROOT")
  if (nzchar(override)) return(path_norm(override))
  start = path_norm(path)
  dir = start
  repeat {
    if (is_project_dir(dir)) return(dir)
    parent = dirname(dir)
    if (identical(parent, dir)) break
    dir = parent
  }
  start
}

#' Does `dir` hold a project marker?
#'
#' The `*.Rproj` probe lists the directory, which takes seconds in a large ancestor (macOS
#' `$TMPDIR`) over the 100 or so walks of one call; its answer is kept per directory and redone
#' when the directory's mtime changes, as adding, removing or renaming an entry does.
#' @noRd
is_project_dir = function(dir) {
  if (dir.exists(file.path(dir, ".gptr")) || file.exists(file.path(dir, "DESCRIPTION")) ||
      file.exists(file.path(dir, ".git")) || file.exists(file.path(dir, "_quarto.yml"))) {
    return(TRUE)
  }
  mtime = file.mtime(dir)
  hit = the$rproj[[dir]]
  if (is.null(hit) || !identical(hit$mtime, mtime)) {
    hit = list(mtime = mtime, found = dir_list_rproj(dir))
    the$rproj[[dir]] = hit
  }
  hit$found
}

#' Does a listing of `dir` hold an `*.Rproj` file?
#' @noRd
dir_list_rproj = function(dir) length(list.files(dir, pattern = "\\.Rproj$")) > 0L

#' The existing `.gptr/` directory of the project root of `path`, or NULL
#' @noRd
workspace_dir = function(path = getwd()) {
  ws = file.path(project_root(path), ".gptr")
  if (dir.exists(ws)) ws else NULL
}

#' The workspace root: `.gptr/` when it exists, else `tempdir()/gptr` (created lazily)
#' @noRd
workspace_root = function(create = TRUE) {
  ws = workspace_dir()
  if (!is.null(ws)) return(ws)
  root = file.path(tempdir(), "gptr")
  if (create && !dir.exists(root)) dir.create(root, recursive = TRUE, showWarnings = FALSE)
  root
}

#' A path inside the workspace root; its parent directory is created by default
#' @noRd
ws_path = function(..., create_parent = TRUE) {
  path = file.path(workspace_root(), ...)
  if (create_parent) dir.create(dirname(path), recursive = TRUE, showWarnings = FALSE)
  path
}

#' The one saveRDS() of user data: always ascii = FALSE (copy-safety rule R7) (a leaf function)
#' @noRd
save_rds = function(object, file, compress = FALSE, refhook = NULL) {
  saveRDS(object, file, ascii = FALSE, compress = compress, refhook = refhook)
}

#' The one serialize() of user data: always ascii = FALSE (copy-safety rule R7) (a leaf function)
#' @noRd
serialize_leaf = function(object, xdr = TRUE) {
  serialize(object, NULL, ascii = FALSE, xdr = xdr)
}

#' Root-relative path when inside `root`, else the normalised absolute path
#' @noRd
path_rel = function(path, root = project_root()) {
  abs = path_norm(path)
  base = path_norm(root)
  inside = path_inside(abs, base)
  out = abs
  prefix = if (endsWith(base, "/")) base else paste0(base, "/")
  out[inside] = substring(abs[inside], nchar(prefix) + 1L)
  out[inside & !nzchar(out)] = "."
  out
}

#' Windows reserved device names (con, prn, aux, nul, com1-9, lpt1-9), with or without extension
#' @noRd
reserved_name = function(x) {
  grepl("^(con|prn|aux|nul|com[1-9]|lpt[1-9])(\\..*)?$", x, ignore.case = TRUE)
}

#' Path class of each path (contract section 7.1; report 18 section 3.8; IC-54)
#'
#' One of `url`, `wildcard`, `control` (level 4), `critical`, `protected`, `instructions`
#' (level 3), `workspace`, `temp`, `outside`, or `unknown` (missing or empty). Relative paths are
#' resolved against `root`; `context` is that root's path_class_context(), given by a caller that
#' classes many paths in one go.
#' @noRd
path_class = function(path, root = project_root(), context = path_class_context(root)) {
  if (!is.character(path)) arg_abort(path, "path", "a character vector")
  check_string(root, "root")
  force(context)
  # one encoding mark for the vector: a C locale cannot match marked and unmarked text together
  path = as_utf8(path)
  out = rep("unknown", length(path))
  ok = !is.na(path) & nzchar(path)
  out[ok & is_drive_rel(path)] = "outside"
  out[ok & grepl("[*?]", path)] = "wildcard"
  out[ok & grepl("^(https?|ftps?|s3|gs)://", path, ignore.case = TRUE)] = "url"
  todo = which(ok & out == "unknown")
  expanded = gsub("\\", "/", path[todo], fixed = TRUE)
  rel = !is_abs_path(expanded) & !startsWith(expanded, "~")
  expanded[rel] = file.path(root, expanded[rel])
  resolved = path_class_key(path_key(expanded), context)
  # Both the requested pathname and its symlink target carry policy authority. A path with no
  # empty, "." or ".." part is lexical already.
  lexical = as_utf8(expanded)
  odd = grepl("//|/$|(^|/)[.][.]?(/|$)", lexical)
  lexical[odd] = vapply(lexical[odd], path_lexical, "", USE.NAMES = FALSE)
  if (is_windows() || is_macos()) lexical = tolower(lexical)
  guarded = c("control", "critical", "protected", "instructions")
  rank = pmin(match(path_class_key(lexical, context), guarded), match(resolved, guarded),
              na.rm = TRUE)
  out[todo] = ifelse(is.na(rank), resolved, guarded[rank])
  out
}

#' Precomputed keys used by path_class_key()
#' @noRd
path_class_context = function(root) {
  env_target = function(name, default) {
    value = Sys.getenv(name, unset = "")
    if (nzchar(value)) value else default
  }
  home = user_home()
  list(
    root_key = path_key(root),
    home_key = path_key(home),
    temp_key = path_key(tempdir()),
    config_key = path_key(gptr_user_dir("config")),
    control_files = path_key(c(
      env_target("R_PROFILE_USER", file.path(home, ".Rprofile")),
      env_target("R_ENVIRON_USER", file.path(home, ".Renviron")),
      file.path(root, ".Renviron")
    )),
    makevars_key = path_key(file.path(home, ".R"))
  )
}

#' Classify absolute lexical or resolved path keys without resolving them again
#' @noRd
path_class_key = function(key, context) {
  has = function(pattern) grepl(pattern, key, ignore.case = TRUE, perl = TRUE)
  inside = function(base) key == base | startsWith(key, paste0(sub("/$", "", base), "/"))
  control = has("(^|/)\\.gptr/settings[^/]*\\.json$") |
    has("(^|/)\\.gptr/mcp\\.json$") |
    has("(^|/)\\.gptr/(extensions|plugins|agents)(/|$)") |
    has("(^|/)\\.gptr/(system|append_system)\\.md$") |
    has("(^|/)\\.git/hooks(/|$)") |
    has("(^|/)\\.git/config$") |
    has("(^|/)\\.rprofile$") |
    has("(^|/)(rprofile|renviron)\\.site$") |
    key %in% context$control_files |
    inside(context$config_key) |
    startsWith(tolower(key), paste0(tolower(context$makevars_key), "/makevars"))
  critical = key %in% c("/", context$home_key, context$root_key, context$temp_key) |
    grepl("^[a-z]:/?$", key, ignore.case = TRUE)
  temp = inside(context$temp_key)
  # a path in the project is guarded by its part below the root, as a project may sit in a
  # protected folder (Claude Code's worktrees in .claude/worktrees)
  ws = inside(context$root_key)
  key[ws] = substring(key[ws], nchar(sub("/$", "", context$root_key)) + 1L)
  protected = has("(^|/)\\.git(/|$)") |
    has("(^|/)\\.renviron$") |
    has("(^|/)\\.env([.][^/]*)?$") |
    has("(^|/)[^/]+[.]env$") |
    has("(^|/)\\.(secrets|ssh|codex|claude|aws|gnupg)(/|$)") |
    has("(^|/)\\.netrc$") |
    has("(^|/)renv\\.lock$")
  instructions = has("(^|/)(agents|claude)\\.md$") |
    has("(^|/)\\.gptr/vignette\\.rmd$") |
    has("(^|/)\\.gptr/(skills|prompts)(/|$)")
  # each key takes the first class that applies: control, critical, protected, instructions,
  # workspace, temp, else outside
  out = rep("outside", length(key))
  out[temp] = "temp"
  out[ws] = "workspace"
  out[instructions] = "instructions"
  out[protected] = "protected"
  out[critical] = "critical"
  out[control] = "control"
  out
}

#' Normalise one path lexically, without the file system: "/" separators; ".." never climbs above
#' a root ("/", "C:/", "//server/share") and is kept at the start of a relative path ("" is ".")
#' @noRd
path_lexical = function(path) {
  path = gsub("\\", "/", as_utf8(path), fixed = TRUE)
  unc = startsWith(path, "//")
  prefix = if (unc) "//" else if (startsWith(path, "/")) "/" else ""
  floor = if (unc) 2L else if (grepl("^[A-Za-z]:/", path)) 1L else 0L
  out = character()
  for (piece in strsplit(path, "/", fixed = TRUE)[[1L]]) {
    if (piece %in% c("", ".")) next
    if (piece != "..") {
      out = c(out, piece)
    } else if (length(out) > floor && out[length(out)] != "..") {
      out = out[-length(out)]
    } else if (!nzchar(prefix) && !floor) {
      out = c(out, "..")
    }
  }
  out = paste0(prefix, paste(out, collapse = "/"))
  if (floor == 1L && !grepl("/", out, fixed = TRUE)) out = paste0(out, "/")
  if (nzchar(out)) out else "."
}
