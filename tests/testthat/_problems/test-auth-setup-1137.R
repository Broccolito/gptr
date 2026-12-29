# Extracted from test-auth-setup.R:1137

# setup ------------------------------------------------------------------------
library(testthat)
test_env <- simulate_test_env(package = "gptr", path = "..")
attach(test_env, warn.conflicts = FALSE)

# prequel ----------------------------------------------------------------------
local_yes = function(.env = parent.frame()) {
  local_mocked_bindings(gptr_confirm = function(...) TRUE, .env = .env)
}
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

# test -------------------------------------------------------------------------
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
withr::local_envvar(OPENAI_API_KEY = NA)
gptr_setup()
expect_identical(shown[[1L]], "Codex (installed)")
gptr_config(model = "openai/gpt-6.2-sol", .scope = "session")
gptr_setup()
expect_true("OpenAI" %in% shown)
