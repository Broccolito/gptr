# The first peter() without a session: it opens when a chat model is found, else gptr_setup() asks.
source(testthat::test_path("fixtures", "cli", "local-fake-cli.R"), local = TRUE)

# Nothing is set up: a private user directory, scripted answers, consent given, no provider asked
local_first_run = function(answers = list(), .env = parent.frame()) {
  local_gw(workspace = FALSE, .env = .env)
  local_no_fd0(.env = .env)
  pcli_cache_clear()
  withr::defer(pcli_cache_clear(), envir = .env)
  local_mocked_bindings(gptr_confirm = function(...) TRUE, setup_check = function(...) NULL,
                        gptr_readline = function(prompt = "", ...) "/exit", .env = .env)
  local_scripted_ui(answers, .env = .env)
}

test_that("without a model peter() offers the providers and opens on the one set up", {
  ui = local_first_run(list("Anthropic", "first-canary-123456"))
  out = paste(utils::capture.output(peter()), collapse = "\n")
  expect_identical(ui$log$prompt[[1L]], "Set up a provider")
  expect_match(out, "gptr [0-9.]+ - anthropic/claude-sonnet-5-5 - ")
  expect_identical(settings_read("user")$model, "anthropic/claude-sonnet-5-5")
  utils::capture.output(peter())
  expect_identical(nrow(ui$log), 2L)
})

test_that("cancelling the first setup returns to R before any chat input is read", {
  local_first_run()
  local_mocked_bindings(gptr_readline = function(prompt = "", ...) stop("read chat input"))
  expect_null(peter())
  expect_false(file.exists(settings_path("user")))
})

test_that("in the console Enter cancels the choice (cheat-sheet review)", {
  local_first_run()
  local_gptr_options(ui = "console")
  reads = 0L
  local_mocked_bindings(gptr_readline = function(prompt = "", ...) {
    reads <<- reads + 1L
    ""
  })
  out = paste(utils::capture.output(expect_null(peter())), collapse = "\n")
  expect_match(out, "Choose a number; Enter = Cancel", fixed = TRUE)
  expect_identical(reads, 1L)
})

test_that("a model, a session, a key or a CLI that is there opens the console without a question", {
  ui = local_first_run()
  open = function(rs = repl_state(NULL, new.env())) expect_true(repl_setup(rs))
  rs = repl_state(NULL, new.env())
  rs$model = "codex/default"
  open(rs)
  rs$model = NULL
  rs$session = session_new("fake/fake-1", "manual", home = new.env())
  open(rs)
  open(repl_state(NULL, new.env(), stdin = TRUE))
  withr::with_options(list(gptr.interactive = FALSE), open())
  withr::with_envvar(c(OPENAI_API_KEY = "ambient-canary-123456"), open())
  local({
    local_mocked_bindings(model_cli_available = function(id) id == "codex")
    open()
  })
  gptr_config(model = "openai/gpt-6-sol", .scope = "session")
  open()
  expect_identical(nrow(ui$log), 0L)
  expect_false(file.exists(settings_path("user")))
})

test_that("with Claude Code alone the chat opens on it and one yes answers the first prompt", {
  skip_on_cran()
  local_first_run()
  local_fake_cli_path("claude", "text")
  local_gptr_options(replay = "auto")
  asked = character()
  lines = c("hello", "/exit")
  local_mocked_bindings(
    gptr_confirm = function(question, ...) {
      asked <<- c(asked, question)
      TRUE
    },
    gptr_readline = function(prompt = "", ...) {
      line = lines[[1L]]
      lines <<- lines[-1L]
      line
    })
  out = paste(utils::capture.output({
    s = peter()
  }), collapse = "\n")
  expect_match(out, "gptr [0-9.]+ - claude-cli/default - ")
  expect_length(asked, 1L)
  expect_match(asked, "Claude Code", fixed = TRUE)
  expect_true(nzchar(s$text))
})

test_that("a call with a prompt never shows the setup menu", {
  local_first_run()
  expect_error(peter("x"), "No model is set up. Run gptr_setup().", fixed = TRUE,
               class = "gptr_error_no_key")
})
