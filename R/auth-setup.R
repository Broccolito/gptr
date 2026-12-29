# gptr_setup() (D-437): address, consent, key, check and default model of one provider in one call.
# setup_provider() does the work for gptr_setup() and for the provider branch of gptr_login();
# each of them keeps its own ext_control_guard().

#' Set up a model provider
#'
#' Asks for what the provider needs and stores it: your consent that prompts and session context may
#' go there, its address where it has one of your own (Azure OpenAI, Amazon Bedrock, an
#' OpenAI-compatible server), its API key, and the model to use by default. When the server does not
#' say whether that model supports tool calls, which Peter needs to run R code, you are asked, and a
#' script gets yes. It works for chat models and System 1 models, and for Claude Code and Codex,
#' which use their own sign-in. In the console of [peter()], type `/setup`.
#'
#' Without arguments it shows what is set up and lets you choose a provider. At the prompt for a
#' key, type the key, which is hidden, or the path of a file that holds it: a file with the key
#' alone, or a `.env` file. Where a front end cannot hide typing, only a path is accepted. The new
#' key is used at once, before one from the environment, until this R session ends; in later
#' sessions one from the environment comes first. Each provider has a key of its own, so Jev on
#' OpenRouter asks for the OpenRouter key again. A blank answer skips a question or keeps what is
#' there, and `/cancel` stops.
#'
#' A script gives the answers as arguments. A key written in code stays in the script and in R's
#' history, so give the path of a file or `Sys.getenv("NAME")` instead. When a model's code calls
#' `gptr_setup()`, it may name only the provider or model; you approve the call and answer the
#' questions yourself.
#'
#' @param provider A provider such as `"openai"` ([gptr_providers()] lists them), or a model such
#'   as `"openai/gpt-6.2-sol"`, `"jev"` or `"emulate:anthropic/claude-haiku-5-5"`, which becomes the
#'   default chat or System 1 model. A short name such as `"sonnet"` sets up its provider, and you
#'   are asked whether that model becomes the default. `NULL` shows the status and a choice of
#'   providers.
#' @param key The API key, or the path of a file that holds it.
#' @param url The provider's address: an Azure OpenAI endpoint, an AWS region, or the base URL of
#'   a server or proxy.
#' @param ack `TRUE` allows prompts and session context to go to this provider from now on, without
#'   the question.
#' @param check Ask the provider for its models, which shows whether it accepts the key? A refused
#'   key is not stored.
#' @param scope Where the key is kept: `"user"`, on this computer; `"session"`, in this R session
#'   only; or `"keyring"`, in the system's credential store through the 'keyring' package.
#' @return Invisibly `TRUE`, with the attribute `model` when a default chat model was saved; or
#'   `FALSE`, with the attribute `status`, `"skipped"` or `"cancelled"`.
#' @seealso [gptr_login()] for MCP servers, [gptr_logout()] to remove a key, [gptr_config()].
#' @examples
#' gptr_setup()                # what is set up
#' if (interactive()) {
#'   gptr_setup("openai")
#'   gptr_setup("azure/my-deployment", key = "~/keys/azure.txt",
#'              url = "https://lab.openai.azure.com", ack = TRUE)
#' }
#' @export
gptr_setup = function(provider = NULL, key = NULL, url = NULL, ack = FALSE, check = TRUE,
                      scope = c("user", "session", "keyring")) {
  by_model = length(registry_env()$executing) > 0L
  if (by_model &&
        !(missing(key) && missing(url) && missing(ack) && missing(check) && missing(scope))) {
    gptr_abort("Model code may give gptr_setup() only `provider`; the person answers the rest.",
               "permission", action = "gptr_setup", tool = "r", risk = 4L,
               how_to_allow = "call gptr_setup() with the provider alone", session = NULL)
  }
  if (is.character(key)) setup_hide(key)
  check_string(provider, "provider", null = TRUE)
  check_string(key, "key", null = TRUE, empty = TRUE)
  check_string(url, "url", null = TRUE)
  check_flag(ack, "ack")
  check_flag(check, "check")
  scope = check_choice(scope, c("user", "session", "keyring"), "scope")
  ext_control_guard("gptr_setup")
  person = setup_person()
  if (by_model && !person) {
    gptr_abort("gptr_setup() needs a person to answer; run it in an interactive R session.",
               "noninteractive", what = "gptr_setup()", questions = NULL)
  }
  if (is.null(provider) && !(is.null(key) && is.null(url))) {
    arg_abort(provider, "provider", "the provider that the key or address is for")
  }
  target = if (!is.null(provider)) setup_target(provider)
  if (is.null(target)) {
    if (!is.null(provider)) {
      if (!person || !is.null(key) || !is.null(url)) setup_unknown(provider)
      gptr_inform(setup_unknown_text(provider), "setup")
    }
    rows = setup_status()
    if (!person) return(invisible(TRUE))
    pick = oauth_ui()$select("Set up a provider", c(rows$label, "Cancel"),
                             default = nrow(rows) + 1L)
    if (!isTRUE(pick <= nrow(rows))) return(invisible(structure(FALSE, status = "cancelled")))
    target = setup_target(rows$id[[pick]])
  }
  done = setup_provider(target$p, key, url, ack, check, scope,
                        if (!isTRUE(target$ask)) target$model)
  if (!done) return(invisible(done))
  invisible(setup_model(target, attr(done, "ids")))
}

#' Can a person answer setup's questions now?
#' @noRd
setup_person = function() egress_can_ask() && isTRUE(oauth_ui()$has_ui())

#' Refuse the value of `arg`
#' @noRd
setup_abort = function(arg, message) {
  gptr_abort(message, "invalid_argument", arg = arg, expected = "a value this provider takes")
}

#' The variables that hold a provider's key (none: it takes no key)
#' @noRd
setup_vars = function(p) {
  auth = p[["auth"]]
  if (is.function(auth)) auth = attr(auth, "gptr_optional_auth", exact = TRUE)
  as.character(auth)
}

#' Shows what is set up; returns the providers, the ones that are there first. A command-line tool
#' is only installed until setup_check() saw it signed in: asking it here would start a process.
#' @noRd
setup_status = function() {
  models = list(model_default("chat"), model_default("system1"))
  used = sub("/.*$", "", sub("^emulate:", "", unlist(models)))
  ps = lapply(setdiff(registry_names("provider"), provider_internal()), provider_get)
  ps = Filter(function(p) !isTRUE(p$offline) && !isFALSE(p$enabled), ps)
  state = vapply(ps, function(p) {
    cli = model_cli_available(p$id)
    if (cli && !isTRUE(pcli_cache[[paste0("signed_in:", p$id)]])) {
      " (installed)"
    } else if (cli || p$id %in% used || model_key_present(p$id, setup_vars(p))) {
      " (ready)"
    } else {
      ""
    }
  }, "")
  rows = data.frame(id = vapply(ps, `[[`, "", "id"), label = vapply(ps, `[[`, "", "label"), state)
  rows = rows[order(!nzchar(rows$state), tolower(rows$label), method = "radix"), ]
  rows$label = paste0(rows$label, rows$state)
  there = sub(" (ready)", "", rows$label[nzchar(rows$state)], fixed = TRUE)
  gptr_inform(paste0("Set up: ", if (length(there)) paste(there, collapse = ", ") else "none"),
              "setup")
  gptr_inform(paste0("Chat model: ", models[[1L]] %||% "none"), "setup")
  gptr_inform(paste0("System 1 model: ", models[[2L]] %||% "none"), "setup")
  rows
}

#' @noRd
setup_unknown = function(x) {
  setup_abort("provider", paste(setup_unknown_text(x), "Run gptr_setup() to choose one."))
}

#' What is said of a name that nothing resolves; one that can be a key is not repeated
#' @noRd
setup_unknown_text = function(x) {
  paste0("Unknown provider or model", if (!setup_hide_words(x)) paste0(": ", x), ".")
}

#' What `x` names: the provider record `p`, and for a model its id, the reference to save, the
#' setting that holds it and whether to `ask` before saving it, as for a chat alias; NULL for an
#' unknown name
#' @noRd
setup_target = function(x) {
  prefix = if (startsWith(x, "emulate:")) "emulate:" else ""
  setting = function(type) if (nzchar(prefix) || type == "classifier") "system1" else "model"
  p = if (!nzchar(prefix)) provider_get(x)
  if (!is.null(p)) return(list(p = p, setting = setting(p$type)))
  hit = model_lookup(substring(x, nchar(prefix) + 1L), catalog_get())
  p = if (!is.null(hit$entry)) provider_get(hit$entry$provider)
  if (is.null(p)) return(NULL)
  key = setting(hit$entry$type %||% p$type)
  list(p = p, setting = key, model = hit$entry$id,
       ref = paste0(prefix, p$id, "/", hit$entry$id, if (!is.null(hit$thinking)) ":",
                    hit$thinking),
       ask = key == "model" && !grepl("/", x, fixed = TRUE))
}

#' Address, consent, key and check of provider `p`: TRUE with the listed model `ids`, or FALSE with
#' a `status`. With a `model` named, only what is missing is asked for. A call that does not finish
#' leaves the address and the key as they were.
#' @noRd
setup_provider = function(p, key = NULL, url = NULL, ack = FALSE, check = TRUE, scope = "user",
                          model = NULL, method = "auto") {
  id = p$id
  person = setup_person()
  vars = setup_vars(p)
  optional = is.function(p$auth)
  unfinished = function(value) oauth_login_incomplete(value, id, if (length(vars)) p$label)
  if (!is.null(key) && !length(vars)) setup_abort("key", paste(p$label, "needs no key."))
  if (identical(scope, "keyring")) auth_need_os_keyring()
  st = secrets_state()
  old_key = st$auth[[id]]
  saved_url = function() settings_read("user")$providers[[id]]$base_url
  old_url = saved_url()
  done = FALSE
  on.exit(if (!done) {
    st$auth[[id]] = old_key
    if (!identical(saved_url(), old_url)) setup_url_save(id, old_url)
  }, add = TRUE)

  if (!is.null(url)) setup_url(p, url)
  base = provider_base_url(p)
  ask = person && is.null(model)
  address = p$compat$base_url_label
  if (is.null(url) && person && (ask && !is.null(address) || is.null(base) && provider_http(p))) {
    # the default is what a person types: a region, not the address that the template makes of it
    around = strsplit(p$compat$base_url_template %||% "", "{value}", fixed = TRUE)[[1L]]
    typed = sub(paste0("^", paste(re_escape(around), collapse = "(.+)"), "$"), "\\1", base %||% "")
    answer = oauth_read(oauth_ui(), address %||% paste(p$label, "address"), FALSE, typed)
    if (is.na(answer) || !nzchar(answer) && is.null(base)) return(unfinished(answer))
    if (nzchar(answer)) setup_url(p, answer)
  }
  if (ack && !isTRUE(egress_state(p)$exempt)) egress_record(id)
  ok = tryCatch(egress_check(id, p), gptr_error_egress = function(e) {
    if (isTRUE(e$declined)) FALSE else stop(e)
  })
  if (!ok) return(unfinished(NA_character_))

  has_key = length(vars) > 0L &&
    !is.null(tryCatch(provider_credential(p, register = FALSE), gptr_error = function(e) NULL))
  rec = if (!is.null(key)) {
    list(type = "api_key", key = setup_key(p, key))
  } else if (length(vars) && person && (ask || !has_key && !optional)) {
    setup_ask_key(p, method, if (has_key) "blank keeps the current one" else
      if (optional) "blank if it has none")
  }
  if (!is.list(rec) && !is.null(rec)) {
    if (is.na(rec) || !has_key && !optional) return(unfinished(rec))
    rec = NULL
  }
  if (!person) setup_need(p, model, !has_key && !optional && length(vars) && is.null(rec))
  if (!is.null(rec)) {
    dest = provider_base_url(p)
    rec$resource = url_for_log(dest)
    rec$endpoint_hash = hash_sha256(dest)
    auth_store_set(id, rec, "session")
  }
  found = if (check) setup_check(p, model)
  if (isTRUE(found$error %in% c("HTTP 401", "HTTP 403")) && length(vars)) {
    gptr_abort(paste0(p$label, if (has_key || !is.null(rec)) " refused the" else " needs a",
                      " key (", found$error, ").",
                      if (!is.null(rec)) " The key was not saved."),
               "provider", provider = id, status = as.integer(sub("HTTP ", "", found$error)))
  }
  if (identical(found$error, "not signed in")) {
    gptr_inform(paste0(p$label, " is not signed in. Run `",
                       if (identical(id, "codex")) "codex login" else "claude auth login",
                       "` in a terminal, then gptr_setup(\"", id, "\") again."), "setup")
    return(invisible(structure(FALSE, status = "skipped")))
  }
  if (!is.null(rec)) {
    oauth_login_store(id, rec, scope)
    # a key that gptr_env() loaded comes before the store, so this session keeps the new one
    used = provider_credential(p)$fp
    if (!identical(used, substr(hash_sha256(rec$key), 1L, 6L))) auth_store_set(id, rec, "session")
  }
  done = TRUE
  if (!is.null(found)) {
    gptr_inform(if (is.null(found$error)) "Ready." else
      paste0("Not checked (", found$error, ")."), "setup")
  }
  invisible(structure(TRUE, ids = found$ids))
}

#' Without a person, what is still missing is an error that names it
#' @noRd
setup_need = function(p, model, need_key) {
  need = c(url = if (is.null(provider_base_url(p)) && provider_http(p)) {
    p$compat$base_url_label %||% paste(p$label, "address")
  }, key = if (need_key) paste(p$label, "API key"))
  if (!length(need)) return(invisible(NULL))
  id = paste0(p$id, if (isTRUE(p$compat$deployment_model)) paste0("/", model %||% "<deployment>"))
  gptr_abort(paste0("gptr_setup(\"", id, "\") needs ", paste(need, collapse = " and "), ": pass ",
                    paste0(names(need), " =", collapse = " and "),
                    ", or run it in an interactive session."),
             "noninteractive", what = "gptr_setup()", questions = NULL)
}

#' Save the address of provider `p`, filled into its template: a full address, or a region
#' @noRd
setup_url = function(p, url) {
  if (!provider_http(p)) setup_abort("url", paste(p$label, "takes no address."))
  url = sub("/+$", "", trimws(url))
  full = sub("/+$", "", provider_url_fill(url, p$compat))
  if (!grepl("^(https?://.*|[a-z0-9-]+)$", url) || is.na(url_origin(full))) {
    setup_abort("url", paste0("Not a valid ", p$compat$base_url_label %||% "address", "."))
  }
  if (!identical(full, provider_base_url(p))) setup_url_save(p$id, full)
}

#' @noRd
setup_url_save = function(id, url) {
  settings_user_merge(list(providers = stats::setNames(list(list(base_url = url)), id)))
}

# what is no key: the path of a file, and the name of a variable
setup_path = "^(~|[.]{0,2}[/\\\\]|[A-Za-z]:[/\\\\])|[.](txt|env|key)$"
setup_var = "^[A-Z]+(_[A-Z]+)+$"

#' Register each key given or typed for redaction, before anything can print it
#' @noRd
setup_hide = function(x) {
  for (key in trimws(x[!is.na(x)])) {
    if (nzchar(key) && !utils::file_test("-f", key)) {
      secret_register(key, "login-input", source = "hidden input", active = FALSE)
    }
  }
}

#' Hide the words of `text`, a console line that names gptr_setup() or an unknown name, that can be
#' keys: 20 characters or more, not dashes only, that are no variable, address, provider or model.
#' TRUE for any.
#' @noRd
setup_hide_words = function(text) {
  words = strsplit(text, "[][\"'`(){},;=[:space:]]+")[[1L]]
  words = words[nchar(words) >= 20L & grepl("[0-9A-Za-z]{8}", words) &
                  !grepl(paste0(setup_var, "|://"), words)]
  words = Filter(function(word) is.null(setup_target(word)), words)
  setup_hide(words)
  length(words) > 0L
}

#' The API key that `x` is, or that the file `x` holds: the value of one of the provider's variables
#' in a .env file, or its only line, without quotes, when that assigns nothing. No error shows a
#' value.
#' @noRd
setup_key = function(p, x) {
  what = paste(p$label, "API key")
  x = trimws(x)
  setup_hide(x)
  if (utils::file_test("-f", x)) {
    rows = dotenv_parse(x)
    mine = alias_resolve(rows$name) %in% alias_resolve(setup_vars(p))
    keys = unique(rows$value[mine & nzchar(rows$value)])
    if (!any(mine)) {
      keys = trimws(strsplit(read_utf8(x)$text, "[\r\n]+")[[1L]])
      keys = keys[nzchar(keys)]
      # `=` at the end of a line is the padding of a base64 key
      sets = "^(export[ \t]+)?[A-Za-z_][A-Za-z0-9_.-]*[ \t]*=[ \t]*[^= \t]"
      # the lines of a wrong file are no secrets
      keys = if (length(keys) == 1L && !grepl(sets, keys)) sub("^([\"'])(.*)\\1$", "\\2", keys)
    }
    setup_hide(keys)
    if (length(keys) != 1L) setup_abort("key", paste0(x, " does not hold one ", what, "."))
    x = keys
  } else if (grepl(setup_path, x)) {
    setup_abort("key", paste0("No file at the path given for the ", what, "."))
  } else if (grepl(setup_var, x)) {
    setup_abort("key", paste0("That is the name of a variable, not the ", what, "."))
  }
  if (!nzchar(x)) setup_abort("key", paste0("The ", what, " is empty."))
  if (grepl("[^\x21-\x7e]", x)) {
    setup_abort("key", paste0("The ", what, " has blanks or non-ASCII characters."))
  }
  x
}

#' Ask the person for the key of provider `p`: a credential record, "" for a blank, NA when
#' cancelled. `blank` says what a blank answer does, when it is allowed.
#' @noRd
setup_ask_key = function(p, method = "auto", blank = NULL) {
  ui = oauth_ui()
  if (!is.null(oauth_builtin_flows()[[p$id]]) && !identical(method, "key")) {
    ways = c("Sign in with the browser", if (identical(method, "auto")) "Enter an API key",
             "Cancel")
    way = ways[ui$select(paste("Set up", p$label), ways)]
    if (way %in% c("Cancel", NA)) return(NA_character_)
    if (way == ways[[1L]]) return(oauth_flow(p$id, client = list(key = p$id)))
  }
  hidden = oauth_hidden(ui)
  what = paste(p$label, "API key")
  hint = c(if (hidden) "or the path of a file that holds it", blank)
  x = oauth_read(ui, paste0(if (!hidden) "Path of a file that holds the ", what,
                            if (length(hint)) paste0(" (", paste(hint, collapse = "; "), ")")),
                 secret = hidden)
  if (is.na(x) || !nzchar(x)) return(x)
  if (!hidden && !utils::file_test("-f", x)) {
    setup_hide(x)
    setup_abort("key", paste0("That is not a file. This front end cannot hide typing, so give ",
                              "the path of a file that holds the ", what, "."))
  }
  list(type = "api_key", key = setup_key(p, x))
}

#' Ask provider `p` for its models: `ids` when that shows it is ready, else why not in `error`; NULL
#' when it has no listing
#' @noRd
setup_check = function(p, model = NULL) {
  if (p$id %in% c("claude-cli", "codex")) {
    cli = sub("-cli$", "", p$id)
    pcli_find(cli)
    signed = pcli_login_status(cli)
    pcli_cache[[paste0("signed_in:", p$id)]] = identical(signed, "signed in")
    if (!identical(signed, "signed in")) {
      return(list(error = if (identical(signed, "unknown")) "sign-in status unknown" else signed))
    }
  }
  if (!catalog_listable(p)) return(NULL)
  if (catalog_ollama_provider(p) && !is.null(model)) {
    catalog_ollama_discover(p, only = model)
    return(list(ids = model))
  }
  catalog_inventory(p, refresh = TRUE)
  got = the$catalog$inventory[[p$id]]
  if (is.null(got)) return(list(error = "listing unavailable"))
  if (!is.null(got$error)) return(list(error = got$error))
  list(ids = got$ids, error = if (identical(p$id, "openrouter")) "its model list needs no key")
}

#' Save the model of `target`, or one the person chooses, as the default; TRUE, with the saved chat
#' model
#' @noRd
setup_model = function(target, ids) {
  p = target$p
  deployment = isTRUE(p$compat$deployment_model)
  if (deployment) ids = NULL                      # a listing names models, not deployments
  if (is.null(target$model) || target$ask) {
    ref = if (setup_person()) setup_choose(target, ids, deployment)
    if (is.null(ref)) return(TRUE)
    target = setup_target(ref)
  }
  if (length(ids) && !target$model %in% ids) {
    gptr_abort(paste0(p$label, " does not list ", target$model, ". gptr_models(provider = \"", p$id,
                      "\") shows its models."), "unknown_model", ref = target$ref,
               suggestions = character())
  }
  chat = identical(target$setting, "model")
  if (chat) setup_tools(target)
  settings_user_merge(stats::setNames(list(target$ref), target$setting))
  gptr_inform(paste0("Default ", if (chat) "chat" else "System 1", " model: ", target$ref), "setup")
  now = settings_layered(target$setting)
  if (!identical(now$value, target$ref)) {
    gptr_inform(paste0("This session's default is still ", now$value, ": the ", now$source,
                       " setting `", target$setting, "` comes first."), "setup")
  }
  if (chat) structure(TRUE, model = target$ref) else TRUE
}

#' When neither the catalog nor the server says whether the model of `target` takes tools, ask, and
#' declare the answer in the user settings: without tools Peter runs no code (D-446)
#' @noRd
setup_tools = function(target) {
  id = target$model
  hit = model_lookup(target$ref, catalog_get())
  known = hit$entry$tool_call
  # a local server's model that the catalog lacks is written in as FALSE
  if (identical(target$p$type, "cli") || isTRUE(known) ||
        !is.null(known) && !identical(hit$how, "write-in")) return(invisible(NULL))
  tools = gptr_confirm(paste0("Does ", id, " support tool calls?"), TRUE)
  settings_file_update(settings_path("user", create = TRUE), function(cur) {
    old = cur$providers[[target$p$id]]$models
    cur$providers[[target$p$id]]$models = c(old, list(list(id = id, tool_call = tools)))
    cur
  })
}

#' The default model that the person chooses, or NULL: the one `target` names, else the reviewed
#' one, else one of the listed `ids` when they fit a menu, else a typed name
#' @noRd
setup_choose = function(target, ids, deployment) {
  p = target$p
  setting = target$setting
  ref = function(id) paste0(p$id, "/", id)
  kind = if (identical(setting, "model")) "chat" else "System 1"
  # Ollama lists chat and decision models together
  ids = Filter(function(id) identical(setup_target(ref(id))$setting, setting), ids)
  now = setting_get(setting)
  best = target$model %||% catalog_get()$defaults[[p$id]][[setting]] %||%
    if (length(p$models)) p$models[[1L]]$id
  if (!is.null(best) && (!length(ids) || best %in% ids)) {
    best = target$ref %||% ref(best)
    if (identical(now, best)) return(NULL)
    ok = gptr_confirm(paste0("Use ", best, " as your default ", kind, " model?"), is.null(now))
    return(if (ok) best)
  }
  if (length(ids) && length(ids) <= 20L) {
    pick = oauth_ui()$select(paste("Default", kind, "model"), c(ids, "Skip"),
                             default = length(ids) + 1L)
    return(if (isTRUE(pick <= length(ids))) ref(ids[[pick]]))
  }
  name = oauth_read(oauth_ui(), paste(if (deployment) "Deployment name" else "Model name",
                                      "(blank skips)"), secret = FALSE)
  name = sub(paste0("^", p$id, "/"), "", name)
  if (!is.na(name) && nzchar(name)) ref(name)
}
