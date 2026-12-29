# gptr-capture.R -- copy-safe capture of peter() calls (rules R2-R3, G3 section 3; IC-41),
# interpolation (6.1.4), argument validation, the gptr_call record (7.8, IC-13) and identifier
# resolution (6.1.3, IC-42). Plan P08, layer L6. Every helper touching a user value is a [leaf]:
# it forces its arguments on entry, makes no closure, handler or match.arg() and returns primitives.

# ------------------------------------------------------------------ dot facts (leaves)

#' Facts about one dot value (leaf function; contract 7.8; G3 `.leaf_dot`). The session a call
#' continues (`first`: select_prompt()'s target) is no context item, so its size, a walk of its
#' whole history, is not taken; the stored one is dropped, as the call adds to that history.
#' @noRd
dot_facts = function(x, first = FALSE) {
  chr = is.character(x)
  n = length(x)
  is_session = inherits(x, "gptr_session")
  list(class = class(x),
       is_session = is_session,
       is_chr1 = chr && n == 1L && !is.na(x) && (!is.object(x) || inherits(x, c("glue", "AsIs"))),
       length = n,
       dim = dim(x),
       bytes = if (first && is_session) {
         env_size_drop(rlang::obj_address(x))
       } else {
         env_size_of(x, NULL, fresh = TRUE)
       },
       text = if (chr && n <= 65536L && sum(nchar(x, type = "bytes"), na.rm = TRUE) <= 65536L) {
         as_utf8(paste0(x))
       } else {
         NULL
       })
}

#' The value bound to a call-site symbol, read by name (leaf function); an argument error naming the
#' symbol when it is unbound
#' @noRd
dot_get = function(name, envir) {
  if (!exists(name, envir = envir, inherits = TRUE)) {
    gptr_abort(paste0("object '", name, "' not found"), "invalid_argument", arg = name,
               expected = "an object that exists")
  }
  get0(name, envir = envir, inherits = TRUE)
}

#' Address of the object bound to `name` as seen from `envir`, or NA (leaf function)
#' @noRd
binding_address = function(name, envir) {
  if (!exists(name, envir = envir, inherits = TRUE)) return(NA_character_)
  obj_address_leaf(get0(name, envir = envir, inherits = TRUE))
}

#' rlang::obj_address() of a forced value (leaf function)
#' @noRd
obj_address_leaf = function(x) rlang::obj_address(x)

#' TRUE for a length-1 constant written at the call site (a literal)
#' @noRd
dot_is_literal = function(e) {
  (is.character(e) || is.numeric(e) || is.logical(e) || is.complex(e)) && length(e) == 1L &&
    is.null(attributes(e))
}

#' For each dot, the symbol written at the call site when the dot is a plain symbol there, else NA;
#' forwarded dots are NA, forced through ...elt() (IC-41). Arguments are read by index, never bound
#' to a local, so an empty one is never evaluated.
#' @noRd
dot_sites = function(sc, n) {
  sites = rep(NA_character_, n)
  if (!n) return(sites)
  args = as.list(sc)[-1L]
  nm = names(args)
  if (is.null(nm)) nm = rep("", length(args))
  nm[is.na(nm)] = ""
  keep = which(!(nzchar(nm) & nm %in% setdiff(names(formals(peter)), "...")))
  syms = character(length(keep))
  fwd = logical(length(keep))
  k = 1L
  while (k <= length(keep)) {
    j = keep[k]
    s = if (is.symbol(args[[j]])) as.character(args[[j]]) else ""
    fwd[k] = identical(s, "...") || grepl("^[.][.][0-9]+\\z", s, perl = TRUE)
    syms[k] = if (fwd[k]) "" else s
    k = k + 1L
  }
  if (sum(fwd) > 1L) return(sites)
  width = n - sum(!fwd)
  pos = 1L
  k = 1L
  while (k <= length(syms) && pos <= n) {
    if (fwd[k]) {
      pos = pos + max(width, 0L)
    } else {
      if (nzchar(syms[k])) sites[pos] = syms[k]
      pos = pos + 1L
    }
    k = k + 1L
  }
  sites
}

#' Context labels: the argument name, else the symbol, else the deparsed expression (60 chars),
#' else `..i`; read by index as in dot_sites()
#' @noRd
dot_labels = function(exprs, nms) {
  if (!length(exprs)) return(character())
  out = character(length(exprs))
  i = 1L
  while (i <= length(exprs)) {
    sym = is.symbol(exprs[[i]])
    out[i] = if (nzchar(nms[i])) {
      nms[i]
    } else if (sym && nzchar(as.character(exprs[[i]]))) {
      as.character(exprs[[i]])
    } else if (!sym && (is.language(exprs[[i]]) || dot_is_literal(exprs[[i]]))) {
      d = paste(deparse_code(exprs[[i]], width.cutoff = 60L, nlines = 1L), collapse = "")
      if (nchar(d) > 60L) paste0(substr(d, 1L, 57L), "...") else d
    } else {
      paste0("..", i)
    }
    i = i + 1L
  }
  as_utf8(out)
}

#' Chooses the continuation target, the prompt and the context dots from facts only (contract
#' 6.1.1 step 2; report 12 section 2.D3)
#' @noRd
select_prompt = function(nms, facts, kinds, have_prompt) {
  n = length(facts)
  named = nzchar(nms)
  is_s = vapply(facts, function(f) isTRUE(f$is_session), NA)
  chr1 = vapply(facts, function(f) isTRUE(f$is_chr1), NA)
  target = if (n >= 1L && !named[1L] && is_s[1L]) 1L else NA_integer_
  cand = setdiff(which(!named), target)
  lits = cand[kinds[cand] == "literal" & chr1[cand]]
  vals = cand[kinds[cand] != "literal" & chr1[cand] & !is_s[cand]]
  prompt = if (have_prompt) {
    NA_integer_
  } else if (length(lits)) {
    lits[1L]
  } else if (length(vals)) {
    vals[1L]
  } else {
    NA_integer_
  }
  context = setdiff(seq_len(n), c(target, prompt))
  list(target = target, prompt = prompt,
       literal = !is.na(prompt) && identical(kinds[prompt], "literal"),
       context = context, two = !have_prompt && length(lits) >= 2L)
}

#' Warns for each named dot of `idx` whose name is a prefix of a peter() argument its value fits,
#' or that argument plus "s", or that is a character agent() option peter() lacks (`backend`,
#' `objects`, `export`); reads facts only. One-letter names (`a`, `p`), common context names,
#' are skipped.
#' @noRd
warn_partial_names = function(nms, facts, idx) {
  for (j in idx[nchar(nms[idx]) >= 2L]) {
    if (nms[j] %in% c("backend", "objects", "export") && "character" %in% facts[[j]]$class) {
      gptr_warn(c(paste0("`", nms[j], " =` is attached as a context object: it is an agent() ",
                         "option, not a peter() argument."),
                  paste0("Pass it as agents = list(<name> = agent(", nms[j], " = ...)), or ",
                         "rename the object if it is context.")),
                "partial_name")
      next
    }
    cl = facts[[j]]$class
    fits = if ("character" %in% cl) {
      c("model", "mode", "skills", "plugins", "extensions", "tools", "prompt", "replay")
    } else if (identical(cl, "list")) {
      c(".opts", "budget", "agents")
    } else if (any(c("function", "gptr_spec") %in% cl)) {
      c("model", "extensions", "tools")
    } else {
      character()
    }
    hit = fits[startsWith(fits, nms[j]) | nms[j] == paste0(fits, "s")]
    if (length(hit)) {
      gptr_warn(c(paste0("`", nms[j], " =` is attached as a context object, not read as ",
                         paste0("`", hit, " =`", collapse = " or "), "."),
                  "Name the argument in full, or rename the object if it is context."),
                "partial_name")
    }
  }
}

#' Context items of the call record (contract 7.8): label, kind, name (symbols), named (an argument
#' name was given), slot (values and literals in `values`), address (symbols; IC-40) and facts
#' @noRd
gateway_context_items = function(idx, kinds, sites, labels, facts, addrs, nms) {
  out = vector("list", length(idx))
  for (k in seq_along(idx)) {
    j = idx[k]
    f = facts[[j]]
    sym = identical(kinds[j], "symbol")
    out[[k]] = list(label = labels[j], kind = kinds[j],
                    name = if (sym) sites[j] else NULL, named = nzchar(nms[j]),
                    slot = if (sym) NULL else paste0(".v", j),
                    address = if (sym) addrs[j] else NULL,
                    facts = list(class = f$class, dim = f$dim, length = f$length, bytes = f$bytes,
                                 is_chr1 = f$is_chr1))
  }
  out
}

#' Replaces a magrittr mask (an environment whose only binding is `.`) by its parent. Uses the
#' primitive names(): ls()'s internal tryCatch() would keep a user frame referenced (rule R3).
#' @noRd
unmask_env = function(env) {
  if (!identical(env, globalenv()) && identical(names(env), ".")) return(parent.env(env))
  env
}

# ------------------------------------------------------------------ fixed vocabularies

#' `name_norm(x)`: lower case with `_` and `.` mapped to `-` (IC-42)
#' @noRd
name_norm = function(x) tolower(gsub("[._]", "-", x))

#' The built-in preset names (P07 registers them as `preset` records)
#' @noRd
gateway_presets = function() c("minimal", "standard", "readonly", "extended")

#' The built-in tool names (P10 and P11 register them as `tool` records)
#' @noRd
gateway_builtin_tools = function() c("read", "edit", "write", "grep", "find", "ls", "r", "ask")

# ------------------------------------------------------------------ interpolation (6.1.4; IC-45)

#' Formats one interpolated value: an atomic vector of 1-50 elements, joined with ", ", cut at
#' 1,000 characters; anything else is not interpolated (NULL). A leaf function.
#' @noRd
interp_format = function(x) {
  if (is.null(x) || !is.atomic(x) || length(x) < 1L || length(x) > 50L) return(NULL)
  v = as_utf8(paste(format(x, trim = TRUE, justify = "none"), collapse = ", "))
  if (nchar(v) > 1000L) v = substr(v, 1L, 1000L)
  v
}

#' The interpolated text of `{name}`, or NULL when `name` is unbound or not a short atomic vector
#' @noRd
interp_value = function(name, envir) {
  interp_format(get0(name, envir = envir, inherits = TRUE))
}

#' `{identifier}` interpolation of a literal prompt (contract 6.1.4): list(prompt, interp), interp
#' the sorted `name=value` pairs used. A `while` loop: a `for` loop calling a closure with a user
#' frame keeps it referenced (G3 cause 2).
#' @noRd
interpolate_prompt = function(template, envir) {
  check_string(template, "template", empty = TRUE)
  check_env(envir, "envir")
  hits = gregexpr("\\{\\{|\\}\\}|\\{[.A-Za-z][.A-Za-z0-9_]*\\}", template, perl = TRUE)[[1L]]
  if (hits[1L] == -1L) return(list(prompt = template, interp = character()))
  starts = as.integer(hits)
  lens = attr(hits, "match.length")
  out = character()
  pairs = character()
  pos = 1L
  k = 1L
  while (k <= length(starts)) {
    s = starts[k]
    e = s + lens[k] - 1L
    out = c(out, substr(template, pos, s - 1L))
    tok = substr(template, s, e)
    if (identical(tok, "{{")) {
      out = c(out, "{")
    } else if (identical(tok, "}}")) {
      out = c(out, "}")
    } else {
      nm = substr(tok, 2L, nchar(tok) - 1L)
      v = interp_value(nm, envir)
      if (is.null(v)) {
        out = c(out, tok)
      } else {
        out = c(out, v)
        pairs = c(pairs, paste0(nm, "=", v))
      }
    }
    pos = e + 1L
    k = k + 1L
  }
  out = c(out, substr(template, pos, nchar(template)))
  list(prompt = as_utf8(paste(out, collapse = "")),
       interp = sort(unique(pairs), method = "radix"))
}

#' TRUE unless `.opts$interpolate = FALSE` or `options(gptr.interpolate = FALSE)`
#' @noRd
gateway_interpolate = function(opts) {
  if (isFALSE(opts$interpolate)) return(FALSE)
  !isFALSE(gptr_opt("interpolate"))
}

# ------------------------------------------------------------------ argument validation (6.1)

#' The `.opts` names of contract 6.1, plus `system1_images` (IC-74, 07-local-ollama.md section 4)
#' @noRd
gateway_opts_names = function() {
  c("thinking", "max_turns", "context", "record", "interpolate", "timeout", "output", "system",
    "preset", "returns", "max_active", "backend", "frontend", "images", "seed", "system1_images")
}

#' One string out of `choices`; check_choice() would accept the whole choices vector, taking its
#' first element (match.arg())
#' @noRd
gateway_choice = function(x, choices, arg) {
  if (!rlang::is_string(x) || !x %in% choices) choice_abort(x, choices, arg)
  x
}

#' Validates `.opts`: the core switches, and plugin-namespace entries by that plugin's `setting`
#' specs `<namespace>.<field>` (IC-44); the protected settings and `safety`, the run's frozen
#' record, are refused (IC-53; IC-74: per-call options cannot relax `local_only`)
#' @noRd
gateway_opts = function(opts) {
  if (is.null(opts) || (is.list(opts) && !length(opts))) return(list())
  check_list(opts, ".opts", named = TRUE)
  out = opts
  settings = registry_names("setting")
  for (k in names(opts)) {
    v = opts[[k]]
    if (k %in% gateway_opts_names()) {
      out[k] = list(gateway_opt_check(k, v))
      next
    }
    if (settings_protected(k) || identical(k, "safety")) {
      hint = if (settings_protected(k)) {
        paste0("Set `", k, "` with gptr_config(", k, " = ..., .scope = \"user\").")
      } else {
        "A run's safety record is taken from your options and user configuration when it starts."
      }
      gptr_abort(c(paste0("`.opts$", k, "` cannot be set per call."), hint),
                 "invalid_argument", arg = ".opts",
                 expected = "options other than providers, egress and safety")
    }
    fields = settings[startsWith(settings, paste0(k, "."))]
    if (!length(fields)) {
      gptr_abort(paste0("`.opts$", k, "` is not a known option or plugin namespace."),
                 "invalid_argument", arg = ".opts",
                 expected = paste(gateway_opts_names(), collapse = ", "))
    }
    check_list(v, paste0(".opts$", k), named = TRUE)
    for (f in names(v)) {
      key = paste0(k, ".", f)
      if (!key %in% fields) {
        gptr_abort(paste0("`.opts$", k, "$", f, "` is not a setting of the `", k, "` plugin."),
                   "invalid_argument", arg = ".opts", expected = paste(fields, collapse = ", "))
      }
      spec = registry_get("setting", key)
      if (!is.null(v[[f]]) && is.function(spec$validate)) v[f] = list(spec$validate(v[[f]]))
    }
    out[k] = list(v)
  }
  out
}

#' Validates one core `.opts` entry
#' @noRd
gateway_opt_check = function(k, v) {
  arg = paste0(".opts$", k)
  switch(k,
    thinking = gateway_choice(v, catalog_thinking_levels, arg),
    max_turns = as.integer(check_number(v, arg, min = 1, int = TRUE)),
    context = gateway_choice(v, c("summary", "names", "none"), arg),
    record = check_flag(v, arg),
    interpolate = check_flag(v, arg),
    timeout = check_number(v, arg, min = 0),
    output = gateway_choice(v, "factor", arg),
    system = {
      if (is.character(v)) check_string(v, arg) else check_list(v, arg, named = TRUE)
      v
    },
    preset = gateway_choice(v, unique(c(gateway_presets(), registry_names("preset"))), arg),
    returns = {
      check_list(v, arg, named = TRUE)
      bad = schema_problems(v)
      if (length(bad)) {
        gptr_abort(c("`.opts$returns` is not a valid JSON Schema:", bad), "invalid_argument",
                   arg = arg, expected = "a JSON Schema list")
      }
      v
    },
    max_active = as.integer(check_number(v, arg, min = 1, int = TRUE)),
    backend = gateway_choice(v, unique(c("auto", registry_names("backend"))), arg),
    frontend = gateway_choice(v, registry_names("frontend"), arg),
    images = gateway_images_check(v),
    seed = as.integer(check_number(v, arg, int = TRUE)),
    system1_images = gateway_s1_images_check(v),
    v)
}

#' `.opts$images`: image file paths, ggplot or recordedplot objects (IC-44); gateway_image_blocks()
#' checks a path's type
#' @noRd
gateway_images_check = function(v) {
  items = if (is.character(v)) {
    as.list(v)
  } else if (inherits(v, c("ggplot", "recordedplot"))) {
    list(v)
  } else {
    v
  }
  if (!is.list(items) || is.object(items)) {
    gptr_abort("`.opts$images` takes image paths, ggplot objects or recorded plots.",
               "invalid_argument", arg = ".opts$images", expected = "a list of images")
  }
  for (x in items) {
    ok = (is.character(x) && length(x) == 1L && !is.na(x) && path_info(x)$isdir %in% FALSE) ||
      inherits(x, c("ggplot", "recordedplot"))
    if (!ok) {
      gptr_abort("Each image must be an existing PNG/JPEG path, a ggplot or a recordedplot.",
                 "invalid_argument", arg = ".opts$images", expected = "image paths or plots")
    }
  }
  items
}

#' The MIME types of System 1 image records (07-local-ollama.md section 4)
#' @noRd
gateway_s1_mimes = function() c("image/png", "image/jpeg", "image/webp")

#' `.opts$system1_images` (IC-74, 07 section 4): image records `list(data = <raw>, mime)`, shape
#' only (P13 checks the model and limits); one record is a list of one, and names are dropped
#' (order is send and hash order)
#' @noRd
gateway_s1_images_check = function(v) {
  expected = paste0("a list of image records list(data = <raw bytes>, mime = ",
                    paste0("\"", gateway_s1_mimes(), "\"", collapse = " | "), ")")
  if (is.list(v) && !is.object(v) && is.raw(v[["data"]])) v = list(v)
  if (!is.list(v) || is.object(v)) arg_abort(v, ".opts$system1_images", expected)
  for (im in v) {
    nms = names(im)
    ok = is.list(im) && !is.object(im) && length(im) == 2L && !is.null(nms) &&
      setequal(nms, c("data", "mime")) && is.raw(im[["data"]]) && length(im[["data"]]) > 0L &&
      is.character(im[["mime"]]) && length(im[["mime"]]) == 1L && !is.na(im[["mime"]]) &&
      im[["mime"]] %in% gateway_s1_mimes()
    if (!ok) arg_abort(im, ".opts$system1_images", expected)
  }
  unname(v)
}

#' Labels of a `choices` value, read as P13 reads them: a factor's levels, the names of a fully
#' named character vector (descriptions as values), otherwise its values
#' @noRd
gateway_choice_labels = function(choices) {
  if (is.factor(choices)) return(levels(choices))
  if (!is.character(choices)) {
    arg_abort(choices, "choices", "a character vector or a factor")
  }
  nm = names(choices)
  if (!is.null(nm) && !anyNA(nm) && all(nzchar(nm))) return(nm)
  check_strings(choices, "choices")
  unname(choices)
}

#' Validates the value arguments of peter(); forces each on entry (leaf function)
#' @noRd
gateway_args = function(parallel, choices, lvls, threshold, min_confidence, uncertain, background,
                        budget, replay, opts, run, stdin, until = NULL) {
  force(parallel)
  force(choices)
  force(lvls)
  force(threshold)
  force(min_confidence)
  force(uncertain)
  force(background)
  force(budget)
  force(replay)
  force(opts)
  force(run)
  force(stdin)
  par_n = NULL
  if (!is.null(parallel)) {
    par_n = as.integer(check_number(parallel, "parallel", min = 1, int = TRUE))
  }
  if (!is.null(choices)) {
    labs = gateway_choice_labels(choices)
    if (length(labs) < 2L || anyNA(labs) || !all(nzchar(labs)) || anyDuplicated(labs)) {
      gptr_abort("`choices` needs at least two unique, non-empty labels.", "invalid_argument",
                 arg = "choices", expected = "two or more unique labels")
    }
  }
  if (!is.null(lvls)) {
    check_strings(lvls, "levels")
    if (length(lvls) < 2L) {
      gptr_abort("`levels` needs at least two level descriptions.", "invalid_argument",
                 arg = "levels", expected = "two or more levels")
    }
  }
  check_number(threshold, "threshold", min = 0, max = 1)
  if (threshold <= 0 || threshold >= 1) {
    gptr_abort("`threshold` must lie strictly between 0 and 1.", "invalid_argument",
               arg = "threshold", expected = "a number in (0, 1)")
  }
  check_number(min_confidence, "min_confidence", min = 0, max = 1, null = TRUE)
  ok_unc = is.null(uncertain) || is.function(uncertain) || identical(uncertain, "stop") ||
    (is.logical(uncertain) && length(uncertain) == 1L)
  if (!ok_unc) {
    gptr_abort("`uncertain` takes NA, TRUE, FALSE, \"stop\" or function(state, answer).",
               "invalid_argument", arg = "uncertain",
               expected = "NA, TRUE, FALSE, \"stop\" or a function")
  }
  check_flag(background, "background")
  check_flag(run, ".run")
  check_flag(stdin, ".stdin")
  if (!is.null(budget)) {
    check_list(budget, "budget", named = TRUE)
    bad = setdiff(names(budget), c("tokens", "cost", "turns", "runs"))
    if (length(bad)) {
      gptr_abort(paste0("Unknown budget field: ", paste(bad, collapse = ", "), "."),
                 "invalid_argument", arg = "budget", expected = "tokens, cost, turns and runs")
    }
    for (k in names(budget)) check_number(budget[[k]], paste0("budget$", k), min = 0, null = TRUE)
    # `runs` caps a loop's rounds; a call without a loop ignores it (D-431)
    check_number(budget$runs, "budget$runs", min = 1, int = TRUE, null = TRUE)
  }
  rep_mode = if (is.null(replay)) NULL else gateway_choice(replay, replay_modes(), "replay")
  list(parallel = par_n, choices = choices, levels = lvls, threshold = threshold,
       min_confidence = min_confidence, uncertain = uncertain, background = background,
       budget = budget, replay = rep_mode, opts = gateway_opts(opts), run = run, stdin = stdin,
       until = until)
}

# ------------------------------------------------------------------ the gptr_call record (7.8)

#' Builds the gptr_call record (IC-13): an environment with the bindings of contract 7.8, plus
#' `interp` (the sorted `name=value` pairs of 6.1.4), `literal` (TRUE when the prompt was written
#' in the call, so `template` was given; D-431) and `hold` (TRUE while a started run still needs
#' the record after peter() returned)
#' @noRd
call_new = function(prompt = NULL, template = NULL, interp = character(), session = NULL,
                    context = list(), values = NULL, envir = NULL, ids = list(), args = list(),
                    sys_call = NULL, nframe = NA_integer_) {
  call = new.env(parent = emptyenv())
  call$id = id_new("c", 8L)
  call$prompt = prompt
  call$template = template %||% prompt
  call$literal = !is.null(template)
  call$interp = interp
  call$session = session
  call$context = context
  call$values = values %||% new.env(parent = emptyenv())
  call$envir = envir
  call$ids = ids
  call$args = args
  call$sys_call = sys_call
  call$nframe = nframe
  call$top_level = NA
  call$doc = NULL
  call$sent = NULL
  call$hold = FALSE
  class(call) = "gptr_call"
  call
}

#' Releases a call record on every exit of peter() (rule R2): values removed, `envir` and `sys_call`
#' NULL; a held record is left to gateway_release_held()
#' @noRd
call_release = function(call) {
  if (!inherits(call, "gptr_call")) return(invisible(FALSE))
  if (isTRUE(call$hold)) return(invisible(FALSE))
  v = call$values
  if (is.environment(v)) rm(list = names(v), envir = v)
  call$envir = NULL
  call$sys_call = NULL
  invisible(TRUE)
}

#' The value of context item `i` (leaf function): symbols by name from `envir`, others from
#' `values`; gptr_error_internal after call_release()
#' @noRd
call_value = function(call, i) {
  check_class(call, "gptr_call", "call")
  i = check_number(i, "i", min = 1, max = length(call$context), int = TRUE)
  it = call$context[[i]]
  if (identical(it$kind, "symbol")) {
    env = call$envir
    if (!is.environment(env)) {
      gptr_abort("The gateway call was already released; its context cannot be read.",
                 "internal", detail = "call_value() after call_release()")
    }
    return(get0(it$name, envir = env, inherits = TRUE))
  }
  v = call$values
  if (!is.environment(v) || !exists(it$slot, envir = v, inherits = FALSE)) {
    gptr_abort("The gateway call was already released; its context cannot be read.",
               "internal", detail = "call_value() after call_release()")
  }
  get0(it$slot, envir = v, inherits = FALSE)
}

# ------------------------------------------------------------------ identifiers (6.1.3, IC-42)

#' Aliases declared by registered provider records
#' @noRd
identifier_provider_aliases = function() {
  out = character()
  for (id in registry_names("provider")) {
    out = c(out, as.character(registry_get("provider", id)$aliases))
  }
  out
}

#' Names of plugins that have registry records (sources `plugin:<name>`)
#' @noRd
identifier_plugin_names = function() {
  src = unique(as.character(gptr_registry()$source))
  sub("^plugin:", "", src[startsWith(src, "plugin:")])
}

#' Known identifiers for an argument (never empty or missing names, which no mask can bind).
#' Deterministic: catalog aliases and registry names only, no discovery (IC-74, 07 section 2.1)
#' @noRd
identifier_pool = function(arg) {
  out = switch(arg,
    model = , small_model = , system1 = c(catalog_aliases(), registry_names("provider"),
                                          registry_names("router"), registry_names("model"),
                                          identifier_provider_aliases()),
    mode = session_modes,
    preset = c(gateway_presets(), registry_names("preset")),
    tools = c(registry_names("tool"), gateway_builtin_tools(), gateway_presets()),
    skills = registry_names("skill"),
    agents = registry_names("agent"),
    plugins = , extensions = identifier_plugin_names(),
    character())
  out = as.character(out)
  unique(out[!is.na(out) & nzchar(out)])
}

#' Canonical names matching `name` for `arg`: exact, else after name_norm() for skills, plugins,
#' extensions and agents (IC-42; as ident_mask_vals() binds)
#' @noRd
identifier_match = function(name, arg) {
  pool = identifier_pool(arg)
  if (!length(pool)) return(character())
  if (name %in% pool) return(name)
  if (arg %in% c("skills", "agents", "plugins", "extensions")) {
    return(unique(pool[name_norm(pool) == name_norm(name)]))
  }
  character()
}

#' `identifier_known(name, arg)`: TRUE when `name` is a known identifier for `arg` (contract 7.8)
#' @noRd
identifier_known = function(name, arg) length(identifier_match(name, arg)) > 0L

#' A noun for messages
#' @noRd
ident_noun = function(arg) {
  switch(arg, model = , small_model = , system1 = "model name", mode = "mode name",
         preset = "preset name", tools = "tool name", skills = "skill name",
         plugins = "plugin name", extensions = "extension name", agents = "agent name",
         paste(arg, "name"))
}

#' One-line deparse of an identifier expression
#' @noRd
ident_label = function(expr) {
  paste(deparse_code(expr, width.cutoff = 60L, nlines = 1L), collapse = "")
}

#' Checks character identifiers (a mode is exactly one of the four, contract 6.1). Messages never
#' repeat the value (contract 1.1)
#' @noRd
ident_check_chr = function(x, arg) {
  if (anyNA(x) || any(!nzchar(x))) {
    gptr_abort(paste0("`", arg, "` contains an empty or missing name."), "invalid_argument",
               arg = arg, expected = "non-empty names")
  }
  if (identical(arg, "mode") && (length(x) != 1L || !(x %in% session_modes))) {
    gptr_abort("`mode` must be one of plan, manual, edits, auto or yolo.", "invalid_argument",
               arg = "mode", expected = "plan, manual, edits, auto or yolo")
  }
  x
}

#' Which spec classes an argument accepts
#' @noRd
ident_spec_ok = function(spec, arg) {
  switch(arg,
    model = , small_model = , system1 = inherits(spec, c("gptr_provider", "gptr_router")),
    tools = inherits(spec, "gptr_tool"),
    agents = inherits(spec, "gptr_agent"),
    extensions = TRUE,
    FALSE)
}

#' Accepts a resolved value: character (identifiers), a spec of the right kind, a factory for
#' `extensions`, or a list of those for `tools`/`extensions`; anything else is
#' gptr_error_invalid_identifier naming its class (leaf function)
#' @noRd
ident_accept = function(value, arg, label) {
  if (inherits(value, "AsIs")) class(value) = setdiff(class(value), "AsIs")
  if (is.null(value)) return(NULL)
  if (is.character(value)) return(ident_check_chr(as_utf8(as.character(value)), arg))
  if (inherits(value, "gptr_spec") && ident_spec_ok(value, arg)) return(value)
  if (is.function(value) && identical(arg, "extensions")) return(value)
  if (is.list(value) && !is.object(value) && arg %in% c("tools", "extensions")) {
    return(ident_combine(lapply(value, ident_accept, arg = arg, label = label)))
  }
  gptr_abort(paste0("`", label, "` is a ", class(value)[1L], ", not a ", ident_noun(arg),
                    ". Quote the name (\"", label, "\") or pass a character value."),
             c("invalid_identifier", "invalid_argument"), arg = arg,
             .data = list(class = class(value)[1L]))
}

#' Combines element-wise results: all character -> a character vector, else a list
#' @noRd
ident_combine = function(parts) {
  parts = parts[!vapply(parts, is.null, NA)]
  if (!length(parts)) return(NULL)
  if (all(vapply(parts, is.character, NA))) return(unlist(parts, use.names = FALSE))
  out = list()
  for (p in parts) {
    if (is.character(p)) {
      out = c(out, as.list(p))
    } else if (inherits(p, "gptr_spec") || is.function(p)) {
      out = c(out, list(p))
    } else {
      out = c(out, p)
    }
  }
  out
}

#' The once-per-session `alias_shadowed` message: a known identifier won over a character variable
#' of the same name holding a different value, or a spec the argument accepts with a different name
#' @noRd
ident_shadow_notice = function(nm, hit, arg, envir) {
  if (!exists(nm, envir = envir, inherits = TRUE)) return(invisible(NULL))
  v = get0(nm, envir = envir, inherits = TRUE)
  # only a gptr user makes a spec, so unlike a package's function it is worth naming
  if (inherits(v, "gptr_spec") && ident_spec_ok(v, arg)) v = v$name
  if (is.character(v) && !identical(as.character(v), hit)) {
    gptr_inform(paste0("`", nm, "` was read as the ", ident_noun(arg), " \"", hit, "\", not as ",
                       "your variable of the same name; write !!", nm, " to use the variable."),
                "alias_shadowed", .once = paste0("alias_shadowed:", arg, ":", nm))
  }
  invisible(NULL)
}

#' Echoes once a model name that looks like a decimal version (gpt5.1) and was taken literally
#' @noRd
ident_decimal_notice = function(nm, arg) {
  if (arg %in% c("model", "small_model", "system1") && grepl("[0-9][.][0-9]", nm)) {
    gptr_inform(paste0("The model name `", nm, "` was taken literally as \"", nm,
                       "\"; documents record it quoted."), "notice",
                .once = paste0("decimal:", nm))
  }
  invisible(NULL)
}

#' A symbol: known identifier > bound value > literal name
#' @noRd
ident_symbol = function(nm, arg, envir) {
  hit = identifier_match(nm, arg)
  if (length(hit) > 1L) {
    gptr_abort(paste0("`", nm, "` matches several ", ident_noun(arg), "s (",
                      paste(hit, collapse = ", "), "). Write the one you mean as a string."),
               c("invalid_identifier", "invalid_argument"), arg = arg,
               .data = list(class = "name", candidates = hit))
  }
  if (length(hit) == 1L) {
    ident_shadow_notice(nm, hit, arg, envir)
    return(hit)
  }
  if (exists(nm, envir = envir, inherits = TRUE)) {
    return(ident_accept(get0(nm, envir = envir, inherits = TRUE), arg, nm))
  }
  ident_decimal_notice(nm, arg)
  # a literal name is checked like a string (`mode = fast` fails here, not in the kernel)
  ident_check_chr(nm, arg)
}

#' Spends one step of a reachability walk (ident_holds_env()); TRUE once 100000 steps are spent,
#' and the walk then counts as reaching the mask (leaf function)
#' @noRd
ident_walk_spent = function(seen) {
  n = get0(".n", envir = seen, inherits = FALSE, ifnotfound = 0L) + 1L
  assign(".n", n, envir = seen)
  n > 100000L
}

#' TRUE when the unforced binding `nm` of frame `env` is the default of an unsupplied formal, which
#' R evaluates in `env` itself (missing() forces nothing; a forwarded default counts as supplied,
#' and a forwarded missing argument fails when forced either way). A leaf function.
#' @noRd
ident_lazy_default = function(nm, env) {
  isTRUE(eval(as.call(list(base::missing, as.name(nm))), env))
}

#' TRUE when environment `env` can reach the mask `target`, walking parents up to `stop` or a named
#' environment. Unforced promises other than ident_lazy_default() ones, non-empty dots and active
#' bindings count as reaching it (D-105); `seen` holds visited addresses (rule R2). A leaf function.
#' @noRd
ident_env_reaches = function(env, target, stop, seen, depth) {
  while (is.environment(env)) {
    if (identical(env, target)) return(TRUE)
    if (identical(env, stop) || nzchar(environmentName(env))) return(FALSE)
    key = rlang::obj_address(env)
    if (exists(key, envir = seen, inherits = FALSE)) return(FALSE)
    assign(key, TRUE, envir = seen)
    if (ident_walk_spent(seen)) return(TRUE)
    nms = ls(env, all.names = TRUE, sorted = FALSE)
    if (length(nms) && any(rlang::env_binding_are_active(env, nms))) return(TRUE)
    lazy = if (length(nms)) rlang::env_binding_are_lazy(env, nms) else logical()
    i = 1L
    while (i <= length(nms)) {
      nm = nms[i]
      if (lazy[[i]]) {
        # never read with .subset2(), which would force the promise
        if (!ident_lazy_default(nm, env)) return(TRUE)
      } else if (!identical(.subset2(env, nm), quote(expr = ))) {
        # an unsupplied formal without a default, or empty dots, holds R's missing argument
        if (identical(typeof(.subset2(env, nm)), "...")) return(TRUE)
        if (ident_holds_env(.subset2(env, nm), target, stop, seen, depth + 1L)) return(TRUE)
      }
      i = i + 1L
    }
    env = parent.env(env)
  }
  FALSE
}

#' TRUE when a resolved value can reach the mask `target` through a closure environment, an
#' environment, a list element or an attribute (ident_env_reaches()); nesting deeper than 64 or a
#' walk over 100000 steps counts as reaching it (leaf function)
#' @noRd
ident_holds_env = function(x, target, stop, seen = NULL, depth = 0L) {
  force(x)
  s = if (is.null(seen)) new.env(parent = emptyenv()) else seen
  if (depth > 64L || ident_walk_spent(s)) return(TRUE)
  if (typeof(x) == "closure") return(ident_env_reaches(environment(x), target, stop, s, depth))
  if (is.environment(x)) return(ident_env_reaches(x, target, stop, s, depth))
  at = attributes(x)
  at = at[setdiff(names(at), c("names", "class", "srcref", "srcfile", "wholeSrcref"))]
  i = 1L
  while (i <= length(at)) {
    if (ident_holds_env(at[[i]], target, stop, s, depth + 1L)) return(TRUE)
    i = i + 1L
  }
  if (typeof(x) != "list") return(FALSE)
  i = 1L
  while (i <= length(x)) {
    if (ident_holds_env(.subset2(x, i), target, stop, s, depth + 1L)) return(TRUE)
    i = i + 1L
  }
  FALSE
}

#' The alias mask's bindings for `arg`: each known identifier bound to itself and, for the kinds
#' compared after name_norm(), the unambiguous `_` and `.` spellings of a `-` name (IC-42)
#' @noRd
ident_mask_vals = function(arg) {
  pool = identifier_pool(arg)
  vals = stats::setNames(as.list(pool), pool)
  if (!(arg %in% c("skills", "agents", "plugins", "extensions"))) return(vals)
  alt = unique(c(gsub("-", "_", pool, fixed = TRUE), gsub("-", ".", pool, fixed = TRUE)))
  norm = name_norm(pool)
  for (s in alt[!(alt %in% pool)]) {
    hit = pool[norm == name_norm(s)]
    if (length(hit) == 1L) vals[[s]] = hit
  }
  vals
}

#' Removes from a kept mask the bindings it was given (`vals`) that still hold their value, so its
#' functions see the caller's variables (D-105)
#' @noRd
ident_mask_clear = function(mask, vals) {
  nms = names(vals)[names(vals) %in% ls(mask, all.names = TRUE, sorted = FALSE)]
  if (!length(nms)) return(invisible(NULL))
  plain = !rlang::env_binding_are_lazy(mask, nms) & !rlang::env_binding_are_active(mask, nms)
  for (nm in nms[plain]) {
    if (identical(.subset2(mask, nm), vals[[nm]])) rm(list = nm, envir = mask)
  }
  invisible(NULL)
}

#' Evaluates a call in the alias mask (parent = the caller), detached afterwards (rule R3), on
#' error too, unless the value can reach it (ident_holds_env()); a kept mask loses its aliases
#' (D-105)
#' @noRd
ident_mask = function(expr, arg, envir) {
  vals = ident_mask_vals(arg)
  mask = list2env(if (length(vals)) vals else json_obj(), parent = envir)
  keep = FALSE
  on.exit(if (!keep) `parent.env<-`(mask, emptyenv()), add = TRUE)
  out = ident_accept(eval(expr, mask), arg, ident_label(expr))
  keep = ident_holds_env(out, mask, envir)
  if (keep) ident_mask_clear(mask, vals)
  out
}

#' Checks an element-wise result as a whole: `mode` takes exactly one of the four (contract 6.1);
#' an empty `c()` stays NULL (the settings default)
#' @noRd
ident_whole = function(x, arg) {
  if (identical(arg, "mode") && !is.null(x)) return(ident_check_chr(x, arg))
  x
}

#' Resolves an identifier expression by the table of contract 6.1.3 (the `identifier.resolve`
#' service). Returns NULL, a character vector, a spec, or a list for `tools`/`extensions`.
#' @noRd
resolve_identifier = function(expr, arg, envir) {
  if (is.null(expr)) return(NULL)
  if (is.character(expr)) return(ident_check_chr(as_utf8(expr), arg))
  if (is.symbol(expr)) return(ident_symbol(as.character(expr), arg, envir))
  if (is.call(expr)) {
    head = expr[[1L]]
    if (identical(head, as.name("!")) && length(expr) == 2L && is.call(expr[[2L]]) &&
        identical(expr[[2L]][[1L]], as.name("!")) && length(expr[[2L]]) == 2L) {
      inner = expr[[2L]][[2L]]
      return(ident_accept(eval(inner, envir), arg, ident_label(inner)))
    }
    if (identical(head, as.name("I")) && length(expr) == 2L) {
      return(ident_accept(eval(expr[[2L]], envir), arg, ident_label(expr[[2L]])))
    }
    if (identical(head, as.name("c")) || identical(head, as.name("list"))) {
      items = as.list(expr)[-1L]
      parts = vector("list", length(items))
      i = 1L
      while (i <= length(items)) {
        parts[i] = list(resolve_identifier(items[[i]], arg, envir))
        i = i + 1L
      }
      return(ident_whole(ident_combine(parts), arg))
    }
    if ((identical(head, as.name("+")) || identical(head, as.name("-"))) && length(expr) == 2L) {
      inner = resolve_identifier(expr[[2L]], arg, envir)
      if (!is.character(inner) || length(inner) != 1L) {
        gptr_abort(paste0("`", ident_label(expr), "` needs one name after ", as.character(head),
                          "."), c("invalid_identifier", "invalid_argument"), arg = arg,
                   .data = list(class = class(inner)[1L]))
      }
      return(ident_whole(paste0(as.character(head), inner), arg))
    }
    nm = if (identical(head, as.name("-"))) ident_hyphen_name(expr)
    if (!is.null(nm)) {
      gptr_abort(paste0("`", nm, "` reads as subtraction; quote the name: ", arg, " = \"", nm,
                        "\"."), c("invalid_identifier", "invalid_argument"), arg = arg,
                 .data = list(class = "call"))
    }
    return(ident_mask(expr, arg, envir))
  }
  ident_accept(expr, arg, ident_label(expr))
}

#' The name a bare hyphenated identifier spells (`high-performance-r` parses as subtraction): its
#' symbol and number leaves joined by `-`, else NULL
#' @noRd
ident_hyphen_name = function(expr) {
  if (is.symbol(expr) || (is.numeric(expr) && length(expr) == 1L)) return(as.character(expr))
  if (!is.call(expr) || !identical(expr[[1L]], as.name("-")) || length(expr) != 3L) return(NULL)
  l = ident_hyphen_name(expr[[2L]])
  r = ident_hyphen_name(expr[[3L]])
  if (!is.null(l) && !is.null(r)) paste0(l, "-", r)
}

#' Where the argument `nm` of the call that made frame number `n` was written: the frame that call
#' was made from or, when it passed `nm` on through `...`, the frame of the first call up the chain
#' that names it. An identifier is resolved there, so a function it makes keeps no frame that only
#' forwarded it, nor that frame's forced dots (rule R2). Frames are read by number, never listed.
#' A call made off the stack (from a do.call() envir, or a promise forced after its function
#' returned) has its own frame number as parent, so the walk stops there at its parent.frame().
#' @noRd
ident_home = function(nm, n) {
  repeat {
    sc = sys.call(n)
    p = sys.parents()[n]
    if (p >= n) return(do.call(parent.frame, list(), envir = sys.frame(n)))
    if (p == 0L || nm %in% names(sc) || !any(vapply(as.list(sc), identical, NA, quote(...)))) {
      return(sys.frame(p))
    }
    n = p
  }
}

#' TRUE when the gateway must force the formal's promise (evaluated in its own environment, G3
#' t2b): an unknown symbol bound where it is called, or an I() call
#' @noRd
ident_force_needed = function(expr, arg, envir) {
  if (is.symbol(expr)) {
    nm = as.character(expr)
    if (!nzchar(nm) || identifier_known(nm, arg)) return(FALSE)
    return(exists(nm, envir = envir, inherits = TRUE))
  }
  is.call(expr) && identical(expr[[1L]], as.name("I"))
}

#' Forces a formal's promise and accepts its value (leaf function)
#' @noRd
ident_value = function(x, arg, expr) {
  force(x)
  label = if (is.call(expr) && identical(expr[[1L]], as.name("I"))) expr[[2L]] else expr
  ident_accept(x, arg, ident_label(label))
}

#' Checks agent names: unique syntactic names that are not session accessors (contract 6.1, IC-71)
#' @noRd
agents_check_names = function(nms) {
  if (is.null(nms) || anyNA(nms) || any(!nzchar(nms)) || anyDuplicated(nms) ||
      any(make.names(nms) != nms)) {
    gptr_abort("Agent names must be unique syntactic names, as in agents = list(stats = agent()).",
               "invalid_argument", arg = "agents", expected = "unique syntactic names")
  }
  clash = intersect(nms, session_accessors)
  if (length(clash)) {
    gptr_abort(paste0("Agent names may not equal session accessors: ",
                      paste(clash, collapse = ", "), "."), "invalid_argument", arg = "agents",
               expected = "names other than session accessors")
  }
  invisible(nms)
}

#' TRUE for a call to `agent()`, `gptr_agent()` or `gptr::gptr_agent()` (package code and its
#' documentation write the last form, IC-42)
#' @noRd
agents_is_definition = function(a) {
  if (!is.call(a)) return(FALSE)
  h = a[[1L]]
  identical(h, as.name("agent")) || identical(h, as.name("gptr_agent")) ||
    identical(h, quote(gptr::gptr_agent))
}

#' TRUE when an agent definition call names itself: an argument named `name` (or a prefix) or a
#' non-empty unnamed one, which R binds to gptr_agent()'s first formal `name` (leaf function)
#' @noRd
agents_own_name = function(a) {
  an = names(a)
  if (is.null(an)) an = rep("", length(a))
  k = 2L
  while (k <= length(a)) {
    if (nzchar(an[k]) && startsWith("name", an[k])) return(TRUE)
    if (!nzchar(an[k]) && !identical(a[[k]], quote(expr = ))) return(TRUE)
    k = k + 1L
  }
  FALSE
}

#' Gives each agent definition call of a literal `list(name = agent(...))` that names none its list
#' name (gptr_agent() requires one; contract 6.1)
#' @noRd
agents_named_call = function(expr) {
  nms = names(expr)
  if (is.null(nms)) return(expr)
  j = 2L
  while (j <= length(expr)) {
    a = expr[[j]]
    if (nzchar(nms[j]) && agents_is_definition(a) && !agents_own_name(a)) {
      a$name = nms[j]
      expr[[j]] = a
    }
    j = j + 1L
  }
  expr
}

#' Evaluates `agents =` in a mask where `agent` is gptr_agent() and resolves each definition's
#' `model` and `skills` (IC-34, IC-71); the mask is detached or kept as in ident_mask() (D-105)
#' @noRd
resolve_agents = function(expr, envir) {
  if (is.null(expr)) return(NULL)
  if (is.call(expr) && identical(expr[[1L]], as.name("list"))) {
    n0 = names(expr)
    agents_check_names(if (is.null(n0)) rep("", length(expr) - 1L) else n0[-1L])
    expr = agents_named_call(expr)
  }
  mask = new.env(parent = envir)
  assign("agent", gptr_agent, envir = mask)
  keep = FALSE
  on.exit(if (!keep) `parent.env<-`(mask, emptyenv()), add = TRUE)
  val = eval(expr, mask)
  if (is.null(val)) return(NULL)
  if (!is.list(val) || inherits(val, "gptr_spec") || !length(val)) {
    gptr_abort("`agents` must be a named list, as in agents = list(stats = agent(model = opus)).",
               "invalid_argument", arg = "agents", expected = "a named list of agent definitions")
  }
  nms = names(val)
  agents_check_names(nms)
  out = vector("list", length(val))
  i = 1L
  while (i <= length(val)) {
    sp = val[[i]]
    if (!inherits(sp, "gptr_agent")) {
      gptr_abort(paste0("agents$", nms[i], " is not an agent definition; use agent(...)."),
                 "invalid_argument", arg = "agents", expected = "gptr_agent() definitions")
    }
    if (is.language(sp$model)) sp$model = resolve_identifier(sp$model, "model", envir)
    if (is.language(sp$skills)) sp$skills = resolve_identifier(sp$skills, "skills", envir)
    if (is.null(sp$name) || !nzchar(sp$name)) sp$name = nms[i]
    out[[i]] = sp
    i = i + 1L
  }
  names(out) = nms
  keep = ident_holds_env(out, mask, envir)
  if (keep) ident_mask_clear(mask, list(agent = gptr_agent))
  out
}

on_load(ext_service_set("identifier.resolve", resolve_identifier, provided_by = "P08",
                        builtin = "gateway"))
