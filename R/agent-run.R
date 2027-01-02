# agent-run.R -- the run lifecycle on the reactor (P06, layer L3).
# run_start() registers a run and one reactor task that drives the loop of agent-loop.R; requests
# go through P05's provider_stream(), sequential tool batches through the reactor's tool FIFO.
# Recovery: report 02 section 5.3 with C-33. No run state lives in the namespace (INFRA-15).

#' A new run record (04 section 7.6 fields plus private fields)
#' Safety options are snapshotted for a root run and inherited by nested runs (IC-53); the
#' evaluation environment is held only in `home`, reset at settlement (rule R2).
#' @noRd
run_new = function(s, opts, outer) {
  d = session_data(s)
  live = session_live(s)
  run = new.env(parent = emptyenv())
  class(run) = "gptr_run"
  run$id = id_new("u", 8L)
  run$session = d$id
  run$shell = s
  run$status = "queued"
  run$turn = 0L
  run$opts = opts
  run$opts$safety = opts$safety %||% (if (is.null(outer)) safety_snapshot() else outer$opts$safety)
  # `interactive = FALSE` (04 section 7.6): nobody can answer this run's gate
  if (isFALSE(opts$interactive)) run$opts$safety$can_prompt = FALSE
  run$mode = if (is.null(outer)) d$mode else run_mode_tighter(outer$mode, d$mode)
  run$model = NULL
  run$depth = as.integer(opts$depth %||% d$depth)
  run$parent_run = opts$parent_run %||% (if (is.null(outer)) NULL else outer$id)
  run$signal = new.env(parent = emptyenv())
  run$signal$aborted = FALSE
  run$signal$reason = NULL
  # IC-53 item 3 one-shot approval tokens; the stored condition P08's gateway_signal() reads
  run$signal$control = character()
  run$signal$condition = NULL
  run$started = Sys.time()
  run$children = character()
  run$outer = outer
  run$max_turns = as.integer(opts$max_turns %||% d$max_turns %||% gptr_opt("max_turns"))
  run$budget = run_budget_limits(s, opts, outer)
  # the shared pool of a root without a run (opts$root names a team or fan-out container, IC-66)
  run$budget_root = if (is.null(outer)) run_budget_pool(s, opts) else NULL
  run$usage_start = nrow(d$usage)
  run$near = character()
  run$home = opts$call$envir %||% live$home
  plan = identical(run$mode, "plan") && !is.null(run$home)
  run$scratch = if (plan) new.env(parent = run$home) else NULL
  run$busy = FALSE
  run$settled = FALSE
  run$requested = FALSE
  run$counted_turn = FALSE
  run$attempt = 0L
  run$empty_length_retries = 0L
  run$transfers = character()
  run$timers = character()
  run$fifo = character()
  run$request_ids = character()
  run$nested = list()
  run$nested_count = list()
  run$pending_operator = list()
  run$pending_model = NULL
  run$pending_compact = NULL
  run$compact_finish = NULL
  run$compact_pending = NULL
  run$compact_recovery = NULL
  run$compact_defer = NULL
  run$blocked = NULL
  run$condition = NULL
  run$message = NULL
  run$tool_call = NULL
  run$abort_after_call = FALSE
  if (!is.null(outer)) outer$children = unique(c(outer$children, d$id))
  run
}

#' The safety options of a run, snapshotted at its start (IC-53 item 2)
#' @noRd
safety_snapshot = function() {
  list(ui = getOption("gptr.ui"), interactive = getOption("gptr.interactive"),
       critical_guard = gptr_opt("critical_guard"), secret_guard = gptr_opt("secret_guard"),
       noninteractive_ask = gptr_opt("noninteractive_ask"), protect_size = gptr_opt("protect_size"),
       mode = getOption("gptr.mode"),
       unsafe_no_permissions = isTRUE(gptr_opt("unsafe_no_permissions")),
       can_prompt = gptr_can_prompt(), has_human = gptr_has_human())
}

#' The stricter of two modes (plan < manual < edits < auto < yolo)
#' @noRd
run_mode_tighter = function(a, b) session_modes[min(match(c(a, b), session_modes))]

#' The innermost run whose tool is executing on this call stack, or NULL
#' Finds tool_execute_frame()'s `.gptr_tool_run`, so no package-global stack exists (INFRA-15). A
#' callback in reactor_app_turn() belongs to no run.
#' @noRd
run_current = function() {
  run = console_eval_value(".gptr_tool_run")
  if (inherits(run, "gptr_run")) run
}

#' Where `r` evaluates for this run: the plan-mode scratch overlay (IC-15), else the run's home
#' @noRd
run_eval_env = function(run) {
  if (is.null(run)) return(NULL)
  run$scratch %||% run$home
}

#' Build and dispatch an event of a run (ev_dispatch() redacts the payload)
#' @return The dispatch result (decision, collect and patch events).
#' @noRd
run_emit = function(run, type, ...) session_emit(run$shell, type, ..., .run = run)

#' Build and dispatch an event of a session: for `.run`, else for the session's current run with
#' agent "main"
#' @noRd
session_emit = function(s, type, ..., .run = NULL) {
  d = session_data(s)
  live = session_live(s)
  ev = ev_new(type, session = d$id, run = (.run %||% live$run)$id,
              agent = .run$opts$agent %||% "main", turn = d$turns, ...)
  ev_dispatch(type, ev, session = s, ctx = live$ctx)
}

#' The UI backend of a run (the `ui.get` service of P11), or NULL
#' @noRd
run_ui = function(run) {
  if (!ext_service_has("ui.get")) return(NULL)
  tryCatch(ext_service_get("ui.get")(run$shell), error = function(e) NULL)
}

# The L2 dispatcher reaches the session only through its run and the helpers below (03 section
# 2.2; test-arch-layers.R).

#' The data environment of a run's session
#' @noRd
run_data = function(run) session_data(run$shell)

#' The live record of a run's session, or NULL
#' @noRd
run_live = function(run) session_live(run$shell)

#' The ctx of a run's session, or NULL
#' @noRd
run_ctx = function(run) {
  live = session_live(run$shell)
  if (is.null(live)) NULL else live$ctx
}

#' The id of a ctx's session, or NULL for a process-level ctx
#' @noRd
run_ctx_sid = function(ctx) {
  s = ctx$session
  if (is.null(s)) NULL else session_data(s)$id
}

#' Append a message (a tool result) to a run's session; returns the entry id invisibly
#' @noRd
run_append_message = function(run, msg) session_append(run$shell, entry_message(msg))

#' Append a custom entry to a run's session; returns the entry id invisibly
#' @noRd
run_append_custom = function(run, type, data) {
  session_append(run$shell, entry_custom(type, data))
}

# ---------------------------------------------------------------------------- recovery

# Provider error texts collected by Pi (MIT licence; packages/ai/src/utils/overflow.ts and
# retry.ts at 1b347794) via report 02 section 5.3, plus libcurl texts; PCRE, case-insensitive.
overflow_patterns = c(
  "prompt (?:is )?too long", "request_too_large", "input is too long for requested model",
  "exceeds the context window",
  "exceeds (?:the )?(?:model'?s )?maximum context length(?: of [\\d,]+ tokens?|\\s*\\([\\d,]+\\))",
  "input token count.*exceeds the maximum", "maximum prompt length is \\d+",
  "reduce the length of the messages", "maximum context length is \\d+ tokens",
  "exceeds (?:the )?maximum allowed input length of [\\d,]+ tokens?",
  "input \\(\\d+ tokens\\) is longer than the model'?s context length \\(\\d+ tokens\\)",
  "exceeds the limit of \\d+", "exceeds the available context size",
  "greater than the context length", "context window exceeds limit", "exceeded model token limit",
  "too large for model with \\d+ maximum context length",
  "prompt has [\\d,]+ tokens?, but the configured context size is [\\d,]+ tokens?",
  "model_context_window_exceeded", "prompt too long; exceeded (?:max )?context length",
  "range of input length should be", "context[_ ]length[_ ]exceeded", "too many tokens",
  "token limit exceeded")
non_overflow_patterns = c("^(Throttling error|Service unavailable):", "rate limit",
                          "too many requests")
bodyless_overflow_pattern = "^4(?:00|13)\\s*(?:status code)?\\s*\\(no body\\)"
# a plan's session, weekly or model-family limit ("You've hit your Opus limit"), not a throttle
plan_limit_pattern = "hit (?:the session|your(?! rate)[^\\n]{0,40}?) limit\\b"
non_retryable_pattern = paste(c(
  "GoUsageLimitError", "FreeUsageLimitError", "Monthly usage limit reached", "available balance",
  "insufficient_quota", "out of budget", "quota exceeded", "billing",
  "subscription_sharing_usage_limit_exceeded", plan_limit_pattern), collapse = "|")
retryable_pattern = paste(c(
  "overloaded", "currently experiencing high demand", "rate.?limit", "too many requests",
  "(?<![0-9])(?:429|500|502|503|504|520|524)(?![0-9])", "service.?unavailable", "server.?error",
  "internal.?error", "provider.?returned.?error",
  "exceeded request buffer limit while retrying upstream", "network.?error",
  "connection.?error", "connection.?refused", "connection.?lost", "other side closed",
  "fetch failed", "getaddrinfo", "ENOTFOUND", "EAI_AGAIN", "upstream.?connect",
  "reset before headers", "socket hang up", "socket connection was closed", "timed? out",
  "timeout", "terminated", "websocket.?closed", "websocket.?error", "ended without",
  "stream ended before message_stop", "stream ended before a terminal response event",
  "http2 request did not get a response", "retry delay", "you can retry your request",
  "try your request again", "please retry your request", "ResourceExhausted",
  "subscription_sharing_usage_unavailable", "subscription_sharing_user_unavailable",
  "could not resolve host", "failed to connect", "recv failure", "send failure",
  "ssl connect error", "transfer closed with", "empty reply from server"), collapse = "|")

#' Does any of the patterns match the text? (PCRE, case-insensitive)
#' @noRd
any_match = function(patterns, x) {
  any(vapply(patterns, function(p) grepl(p, x, perl = TRUE, ignore.case = TRUE), NA))
}

#' The error text of a message: its `error_message` when that is one string, else ""
#' @noRd
run_error_text = function(msg) {
  x = if (is.list(msg)) msg[["error_message"]] else NULL
  if (rlang::is_string(x)) x else ""
}

#' A context window in tokens (one positive finite number), else NA
#' @noRd
overflow_window = function(x) {
  if (!(is.numeric(x) || is.character(x)) || length(x) != 1L) return(NA_real_)
  x = suppressWarnings(as.numeric(x))
  if (is.finite(x) && x > 0) x else NA_real_
}

#' One token count of a usage record: 0 when left out (P05's legacy zero), NA when unknown or not
#' one nonnegative number (IC-74)
#' @noRd
overflow_count = function(usage, field) {
  if (!field %in% names(usage)) return(0)
  x = usage[[field]]
  if (!is.numeric(x) || length(x) != 1L || !is.finite(x) || x < 0) return(NA_real_)
  as.numeric(x)
}

#' Is a response a context overflow? (report 02 section 5.3 `is_context_overflow()`)
#' Signals: the error class, the provider's error text, reported usage over the window; known
#' counts are a lower bound and an estimate proves nothing (IC-74). Never an error.
#' @noRd
is_context_overflow = function(message, context_window = NULL, error = NULL) {
  if (identical(err_class(error), "context_overflow")) return(TRUE)
  if (!is.list(message)) return(FALSE)
  err = run_error_text(message)
  if (identical(message[["stop_reason"]], "error") && nzchar(err) &&
      !any_match(non_overflow_patterns, err)) {
    if (any_match(overflow_patterns, err)) return(TRUE)
    if (identical(message[["provider"]], "cerebras") && any_match(bodyless_overflow_pattern, err)) {
      return(TRUE)
    }
  }
  window = overflow_window(context_window)
  usage = message[["usage"]]
  if (is.na(window) || !is.list(usage) || isTRUE(usage[["estimated"]])) return(FALSE)
  input = sum(overflow_count(usage, "input"), overflow_count(usage, "cache_read"), na.rm = TRUE)
  if (identical(message[["stop_reason"]], "stop") && input > window) return(TRUE)
  identical(message[["stop_reason"]], "length") &&
    identical(overflow_count(usage, "output"), 0) && input >= window * 0.99
}

#' Does an error text describe a transient failure? (non-retryable patterns win)
#' @noRd
retryable_error_text = function(text) {
  if (!rlang::is_string(text) || !nzchar(text)) return(FALSE)
  if (grepl(non_retryable_pattern, text, perl = TRUE, ignore.case = TRUE)) return(FALSE)
  grepl(retryable_pattern, text, perl = TRUE, ignore.case = TRUE)
}

#' The HTTP status of an error record as one integer, else NA
#' @noRd
err_status = function(err) {
  st = if (is.list(err)) err[["status"]] else NULL
  if (!(is.numeric(st) || is.character(st)) || length(st) != 1L) return(NA_integer_)
  suppressWarnings(as.integer(st))
}

#' The gptr class name of an error record (`list(class, status, ...)` of an `error` event)
#' @noRd
err_class = function(err) {
  cls = if (is.list(err)) err[["class"]] else NULL
  cls = if (is.character(cls)) cls[!is.na(cls) & nzchar(cls)] else character()
  cls = setdiff(sub("^gptr_error_", "", cls),
                c("gptr_error", "error", "condition", "provider", "timeout"))
  if (length(cls)) return(cls[[1L]])
  st = err_status(err)
  if (is.na(st)) return(NA_character_)
  if (st %in% c(401L, 403L)) return("auth")
  if (st == 429L) return("rate_limit")
  if (st >= 500L) return("overloaded")
  NA_character_
}

#' The condition classes of a failed request (most specific first)
#' @noRd
provider_classes = function(err) {
  k = err_class(err)
  if (is.na(k)) return("provider")
  if (startsWith(k, "timeout")) return(c(k, "timeout"))
  if (k %in% c("auth", "rate_limit", "spend_cap", "retry_after", "overloaded", "context_overflow",
               "network", "redirect", "billing", "plan_limit", "cli_check", "model_refused")) {
    return(c(k, "provider"))
  }
  "provider"
}

#' Is a failed request transient, to be retried at agent level?
#' Never an overflow (compaction recovers it), a provider's definitive answer, or one of gptr's
#' own local failures, whose message is gptr's text, not a provider's.
#' @noRd
run_retryable = function(msg, err) {
  if (is_context_overflow(msg, NULL, err)) return(FALSE)
  text = run_error_text(msg)
  k = err_class(err)
  if (!is.na(k) && k %in% c("spend_cap", "auth", "retry_after", "redirect", "billing",
                            "context_overflow", "no_key", "not_available", "untrusted",
                            "invalid_argument", "invalid_spec", "missing_package", "process",
                            "plan_limit", "cli_check", "model_refused")) {
    return(FALSE)
  }
  quota = grepl(non_retryable_pattern, text, perl = TRUE, ignore.case = TRUE)
  if (!is.na(k) && k %in% c("overloaded", "rate_limit", "network", "timeout_idle",
                            "timeout_first_byte", "timeout_connect")) {
    return(!quota)
  }
  st = err_status(err)
  if (!is.na(st) && (st %in% c(408L, 409L, 429L, 529L) || st >= 500L)) return(!quota)
  retryable_error_text(text)
}

#' Agent-level retry delays in seconds: 2 s, then 4 s (C-33)
#' @noRd
agent_retry_delay = function(attempt) c(2, 4)[min(attempt, 2L)]

# ---------------------------------------------------------------------------- freeze and input

#' Freeze the prompt at the first run: `session_start` (collect), then `prompt.freeze` (P07) or
#' freeze_fallback(); blocks the handlers return join the first user message
#' @return The input messages, with the collected blocks inserted.
#' @noRd
run_freeze = function(run, input) {
  s = run$shell
  d = session_data(s)
  if (length(d$frozen)) return(input)
  collected = run_emit(run, "session_start", reason = session_start_reason(d))
  if (ext_service_has("prompt.freeze")) {
    # P07's prompt_compose() options plus `start`, `interactive` and `refreeze` (IC-52)
    fopts = run$opts
    fopts$start = collected
    fopts$interactive = fopts$interactive %||% isTRUE(fopts$safety$can_prompt)
    fopts$refreeze = isTRUE(d$refreeze)
    fr = ext_service_get("prompt.freeze")(s, fopts)
    if (!length(d$frozen)) d$frozen = fr
  } else {
    freeze_fallback(s)
  }
  d$refreeze = FALSE
  blocks = if (is.list(collected)) collected$blocks else NULL
  if (length(blocks) && !is.null(input)) input = input_insert_blocks(input, blocks)
  input
}

#' The `session_start` reason of a session's first freeze
#' @noRd
session_start_reason = function(d) {
  if (!is.null(d$fork_of)) return("fork")
  if (identical(d$kind, "child")) return("child")
  if (identical(d$kind, "replayed")) return("replay")
  if (length(d$entries)) return("resume")
  "new"
}

#' The fallback freeze used before P07 is loaded: empty T0/T1 and the four core tools' JSON, each
#' through freeze_tool_decl() as at any freeze (04 section 9.1)
#' @noRd
freeze_fallback = function(s) {
  d = session_data(s)
  live = session_live(s)
  ctx = if (is.null(live)) NULL else live$ctx
  core = c("read", "r", "edit", "write")
  decls = lapply(core, function(n) freeze_tool_decl(tool_lookup(n, d$id), ctx))
  keep = !vapply(decls, is.null, NA)
  fr = list(t0 = "", t1 = "", tools_json = json_encode(decls[keep]), tool_names = core[keep],
            sections = frozen_sections_df(list()))
  d$frozen = fr
  session_append(s, entry_custom("gptr.frozen",
                                 list(preset = d$preset, t0 = "", t1 = "",
                                      toolsJson = fr$tools_json,
                                      toolNames = I(fr$tool_names), sections = list(),
                                      model = d$model, mode = d$mode)))
  invisible(fr)
}

#' The frozen declaration `{name, description, input_schema}` of a tool (04 section 9.1), or NULL
#' (absent, not `available(ctx)`, no object schema; a failing callback adds a diagnostic)
#' @noRd
freeze_tool_decl = function(tool, ctx) {
  if (is.null(tool)) return(NULL)
  left_out = function(why) {
    registry_diagnostic("session", "freeze", "tool_left_out",
                        paste0("tool ", tool[["name"]], " is not frozen: ", why))
    NULL
  }
  avail = tool[["available"]]
  if (is.function(avail)) {
    ok = tryCatch(isTRUE(avail(ctx)), error = function(e) {
      left_out(paste0("available() failed: ", conditionMessage(e)))
      FALSE
    })
    if (!ok) return(NULL)
  }
  params = tool[["parameters"]]
  schema = if (is.function(params)) {
    tryCatch(params(ctx), error = function(e) e)
  } else {
    tool_schema(tool) %||% list(type = "object", properties = json_obj())
  }
  if (inherits(schema, "error")) {
    return(left_out(paste0("parameters() failed: ", conditionMessage(schema))))
  }
  if (!is.list(schema) || !identical(schema[["type"]], "object")) {
    return(left_out("its parameters are not a JSON Schema with type \"object\""))
  }
  list(name = tool[["name"]], description = tool[["description"]], input_schema = schema)
}

#' Insert context blocks contributed by session_start handlers into the first user message,
#' after its leading context blocks and before its text
#' @noRd
input_insert_blocks = function(input, blocks) {
  for (i in seq_along(input)) {
    m = input[[i]]
    if (!is.list(m) || !identical(m[["role"]], "user")) next
    content = m$content
    pos = which(!vapply(content, function(b) identical(b$type, "context"), NA))
    at = if (length(pos)) pos[[1L]] - 1L else length(content)
    m$content = append(content, blocks, after = at)
    input[[i]] = m
    break
  }
  input
}

# ---------------------------------------------------------------------------- the next request

#' The model record of the next request: a pending `ctx$set_model()` switch first, then the router
#' (`router.call`, IC-69) for `router:` models, else the session's model
#' A decision-only model is refused before any request is built (IC-74, D-017). The run's first
#' request to the session's model prepares it, as the gateway's checks do (model_prepare()
#' discovers an Ollama model only without current evidence, D-251).
#' @noRd
run_target = function(run) {
  d = session_data(run$shell)
  run_apply_pending_model(run)
  if (startsWith(d$model, "router:")) return(run_route(run, "turn"))
  if (is.null(run$model) || !identical(run$model_key, d$model)) {
    rec = run_model_ready(run, d$model)
    stream_chat_model(rec)
    if (catalog_ollama_route(rec, NULL)) rec = model_prepare(rec$ref, run$opts$safety)
    run$model = rec
    run$model_key = d$model
  }
  if (!is.null(d$thinking)) {
    run$model$thinking = model_clamp_thinking(run$model$thinking_levels, d$thinking, run$model$ref)
  }
  run$model
}

#' The model record of `ref` for the run's next request, after the consent and replay checks: a
#' selected Ollama model is prepared (discovered when its evidence is missing or stale, then
#' resolved again; 07 section 2), as System 1 does; another globally registered provider is
#' inventoried through provider_ready(prepare = TRUE); a provider registered for the session only
#' is left to provider_stream()'s preflight
#' @noRd
run_model_ready = function(run, ref) {
  sid = session_data(run$shell)$id
  rec = run_model_resolve(ref, sid)
  # Router fallbacks and in-run model switches also need consent before model preparation.
  pr = provider_effective(registry_get("provider", rec$provider, session = sid)) %||%
    provider_get(rec$provider)
  call = run$opts$call
  egress_check(rec$provider, pr, run$opts$safety %||% list(),
                context = context_mode(call$args$opts))
  replay_guard(pr %||% rec, mode = replay_mode(call$args$replay))
  if (!is.null(registry_model_spec(ref, sid))) return(rec)
  provider_ready(rec, pr, safety = stream_safety(NULL, run), prepare = TRUE,
                   replay = call$args$replay)
}

#' Resolve a model reference for a session: P05's catalog, else a provider spec registered for
#' this session only (04 section 6.1), named alone for its first model or narrowed to a model;
#' an id may hold a colon (an Ollama tag, IC-74), so `:<suffix>` is a thinking level only when
#' it is one
#' @noRd
run_model_resolve = function(ref, sid) {
  rec = model_resolve(ref, strict = FALSE)
  if (!is.null(rec)) return(rec)
  pr = registry_get("provider", ref, session = sid)
  if (inherits(pr, "gptr_provider") && length(pr$models)) return(model_resolve(pr))
  if (grepl("/", ref, fixed = TRUE)) {
    pr = tryCatch(registry_get("provider", sub("/.*$", "", ref), session = sid),
                  error = function(e) NULL)
    if (inherits(pr, "gptr_provider")) {
      mid = sub("^[^/]*/", "", ref)
      rec = session_model_resolve(pr, mid)
      if (!is.null(rec)) return(rec)
      pos = regexpr(":[^:]*$", mid)
      level = if (pos > 0L) substring(mid, pos + 1L) else ""
      if (level %in% catalog_thinking_levels) {
        rec = session_model_resolve(pr, substr(mid, 1L, pos - 1L))
        if (!is.null(rec)) {
          rec$thinking = model_clamp_thinking(rec$thinking_levels, level, rec$ref)
          return(rec)
        }
      }
    }
  }
  model_resolve(ref)
}

#' The model record of a session-registered provider spec's model `id` (by `id`, or the `ref` P08's
#' specs may carry), or NULL when the spec declares no such model
#' @noRd
session_model_resolve = function(pr, id) {
  model_id = function(m) as.character(m[["id"]] %||% sub("^[^/]*/", "", m[["ref"]] %||% ""))
  keep = Filter(function(m) is.list(m) && identical(model_id(m), id), pr$models %||% list())
  if (!length(keep)) return(NULL)
  pr$models = keep[1L]
  model_resolve(pr)
}

#' Ask the session's router for the model (IC-69); an unusable answer falls back to the default
#' chat model with a diagnostic. Only a model other than the path's last `model_change` is a
#' switch: it appends `model_change` and `gptr.router` and emits `route`.
#' @noRd
run_route = function(run, reason = "turn") {
  s = run$shell
  d = session_data(s)
  router = sub("^router:", "", d$model)
  res = tryCatch(ext_service_get("router.call")(s, reason), error = function(e) e)
  ans = if (inherits(res, "error")) {
    list(why = paste0("failed: ", conditionMessage(res)))
  } else {
    route_answer(res, run)
  }
  path = entries_path(d)
  state = NULL
  rec = ans$rec
  if (is.null(rec)) {
    registry_diagnostic("session", "router", "router_fallback",
                        paste0("router ", router, " ", ans$why, "; using the default model"))
    rec = route_default(router, run)
    state = path_custom(path, "gptr.router")$data$state
  } else if (is.list(res)) {
    state = res[["state"]]
  }
  run$model = rec
  run$model_key = NULL
  if (identical(path_model_ref(path), rec$ref)) return(rec)
  if (!is.null(state) && inherits(tryCatch(json_encode(state), error = function(e) e), "error")) {
    registry_diagnostic("session", "router", "router_state",
                        paste0("router ", router, " returned a state that is not JSON; not kept"))
    state = NULL
  }
  session_append(s, entry_model_change(rec$ref, rec$thinking, "router"))
  session_append(s, entry_custom("gptr.router",
                                 compact(list(router = router, state = state, model = rec$ref,
                                              reason = reason))))
  run_emit(run, "route", route = "router", router = router, model = rec$ref, reason = reason)
  rec
}

#' The model record of a router's answer (`list(model, thinking, state)` or a model reference),
#' as `list(rec)`, or `list(why)` when the answer is unusable
#' @noRd
route_answer = function(res, run) {
  ref = if (is.list(res)) res[["model"]] else res
  if (!rlang::is_string(ref) || !nzchar(ref)) {
    return(list(why = "gave no model"))
  }
  rec = tryCatch(run_model_ready(run, ref), error = function(e) e)
  if (inherits(rec, "error")) {
    return(list(why = paste0("chose a model that does not resolve (", ref, "): ",
                             conditionMessage(rec))))
  }
  if (identical(rec$type, "classifier")) {
    return(list(why = paste0("chose the System 1 model ", rec$ref, ", which cannot hold a ",
                             "conversation")))
  }
  th = if (is.list(res)) res[["thinking"]] else NULL
  if (rlang::is_string(th)) {
    rec$thinking = model_clamp_thinking(rec$thinking_levels, th, rec$ref)
  }
  list(rec = rec)
}

#' The default chat model a router falls back to (a decision-only default is refused)
#' @noRd
route_default = function(router, run) {
  ref = model_default("chat")
  if (is.null(ref)) {
    gptr_abort(paste0("router ", router, " gave no model and no model is set up. Run ",
                      "gptr_setup()."),
               "unknown_model", ref = session_data(run$shell)$model, suggestions = character())
  }
  rec = run_model_ready(run, ref)
  stream_chat_model(rec)
  rec
}

#' The model of the last `model_change` entry of a path, or NULL
#' @noRd
path_model_ref = function(path) {
  for (e in rev(path)) if (identical(e$type, "model_change")) return(entry_model_ref(e))
  NULL
}

#' The request for a target: the `request.build` service (P07) then image elision, or the fallback
#' (which elides before it estimates)
#' @return `list(context, view, tokens_est, components)`.
#' @noRd
run_build = function(run, target) {
  s = run$shell
  d = session_data(s)
  messages = path_context(d$entries, d$leaf)
  block = run_identity(run, target, messages)
  previous = NULL
  for (m in rev(messages)) {
    if (!identical(m$role, "operator")) next
    for (b in m$content) {
      if (identical(b$kind, "gptr_runtime")) {
        previous = b$text
        break
      }
    }
    if (!is.null(previous)) break
  }
  if (!identical(previous, block$text)) {
    note = msg_operator("reminder", block$text)
    note$content = list(block)
    run_append_message(run, note)
  }
  if (ext_service_has("request.build")) {
    req = ext_service_get("request.build")(s, target, NULL)
    req$context$messages = images_elide(s, req$context$messages, target)
  } else {
    req = request_fallback(run, target)
  }
  req$context$request_id = req$context$request_id %||% id_new("q", 12L)
  req$context$session_id = req$context$session_id %||% session_data(s)$id
  est = prompt_request_estimate(req$context, target$api, req$context$session_id)
  req$tokens_est = est$total
  req$components = est$components
  req
}

#' Small current-request identity context: configuration and reported metadata have separate
#' labels. Changes append an operator entry so the request remains an append-only history.
#' `messages` are the path's context messages (`path_context()`): the projection keeps their
#' operator messages in order and drops only failed turns, which the search skips, so both reach
#' the projected request's note and response model.
#' @noRd
run_identity = function(run, target, messages) {
  quote = function(x) encodeString(substr(x %||% "unknown", 1L, 200L), quote = '"')
  reported = NULL
  for (m in rev(messages)) {
    if (identical(m$role, "assistant") && identical(m$provider, target$provider) &&
        identical(m$api, target$api) && identical(m$model, target$id) && !msg_failed(m)) {
      if (rlang::is_string(m$response_model) && nzchar(m$response_model)) {
        reported = m$response_model
      }
      break
    }
  }
  cli = target$api %in% c("cli-claude", "cli-codex")
  requested = session_data(run$shell)$model
  route = if (identical(requested, target$ref)) {
    paste0("requested/resolved ", quote(target$ref))
  } else {
    paste0("requested ", quote(requested), "; resolved ", quote(target$ref))
  }
  body = paste0("Current request in gptr/Peter (R): ", route, " via ", quote(target$api), ".",
    if (cli) paste0(" CLI model argument: ", quote(pcli_model_id(target)), "."),
    " Prior completed response_model: ", if (is.null(reported)) "not reported" else quote(reported),
    ". Current response metadata may arrive after generation; ",
    "console footers show it when supplied. Configuration does not verify backend identity. ",
    "Use gptr::gptr_models()/gptr::gptr_providers() for R-session routes; ",
    "CLI helper/delegate choices are separate.")
  block_context("gptr_runtime", body)
}

#' The fallback request before P07 is loaded: the projected messages after image elision (so the
#' estimate counts what is sent) and the frozen tools
#' @noRd
request_fallback = function(run, target) {
  s = run$shell
  d = session_data(s)
  fr = d$frozen
  msgs = images_omit(project_messages(d$entries, d$leaf, target), elided_image_ids(d))
  msgs = images_elide(s, msgs, target)
  tools = lapply(fr$tool_names %||% character(), function(n) tool_lookup(n, d$id))
  tools = Filter(Negate(is.null), tools)
  context = list(system = list(t0 = fr$t0 %||% "", t1 = fr$t1 %||% ""),
                 tools_json = json_verbatim(fr$tools_json %||% "[]"), tools = tools,
                 messages = msgs,
                 cache_plan = list(anchors = character(), tail_ttl = "5m", key = ""),
                 params = list(max_tokens = model_request_max_tokens(target),
                               thinking = target$thinking, effort = NULL, tool_choice = "auto",
                               returns = run$opts$returns, temperature = NULL),
                 session_id = d$id, request_id = id_new("q", 12L))
  est = prompt_request_estimate(context, target$api, d$id)
  list(context = context, view = NULL, tokens_est = est$total, components = est$components)
}

#' The `request_params` patch chain over the adapter's declared non-prefix fields (IC-69)
#' @noRd
run_request_params = function(run, target, params) {
  adapter = tryCatch(adapter_get(target$api), error = function(e) NULL)
  fields = adapter$capabilities$request_params %||% character()
  if (!length(fields)) return(params)
  res = run_emit(run, "request_params", provider = target$provider, model = target$ref,
                 params = params[intersect(names(params), fields)], budget = run_left(run))
  patched = if (is.list(res)) res$params else NULL
  if (!is.list(patched)) return(params)
  bad = setdiff(names(patched), fields)
  if (length(bad)) {
    registry_diagnostic("session", "request_params", "ignored_patch",
                        paste0("request_params handlers may not patch: ",
                               paste(bad, collapse = ", ")))
  }
  for (f in intersect(names(patched), fields)) params[f] = list(patched[[f]])
  params
}

#' Older images projected as omitted when a request exceeds the model's image count or 32 MB (IC-67)
#' `messages` already omit the path's elisions; every copy of the oldest image goes at once, listed
#' once per copy in one `gptr.image_elision` entry kept on the path.
#' @noRd
images_elide = function(s, messages, target) {
  info = images_scan(messages)
  max_n = suppressWarnings(as.numeric(target[["max_images"]] %||% NA))
  keep = rep(TRUE, nrow(info))
  over = function() (is.finite(max_n) && sum(keep) > max_n) || sum(info$bytes[keep]) > 32 * 1024^2
  while (any(keep) && over()) keep[info$id %in% info$id[which(keep)[[1L]]]] = FALSE
  if (all(keep)) return(messages)
  session_append(s, entry_custom("gptr.image_elision", list(images = I(info$id[!keep]))))
  images_omit(messages, info$id[!keep], info)
}

#' The messages with one image per id in `ids`, oldest first, projected as its omission text (IC-67)
#' A copy attached after the elision (by peter$plot(<id>)) is sent.
#' @noRd
images_omit = function(messages, ids, info = images_scan(messages)) {
  if (!length(ids)) return(messages)
  for (r in seq_len(nrow(info))) {
    k = match(info$id[r], ids)
    if (is.na(k)) next
    ids = ids[-k]
    messages[[info$msg[r]]]$content[[info$block[r]]] =
      block_text(paste0("[image omitted: peter$plot(\"", info$id[r], "\")]"))
  }
  messages
}

#' Image ids elided on the session's path, one per omitted copy
#' @noRd
elided_image_ids = function(d) {
  ids = character()
  for (e in entries_path(d)) {
    if (identical(e$type, "custom") && identical(e$custom_type, "gptr.image_elision")) {
      ids = c(ids, as.character(unlist(e$data$images)))
    }
  }
  ids
}

# ---------------------------------------------------------------------------- answers and state

#' Structured final answers (`opts$returns`, INFRA-25): the final text, or the content of the one
#' code fence it is (D-434), parsed, validated and designated as the run's value; a mismatch, or a
#' schema that cannot be applied, is a notice
#' @noRd
run_returns = function(run) {
  schema = run$opts$returns
  if (is.null(schema)) return(invisible(NULL))
  s = run$shell
  txt = session_data(s)$last_text
  if (rlang::is_string(txt)) {
    txt = sub("(?s)^\\s*```\\w*[ \t]*\r?\n(.*?)\r?\n[ \t]*```\\s*$", "\\1", txt, perl = TRUE)
  }
  val = if (rlang::is_string(txt)) tryCatch(json_decode(txt), error = function(e) NULL) else NULL
  chk = if (is.null(val)) NULL else tryCatch(schema_validate(schema, val), error = function(e) e)
  if (is.null(chk) || inherits(chk, "error") || !isTRUE(chk$ok)) {
    why = if (is.null(chk)) {
      " (not JSON)"
    } else if (inherits(chk, "error")) {
      paste0(" (the schema cannot be applied: ", conditionMessage(chk), ")")
    } else {
      paste0(": ", paste(chk$errors, collapse = "; "))
    }
    gptr_inform(paste0("the final answer does not match `returns`", why), "notice")
    return(invisible(NULL))
  }
  session_value_set(s, "returns", chk$input)
  invisible(NULL)
}

#' Persist JSON-able per-plugin state (`ctx$state()`) as gptr.ext entries when it changed; an
#' emptied state is persisted as `{}` so a resume does not bring the old one back
#' @noRd
plugin_state_persist = function(s) {
  live = session_live(s)
  if (is.null(live)) return(invisible(NULL))
  d = session_data(s)
  for (plugin in ls(live$ext)) {
    st = get(plugin, envir = live$ext)
    if (!is.environment(st)) next
    vals = as.list(st, sorted = TRUE)
    if (!length(vals)) {
      if (!length(d$ext[[plugin]])) next
      vals = json_obj()
    }
    if (identical(d$ext[[plugin]], vals)) next
    ok = tryCatch({
      json_encode(vals)
      TRUE
    }, error = function(e) FALSE)
    if (!ok) next
    ext = d$ext
    ext[[plugin]] = vals
    d$ext = ext
    session_append(s, entry_custom("gptr.ext", list(plugin = plugin, state = vals)))
  }
  invisible(NULL)
}

#' Update the session's estimator multiplier from provider-reported usage (03 section 12.5)
#' Only a reported prompt total updates it, never an estimate, an unknown count (IC-74) or a
#' plan-cli turn's sum over the CLI's model calls (D-202).
#' @noRd
run_estimator_update = function(run, msg) {
  d = session_data(run$shell)
  u = msg[["usage"]]
  if (!is.list(u) || isTRUE(u[["estimated"]]) || identical(msg[["route"]], "plan-cli")) {
    return(invisible(NULL))
  }
  counts = vapply(c("input", "cache_read", "cache_write_5m", "cache_write_1h"),
                  function(f) overflow_count(u, f), 1)
  est = run$tokens_est %||% 0
  if (anyNA(counts) || !(sum(counts) > 0) || !isTRUE(est > 0)) return(invisible(NULL))
  prior = switch(run$model$provider %||% "", anthropic = 1.35, google = 1.10, 1.00)
  state = d$estimator %||% list(m = prior, n = 0L)
  d$estimator = est_multiplier(state, estimated = est, reported = sum(counts), prior = prior)
  invisible(NULL)
}

#' Context size projection (03 section 12.5): the last provider-reported total plus the
#' multiplier times P07's estimate of the messages sent after it (elided images as omitted)
#' The anchor is the newest compaction or reported total (an unknown one is none, IC-74).
#' @noRd
context_tokens = function(s) {
  d = session_data(s)
  path = entries_path(d)
  m = d$estimator$m %||% 1
  est = function(entries, fr = NULL) {
    msgs = Filter(Negate(msg_failed), unlist(lapply(entries, entry_messages), recursive = FALSE))
    context = list(system = list(t0 = fr$t0, t1 = fr$t1), tools_json = fr$tools_json %||% "",
                   messages = images_omit(msgs, elided_image_ids(d)))
    prompt_request_estimate(context, session_id = d$id)$total
  }
  for (i in rev(seq_along(path))) {
    if (identical(path[[i]]$type, "compaction")) {
      return(m * est(entry_compaction_cut(path), d$frozen))
    }
    total = reported_total(path[[i]])
    if (!is.na(total)) return(total + m * est(path[-seq_len(i)]))
  }
  m * est(path, d$frozen)
}

#' The provider-reported total of an entry (an assistant reply that did not fail), else NA; a
#' plan-cli reply's total sums the CLI's model calls of a turn, no context size (D-202)
#' @noRd
reported_total = function(e) {
  m = e$message
  if (!identical(e$type, "message") || !is.list(m) || !identical(m$role, "assistant") ||
      msg_failed(m) || identical(m$route, "plan-cli")) {
    return(NA_real_)
  }
  u = m$usage
  if (!is.list(u) || isTRUE(u[["estimated"]])) return(NA_real_)
  total = u[["total"]]
  if (!is.numeric(total) || length(total) != 1L || !is.finite(total) || total < 0) {
    return(NA_real_)
  }
  as.numeric(total)
}

# ---------------------------------------------------------------------------- starting and waiting

#' Run a session to settlement under the interrupt policy (`console.interrupt_policy`, P14, else
#' abort-only); raises nothing itself: the gateway maps statuses to conditions (04 section 6.1.2)
#' @return `s`, invisibly.
#' @noRd
session_run = function(s, input, opts = list()) {
  run = run_start(s, input, opts)
  wait = function() run_wait(run, background = TRUE)
  if (ext_service_has("console.interrupt_policy")) {
    ext_service_get("console.interrupt_policy")(wait, list(run), mode = "call")
  } else {
    run_abort_only(wait, run)
  }
  invisible(s)
}

#' The abort-only interrupt policy: abort the run, then re-signal the interrupt
#' @noRd
run_abort_only = function(expr_fun, run) {
  tryCatch(expr_fun(), interrupt = function(cnd) {
    run_abort(run, "interrupt")
    run_resignal_interrupt()
  })
}

#' Re-signal an interrupt after cleanup (report 02 section 5.8): enclosing handlers see it, and
#' without one the evaluation returns to the top level
#' @noRd
run_resignal_interrupt = function() {
  cnd = structure(class = c("interrupt", "condition"), list(message = "", call = NULL))
  signalCondition(cnd)
  invokeRestart("abort")
}

#' Start a run without blocking: attach a detached copy, refuse a running session (`busy`), count
#' nested peter() calls (IC-66), freeze the prompt, append the input, register with the reactor
#' @return A `gptr_run` held by the reactor until it settles.
#' @noRd
run_start = function(s, input, opts = list()) {
  check_class(s, "gptr_session", "s")
  check_list(opts, "opts")
  input = run_input(input)
  outer = run_current()
  run_outer_check(outer)
  # IRkernel and knitr run cells and chunks without R's task callbacks, so the history log
  # (env-history.R) never starts the epoch of an in-place edit there (D-367)
  if (is.null(outer) && front_end() %in% c("jupyter", "quarto", "knitr")) env_size_epoch()
  live = session_attach(s)
  d = session_data(s)
  if (!is.null(live$run) || identical(d$status, "running")) {
    gptr_abort(paste0("session ", d$id, " is running; steer it with gptr_steer() or wait for it"),
               "busy", session = d$id)
  }
  if (!is.null(outer)) run_count_nested(outer, opts)
  run = run_new(s, opts, outer)
  replay_notice(s)
  input = run_initial_input(run, input)
  # Startup failures settle the registered run before re-signalling the original condition.
  started = tryCatch({
    live$run = run
    d$status = "running"
    d$reason = NULL
    d$condition = NULL
    d$budget = run$budget
    if (is.null(d$parent_id)) last_set(s)
    reactor_run_add(run)
    input = run_freeze(run, input)
    run_emit(run, "agent_start")
    run_emit(run, "turn_start")
    if (!is.null(input)) run_append_messages(run, input)
    run_wire(run)
    TRUE
  }, error = function(e) e, interrupt = function(e) e)
  if (!isTRUE(started)) {
    if (inherits(started, "interrupt")) {
      on.exit({
        signalCondition(started)
        invokeRestart("abort")
      }, add = TRUE)
      suspendInterrupts(tryCatch(run_abort(run, "interrupt"),
                                 error = function(e) NULL, interrupt = function(e) NULL))
    } else {
      run_fail(run, started)
      stop(started)
    }
  }
  run
}

#' Normalise the input of a run: NULL, one message, or a list of messages
#' @noRd
run_input = function(input) {
  if (is.null(input)) return(NULL)
  if (is.list(input) && !is.null(input[["role"]])) return(list(input))
  if (is.list(input) && length(input) &&
      all(vapply(input, function(m) is.list(m) && !is.null(m[["role"]]), NA))) {
    return(input)
  }
  gptr_abort("`input` must be a message or a list of messages", "invalid_argument", arg = "input",
             expected = "a message from msg_user() or a list of messages")
}

#' Without input the older queue head opens the turn (D-242): the first follow-up (a deferred
#' prompt) when no steer is older, and the steers sent after it join at the loop's start poll;
#' else the queued steers (a leftover steer, or a follow-up without a time). With an empty queue
#' the run continues from the leaf when the path awaits a response, else there is nothing to run
#' @noRd
run_initial_input = function(run, input) {
  if (!is.null(input)) return(input)
  d = session_data(run$shell)
  fu = d$queue$follow_up
  st = d$queue$steer
  if (length(fu) && (!length(st) || isTRUE(fu[[1L]]$t <= (st[[1L]]$t %||% Inf)))) {
    return(run_take(run, "follow_up"))
  }
  for (which in c("steer", "follow_up")) {
    if (length(d$queue[[which]])) return(run_take(run, which))
  }
  msgs = Filter(function(m) !(identical(m$role, "assistant") && msg_failed(m)),
                path_messages(entries_path(d)))
  if (length(msgs) && !msg_final(msgs[[length(msgs)]])) return(NULL)
  gptr_abort("nothing to run: no input, an empty queue and a finished answer", "invalid_argument",
             arg = "input", expected = "a message or queued items")
}

#' Wire a run: the loop, its reactor task, the heartbeat and the callbacks that provider_stream()
#' injects into adapters (IC-33); the closures capture a frame that holds only `run` (rule R2)
#' @noRd
run_wire = function(run) {
  run$gate = function(call) {
    dec = perm_check(call, run)
    # no dispatcher stops an adapter's run after the user's abort answer: the gate does
    if (isTRUE(run$abort_after_call)) {
      run$signal$reason = "user"
      run$signal$aborted = TRUE
    }
    dec
  }
  run$tool_result = function(result, call) tool_result_message(result, call)
  run$mcp_dispatch = function(message) ext_service_get("mcp.dispatch_local")(message, run$shell)
  run$loop = loop_new(max_turns = run$max_turns,
                      steering = function() run_take(run, "steer"),
                      follow_up = function() run_take(run, "follow_up"),
                      finish_turn = function(turn) run_finish_turn(run, turn),
                      emit = function(type, ...) run_emit(run, type, ...))
  run$task = reactor_task(function() run_drive(run), run = run)
  # touch the lock now and every 10 minutes, so an active session's lock never looks stale (IC-59)
  run_heartbeat(run)
  invisible(run)
}

#' Count peter() calls made from one `r` evaluation (gptr.max_nested_calls, IC-66); the children of
#' one team or fan-out share `opts$nested_group` and count once
#' @noRd
run_count_nested = function(outer, opts) {
  tc = outer$tool_call
  if (is.null(tc)) return(invisible(NULL))
  counts = outer$nested_count
  keys = unique(c(counts[[tc$id]], opts$nested_group %||% id_new("g", 8L)))
  counts[[tc$id]] = keys
  outer$nested_count = counts
  cap = gptr_opt("max_nested_calls")
  if (length(keys) > cap) {
    gptr_abort(paste0("too many peter() calls in one evaluation (limit ", cap,
                      ", option gptr.max_nested_calls)"),
               "budget", kind = "nested_calls", budget = cap, used = length(keys),
               session = outer$session)
  }
  invisible(length(keys))
}

#' End the code of a tool whose run was stopped while it waited for other runs: an ordinary error,
#' so the code neither goes on without the answers nor starts another sub-agent (D-481)
#' @noRd
run_outer_check = function(outer = run_current()) {
  if (is.null(outer) || !run_halted(outer)) return(invisible(NULL))
  gptr_abort("This run was stopped, so its code ends here.", "tool",
             tool = outer$tool_call[["name"]] %||% "r", status = "aborted")
}

#' Pump the reactor until `until()` holds (by default until every run settled or, with
#' `background`, was sent to the background) or `timeout` seconds passed; a nested pump runs only
#' the awaited runs' FIFO tools (IC-57). The wait of a run's tool gives an app its turn when the
#' app waits for gptr with a time limit; not while gptr_mcp_serve() listens, whose requests come
#' through `later` too (D-481).
#' @return `invisible(TRUE)` when `until()` holds.
#' @noRd
run_wait = function(runs, timeout = Inf, background = FALSE, until = NULL) {
  if (inherits(runs, "gptr_run")) runs = list(runs)
  done = until %||% function() {
    all(vapply(runs, function(r) isTRUE(r$settled) || (background && isTRUE(r$opts$background)),
               NA))
  }
  if (done()) return(invisible(TRUE))
  allow = if (reactor_nested()) vapply(runs, function(r) r$id, "")
  # no R tool runs in the middle of the code whose wait a callback interrupts
  if (reactor_in_app_turn()) allow = character()
  turns = !is.null(run_current()) && isTRUE(reactor_get()$timed)
  step = function() {
    if (turns && is.null(the$mcp_server)) reactor_app_turn()
    done()
  }
  ok = reactor_pump(until = step, slice_ms = 100L, allow_runs = allow, timeout = timeout)
  run_outer_check()
  invisible(isTRUE(ok) || done())
}

#' Append messages and emit their events; the first user message of a run opens a prompt turn
#' @noRd
run_append_messages = function(run, msgs) {
  s = run$shell
  d = session_data(s)
  for (m in msgs) {
    if (identical(m$role, "user") && !isTRUE(run$counted_turn) && !isTRUE(run$requested)) {
      d$turns = d$turns + 1L
      run$counted_turn = TRUE
    }
    session_append(s, entry_message(m))
    run_emit(run, "message_start", role = m$role)
    run_emit(run, "message_end", role = m$role, message = m)
  }
  invisible(NULL)
}

# ---------------------------------------------------------------------------- driving the loop

#' The reactor task of a run: one loop action per call while not waiting
#' @return `FALSE` once settled; `0` (due now) after a step that advanced the loop, else `TRUE`.
#' @noRd
run_drive = function(run) {
  if (isTRUE(run$settled)) return(FALSE)
  if (isTRUE(run$busy)) return(TRUE)
  state = run$loop$state
  tryCatch({
    if (is.null(run$compact_pending)) run_step(run) else run_compact_resume(run)
  }, error = function(e) run_fail(run, e))
  if (isTRUE(run$settled)) FALSE else if (identical(run$loop$state, state)) TRUE else 0
}

#' One step: abort when signalled, else the loop's next action
#' @noRd
run_step = function(run) {
  if (isTRUE(run$signal$aborted)) return(run_abort(run, run$signal$reason %||% "user"))
  act = loop_next(run$loop)
  switch(act$action,
    request = run_begin_request(run, act$messages),
    tools = run_tools(run, act),
    end = run_settle(run, act$reason),
    invisible(NULL))
}

#' Is the run aborted (signalled) or already settled, for example by a hook that called
#' `ctx$abort()` during the current step?
#' @noRd
run_halted = function(run) isTRUE(run$settled) || isTRUE(run$signal$aborted)

#' Take every queued steer, or the first follow-up, and turn each into a message (IC-55, D-242);
#' steers become relays once the run has made a request; one `queue_update` names each item
#' @noRd
run_take = function(run, which) {
  d = session_data(run$shell)
  q = d$queue
  n = if (identical(which, "steer")) length(q$steer) else min(1L, length(q$follow_up))
  if (!n) return(list())
  items = q[[which]][seq_len(n)]
  q[[which]] = q[[which]][-seq_len(n)]
  d$queue = q
  for (item in items) queue_emit(run$shell, "take", which, item, .run = run)
  lapply(items, queue_item_message, which, relay = isTRUE(run$requested))
}

#' Did a turn hit the output token limit before producing any visible text or tool call?
#' @noRd
run_empty_length = function(msg) {
  is.list(msg) && identical(msg$stop_reason, "length") &&
    !length(msg_calls(msg)) && !nzchar(trimws(msg_text(msg)))
}

#' The loop's finish_turn hook: a blocked gate or an abort ends the run; an empty length stop gets
#' one bounded continuation nudge before failing with status error; a partial reply at the output
#' limit is a notice
#' @noRd
run_finish_turn = function(run, turn) {
  if (!is.null(run$blocked)) return(list(action = "end", reason = "blocked"))
  if (isTRUE(run$signal$aborted)) return(list(action = "end", reason = "aborted"))
  if (run_empty_length(turn$message)) {
    if (run$empty_length_retries < 1L) {
      run$empty_length_retries = run$empty_length_retries + 1L
      nudge = msg_operator(
        "reminder",
        paste0("Your previous response hit the output token limit before producing any reply or ",
               "tool call. Keep reasoning brief and output your reply or tool call now.")
      )
      return(list(action = "continue", messages = list(nudge)))
    }
    run$condition = run_condition(
      run, turn$message, "provider",
      message = "The model hit its output token limit before producing a reply or tool call."
    )
    return(list(action = "end", reason = "error"))
  }
  run$empty_length_retries = 0L
  if (identical(turn$message$stop_reason, "length")) {
    gptr_inform("The reply stopped at the model's output limit, so it may be incomplete.", "notice")
  }
  NULL
}

#' Start a turn's request: pending operator messages and queued messages first
#' @noRd
run_begin_request = function(run, messages) {
  ops = run$pending_operator
  run$pending_operator = list()
  run_append_messages(run, c(ops, messages))
  run$requested = TRUE
  run$boundary_compacted = FALSE
  run$overflow_used = FALSE
  run_request(run)
}

#' Make one model request (also used for retries)
#' A provider_stream() refusal (the IC-74 preflight reads the run's safety snapshot) ends the run
#' with status error; a preparation hook that aborts stops it before any transfer starts.
#' @noRd
run_request = function(run, check_compact = TRUE) {
  s = run$shell
  d = session_data(s)
  live = session_live(s)
  if (run_halted(run)) return(run_abort(run, run$signal$reason %||% "user"))
  if (check_compact && identical(run$attempt, 0L) && !isTRUE(run$boundary_compacted)) {
    run_compact_check(run)
    if (!is.null(run$compact_pending)) return(invisible(NULL))
  }
  target = run_target(run)
  if (run_halted(run)) return(run_abort(run, run$signal$reason %||% "user"))
  req = run_build(run, target)
  hit = budget_check(s, req$tokens_est)
  while (!is.null(hit)) {
    if (!run_budget_extend(run, hit)) return(run_stop_budget(run, hit))
    hit = budget_check(s, req$tokens_est)
  }
  if (ext_service_has("prefix.guard")) {
    # gptr.check_prefix = "error" (04 section 3.1) ends the run; other failures are diagnostics
    tryCatch(ext_service_get("prefix.guard")(s, target, req$view), error = function(e) {
      if (inherits(e, "gptr_error_internal") && identical(gptr_opt("check_prefix"), "error")) {
        stop(e)
      }
      registry_diagnostic("session", "prefix.guard", "service_error", conditionMessage(e))
    })
  }
  run$request_id = req$context$request_id
  run$request_ids = c(run$request_ids, run$request_id)
  run$tokens_est = req$tokens_est
  ledger_add(s, run$request_id, req$components)
  run_emit(run, "before_request", provider = target$provider, model = target$ref,
           request_id = run$request_id, view = req$view, tokens_est = req$tokens_est)
  if (run_halted(run)) return(run_abort(run, run$signal$reason %||% "user"))
  req$context$params = run_request_params(run, target, req$context$params)
  if (run_halted(run)) return(run_abort(run, run$signal$reason %||% "user"))
  run$acc = acc_new()
  run$rs = new.env(parent = emptyenv())
  run$last_error = NULL
  run$request_started = Sys.time()
  run$request_closed = FALSE
  run$busy = TRUE
  run$status = "requesting"
  run$turn = run$loop$turn
  # IC-33: the run's gate, tool-result builder and MCP dispatcher reach the adapter via `opts`
  opts = list(signal = run$signal, state = live$adapter, memo = live$memo, run = run$id,
              session = d$id, gate = run$gate, tool_result = run$tool_result)
  if (ext_service_has("mcp.dispatch_local")) opts$mcp_dispatch = run$mcp_dispatch
  cb = run_stream_callbacks(run)
  tid = provider_stream(target, req$context, opts, emit = cb$emit, done = cb$done, run = run)
  tid = as.character(tid)
  if (length(tid) == 1L && !is.na(tid)) run$transfers = c(run$transfers, tid)
  invisible(NULL)
}

#' The emit/done callbacks of a request; their frame holds only the run (rule R2)
#' @noRd
run_stream_callbacks = function(run) {
  list(emit = function(ev) run_on_event(run, ev), done = function(msg) run_on_done(run, msg))
}

# ---------------------------------------------------------------------------- stream callbacks

#' INFRA-02 events: delta-only agent events, redacted per content block with a streaming hold-back;
#' the informational tool events of the CLI routes (04 section 8.5) reach the session's hooks
#' @noRd
run_on_event = function(run, ev) {
  if (isTRUE(run$settled) || isTRUE(run$request_closed)) return(invisible(NULL))
  run$acc$push(ev)
  type = ev$type
  if (identical(type, "start")) {
    run$status = "streaming"
    run_emit(run, "message_start", role = "assistant")
  } else if (type %in% c("text_delta", "thinking_delta", "toolcall_delta")) {
    kind = sub("_delta$", "", type)
    key = as.character(ev$index)
    x = get0(key, envir = run$rs, inherits = FALSE)
    if (is.null(x)) {
      x = list(rs = redact_stream("stream"), kind = kind)
      assign(key, x, envir = run$rs)
    }
    safe = x$rs$push(ev$delta)
    if (nzchar(safe)) run_emit(run, "message_update", index = ev$index, kind = kind, delta = safe)
  } else if (type %in% c("text_end", "thinking_end", "toolcall_end")) {
    run_flush_deltas(run, as.character(ev$index))
  } else if (identical(type, "error")) {
    run$last_error = ev$error
  } else if (type %in% c("retry_start", "retry_end", "tool_execution_start",
                         "tool_execution_end")) {
    args = ev[setdiff(names(ev), c("type", "ts", "session", "run", "agent", "turn"))]
    do.call(run_emit, c(list(run, type), args))
  }
  invisible(NULL)
}

#' Flush completed blocks, or all remaining blocks in index order; remove each redactor before
#' emitting so a repeated end cannot flush it twice. Failed-closed held text (D-010) is dropped.
#' @noRd
run_flush_deltas = function(run, keys = ls(run$rs)) {
  for (key in keys[order(as.integer(keys))]) {
    x = get0(key, envir = run$rs, inherits = FALSE)
    if (is.null(x)) next
    rm(list = key, envir = run$rs)
    rest = tryCatch(x$rs$flush(), error = function(e) {
      registry_diagnostic("session", "message_update", class(e)[[1L]], conditionMessage(e))
      ""
    })
    if (nzchar(rest)) {
      run_emit(run, "message_update", index = as.integer(key), kind = x$kind, delta = rest)
    }
  }
  invisible(NULL)
}

#' The final assistant message of a request (called once by provider_stream())
#' @noRd
run_on_done = function(run, msg) {
  if (isTRUE(run$settled) || isTRUE(run$request_closed)) return(invisible(NULL))
  run$request_closed = TRUE
  tryCatch(run_response(run, msg), error = function(e) run_fail(run, e))
  invisible(NULL)
}

#' Account, append and hand the response to the loop (or to recovery when it failed)
#' Reported usage is kept as reported, unknown counts NA (IC-74); a reply with no count at all is
#' estimated (`estimated = TRUE`, 04 section 4.3), unless no provider bills it (D-251).
#' @noRd
run_response = function(run, msg) {
  s = run$shell
  d = session_data(s)
  run_flush_deltas(run)
  if (!run_usage_reported(msg[["usage"]])) {
    msg$usage = if (run_unbilled(msg, run$last_error)) {
      usage_new(input = 0, output = 0)
    } else {
      usage_new(input = run$tokens_est %||% 0, output = est_tokens(msg_text(msg), "prose"),
                estimated = TRUE)
    }
  }
  row = usage_row(msg, session = d$id, agent = run$opts$agent %||% "main",
                  parent_id = d$parent_id %||% NA_character_, started = run$request_started,
                  seconds = max(0, as.numeric(difftime(Sys.time(), run$request_started,
                                                       units = "secs"))),
                  multiplier = d$estimator$m %||% 1)
  row$request_id = run$request_id
  row = usage_add_durable(s, row)
  ledger_mark_cached(s, run$request_id, usage_as(msg[["usage"]])[["cache_read"]])
  run_emit(run, "usage", row = row)
  run_estimator_update(run, msg)
  session_append(s, usage_message_entry(msg, row))
  run_emit(run, "message_end", role = "assistant", message = msg)
  run$message = msg
  if (identical(msg$stop_reason, "error")) return(run_response_error(run, msg))
  if (run$attempt > 0L) {
    run_emit(run, "retry_end", attempt = run$attempt, ok = TRUE)
    run$attempt = 0L
  }
  if (identical(msg$stop_reason, "stop") && is_context_overflow(msg, run$model$context)) {
    run$pending_compact = "overflow"
  }
  budget_near(run)
  run$busy = FALSE
  loop_response(run$loop, msg)
  invisible(NULL)
}

#' Did the provider report usage? TRUE when P05 accepts the record (usage_as()) and it holds at
#' least one known positive token count; a partial report is a report (IC-74)
#' @noRd
run_usage_reported = function(usage) {
  if (!is.list(usage)) return(FALSE)
  u = tryCatch(usage_as(usage), error = function(e) NULL)
  if (is.null(u)) return(FALSE)
  counts = vapply(c("input", "output", "cache_read", "cache_write_5m", "cache_write_1h"),
                  function(f) as.numeric(u[[f]]), 1)
  any(!is.na(counts) & counts > 0)
}

#' Did no provider bill a failed reply? It has no content, and its request was rejected (an HTTP
#' status of 400 or more) or never received (a network error or connect timeout) (D-251)
#' @noRd
run_unbilled = function(msg, err) {
  if (!identical(msg[["stop_reason"]], "error") || length(msg[["content"]])) return(FALSE)
  st = err_status(err)
  if (!is.na(st)) return(st >= 400L)
  err_class(err) %in% c("network", "timeout_connect")
}

#' Recovery of a failed request: one compact-and-retry on overflow for each request of the run
#' (D-463), at most two agent-level retries of transient errors, else the error ends the run
#' (report 02 sections 2.8-2.9, C-33)
#' @noRd
run_response_error = function(run, msg) {
  err = run$last_error %||% list()
  if (is_context_overflow(msg, run$model$context, err)) {
    if (!isTRUE(run$overflow_used) && ext_service_has("compact.run")) {
      run$overflow_used = TRUE
      compacted = run_compact(run, "overflow")
      if (!is.null(run$compact_pending)) {
        run$compact_recovery = msg
        run$busy = FALSE
        return(invisible(NULL))
      }
      if (isTRUE(compacted)) return(run_schedule_request(run, 0))
    }
    return(run_overflow_stop(run, msg))
  }
  if (run_retryable(msg, err) && run$attempt < 2L) {
    run$attempt = run$attempt + 1L
    delay = agent_retry_delay(run$attempt)
    run_emit(run, "retry_start", attempt = run$attempt, delay = delay, class = err_class(err))
    return(run_schedule_request(run, delay))
  }
  if (run$attempt > 0L) run_emit(run, "retry_end", attempt = run$attempt, ok = FALSE)
  run$condition = run_condition(run, msg, provider_classes(err))
  run_response_final(run, msg)
}

#' Finish overflow recovery without discarding the original failed response
#' @noRd
run_overflow_stop = function(run, msg) {
  run$condition = run_condition(
    run, msg, c("context_overflow", "provider"),
    message = paste0("the context is still too large",
                     if (isTRUE(run$overflow_used)) " after one compaction and retry" else "",
                     ": ", msg$error_message %||% "context overflow"),
    tokens = run_overflow_tokens(msg))
  run_response_final(run, msg)
}

#' The prompt tokens the provider reported for an overflowing request, else NA: gptr's own
#' estimate (`estimated = TRUE`) and the zeros of an unbilled request are not its count (IC-74)
#' @noRd
run_overflow_tokens = function(msg) {
  u = msg[["usage"]]
  if (!is.list(u) || isTRUE(u[["estimated"]]) || !run_usage_reported(u)) return(NA_real_)
  overflow_count(u, "input")
}

#' Hand a failed response to the loop, which ends the run
#' @noRd
run_response_final = function(run, msg) {
  run$busy = FALSE
  loop_response(run$loop, msg)
  invisible(NULL)
}

#' Re-send the current request after `delay` seconds (an interruptible reactor timer)
#' @noRd
run_schedule_request = function(run, delay) {
  run$busy = TRUE
  id = reactor_timer(at = reactor_now() + delay, fn = function() {
    tryCatch(run_request(run), error = function(e) run_fail(run, e))
  }, run = run)
  run$timers = c(run$timers, id)
  invisible(NULL)
}

#' The unsignalled condition object stored for a terminal status (04 section 2.2)
#' @noRd
run_condition = function(run, msg, cls, message = NULL, ...) {
  err = run$last_error %||% list()
  d = session_data(run$shell)
  rid = err[["request_id"]]
  if (!rlang::is_string(rid)) rid = run$request_id %||% NA_character_
  # a plan limit's `reason` and `resets_at` (08 section 3.7) travel in the error record
  gptr_condition(message %||% msg$error_message %||% "the model request failed", cls, "error",
                 c(list(provider = run$model$provider %||% NA_character_,
                        model = run$model$ref %||% d$model, status = err_status(err),
                        request_id = rid, error_type = err_class(err), session = d$id, ...),
                   err[intersect(c("reason", "resets_at"), names(err))]))
}

# ---------------------------------------------------------------------------- compaction, budgets

#' Compaction at a request boundary: the agent's own (`peter$compact()`), the pending one after a
#' silent overflow, or the threshold's (compact.should); a router session is asked for the
#' compaction model first (IC-69)
#' @noRd
run_compact_check = function(run) {
  s = run$shell
  live = session_live(s)
  asked = live$compact_asked
  live$compact_asked = NULL
  reason = if (is.null(asked)) run$pending_compact else "manual"
  run$pending_compact = NULL
  if (is.null(reason) && ext_service_has("compact.should")) {
    should_fun = ext_service_get("compact.should")
    should = tryCatch(isTRUE(should_fun(s, context_tokens(s))), error = function(e) FALSE)
    if (should) reason = "threshold"
  }
  if (is.null(reason) || !ext_service_has("compact.run")) return(invisible(FALSE))
  if (startsWith(session_data(s)$model, "router:")) run_route(run, "compaction")
  invisible(run_compact(run, reason, asked$focus))
}

#' Compact the run's session (`compact.run`): TRUE when it did; a failure is a diagnostic
#' @noRd
run_compact = function(run, reason, focus = NULL) {
  prior = run$compact_defer
  run$compact_defer = TRUE
  on.exit({
    run$compact_defer = prior
  }, add = TRUE)
  result = tryCatch(list(ok = TRUE, value = {
    if (is.null(run$compact_pending)) {
      ext_service_get("compact.run")(run$shell, reason, focus)
    } else {
      run$compact_pending$poll()
    }
  }), error = function(e) {
    registry_diagnostic("session", "compaction", "compaction_failed", conditionMessage(e))
    list(ok = FALSE, value = NULL)
  })
  if (inherits(result$value, "gptr_compaction_pending")) {
    run$compact_pending = result$value
    return(invisible(FALSE))
  }
  run$compact_pending = NULL
  if (result$ok) run$boundary_compacted = TRUE
  result$ok
}

#' Resume the request boundary only after its retained checkpoint completes
#' @noRd
run_compact_resume = function(run) {
  if (run_halted(run)) return(run_abort(run, run$signal$reason %||% "user"))
  ok = run_compact(run, NULL)
  if (!is.null(run$compact_pending) || run_halted(run)) return(invisible(NULL))
  original = run$compact_recovery
  run$compact_recovery = NULL
  if (!is.null(original)) {
    if (isTRUE(ok)) return(run_schedule_request(run, 0))
    return(run_overflow_stop(run, original))
  }
  run_request(run, check_compact = FALSE)
}

#' A budget amount as the run's messages show it: tokens as format_count() (2.0M), a cost as
#' format_cost(), turns as they are
#' @noRd
run_budget_amount = function(kind, x) {
  switch(kind, tokens = format_count(x), cost = format_cost(x), format(x))
}

#' Why a budget stops the run: the next request's estimate when it, not the usage, crosses a token
#' budget; else the budget reached
#' @noRd
run_budget_reason = function(hit) {
  amt = function(x) run_budget_amount(hit$kind, x)
  if (identical(hit$kind, "tokens") && hit$used < hit$budget) {
    return(paste0("the next request (~", amt(hit$estimate), " tokens) would exceed the tokens ",
                  "budget of this call (", amt(hit$budget), "; used ", amt(hit$used), ")"))
  }
  paste0("the ", hit$kind, " budget of this call (", amt(hit$budget), ") is reached (used ",
         amt(hit$used), ")")
}

#' Ask to extend a reached budget by the same amount (ask_human: the run's UI only)
#' @noRd
run_budget_extend = function(run, hit) {
  if (!isTRUE(run$opts$safety$can_prompt)) return(FALSE)
  ui = run_ui(run)
  if (is.null(ui) || !isTRUE(tryCatch(ui$has_ui(), error = function(e) FALSE))) return(FALSE)
  who = agent_label(run)
  reason = run_budget_reason(hit)
  title = paste0(if (!identical(who, "main")) paste0("sub-agent ", who, ": "),
                 toupper(substr(reason, 1L, 1L)), substring(reason, 2L), ".")
  ans = tryCatch(ui$select(title, c("Extend it by the same amount", "Stop the run"), default = 2L),
                 error = function(e) NA_integer_)
  if (!identical(suppressWarnings(as.integer(ans)), 1L)) return(FALSE)
  for (r in run_chain(run)) {
    if (identical(r$budget[[hit$kind]], hit$budget)) {
      b = r$budget
      b[[hit$kind]] = 2 * hit$budget
      r$budget = b
      return(TRUE)
    }
  }
  FALSE
}

#' Stop a run at a request boundary because a budget is reached (status budget)
#' @noRd
run_stop_budget = function(run, hit) {
  s = run$shell
  d = session_data(s)
  session_append(s, entry_custom("gptr.budget", hit))
  run_emit(run, "budget_exceeded", kind = hit$kind, budget = hit$budget, used = hit$used,
           estimate = hit$estimate)
  run$condition = gptr_condition(run_budget_reason(hit), c(paste0("budget_", hit$kind), "budget"),
                                 "error", c(hit, list(session = d$id)))
  run_settle(run, "budget")
}

# ---------------------------------------------------------------------------- tools

#' Hand a turn's tool calls to the dispatcher: through the reactor's tool FIFO when any call is
#' sequential, directly when all are concurrent or the batch is truncated; `run$fifo` lets
#' settlement cancel a job that has not started
#' @noRd
run_tools = function(run, act) {
  # what the model was offered: the frozen array and every tool_change addition (D-248)
  offered = names(prompt_tools_known(run$shell, run_data(run)$frozen)$decls)
  calls = lapply(act$calls, function(b) call_record(run, b, offered))
  run$status = "tools"
  run$busy = TRUE
  job = function() {
    tryCatch({
      out = dispatch_tools(run, calls)
      if (!isTRUE(run$settled)) {
        run$busy = FALSE
        run$status = "boundary"
        loop_results(run$loop, out$messages, out$terminate)
      }
    }, error = function(e) run_fail(run, e))
    invisible(NULL)
  }
  sequential = any(vapply(calls, function(cl) {
    is.null(cl$tool) || !identical(cl$tool$execution, "concurrent")
  }, NA))
  if (sequential && !isTRUE(act$truncated)) {
    run$fifo = c(run$fifo, reactor_enqueue_tool(run, job))
  } else {
    job()
  }
  invisible(NULL)
}

# ---------------------------------------------------------------------------- settle and abort

#' Settle a run with a loop end reason: status, stored condition, released frame bindings (rule R2),
#' `agent_end`
#' @noRd
run_settle = function(run, reason) {
  if (isTRUE(run$settled)) return(invisible(NULL))
  run$settled = TRUE
  s = run$shell
  d = session_data(s)
  live = session_live(s)
  status = switch(reason, aborted = "aborted", error = "error", max_turns = "max_turns",
                  blocked = "blocked", budget = "budget", "idle")
  # A nested checkpoint has no ordinary message_end; charge it before persistence and agent_end.
  finish = run$compact_finish
  run$compact_finish = NULL
  run$compact_pending = NULL
  run$compact_recovery = NULL
  if (is.function(finish)) {
    failed = function(e) {
      run_accounting_error(run, e)
      tryCatch(
        registry_diagnostic("session", "compaction_usage", class(e)[[1L]],
                            paste0("the checkpoint charge could not be completed: ",
                                   conditionMessage(e))),
        error = function(e) NULL, interrupt = function(e) NULL)
    }
    tryCatch(finish(), error = failed, interrupt = failed)
  }
  # Cleanup still completes; failed durability reaches the existing gateway error path.
  if (!is.null(run$accounting_error)) status = "error"
  if (identical(status, "max_turns") && is.null(run$condition)) {
    run$condition = gptr_condition(
      paste0("the run stopped after ", run$max_turns, if (identical(run$max_turns, 1L)) " turn" else
               " turns"), "max_turns", "error",
      list(max_turns = run$max_turns, session = d$id))
  }
  if (identical(status, "error") && is.null(run$condition)) {
    run$condition = run_condition(run, run$message %||% list(), "provider")
  }
  # a switch no later request took applies at the end; a failure is a diagnostic, not a failed run
  ref = run$pending_model$ref
  tryCatch(run_apply_pending_model(run), error = function(e) {
    registry_diagnostic("session", "set_model", class(e)[[1L]],
                        paste0("the model switch to ", ref, " was not applied: ",
                               conditionMessage(e)))
  })
  status = run_settle_persist(run, status)
  d$status = status
  d$reason = if (is.null(run$condition)) NULL else conditionMessage(run$condition)
  d$condition = run$condition
  # 04 section 2.2: the condition object travels in the run; P08's gateway_signal() reads it here
  run$signal$condition = run$condition
  run$status = status
  run$home = NULL
  run$scratch = NULL
  run$outer = NULL
  run$opts["call"] = list(NULL)
  ids = as.character(c(run$task, run$timers, run$transfers, run$fifo))
  ids = ids[!is.na(ids) & nzchar(ids)]
  if (length(ids)) tryCatch(reactor_cancel(ids), error = function(e) NULL)
  if (!is.null(live)) {
    if (identical(live$run, run)) live$run = NULL
    # on a CLI route a run is one request, so its peter$compact() waits for the next prompt
    keep = identical(run$model[["type"]], "cli") || isTRUE(live$compact_asked$keep)
    if (!keep) live$compact_asked = NULL
  }
  reactor_run_remove(run)
  u = d$usage
  run_emit(run, "agent_end", status = status, reason = d$reason,
           usage = u[u$request_id %in% run$request_ids, , drop = FALSE], doc = run$opts$doc,
           turns = d$turns)
  if (is.null(d$parent_id)) last_set(s)
  invisible(NULL)
}

#' Apply a pending `ctx$set_model()` switch at a request boundary or the run's end (IC-69, 04
#' section 10.6)
#' @noRd
run_apply_pending_model = function(run) {
  pm = run$pending_model
  if (is.null(pm)) return(invisible(NULL))
  run$pending_model = NULL
  kernel_model_switch(run$shell, pm$ref, pm$thinking, pm$reason)
}

#' Persist a settling run's outcome (last text, `returns` value, plugin state); returns the status
#' A store failure never interrupts settlement: an `idle` run settles `error` with its condition;
#' an `aborted` run or one with a condition keeps it, and the failure is a diagnostic.
#' @noRd
run_settle_persist = function(run, status) {
  s = run$shell
  d = session_data(s)
  err = tryCatch({
    txt = final_text(entries_path(d))
    if (!is.null(txt) && !status %in% c("error", "aborted")) d$last_text = txt
    if (identical(status, "idle")) run_returns(run)
    plugin_state_persist(s)
    NULL
  }, error = function(e) e)
  if (is.null(err)) return(status)
  if (identical(status, "aborted") || !is.null(run$condition)) {
    registry_diagnostic("session", "settle", class(err)[[1L]], conditionMessage(err))
    return(status)
  }
  run$condition = run_error_condition(err)
  "error"
}

#' The stored condition of an unexpected R error: a gptr_error as it is, else
#' `gptr_error_internal`
#' @noRd
run_error_condition = function(e) {
  if (inherits(e, "gptr_error")) return(e)
  gptr_condition(paste0("internal error in the run: ", conditionMessage(e)), "internal", "error",
                 list(detail = conditionMessage(e)))
}

#' Retain a durable accounting failure while permitting complete abort settlement
#' @noRd
run_accounting_error = function(run, e) {
  if (is.null(run$accounting_error)) run$accounting_error = e
  run$signal$accounting_error = run$accounting_error
  d = session_data(run$shell)
  d$accounting_error = run$accounting_error
  if (is.null(run$condition)) {
    failed = function(e) {
      gptr_condition("Durable usage accounting failed.", "internal", "error")
    }
    run$condition = tryCatch(run_error_condition(e), error = failed, interrupt = failed)
  }
  invisible(NULL)
}

#' Settle a run after an unexpected R error (kept as the stored condition)
#' @noRd
run_fail = function(run, e) {
  if (isTRUE(run$settled)) return(invisible(NULL))
  run$condition = run_error_condition(e)
  run_settle(run, "error")
}

#' Abort a run: cancel its transfers and child runs, record the partial answer with
#' `stop_reason = "aborted"`, move the queue to `dropped`, settle with status `aborted`
#' @noRd
run_abort = function(run, reason = "user") {
  if (isTRUE(run$settled)) return(invisible(run))
  s = run$shell
  d = session_data(s)
  run$signal$aborted = TRUE
  run$signal$reason = reason
  for (cid in run$children) {
    cs = session_by_id(cid)
    cl = if (is.null(cs)) NULL else session_live(cs)
    if (!is.null(cl$run)) run_abort(cl$run, reason)
  }
  # what was queued before the stop goes; what is sent after it waits for the next run
  if (!isTRUE(run$dropped)) {
    run$dropped = TRUE
    d$dropped = c(d$dropped, d$queue$steer, d$queue$follow_up)
    d$queue = list(steer = list(), follow_up = list())
  }
  # its tool is on this call stack: run_step() settles the run once the tool has ended (D-481)
  if (!is.null(run$tool_call)) return(invisible(run))
  if (length(run$transfers)) tryCatch(reactor_cancel(run$transfers), error = function(e) NULL)
  streaming = run$status %in% c("requesting", "streaming")
  if (isTRUE(run$busy) && streaming && !isTRUE(run$request_closed)) {
    run$request_closed = TRUE
    run_flush_deltas(run)
    msg = run_partial_message(run)
    msg$stop_reason = "aborted"
    msg$error_message = paste0("aborted (", reason, ")")
    failed_charge = function(e) {
      run_accounting_error(run, e)
      tryCatch(
        registry_diagnostic("session", "abort_usage", class(e)[[1L]], conditionMessage(e)),
        error = function(e) NULL, interrupt = function(e) NULL)
      msg
    }
    msg = tryCatch(run_abort_usage(run, msg), error = failed_charge, interrupt = failed_charge)
    # A failed durable append is retained without stopping abort settlement.
    failed_append = function(e) {
      run_accounting_error(run, e)
      tryCatch(
        registry_diagnostic("session", "abort", class(e)[[1L]], conditionMessage(e)),
        error = function(e) NULL, interrupt = function(e) NULL)
    }
    tryCatch({
      rows = d$usage[d$usage$request_id == run$request_id, , drop = FALSE]
      entry = if (nrow(rows)) {
        usage_message_entry(msg, usage_row_canonical(rows[1L, , drop = FALSE]))
      } else {
        entry_message(msg)
      }
      session_append(s, entry)
    }, error = failed_append, interrupt = failed_append)
    run_emit(run, "message_end", role = "assistant", message = msg)
  }
  run_settle(run, "aborted")
  invisible(run)
}

#' Account for an interrupted request once: preserve reported fields and cost, leaving missing
#' observations unknown. Partial token counts do not establish the final charge.
#' @noRd
run_abort_usage = function(run, msg) {
  s = run$shell
  d = session_data(s)
  msg$request_id = run$request_id
  if (run$request_id %in% d$usage$request_id) return(msg)
  u = msg[["usage"]] %||% list()
  cost = usage_reported_cost(u)
  for (name in setdiff(usage_fields, names(u))) u[[name]] = NA_real_
  if (!("cost" %in% names(u))) u$cost = cost_unknown()
  msg$usage = usage_as(u)
  row = usage_row(msg, session = d$id, agent = run$opts$agent %||% "main",
                  parent_id = d$parent_id %||% NA_character_, started = run$request_started,
                  seconds = max(0, as.numeric(difftime(Sys.time(), run$request_started,
                                                       units = "secs"))),
                  multiplier = d$estimator$m %||% 1)
  row$cost = cost
  row = usage_add_durable(s, row)
  run_emit(run, "usage", row = row)
  msg
}

#' The partial answer of an aborted request: the accumulator's message once the stream's `start`
#' named the model, else an empty message of the run's model (as P05's stream_partial())
#' @noRd
run_partial_message = function(run) {
  msg = if (identical(run$status, "streaming")) {
    tryCatch(run$acc$message(), error = function(e) NULL)
  } else {
    NULL
  }
  if (is.list(msg)) return(msg)
  m = run$model
  msg_assistant(list(), api = m[["api"]] %||% "unknown", provider = m[["provider"]] %||% "unknown",
                model = m[["id"]] %||% "unknown", stop_reason = "aborted", route = stream_route(m),
                request_id = run$request_id)
}

#' Touch the session's lock every 10 minutes while the run is live (IC-59)
#' @noRd
run_heartbeat = function(run) {
  if (isTRUE(run$settled)) return(invisible(NULL))
  live = session_live(run$shell)
  if (!is.null(live$store)) tryCatch(store_heartbeat(live$store), error = function(e) NULL)
  run$timers = c(run$timers, reactor_timer(at = reactor_now() + 600,
                                           fn = function() run_heartbeat(run), run = run))
  invisible(NULL)
}

# ---------------------------------------------------------------------------- ctx.kernel (IC-34)

on_load(ext_service_set("ctx.kernel", ctx_kernel, provided_by = "P06"))

#' The `ctx.kernel` service: the `ctx` members marked P06 in contract section 10.6
#' P02's ctx_call() passes the ctx first and, inside handlers, the source as `extension`; members
#' act on ctx_run(), and the session verbs refuse a process-level ctx (ctx_session()).
#' @noRd
ctx_kernel = function() {
  list(
    envir = function(ctx) {
      run = ctx_run(ctx)
      env = if (is.null(run)) NULL else run_eval_env(run)
      if (!is.null(env)) return(env)
      s = ctx_session(ctx)
      if (is.null(s)) NULL else session_home(s)
    },
    run = function(ctx) {
      run = ctx_run(ctx)
      if (is.null(run)) ctx_own_run_id(ctx) else run$id
    },
    mode = function(ctx) {
      run = ctx_run(ctx)
      if (!is.null(run)) return(run$mode)
      s = ctx_session(ctx)
      if (is.null(s)) setting_get("mode") else session_data(s)$mode
    },
    model = function(ctx) {
      s = ctx_session(ctx)
      if (is.null(s)) model_default("chat") %||% NA_character_ else session_data(s)$model
    },
    execute_tool = function(ctx, name, input) dispatch_nested(name, input, ctx),
    send = function(ctx, text, as = c("steer", "follow_up"), extension = NULL) {
      s = ctx_session(ctx, "send")
      check_strings(text, "text")
      as = check_choice(as, c("steer", "follow_up"), "as")
      d = session_data(s)
      # the item's position, taken before a queue_update hook can enqueue after it
      at = length(d$queue[[as]]) + 1L
      session_enqueue(s, paste(text, collapse = "\n"), as = as, source = "extension")
      q = d$queue
      if (length(q[[as]]) >= at) {
        q[[as]][[at]]$name = ctx_ext_label(extension)
        d$queue = q
      }
      invisible(NULL)
    },
    set_model = function(ctx, ref, thinking = NULL, reason = "plugin") {
      s = ctx_session(ctx, "set_model")
      check_string(ref, "ref")
      if (!is.null(thinking)) thinking = check_choice(thinking, catalog_thinking_levels, "thinking")
      check_string(reason, "reason")
      run = ctx_run(ctx)
      if (is.null(run) || isTRUE(run$settled)) {
        kernel_model_switch(s, ref, thinking, reason)
      } else {
        kernel_model_ref(ref, thinking, session_data(s)$id)
        run$pending_model = list(ref = ref, thinking = thinking, reason = reason)
      }
      invisible(NULL)
    },
    append_entry = function(ctx, type, data, extension = NULL) {
      s = ctx_session(ctx, "append_entry")
      check_string(type, "type")
      custom_type = paste0(ctx_ext_label(extension), ".", type)
      if (startsWith(custom_type, "gptr.")) {
        gptr_abort(paste0("custom entries named gptr.* are written only by gptr itself; ",
                          custom_type, " cannot be appended by an extension"),
                   "invalid_argument", arg = "type",
                   expected = "an entry type outside the reserved gptr.* entries")
      }
      encodable = tryCatch({
        json_encode(data)
        TRUE
      }, error = function(e) FALSE)
      if (!encodable) arg_abort(data, "data", "JSON-able data (lists, atomic vectors and NULL)")
      session_append(s, entry_custom(custom_type, data))
    },
    abort = function(ctx, reason = "plugin") {
      check_string(reason, "reason")
      run = ctx_run(ctx)
      if (is.null(run) || isTRUE(run$settled)) return(invisible(NULL))
      if (!is.null(run$tool_call) || identical(run$status, "tools")) {
        if (!isTRUE(run$signal$aborted)) {
          run$signal$aborted = TRUE
          run$signal$reason = reason
        }
      } else {
        run_abort(run, reason)
      }
      invisible(NULL)
    },
    aborted = function(ctx) {
      run = ctx_run(ctx)
      !is.null(run) && isTRUE(run$signal$aborted)
    },
    update = function(ctx, text) {
      check_string(text, "text")
      run = ctx_run(ctx)
      if (!is.null(run) && !is.null(run$tool_call)) {
        run_emit(run, "tool_execution_update", tool_call_id = run$tool_call$id,
                 tool_name = run$tool_call$name, text = text)
      }
      invisible(NULL)
    },
    usage = function(ctx) gptr_usage(ctx_session(ctx)),
    state = function(ctx, extension = NULL) {
      s = ctx_session(ctx)
      live = if (is.null(s)) NULL else session_live(s)
      if (is.null(live)) return(NULL)
      plugin = ctx_ext_label(extension)
      e = get0(plugin, envir = live$ext, inherits = FALSE)
      if (is.null(e)) {
        e = new.env(parent = emptyenv())
        prior = session_data(s)$ext[[plugin]]
        if (ctx_state_restorable(prior)) list2env(prior, envir = e)
        assign(plugin, e, envir = live$ext)
      }
      e
    })
}

#' The session of a ctx, or NULL for a process-level ctx, which is refused when `member` names a
#' session verb
#' @noRd
ctx_session = function(ctx, member = NULL) {
  s = ctx$session
  if (inherits(s, "gptr_session")) return(s)
  if (is.null(member)) return(NULL)
  gptr_abort(paste0("ctx$", member, "() needs the ctx of a session; this ctx belongs to a ",
                    "dispatch without a session"),
             "invalid_argument", arg = "ctx", expected = "the ctx of a session")
}

#' The run a ctx member acts on: the session's run whose tool executes on this call stack (even
#' settled, so `ctx$aborted()` sees an abort), else the session's current run, or NULL
#' @noRd
ctx_run = function(ctx) {
  s = ctx_session(ctx)
  if (is.null(s)) return(NULL)
  cur = run_current()
  if (!is.null(cur) && identical(cur$shell, s)) return(cur)
  live = session_live(s)
  if (is.null(live)) NULL else live$run
}

#' The run id a ctx was created for (P02's `ctx_new(session, run)`: "the run (or run id) whose
#' tool is executing"), or NULL; `ctx$run` falls back to it when the kernel finds no run
#' @noRd
ctx_own_run_id = function(ctx) {
  id = if (is.environment(ctx)) get0(".run", envir = ctx, inherits = FALSE) else NULL
  if (rlang::is_string(id) && nzchar(id)) id else NULL
}

#' The plugin label of a handler's extension source (`"plugin:units"` -> `"units"`), or `"plugin"`
#' when none is known
#' @noRd
ctx_ext_label = function(extension) {
  if (!is.character(extension) || !length(extension) || is.na(extension[[1L]])) return("plugin")
  label = sub("^[A-Za-z_]+:", "", extension[[1L]])
  if (nzchar(label)) label else "plugin"
}

#' Can a stored plugin state (`gptr.ext`) seed a state environment? A list whose elements all
#' have names (an empty list included)
#' @noRd
ctx_state_restorable = function(prior) {
  if (!is.list(prior)) return(FALSE)
  if (!length(prior)) return(TRUE)
  nms = names(prior)
  !is.null(nms) && !anyNA(nms) && all(nzchar(nms))
}

#' The reference that switches a session to `ref` at thinking level `thinking`
#' Pure resolution (IC-74) that refuses what session_set_model() refuses (D-017); the level
#' travels as a `:<level>` suffix, except for a router, which chooses its own.
#' @noRd
kernel_model_ref = function(ref, thinking = NULL, session = NULL, strict = TRUE) {
  provider = inherits(ref, "gptr_provider")
  m = if (provider) {
    model_resolve(ref, strict = strict)
  } else if (rlang::is_string(ref) && startsWith(ref, "emulate:")) {
    list(ref = ref, type = "classifier")
  } else {
    model_canonical(ref, strict = strict, session = session)
  }
  stream_chat_model(m)
  if (provider) ref = m$ref
  if (is.null(thinking) || startsWith(m$ref, "router:")) return(ref)
  paste0(m$ref, ":", thinking)
}

#' Switch a session's model (and thinking level) now: one `model_change` entry and `model_select`
#' @noRd
kernel_model_switch = function(s, ref, thinking = NULL, reason = "plugin") {
  target = kernel_model_ref(ref, thinking, session_data(s)$id)
  session_set_model(s, target, reason)
  if (!is.null(thinking) && startsWith(target, "router:")) {
    d = session_data(s)
    d$thinking = thinking
  }
  invisible(s)
}
