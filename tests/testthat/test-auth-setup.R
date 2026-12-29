# The yes/no questions of the calling test are answered yes
local_yes = function(.env = parent.frame()) {
  local_mocked_bindings(gptr_confirm = function(...) TRUE, .env = .env)
}

test_that("session login keeps values out of files, returned values and scripted UI logs", {
  local_user_dirs()
  local_yes()
  key = paste0("setup-canary-", strrep("x", 24))
  ui = local_scripted_ui(list(key))
  result = gptr_login("openrouter", method = "key", scope = "session")
  expect_identical(result, TRUE)
  expect_false(file.exists(auth_store_path()))
  expect_false(any(grepl(key, unlist(ui$log), fixed = TRUE)))
  expect_identical(ui$log$prompt, "OpenRouter API key (or the path of a file that holds it)")
  rec = auth_store_get("openrouter")
  expect_identical(secret_value(rec$key, rec$resource), key)
  expect_error(secret_value(rec$key, "https://other.example"),
               class = "gptr_error_untrusted")
  # the entered value redacts, but only its bound handle resolves
  expect_null(secret_lookup("login-input"))
  expect_false(grepl(key, redact(paste("x", key), "context"), fixed = TRUE))
  expect_true(gptr_logout("openrouter"))
  expect_null(auth_store_get("openrouter"))
  expect_false(file.exists(auth_store_path()))
})

test_that("empty and cancelled credential entry have safe distinct results", {
  local_user_dirs()
  local_yes()
  ui = local_scripted_ui(list("", NA_character_))
  skipped = gptr_login("openrouter", method = "key", scope = "session")
  cancelled = gptr_login("openrouter", method = "key", scope = "session")
  expect_false(skipped)
  expect_false(cancelled)
  expect_identical(attr(skipped, "status"), "skipped")
  expect_identical(attr(cancelled, "status"), "cancelled")
  expect_null(auth_store_get("openrouter"))
  expect_false(file.exists(auth_store_path()))
  expect_identical(ui$log$answer, c("[hidden]", "[hidden]"))
})

test_that("an end of input at a terminal's hidden prompt reads as blank and skips", {
  local_user_dirs()
  local_yes()
  local_mocked_bindings(tty_secret = function() "SAVED", gptr_readline = function(...) "")
  withr::local_options(gptr.ui = "console", gptr.interactive = TRUE)
  result = NULL
  utils::capture.output({
    result = gptr_login("openrouter", method = "key", scope = "session")
  })
  expect_identical(attr(result, "status"), "skipped")
})

test_that("login says what it stored, skipped or cancelled, never the value", {
  local_user_dirs()
  local_yes()
  withr::local_options(gptr.quiet = FALSE)
  key = paste0("report-canary-", strrep("r", 24))
  local_scripted_ui(list(key, "", NA_character_, 2L, NA_integer_))
  said = character()
  login = function(method) {
    withCallingHandlers(gptr_login("openrouter", method = method, scope = "session"),
                        gptr_message_login = function(m) {
                          said <<- c(said, trimws(conditionMessage(m)))
                          invokeRestart("muffleMessage")
                        })
  }
  expect_true(login("key"))
  keys = list(login("key"), login("key"))
  oauth = list(login("oauth"), login("oauth"))
  # the first blank keeps the key there is; the browser's menu has no Skip
  expect_true(keys[[1L]])
  expect_identical(vapply(c(keys[2L], oauth), attr, "", "status"), rep("cancelled", 3L))
  expect_identical(said, c("Stored for this R session only.",
                           rep("Cancelled: no key was saved for OpenRouter.", 3L)))
})

test_that("/skip and /cancel at the hidden prompt skip and cancel instead of storing a key", {
  local_user_dirs()
  local_yes()
  ui = local_scripted_ui(list("/skip", "/cancel", " /cancel ", "/SKIP", " /Skip ", "/CANCEL"))
  status = vapply(1:6, function(i) {
    attr(gptr_login("openrouter", method = "key"), "status")
  }, "")
  expect_identical(status, c("skipped", rep("cancelled", 2L), rep("skipped", 2L), "cancelled"))
  expect_false(file.exists(auth_store_path()))
})

test_that("login refuses missing humans before reading", {
  local_user_dirs()
  ui = local_scripted_ui(list("never-consumed"))
  withr::local_options(gptr.interactive = FALSE)
  expect_error(gptr_login("openrouter", method = "key", scope = "session"),
               class = "gptr_error_noninteractive")
  expect_identical(ui$remaining(), 1L)
})

test_that("an OAuth paste fallback without hidden input refuses before the browser opens", {
  local_user_dirs()
  local_yes()
  st = ui_scripted_state(list(1L))
  ui = ui_scripted_spec(st)
  ui$has_secret_input = function() FALSE
  withr::local_options(gptr.ui = ui, gptr.interactive = TRUE)
  local_mocked_bindings(oauth_loopback_ok = function() FALSE,
                        oauth_open_browser = function(url) stop("must not open a browser"))
  expect_error(gptr_login("openrouter", method = "oauth", scope = "session"),
               "cannot hide typing", class = "gptr_error_not_available")
  expect_identical(st$log$method, "select")
})

test_that("provider login asks for a missing address before the key", {
  local_user_dirs()
  local_yes()
  withr::local_envvar(AZURE_OPENAI_ENDPOINT = NA)
  ui = local_scripted_ui(list("not an address", "never-consumed"))
  expect_error(gptr_login("azure", scope = "session"), "Not a valid Azure OpenAI endpoint",
               class = "gptr_error_invalid_argument")
  expect_identical(ui$remaining(), 1L)
})

test_that("provider login binds the configured endpoint and refuses an endpoint edit", {
  local_user_dirs()
  local_yes()
  withr::local_envvar(OPENROUTER_API_KEY = NA_character_)
  endpoint = "https://first.example/v1?tenant=A"
  local_mocked_bindings(provider_base_url = function(provider) endpoint)
  local_scripted_ui(list(paste0("endpoint-canary-", strrep("a", 16))))
  gptr_login("openrouter", method = "key", scope = "session")
  provider = registry_get("provider", "openrouter")
  expect_s3_class(provider_credential(provider), "gptr_secret")
  endpoint = "https://first.example/v1?tenant=B"
  expect_error(provider_credential(provider), class = "gptr_error_no_key")
  endpoint = "https://first.example/other-tenant"
  expect_error(provider_credential(provider), class = "gptr_error_no_key")
  endpoint = "https://second.example/v1"
  expect_error(provider_credential(provider), class = "gptr_error_no_key")
})

test_that("OS keyring login writes only its existing reference format, using fake methods", {
  skip_if_not_installed("keyring")
  local_user_dirs()
  local_yes()
  key = paste0("keyring-canary-", strrep("d", 20))
  captured = new.env(parent = emptyenv())
  local_mocked_bindings(auth_need_os_keyring = function() invisible(TRUE))
  local_mocked_bindings(key_set_with_value = function(service, username, password, ...) {
    captured$value = password
    invisible(NULL)
  }, key_get = function(...) captured$value, .package = "keyring")
  ui = local_scripted_ui(list(key))
  expect_true(gptr_login("openrouter", method = "key", scope = "keyring"))
  expect_identical(captured$value, key)
  rec = auth_store_read()[["openrouter"]]
  expect_null(rec[["key"]])
  expect_identical(rec$keyring, list(service = "gptr", username = "openrouter", field = "key"))
  expect_false(grepl(key, paste(readLines(auth_store_path()), collapse = ""), fixed = TRUE))
  expect_false(any(grepl(key, unlist(ui$log), fixed = TRUE)))
  expect_identical(secret_value(auth_store_get("openrouter")$key, rec$resource), key)
})

test_that("a remembered login names the one store it uses and keeps an existing keyring item", {
  skip_if_not_installed("keyring")
  local_user_dirs()
  local_yes()
  key = paste0("user-canary-", strrep("u", 24))
  captured = new.env(parent = emptyenv())
  local_mocked_bindings(key_set_with_value = function(service, username, password, ...) {
    captured[[username]] = password
    invisible(NULL)
  }, key_get = function(service, username, ...) captured[[username]], .package = "keyring")
  ui = local_scripted_ui(list(key, key))
  expect_true(gptr_login("openrouter", method = "key"))
  expect_identical(auth_store_read()$openrouter$key, key)
  ref = list(service = "gptr", username = "mcp:demo", field = "refresh")
  auth_store_update(function(all) {
    all[["mcp:demo"]] = list(type = "oauth", keyring = ref)
    all
  })
  local_login_target(c(demo = "https://mcp.example/mcp"))
  expect_true(gptr_login("mcp:demo", method = "key"))
  expect_match(ui$log$prompt[[2L]], "Storage: its existing keyring item", fixed = TRUE)
  rec = auth_store_read()[["mcp:demo"]]
  expect_null(rec[["key"]])
  expect_identical(rec$keyring, list(service = "gptr", username = "mcp:demo", field = "key"))
  expect_identical(captured[["mcp:demo"]], key)
})

test_that("keyring storage without the keyring package says how to install it", {
  need = auth_need_keyring
  environment(need) = list2env(list(requireNamespace = function(...) FALSE),
                               parent = asNamespace("gptr"))
  err = expect_error(need(), "install.packages(\"keyring\")", fixed = TRUE,
                     class = "gptr_error_missing_package")
  expect_identical(err$package, "keyring")
})

test_that("explicit keyring storage accepts the native backends only", {
  skip_if_not_installed("keyring")
  backend = NULL
  local_mocked_bindings(default_backend = function(...) structure(list(), class = backend),
                        .package = "keyring")
  for (backend in c("backend_macos", "backend_wincred", "backend_secret_service")) {
    expect_true(auth_need_os_keyring())
  }
  backend = c("backend_file", "backend_keyrings", "backend")
  expect_error(auth_need_os_keyring(), "native OS", class = "gptr_error_not_available")
})

test_that("explicit OS keyring storage refuses an environment fallback before input", {
  skip_if_not_installed("keyring")
  local_user_dirs()
  withr::local_options(keyring_backend = "env")
  ui = local_scripted_ui(list("never-consumed"))
  expect_error(gptr_login("openrouter", method = "key", scope = "keyring"),
               "native OS", class = "gptr_error_not_available")
  expect_identical(ui$remaining(), 1L)
  expect_false(file.exists(auth_store_path()))
})

test_that("broken hidden input is an error and an interrupt is safe cancellation", {
  local_user_dirs()
  local_yes()
  canary = paste0("ui-error-canary-", strrep("e", 20))
  ui = ui_scripted_spec(ui_scripted_state())
  ui$input = function(...) stop(canary)
  withr::local_options(gptr.interactive = TRUE, gptr.ui = ui)
  err = expect_error(gptr_login("openrouter", method = "key", scope = "session"),
                      "input failed", class = "gptr_error_not_available")
  expect_false(grepl(canary, conditionMessage(err), fixed = TRUE))
  ui$input = function(...) {
    signalCondition(structure(list(message = "cancel"), class = c("interrupt", "condition")))
  }
  withr::local_options(gptr.ui = ui)
  result = gptr_login("openrouter", method = "key", scope = "session")
  expect_identical(attr(result, "status"), "cancelled")
  expect_false(file.exists(auth_store_path()))
})

test_that("failed terminal echo control never reads a credential", {
  read = FALSE
  local_mocked_bindings(tty_modes = function(...) NULL)
  expect_error(gptr_readline(hide = "SAVED", read = function(...) {
    read <<- TRUE
    "never-read"
  }), "disable echo", class = "gptr_error_not_available")
  expect_false(read)
})

test_that("secret input does not drain or show a composer's draft", {
  local_mocked_bindings(tty_secret = function() "SAVED",
                        ui_drain = function(...) stop("must not drain"),
                        ui_draft_kept = function(...) stop("must not show draft"),
                        gptr_readline = function(...) "hidden-value")
  expect_identical(ui_console_read("Key", secret = TRUE), "hidden-value")
})

test_that("HTTP MCP login is session-only and bound to the reviewed resource", {
  local_user_dirs()
  local_login_target(c(demo = "https://mcp.example/mcp"))
  local_scripted_ui(list(paste0("http-canary-", strrep("b", 20))))
  expect_true(gptr_login("mcp:demo", method = "key", scope = "session"))
  expect_s3_class(oauth_access("mcp:demo", "https://mcp.example")[[2]], "gptr_secret")
  expect_null(oauth_access("mcp:demo", "https://elsewhere.example"))
  expect_false(file.exists(auth_store_path()))
})

test_that("stdio slots reach only the owned child environment and edits invalidate consent", {
  local_user_dirs()
  key = paste0("stdio-canary-", strrep("c", 20))
  spec = list(name = "demo", command = rscript_path(), args = list("--vanilla"),
              env = list(DEMO_API_TOKEN = "${DEMO_API_TOKEN}"))
  conns = new.env(parent = emptyenv())
  conns$demo = new.env(parent = emptyenv())
  conns$demo$transport = "stdio"
  closed = 0L
  local_mocked_bindings(mcp_server_get = function(name, session = NULL) spec,
                        mcp_state = function() list(conns = conns),
                        mcp_close = function(conn) closed <<- closed + 1L)
  ui = local_scripted_ui(list(key))
  before = Sys.getenv("DEMO_API_TOKEN", unset = NA_character_)
  expect_true(gptr_login("mcp:demo", method = "key", scope = "session",
                         slot = "DEMO_API_TOKEN"))
  ex = mcp_expand_spec(spec)
  env = mcp_stdio_credentials(spec, ex)
  expect_s3_class(env$DEMO_API_TOKEN, "gptr_secret")
  expect_identical(child_env("mcp", set = env)[["DEMO_API_TOKEN"]], key)
  expect_identical(Sys.getenv("DEMO_API_TOKEN", unset = NA_character_), before)
  expect_false(any(grepl(key, unlist(ui$log), fixed = TRUE)))
  expect_match(ui$log$prompt, normalizePath(rscript_path(), winslash = "/"), fixed = TRUE)
  expect_identical(closed, 1L)
  spec$args = list("--vanilla", "--no-environ")
  expect_error(mcp_stdio_credentials(spec, mcp_expand_spec(spec)), "changed",
               class = "gptr_error_untrusted")
  expect_true(gptr_logout("mcp:demo"))
  expect_identical(closed, 2L)
  expect_false(file.exists(auth_store_path()))
})

test_that("a remembered stdio slot survives setwd() and environment values, not a config edit", {
  local_user_dirs()
  withr::local_envvar(DEMO_API_TOKEN = NA, DEMO_PAT = NA, DEMO_HOST = NA, DEMO_ARG = NA)
  key = paste0("stdio-user-canary-", strrep("w", 20))
  spec = list(name = "demo", command = rscript_path(), args = list("--vanilla", "${DEMO_ARG}"),
              env = list(DEMO_API_TOKEN = "${DEMO_API_TOKEN}", GH_PAT = "${DEMO_PAT}",
                         DEMO_HOST = "${DEMO_HOST}"))
  local_mocked_bindings(mcp_server_get = function(name, session = NULL) spec)
  ui = local_scripted_ui(list(key))
  expect_true(gptr_login("mcp:demo", method = "key", slot = "DEMO_API_TOKEN"))
  expect_match(ui$log$prompt, "Working directory: R's working directory when", fixed = TRUE)
  slot = function(spec) {
    env = mcp_stdio_credentials(spec, mcp_expand_spec(spec))
    secret_value(env$DEMO_API_TOKEN, secret_bound_origin(env$DEMO_API_TOKEN))
  }
  withr::with_dir(withr::local_tempdir(), expect_identical(slot(spec), key))
  withr::with_envvar(c(DEMO_API_TOKEN = "ambient-token-12345678",
                       DEMO_PAT = paste0("ghp_", strrep("r", 36)),
                       DEMO_HOST = "elsewhere.example", DEMO_ARG = "--token=rotated-123456"),
                     expect_identical(slot(spec), key))
  edited = spec
  edited$args = list("--vanilla", "--quiet")
  expect_error(slot(edited), "changed", class = "gptr_error_untrusted")
  expect_true("mcp:demo:env:DEMO_API_TOKEN" %in% names(auth_store_read()))
  expect_true(gptr_logout("mcp:demo"))
  expect_false("mcp:demo:env:DEMO_API_TOKEN" %in% names(auth_store_read()))
})

test_that("a malformed credential store does not stop stdio servers; session slots still work", {
  local_user_dirs()
  dir.create(dirname(auth_store_path(create = TRUE)), showWarnings = FALSE)
  writeLines("[1, 2]", auth_store_path())
  plain = list(name = "plain", command = rscript_path(), env = list(MODE = "x"))
  expect_identical(mcp_stdio_credentials(plain, mcp_expand_spec(plain)), list(MODE = "x"))
  spec = list(name = "demo", command = rscript_path(),
              env = list(DEMO_API_TOKEN = "${DEMO_API_TOKEN}"))
  local_mocked_bindings(mcp_server_get = function(name, session = NULL) spec)
  local_scripted_ui(list(paste0("malformed-store-canary-", strrep("m", 16))))
  gptr_login("mcp:demo", method = "key", scope = "session", slot = "DEMO_API_TOKEN")
  env = mcp_stdio_credentials(spec, mcp_expand_spec(spec))
  expect_s3_class(env$DEMO_API_TOKEN, "gptr_secret")
})

test_that("HTTP MCP path and authentication configuration edits invalidate login", {
  local_user_dirs()
  spec = list(name = "demo", url = "https://mcp.example/mcp", headers = list())
  local_mocked_bindings(mcp_server_get = function(name, session = NULL) spec)
  local_scripted_ui(list(paste0("http-config-canary-", strrep("f", 20))))
  gptr_login("mcp:demo", method = "key", scope = "session")
  # a configuration edit rebuilds the connection, as mcp_conn_get() does
  connect = function(spec) {
    conn = new.env(parent = emptyenv())
    conn$name = spec$name
    conn$spec = spec
    conn$project = project_root()
    mcp_http_setup(conn)
  }
  conn = connect(spec)
  get = auth_store_get
  reads = 0L
  local_mocked_bindings(auth_store_get = function(key) {
    reads <<- reads + 1L
    get(key)
  })
  expect_s3_class(mcp_http_auth(conn)[[2]], "gptr_secret")
  expect_identical(reads, 1L)                  # one record read (and keyring access) per request
  moved = utils::modifyList(spec, list(url = "https://mcp.example/other-account"))
  expect_null(mcp_http_auth(connect(moved)))
  edited = utils::modifyList(spec, list(headers = list(`X-Account` = "another")))
  expect_null(mcp_http_auth(connect(edited)))
})

test_that("stdio logout closes a cached child when its configuration is unavailable", {
  local_user_dirs()
  conns = new.env(parent = emptyenv())
  conns$`removed-server` = new.env(parent = emptyenv())
  conns$`removed-server`$transport = "stdio"
  closed = 0L
  local_mocked_bindings(mcp_state = function() list(conns = conns),
                        mcp_server_get = function(...) stop("server is no longer startable"),
                        mcp_server_resolve = function(...) stop("configuration was removed"),
                        mcp_close = function(conn) closed <<- closed + 1L)
  for (name in c("removed-server", "removed_server")) {
    auth_store_set("mcp:removed-server:env:API_TOKEN",
                    list(type = "env", key = "removed-server-canary-123456789"), scope = "session")
    expect_true(gptr_logout(paste0("mcp:", name)))
    expect_null(auth_store_get("mcp:removed-server:env:API_TOKEN"))
  }
  expect_identical(closed, 2L)
})

test_that("logout resolves a configured name before a cached alias", {
  local_user_dirs()
  conns = new.env(parent = emptyenv())
  conns$`a-b` = new.env(parent = emptyenv())
  conns$`a-b`$transport = "stdio"
  local_mocked_bindings(mcp_state = function() list(conns = conns),
                        mcp_server_resolve = function(name, session = NULL) name,
                        mcp_close = function(conn) NULL)
  for (key in c("mcp:a_b:env:API_TOKEN", "mcp:a-b:env:API_TOKEN")) {
    auth_store_set(key, list(type = "env", key = paste0(key, "-canary-123456")),
                   scope = "session")
  }
  expect_true(gptr_logout("mcp:a_b"))
  expect_null(auth_store_get("mcp:a_b:env:API_TOKEN"))
  expect_false(is.null(auth_store_get("mcp:a-b:env:API_TOKEN")))
})

test_that("session OAuth refresh stays in memory without creating a credential lock", {
  root = local_user_dirs()
  auth_store_set("mcp:demo", list(type = "oauth", refresh = "refresh-canary-123456789",
                                  token_endpoint = "https://auth.example/token",
                                  resource = "https://mcp.example/mcp", expires = 0),
                 scope = "session")
  local_mocked_bindings(oauth_post = function(...) {
    list(access_token = "access-canary-123456789", refresh_token = "rotated-canary-123456789")
  })
  header = oauth_access("mcp:demo", "https://mcp.example")
  expect_identical(secret_value(header[[2]], "https://mcp.example"), "access-canary-123456789")
  expect_identical(auth_store_scope("mcp:demo"), "session")
  expect_identical(secret_value(auth_store_get("mcp:demo")$refresh, "https://auth.example"),
                   "rotated-canary-123456789")
  expect_false(dir.exists(file.path(root, "config")))
})

test_that("model-initiated login sends only safe status to requests, messages and history", {
  skip_on_cran()
  local_user_dirs()
  local_project(trust = TRUE)
  local_permission_rules()
  key = paste0("model-login-canary-", strrep("g", 24))
  local_yes()
  ui = local_scripted_ui(list(key))
  fake = local_fake_provider(list(
    fake_tool("r", code = "gptr_login('openrouter', method = 'key', scope = 'session')"),
    "Setup complete."))
  withr::local_options(gptr.quiet = FALSE)
  session = suppressMessages(peter("Set up this provider.", model = fake, mode = "yolo",
                                   envir = new.env()))
  observed = serialize(list(fake_requests(fake), session$messages, session$history, ui$log), NULL)
  expect_length(grepRaw(charToRaw(key), observed, fixed = TRUE, all = TRUE), 0L)
  result = json_encode(fake_requests(fake)[[2L]]$messages)
  expect_match(result, "Stored for this R session only.", fixed = TRUE)
  expect_false(file.exists(auth_store_path()))
  expect_identical(ui$log$method, "input")
  expect_s3_class(auth_store_get("openrouter")$key, "gptr_secret")
})

test_that("pasted OAuth errors cannot echo secret input through an error description", {
  canary = paste0("redirect-canary-", strrep("h", 24))
  redirect = "http://127.0.0.1:50000/callback"
  err = expect_error(oauth_parse_redirect(paste0(redirect, "?error=", canary,
                                                 "&error_description=", canary),
                                          redirect, NULL, "https://auth.example"),
                      "declined", class = "gptr_error_provider")
  expect_length(grepRaw(charToRaw(canary), serialize(err, NULL), fixed = TRUE, all = TRUE), 0L)
})

test_that("nested and served-tool OAuth redirects use hidden paste without a listener", {
  local_user_dirs()
  redirect = "http://127.0.0.1:50111/callback?code=example-code"
  ui = local_scripted_ui(rep(list(redirect), 3L))
  reactor = reactor_get()
  old = c(reactor$depth, reactor$tool_depth)
  withr::defer({
    reactor$depth = old[[1L]]
    reactor$tool_depth = old[[2L]]
  })
  local_mocked_bindings(oauth_loopback_ok = function() stop("must not start a nested listener"))
  for (state in list(c(1L, 0L), c(0L, 1L), c(1L, 1L))) {
    reactor$depth = state[[1L]]
    reactor$tool_depth = state[[2L]]
    cb = oauth_redirect_setup(port = 50111L)
    expect_identical(cb$wait(), redirect)
    cb$close()
  }
  expect_identical(ui$log$answer, rep("[hidden]", 3L))
})

test_that("ordinary text questions can be submitted, skipped and cancelled", {
  answers = c("research-project", "/skip", " /Skip ", "/CANCEL")
  i = 0L
  res = ui_questions_via(function(...) NA_integer_, function(...) {
    i <<- i + 1L
    answers[[i]]
  }, lapply(letters[1:4], function(id) list(id = id, type = "text", question = id)))
  expect_identical(res$answers, list(a = "research-project"))
  expect_identical(res$skipped, c("b", "c"))
  expect_true(res$cancelled)
  expect_match(ask_text_answers(list(list(id = "b")), res$answers, res$skipped),
                "- b: (skipped)", fixed = TRUE)
})

# ---- gptr_setup() (D-437) ------------------------------------------------------------------------

# A user directory of its own, scripted answers and yes/no answers, no key in the environment, and
# a model listing that names `ids` or fails with `error`. In the UI's state returned, `asked` holds
# the yes/no questions and `key` the key the listing used.
local_setup = function(answers = list(), yes = TRUE, ids = character(), error = NULL,
                       .env = parent.frame()) {
  local_user_dirs(.env)
  vars = c("OPENAI_API_KEY", "ANTHROPIC_API_KEY", "OPENROUTER_API_KEY", "TYPESAFE_API_KEY",
           "GEMINI_API_KEY", "GOOGLE_API_KEY", "GROQ_API_KEY", "VLLM_API_KEY",
           "AZURE_OPENAI_API_KEY", "AZURE_OPENAI_ENDPOINT", "AWS_BEARER_TOKEN_BEDROCK",
           "AWS_REGION", "AWS_DEFAULT_REGION")
  withr::local_envvar(stats::setNames(rep(NA, length(vars)), vars), .local_envir = .env)
  old = the$catalog
  withr::defer(assign("catalog", old, envir = the), envir = .env)
  ui = local_scripted_ui(answers, .env)
  local_mocked_bindings(
    gptr_confirm = function(question, default = FALSE) {
      ui$asked = c(ui$asked, question)
      yes
    },
    catalog_inventory = function(p, ...) {
      ui$key = tryCatch(secret_value(provider_credential(p), provider_base_url(p)),
                        error = function(e) NULL)
      st = the$catalog %||% list()
      st$inventory[[p$id]] = list(ids = ids, error = error)
      the$catalog = st
      invisible(ids)
    }, .env = .env)
  ui
}

setup_key_value = function(id) {
  p = provider_get(id)
  secret_value(provider_credential(p), provider_base_url(p))
}

setup_file = function(lines, .env = parent.frame()) {
  path = withr::local_tempfile(fileext = ".txt", .local_envir = .env)
  writeLines(lines, path)
  path
}

test_that("one call asks for consent and the hidden key, stores it and offers the default model", {
  key = paste0("setup-canary-", strrep("k", 24))
  ui = local_setup(list(key), ids = "gpt-6.2-sol")
  withr::local_options(gptr.quiet = FALSE)
  out = utils::capture.output({
    done = withVisible(gptr_setup("openai"))
  })
  expect_identical(done, list(value = structure(TRUE, model = "openai/gpt-6.2-sol"),
                              visible = FALSE))
  expect_identical(ui$log$method, "input")
  expect_identical(ui$log$prompt, "OpenAI API key (or the path of a file that holds it)")
  expect_match(ui$asked[[1L]], "OpenAI (https://api.openai.com)", fixed = TRUE)
  expect_identical(ui$asked[[2L]], "Use openai/gpt-6.2-sol as your default chat model?")
  expect_identical(out, c("Stored on this computer.", "Ready.",
                          "Default chat model: openai/gpt-6.2-sol"))
  expect_identical(ui$key, key)
  expect_identical(setup_key_value("openai"), key)
  expect_identical(auth_store_read()$openai$key, key)
  expect_identical(auth_store_read()$openai$endpoint_hash,
                   hash_sha256("https://api.openai.com/v1"))
  user = settings_read("user")
  expect_identical(user$egress, list(openai = "ack"))
  expect_identical(user$model, "openai/gpt-6.2-sol")
  expect_false(any(grepl(key, c(unlist(ui$log), ui$asked, out), fixed = TRUE)))
})

test_that("a declined consent, a blank and a cancelled key store nothing and say so", {
  ui = local_setup(yes = FALSE)
  expect_identical(attr(gptr_setup("openai"), "status"), "cancelled")
  expect_identical(nrow(ui$log), 0L)
  ui = local_setup(list("", NA_character_))
  expect_identical(attr(gptr_setup("openai"), "status"), "skipped")
  expect_identical(attr(gptr_setup("openai"), "status"), "cancelled")
  expect_false(file.exists(auth_store_path()))
})

test_that("a key is given by hand, in a .env file or alone in a file", {
  key = paste0("value-canary-", strrep("v", 24))
  pad = paste0("ABSK", strrep("Qm", 40), "==")
  for (given in c(key, setup_file(key), setup_file(c("", paste0("  ", key), "")),
                  setup_file(c("# keys", "OTHER_KEY=x",
                               paste0("export OPENAI_API_KEY='", key, "'"))))) {
    local_setup()
    expect_true(gptr_setup("openai", key = given, ack = TRUE))
    expect_identical(setup_key_value("openai"), key)
  }
  local_setup()
  expect_true(gptr_setup("jev", key = setup_file(paste0("jev-key=", key)), ack = TRUE))
  expect_identical(setup_key_value("typesafe"), key)
  # a base64 key's padding is no NAME=value line, and quotes are not part of a key
  for (pad in c(pad, substring(pad, 55L), sub("=$", "", pad))) {
    for (line in c(pad, paste0("\"", pad, "\""), paste0("'", pad, "'"))) {
      expect_true(gptr_setup("bedrock", key = setup_file(line), url = "us-east-1", ack = TRUE))
      expect_identical(setup_key_value("bedrock"), pad)
    }
  }
})

test_that("the lines of a wrong file do not become secrets", {
  local_setup()
  lines = c("library(gptr)", "summary(fit)", "fit_the_model_again()")
  expect_error(gptr_setup("openai", key = setup_file(lines), ack = TRUE), "does not hold one")
  expect_identical(redact(lines, "context"), lines)
})

test_that("a file without one key of the provider, a missing file and a bad key store nothing", {
  local_setup()
  wrong = list("OTHER_KEY=other-canary-123456", "OPENAI_API_KEY=", "OPENAI_API_KEY=\"open",
               c("first-canary-123456", "second-canary-123456"),
               c("OPENAI_API_KEY=first-canary-123456", "OPENAI_API_KEY=second-canary-123456"), "")
  for (lines in wrong) {
    path = setup_file(lines)
    err = expect_error(gptr_setup("openai", key = path, ack = TRUE),
                       class = "gptr_error_invalid_argument")
    expect_identical(conditionMessage(err), paste0(path, " does not hold one OpenAI API key."))
  }
  for (path in c("~/no-such-key", "./no-such-key", "../no/key", "/no/key", "C:/no", ".\\no\\key",
                 "\\\\srv\\share\\key", "keys/no.txt", "no.env")) {
    err = expect_error(gptr_setup("openai", key = path, ack = TRUE),
                       class = "gptr_error_invalid_argument")
    expect_identical(conditionMessage(err), "No file at the path given for the OpenAI API key.")
  }
  expect_error(gptr_setup("openai", key = "OPENAI_API_KEY", ack = TRUE),
               "That is the name of a variable, not the OpenAI API key.", fixed = TRUE)
  expect_error(gptr_setup("openai", key = Sys.getenv("GPTR_UNSET_KEY"), ack = TRUE),
               "The OpenAI API key is empty.", fixed = TRUE)
  for (bad in c("blank canary-123456", "caf\u00e9-canary-123456")) {
    err = expect_error(gptr_setup("openai", key = bad, ack = TRUE), "blanks or non-ASCII")
    expect_false(grepl("canary", conditionMessage(err), fixed = TRUE))
    expect_false(grepl("canary", redact(paste("x", bad), "context"), fixed = TRUE))
  }
  expect_false(file.exists(auth_store_path()))
})

test_that("a literal key is redacted from the first message on, a wrong provider included", {
  local_setup()
  key = paste0("typo-canary-", strrep("t", 24))
  expect_error(gptr_setup("opnai", key = key), "Unknown provider or model: opnai. Run gptr_setup()",
               fixed = TRUE)
  expect_false(grepl(key, redact(paste("x", key), "context"), fixed = TRUE))
  # each value of a vector too, and a name that can be a key is hidden and not repeated
  keys = paste0(c("vector-canary-", "/slash-canary-", "name-canary-"), strrep("u", 24))
  expect_error(gptr_setup("openai", key = c(keys[1], NA, "b")), "single string")
  expect_error(gptr_setup("openai", key = keys[2], ack = TRUE), "No file at the path given")
  err = expect_error(gptr_setup(keys[3], key = "x"), class = "gptr_error_invalid_argument")
  expect_identical(conditionMessage(err),
                   "Unknown provider or model. Run gptr_setup() to choose one.")
  expect_false(any(grepl("canary", redact(paste("x", keys), "context"), fixed = TRUE)))
})

test_that("the words of a line that can be a key are hidden, its names and addresses are not", {
  local_setup()
  key = paste0("word-canary-", strrep("w", 24))
  keep = c("openrouter", "anthropic/claude-haiku-5-5:high", "emulate:anthropic/claude-haiku-5-5",
           "azure/my-own-long-deployment", "https://lab.openai.azure.com", "AZURE_OPENAI_API_KEY")
  expect_false(setup_hide_words(paste0("gptr::gptr_setup('", keep, "') # ", strrep("-", 40),
                                       collapse = "\n")))
  keep = c(keep, setup_file(key))
  setup_hide_words(keep[7])
  expect_identical(redact(keep, "context"), keep)
  expect_true(setup_hide_words(paste0("gptr_setup('groq', key=", key, "')")))
  expect_false(grepl(key, redact(key, "context"), fixed = TRUE))
})

test_that("a file's path answers the key prompt; a UI that shows typing takes only a file", {
  key = paste0("path-canary-", strrep("p", 24))
  ui = local_setup(list(setup_file(key)))
  expect_true(gptr_setup("openai"))
  expect_identical(setup_key_value("openai"), key)
  local_setup()
  typed = paste0("typed-canary-", strrep("y", 24))
  st = ui_scripted_state(list(setup_file(key), typed))
  ui = ui_scripted_spec(st)
  ui$has_secret_input = function() FALSE
  withr::local_options(gptr.ui = ui)
  expect_true(gptr_setup("openai"))
  expect_identical(st$log$prompt, "Path of a file that holds the OpenAI API key")
  expect_identical(setup_key_value("openai"), key)
  err = expect_error(gptr_setup("anthropic"), "not a file", class = "gptr_error_invalid_argument")
  expect_false(grepl(typed, conditionMessage(err), fixed = TRUE))
  expect_false(grepl(typed, redact(paste("x", typed), "context"), fixed = TRUE))
  expect_null(auth_store_get("anthropic"))
})

test_that("without a person a missing value is named by its label and consent by ack = TRUE", {
  local_setup()
  withr::local_options(gptr.interactive = FALSE)
  err = expect_error(gptr_setup("openai", key = "script-canary-123456"),
                     class = "gptr_error_egress")
  expect_identical(err$how_to_ack, "gptr_setup(\"openai\", ack = TRUE)")
  err = expect_error(gptr_setup("openai", ack = TRUE), class = "gptr_error_noninteractive")
  expect_identical(conditionMessage(err), paste0(
    "gptr_setup(\"openai\") needs OpenAI API key: pass key =, or run it in an interactive ",
    "session."))
  err = expect_error(gptr_setup("azure", ack = TRUE), class = "gptr_error_noninteractive")
  expect_identical(conditionMessage(err), paste0(
    "gptr_setup(\"azure/<deployment>\") needs Azure OpenAI endpoint and Azure OpenAI API key: ",
    "pass url = and key =, or run it in an interactive session."))
  gptr_config(egress = list(anthropic = "ack"), .scope = "user")
  expect_true(gptr_setup("openai", key = "script-canary-123456", ack = TRUE))
  expect_identical(settings_read("user")$egress, list(anthropic = "ack", openai = "ack"))
  expect_null(settings_read("user")$model)
  # a key in the environment counts
  withr::local_envvar(ANTHROPIC_API_KEY = "ambient-canary-123456")
  expect_true(gptr_setup("anthropic/claude-sonnet-5-5"))
  expect_identical(settings_read("user")$model, "anthropic/claude-sonnet-5-5")
})

test_that("an address fills the template, is asked for by its label and binds the key", {
  key = paste0("azure-canary-", strrep("z", 24))
  full = "https://lab.openai.azure.com/openai/v1"
  ui = local_setup(list("https://lab.openai.azure.com/", key, "gpt-6"))
  expect_true(gptr_setup("azure"))
  expect_identical(ui$log$prompt, c("Azure OpenAI endpoint",
                                    "Azure OpenAI API key (or the path of a file that holds it)",
                                    "Deployment name (blank skips)"))
  expect_identical(settings_read("user")$providers$azure$base_url, full)
  expect_identical(settings_read("user")$model, "azure/gpt-6")
  expect_identical(auth_store_get("azure")$resource, full)
  expect_identical(setup_key_value("azure"), key)
  local_setup()
  expect_true(gptr_setup("bedrock", key = key, url = "eu-west-1", ack = TRUE))
  expect_identical(settings_read("user")$providers$bedrock$base_url,
                   "https://bedrock-runtime.eu-west-1.amazonaws.com/openai/v1")
  # blank keeps the region there is
  for (blank in c("", "/skip")) {
    ui = local_setup(list(blank, key, ""))
    expect_true(gptr_setup("bedrock"))
    expect_identical(ui$log$prompt[[1L]], "AWS region")
    expect_null(settings_read("user")$providers)
  }
  # any HTTP provider takes an address, a command-line tool none
  expect_true(gptr_setup("openai", key = key, url = "https://proxy.example/v1", ack = TRUE))
  expect_identical(auth_store_get("openai")$resource, "https://proxy.example/v1")
  expect_error(gptr_setup("openai", url = "lab.example"), "Not a valid address", fixed = TRUE)
  expect_error(gptr_setup("azure", url = "lab"), "Not a valid Azure OpenAI endpoint", fixed = TRUE)
  expect_error(gptr_setup("bedrock", url = "ABSKpastedKey", ack = TRUE), "Not a valid AWS region.",
               fixed = TRUE)
  expect_error(gptr_setup("codex", url = "https://x.example"), "Codex takes no address",
               fixed = TRUE)
})

test_that("the region is asked with its default, before the consent that names it", {
  ui = local_setup(yes = FALSE)
  shown = NULL
  typed = "eu-west-1"
  pick = ui_scripted_spec(ui)
  pick$input = function(prompt, default = "", secret = FALSE) {
    shown <<- c(shown, default)
    typed
  }
  withr::local_options(gptr.ui = pick)
  expect_identical(attr(gptr_setup("bedrock"), "status"), "cancelled")
  expect_identical(shown, "us-east-1")
  expect_length(ui$asked, 1L)
  expect_match(ui$asked, "https://bedrock-runtime.eu-west-1.amazonaws.com", fixed = TRUE)
  expect_identical(provider_base_url(provider_get("bedrock")),
                   "https://bedrock-runtime.us-east-1.amazonaws.com/openai/v1")
  withr::local_envvar(AWS_REGION = "eu-north-1", AZURE_OPENAI_ENDPOINT = "https://lab.example/")
  gptr_setup("bedrock")
  typed = NA_character_
  gptr_setup("azure")
  expect_identical(shown[2:3], c("eu-north-1", "https://lab.example"))
})

test_that("/cancel, /skip and an interrupt at an address or a model name save nothing", {
  key = paste0("command-canary-", strrep("c", 24))
  status = function(id, ...) {
    ui = local_setup(list(...), .env = parent.frame())
    res = gptr_setup(id)
    expect_null(settings_read("user")$providers)
    expect_null(settings_read("user")$model)
    attr(res, "status")
  }
  for (id in c("bedrock", "azure", "vllm")) expect_identical(status(id, "/cancel"), "cancelled")
  expect_identical(status("azure", " /Skip "), "skipped")
  for (name in c("/cancel", "/skip")) {
    expect_null(status("groq", key, name))
    expect_identical(setup_key_value("groq"), key)
  }
  ui = local_setup()
  pick = ui_scripted_spec(ui)
  pick$input = function(...) signalCondition(structure(class = c("interrupt", "condition"), list()))
  withr::local_options(gptr.ui = pick)
  expect_identical(attr(gptr_setup("azure"), "status"), "cancelled")
  withr::local_envvar(GROQ_API_KEY = key)
  expect_null(setup_choose(setup_target("groq"), NULL, FALSE))
})

test_that("a server that is not on this machine is asked about once its address is known", {
  ui = local_setup(list("https://gpu.example/v1", ""), ids = c("llama-a", "llama-b"))
  expect_true(gptr_setup("vllm"))
  expect_length(ui$asked, 1L)
  expect_match(ui$asked, "OpenAI-compatible server (vLLM) (https://gpu.example)", fixed = TRUE)
  expect_match(ui$log$prompt[[2L]], "blank if it has none", fixed = TRUE)
  expect_identical(settings_read("user")$providers$vllm$base_url, "https://gpu.example/v1")
  ui = local_setup(list("http://localhost:9000/v1", "", 2L), ids = c("llama-a", "llama-b"))
  expect_true(gptr_setup("vllm"))
  expect_identical(ui$asked, "Does llama-b support tool calls?")
  expect_identical(settings_read("user")$model, "vllm/llama-b")
  local_setup(error = "HTTP 401")
  withr::local_options(gptr.interactive = FALSE)
  expect_error(gptr_setup("vllm"), "OpenAI-compatible server (vLLM) needs a key (HTTP 401).",
               fixed = TRUE)
})

test_that("a refused key is not saved and the one before it stays", {
  old = paste0("old-canary-", strrep("o", 24))
  for (error in c("HTTP 401", "HTTP 403")) {
    local_setup(error = error)
    auth_store_set("openai", list(type = "api_key", key = old))
    err = expect_error(gptr_setup("openai", key = "new-canary-123456", ack = TRUE),
                       class = "gptr_error_provider")
    expect_identical(conditionMessage(err),
                     paste0("OpenAI refused the key (", error, "). The key was not saved."))
    expect_identical(auth_store_read()$openai$key, old)
    expect_identical(setup_key_value("openai"), old)
  }
  # an existing key that is refused says so too
  withr::local_options(gptr.interactive = FALSE)
  expect_error(gptr_setup("openai", ack = TRUE), "OpenAI refused the key (HTTP 403).",
               fixed = TRUE)
})

test_that("a call that does not finish leaves the address as it was", {
  good = paste0("good-canary-", strrep("g", 24))
  ui = local_setup(list("/cancel"), error = "HTTP 401")
  auth_store_set("groq", list(type = "api_key", key = good,
                              endpoint_hash = hash_sha256("https://api.groq.com/openai/v1")))
  set = function(...) gptr_setup("groq", url = "https://proxy.example/v1", ...)
  expect_error(set(key = "bad-canary-123456", ack = TRUE), "The key was not saved.", fixed = TRUE)
  expect_identical(setup_key_value("groq"), good)
  gptr_config(providers = list(groq = list(base_url = "https://old.example/v1", enabled = TRUE)),
              .scope = "user")
  before = settings_read("user")$providers
  expect_error(set(key = "bad-canary-123456", ack = TRUE), class = "gptr_error_provider")
  expect_identical(settings_read("user")$providers, before)
  expect_identical(attr(set(), "status"), "cancelled")
  expect_identical(settings_read("user")$providers, before)
  expect_error(set(key = "", ack = TRUE), "is empty", fixed = TRUE)
  expect_identical(settings_read("user")$providers, before)
})

test_that("the messages after storing tell what was checked", {
  withr::local_options(gptr.quiet = FALSE)
  said = function(id, ..., error = NULL) {
    local_setup(error = error)
    utils::capture.output(gptr_setup(id, key = "check-canary-123456", ack = TRUE,
                                     scope = "session", ...))
  }
  withr::local_options(gptr.interactive = FALSE)
  stored = "Stored for this R session only."
  local_mocked_bindings(setup_person = function() FALSE)
  expect_identical(said("groq"), c(stored, "Ready."))
  expect_identical(said("groq", error = "could not connect"),
                   c(stored, "Not checked (could not connect)."))
  expect_identical(said("groq", check = FALSE), stored)
  expect_identical(said("openrouter"),
                   c(stored, "Not checked (its model list needs no key)."))
  expect_identical(said("vercel-jev"), stored)
})

test_that("a saved key comes before gptr_env(), a trusted project's .env and the environment", {
  new = paste0("new-canary-", strrep("n", 24))
  ui = local_setup()
  local_project(list(.env = "OPENAI_API_KEY=project-canary-123456"), trust = TRUE)
  withr::local_envvar(OPENAI_API_KEY = "env-canary-123456")
  shown = function() {
    rows = gptr_providers()
    rows$credential[rows$id == "openai"]
  }
  fingerprint = function(key) substr(hash_sha256(key), 1L, 6L)
  expect_identical(setup_key_value("openai"), "env-canary-123456")
  secret_discover_env()                                  # as a session's start does
  expect_identical(setup_key_value("openai"), "project-canary-123456")
  gptr_env(setup_file("OPENAI_API_KEY=file-canary-123456"), override = TRUE)
  expect_identical(setup_key_value("openai"), "file-canary-123456")
  expect_identical(shown(), paste0("OPENAI_API_KEY #", fingerprint("file-canary-123456")))
  expect_true(gptr_setup("openai", key = new, ack = TRUE))
  expect_identical(ui$key, new)
  expect_identical(setup_key_value("openai"), new)
  expect_identical(secret_lookup("OPENAI_API_KEY")$fp, fingerprint("file-canary-123456"))
  expect_null(secrets_state()$auth$openai)
  vault_reset()                                          # the next R session
  secret_discover_env()
  expect_identical(setup_key_value("openai"), new)
  expect_identical(shown(), paste0("auth:openai #", fingerprint(new)))
  expect_true(gptr_logout("openai"))
  expect_identical(setup_key_value("openai"), "project-canary-123456")
})

test_that("the environment's key stays redacted while a saved one is used", {
  local_setup()
  withr::local_envvar(OPENAI_API_KEY = "env-canary-123456")
  auth_store_set("openai", list(type = "api_key", key = "saved-canary-123456"))
  expect_identical(setup_key_value("openai"), "saved-canary-123456")
  expect_identical(redact("env-canary-123456"), "[secret:OPENAI_API_KEY]")
  expect_true(gptr_logout("openai"))
  expect_identical(setup_key_value("openai"), "env-canary-123456")
})

test_that("gptr_logout() takes the names that gptr_setup() takes", {
  local_setup()
  expect_true(gptr_setup("jev", key = "saved-canary-123456", ack = TRUE))
  expect_named(auth_store_read(), "typesafe")
  expect_true(gptr_logout("jev"))
  expect_length(auth_store_read(), 0L)
  # the key of a provider that is no longer registered
  auth_store_set("gone", list(type = "api_key", key = "gone-canary-123456"))
  expect_true(gptr_logout("gone"))
})

test_that("a session key comes before a saved one, which comes back after the session", {
  local_setup()
  withr::local_envvar(OPENAI_API_KEY = "env-canary-123456")
  expect_true(gptr_setup("openai", key = "saved-canary-123456", ack = TRUE))
  expect_true(gptr_setup("openai", key = "session-canary-123456", scope = "session"))
  expect_identical(setup_key_value("openai"), "session-canary-123456")
  vault_reset()
  expect_identical(setup_key_value("openai"), "saved-canary-123456")
})

test_that("a saved key for another address and an unreadable store leave the environment's key", {
  local_setup()
  withr::local_envvar(OPENAI_API_KEY = "env-canary-123456")
  expect_true(gptr_setup("openai", key = "saved-canary-123456", ack = TRUE))
  gptr_config(providers = list(openai = list(base_url = "https://proxy.example/v1")),
              .scope = "user")
  expect_identical(setup_key_value("openai"), "env-canary-123456")
  gptr_config(providers = list(openai = NULL), .scope = "user")
  vault_reset()
  expect_identical(setup_key_value("openai"), "saved-canary-123456")
  writeLines("{", auth_store_path())
  expect_identical(setup_key_value("openai"), "env-canary-123456")
})

test_that("a provider that is set up keeps its key on a blank; naming a model asks nothing", {
  key = paste0("kept-canary-", strrep("k", 24))
  ui = local_setup(list(""), ids = c("gpt-6.2-sol", "gpt-6-luna"))
  auth_store_set("openai", list(type = "api_key", key = key))
  expect_true(gptr_setup("openai"))
  expect_match(ui$log$prompt, "blank keeps the current one", fixed = TRUE)
  expect_identical(setup_key_value("openai"), key)
  expect_true(gptr_setup("openai/gpt-6-luna"))
  expect_identical(nrow(ui$log), 1L)
  expect_identical(settings_read("user")$model, "openai/gpt-6-luna")
  expect_error(gptr_setup("openai/gpt-zzz"), "OpenAI does not list gpt-zzz", fixed = TRUE,
               class = "gptr_error_unknown_model")
  expect_identical(settings_read("user")$model, "openai/gpt-6-luna")
})

test_that("a System 1 reference saves the System 1 model, a chat reference the chat model", {
  key = paste0("model-canary-", strrep("m", 24))
  local_setup(ids = c("jev-latest", "claude-haiku-5-5"))
  expect_true(gptr_setup("jev", key = key, ack = TRUE))
  expect_identical(settings_read("user")$system1, "typesafe/jev-latest")
  expect_null(settings_read("user")$model)
  expect_true(gptr_setup("emulate:anthropic/claude-haiku-5-5", key = key, ack = TRUE))
  expect_identical(settings_read("user")$system1, "emulate:anthropic/claude-haiku-5-5")
  expect_null(settings_read("user")$model)
  expect_true(gptr_setup("anthropic/claude-haiku-5-5:high"))
  expect_identical(settings_read("user")$model, "anthropic/claude-haiku-5-5:high")
})

test_that("a chat alias sets up its provider and only proposes its model (D-444)", {
  key = paste0("alias-canary-", strrep("a", 24))
  ref = model_canonical("sonnet")$ref
  ui = local_setup(list(key))
  expect_true(gptr_setup("sonnet"))
  expect_identical(ui$log$prompt, "Anthropic API key (or the path of a file that holds it)")
  expect_identical(ui$asked[[2L]], paste0("Use ", ref, " as your default chat model?"))
  expect_identical(settings_read("user")$model, ref)
  gemini = model_canonical("gemini:high")$ref
  local_setup(list(key))
  expect_true(gptr_setup("gemini:high"))
  expect_identical(settings_read("user")$model, paste0(gemini, ":high"))
  # a no, or nobody to ask, leaves the default there is
  gptr_config(model = "openai/gpt-6-luna", .scope = "user")
  local_mocked_bindings(gptr_confirm = function(...) FALSE)
  local_scripted_ui(list(""))
  expect_true(gptr_setup("gemini"))
  withr::local_options(gptr.interactive = FALSE)
  expect_true(gptr_setup("sonnet", key = key, ack = TRUE))
  expect_identical(settings_read("user")$model, "openai/gpt-6-luna")
})

test_that("an unknown name gives a person the choice, a script an error (D-444)", {
  ui = local_setup()
  withr::local_options(gptr.quiet = FALSE)
  out = utils::capture.output({
    res = gptr_setup("claude")
  })
  expect_identical(out[[1L]], "Unknown provider or model: claude.")
  expect_identical(ui$log$prompt, "Set up a provider")
  expect_identical(attr(res, "status"), "cancelled")
  withr::local_options(gptr.interactive = FALSE)
  err = expect_error(gptr_setup("claude"), class = "gptr_error_invalid_argument")
  expect_identical(conditionMessage(err),
                   "Unknown provider or model: claude. Run gptr_setup() to choose one.")
})

test_that("without a reviewed default the listed models are offered, else a name is asked", {
  key = paste0("offer-canary-", strrep("f", 24))
  ui = local_setup(list(key, 1L), ids = c("model-a", "model-b"))
  expect_true(gptr_setup("groq"))
  expect_identical(ui$log$method, c("input", "select"))
  expect_identical(settings_read("user")$model, "groq/model-a")
  ui = local_setup(list(key, "groq/model-c"), error = "could not connect")
  expect_true(gptr_setup("groq"))
  expect_identical(ui$log$prompt[[2L]], "Model name (blank skips)")
  expect_identical(settings_read("user")$model, "groq/model-c")
  ui = local_setup(list(key, 3L), ids = c("model-a", "model-b"))
  expect_true(gptr_setup("groq"))
  expect_null(settings_read("user")$model)
})

test_that("a model whose tool support is unknown is asked about, and the answer is kept (D-446)", {
  url = "http://localhost:9000/v1"
  tools = function(ref) model_resolve(ref)$tool_call
  ui = local_setup()
  expect_true(gptr_setup("vllm/llama-a", url = url))
  expect_identical(ui$asked, "Does llama-a support tool calls?")
  expect_identical(settings_read("user")$providers$vllm,
                   list(base_url = url, models = list(list(id = "llama-a", tool_call = TRUE))))
  expect_true(tools("vllm/llama-a"))
  # once known it is not asked again; another model is added
  expect_true(gptr_setup("vllm/llama-a"))
  expect_length(ui$asked, 1L)
  local_mocked_bindings(gptr_confirm = function(...) FALSE)
  expect_true(gptr_setup("vllm/llama-b"))
  expect_false(tools("vllm/llama-b"))
  expect_true(tools("vllm/llama-a"))
  # a listed model without the fact counts as unknown, a known one is not asked about
  catalog_discovered_set("groq", list(list(provider = "groq", id = "new-chat", name = "new-chat")))
  local_mocked_bindings(gptr_confirm = function(question, default) default)
  expect_true(gptr_setup("groq/new-chat", key = "tools-canary-123456", ack = TRUE))
  expect_true(tools("groq/new-chat"))
  expect_true(gptr_setup("openai/gpt-6-luna", key = "tools-canary-123456", ack = TRUE))
  expect_named(settings_read("user")$providers, c("vllm", "groq"))
})

test_that("a setting that comes before the saved default is named", {
  local_setup()
  withr::local_options(gptr.quiet = FALSE)
  gptr_config(model = "openai/gpt-6-sol", .scope = "session")
  said = function() {
    utils::capture.output(gptr_setup("anthropic/claude-haiku-5-5", key = "wins-canary-123456",
                                     ack = TRUE))
  }
  saved = "Default chat model: anthropic/claude-haiku-5-5"
  expect_identical(utils::tail(said(), 2L),
                   c(saved, paste("This session's default is still openai/gpt-6-sol: the session",
                                  "setting `model` comes first.")))
  expect_identical(settings_read("user")$model, "anthropic/claude-haiku-5-5")
  gptr_config(model = NULL, .scope = "session")
  expect_identical(utils::tail(said(), 1L), saved)
  withr::local_options(gptr.model = "openai/gpt-6-sol")
  expect_match(utils::tail(said(), 1L), "the option setting `model` comes first", fixed = TRUE)
})

test_that("the choice of a chat model leaves out decision models", {
  ui = local_setup(list("Skip"), ids = c("clef-flash", "qwen3:1.7b"))
  shown = NULL
  pick = ui_scripted_spec(ui)
  pick$select = function(title, choices, ...) {
    shown <<- choices
    1L
  }
  withr::local_options(gptr.ui = pick)
  local_mocked_bindings(gptr_confirm = function(...) TRUE)
  expect_true(gptr_setup("ollama"))
  expect_identical(shown, c("qwen3:1.7b", "Skip"))
  expect_identical(settings_read("user")$model, "ollama/qwen3:1.7b")
})

test_that("a local Ollama model that is not installed names the command that installs it", {
  local_setup()
  local_ollama_server()
  withr::local_options(gptr.interactive = FALSE)
  expect_true(gptr_setup("ollama/clef-flash"))
  expect_match(settings_read("user")$system1, "^ollama/clef-flash")
  expect_error(gptr_setup("ollama/no-such-model"), "ollama pull no-such-model", fixed = TRUE,
               class = "gptr_error_not_available")
  expect_error(gptr_setup("ollama", key = "x-canary-123456"), "Ollama needs no key.", fixed = TRUE)
})

test_that("a command-line tool is set up when signed in; else its command is named", {
  local_setup()
  withr::local_options(gptr.quiet = FALSE)
  local_mocked_bindings(pcli_find = function(cli) cli,
                        pcli_login_status = function(cli) "signed in")
  expect_identical(utils::capture.output(gptr_setup("codex")),
                   c("Ready.", "Default chat model: codex/default"))
  local_mocked_bindings(pcli_login_status = function(cli) "not signed in")
  out = utils::capture.output({
    res = gptr_setup("claude_code")
  })
  expect_identical(attr(res, "status"), "skipped")
  expect_identical(out, paste0("Claude Code is not signed in. Run `claude auth login` in a ",
                               "terminal, then gptr_setup(\"claude-cli\") again."))
  local_mocked_bindings(pcli_login_status = function(cli) "unknown")
  withr::local_options(gptr.interactive = FALSE)
  expect_identical(utils::capture.output(gptr_setup("codex", ack = TRUE)),
                   "Not checked (sign-in status unknown).")
  # it has no key to speak of
  local_setup(yes = FALSE)
  withr::local_options(gptr.quiet = FALSE)
  expect_identical(utils::capture.output(gptr_setup("claude-cli")), "Cancelled.")
})

test_that("without arguments it shows what is set up and offers the providers, ready ones first", {
  ui = local_setup()
  withr::local_options(gptr.quiet = FALSE)
  pcli_cache_clear()
  withr::defer(pcli_cache_clear())
  local_mocked_bindings(model_cli_available = function(id) id == "codex")
  withr::local_envvar(OPENAI_API_KEY = "ambient-canary-123456")
  shown = NULL
  pick = ui_scripted_spec(ui)
  pick$select = function(title, choices, ...) {
    shown <<- choices
    NA_integer_
  }
  withr::local_options(gptr.ui = pick)
  out = utils::capture.output({
    res = gptr_setup()
  })
  expect_identical(out, c("Set up: Codex (installed), OpenAI", "Chat model: openai/gpt-6.2-sol",
                          "System 1 model: none"))
  expect_identical(attr(res, "status"), "cancelled")
  expect_identical(shown[1:3], c("Codex (installed)", "OpenAI (ready)", "Amazon Bedrock"))
  expect_identical(shown[length(shown)], "Cancel")
  expect_false(any(grepl("worker", shown, fixed = TRUE)))
  # as the default model it is still only installed, until its sign-in check has passed
  withr::local_envvar(OPENAI_API_KEY = NA)
  gptr_setup()
  expect_identical(shown[[1L]], "Codex (installed)")
  # nor does a default model stand for a key that is missing; one without a key is ready
  withr::with_options(list(gptr.model = "openai/gpt-6.2-sol"), gptr_setup())
  expect_true("OpenAI" %in% shown)
  withr::with_options(list(gptr.model = "ollama/llama"), gptr_setup())
  expect_true("Ollama (ready)" %in% shown)
  local_mocked_bindings(pcli_find = function(cli) cli,
                        pcli_login_status = function(cli) "signed in")
  gptr_setup("codex")
  gptr_setup()
  expect_identical(shown[[1L]], "Codex (ready)")
  withr::local_options(gptr.interactive = FALSE)
  expect_true(gptr_setup())
})

test_that("model code names only the provider, needs a grant and a person", {
  key = paste0("person-canary-", strrep("q", 24))
  ui = local_setup(list(key), ids = "gpt-6.2-sol")
  reg = registry_env()
  old = reg$executing
  withr::defer(assign("executing", old, envir = reg))
  reg$executing = c(old, t1 = "u1")
  touched = FALSE
  for (call in expression(gptr_setup("vllm", url = (touched = TRUE)),
                          gptr_setup("openai", key = (touched = TRUE)),
                          gptr_setup("openai", ack = TRUE), gptr_setup("openai", check = FALSE),
                          gptr_setup("openai", scope = "session"))) {
    ext_control_grant("u1", "gptr_setup")
    expect_error(eval(call), "only `provider`", fixed = TRUE, class = "gptr_error_permission")
  }
  expect_false(touched)
  reg$grants = list()
  expect_error(gptr_setup("openai"), class = "gptr_error_permission")
  ext_control_grant("u1", "gptr_setup")
  expect_true(gptr_setup("openai/gpt-6.2-sol"))
  expect_identical(setup_key_value("openai"), key)
  expect_identical(settings_read("user")$model, "openai/gpt-6.2-sol")
  withr::local_options(gptr.interactive = FALSE)
  ext_control_grant("u1", "gptr_setup")
  expect_error(gptr_setup("openai/gpt-6.2-sol"), class = "gptr_error_noninteractive")
  reg$grants = list()
})
