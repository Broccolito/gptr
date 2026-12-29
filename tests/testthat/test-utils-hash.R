# Hashes, canonical JSON, ids, seed preservation, ports and fingerprints (Task 8); the
# copy-safety harness self-test (Task 17).

test_that("hash_sha256() hashes UTF-8 bytes, vectorised, and raw vectors", {
  expect_identical(
    hash_sha256("abc"),
    "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad"
  )
  expect_identical(hash_sha256(c("abc", NA))[2], NA_character_)
  expect_identical(hash_sha256(charToRaw("abc")), hash_sha256("abc"))
  expect_identical(hash_sha256("caf\xc3\xa9"), hash_sha256("caf\u00e9"))
  expect_identical(hash_sha256("caf\u00e9"), hash_sha256(charToRaw("caf\u00e9")))
})

test_that("hash_xxh128() and hash_file() are 32-hex rlang hashes", {
  expect_match(hash_xxh128(mtcars), "^[0-9a-f]{32}$")
  file = withr::local_tempfile()
  writeLines("a", file)
  expect_match(hash_file(file), "^[0-9a-f]{32}$")
})

test_that("canonical_json() sorts keys at every level", {
  x = list(b = 1, a = list(d = "x", c = list()), B = TRUE, e = json_obj())
  expect_identical(canonical_json(x), "{\"B\":true,\"a\":{\"c\":[],\"d\":\"x\"},\"b\":1,\"e\":{}}")
})

test_that("canonical_json() gives the same bytes under LC_ALL=C and en_US.UTF-8", {
  x = list(zeta = "caf\u00e9", Alpha = list(beta = 1.5, alpha = c("\u4e2d", "b")), `_x` = NULL)
  old = c(LC_COLLATE = Sys.getlocale("LC_COLLATE"), LC_CTYPE = Sys.getlocale("LC_CTYPE"))
  withr::defer({
    Sys.setlocale("LC_COLLATE", old[["LC_COLLATE"]])
    Sys.setlocale("LC_CTYPE", old[["LC_CTYPE"]])
  })
  out = character()
  for (locale in c("C", "en_US.UTF-8")) {
    ok = suppressWarnings(nzchar(Sys.setlocale("LC_COLLATE", locale)) &&
                            nzchar(Sys.setlocale("LC_CTYPE", locale)))
    if (ok) out[locale] = canonical_json(x)
  }
  skip_if(length(out) < 2L, "the C and en_US.UTF-8 locales are not both available")
  expect_identical(charToRaw(out[["C"]]), charToRaw(out[["en_US.UTF-8"]]))
  expect_identical(Encoding(out[["C"]]), "UTF-8")
})

test_that("ids have the documented shapes (IC-20)", {
  skip_on_cran()
  expect_match(id_new("s", 10L), "^s[0-9a-f]{10}$")
  expect_match(id_new("q", 12L), "^q[0-9a-f]{12}$")
  expect_false(identical(id_new(), id_new()))
  expect_match(id_entry(), "^[0-9a-f]{8}$")
  block = id_block()
  expect_match(block, "^[0-9a-f]{6}$")
  expect_match(block, "[a-f]")
  taken = character()
  for (i in 1:200) taken = c(taken, id_block(taken))
  expect_false(anyDuplicated(taken) > 0)
})

test_that(".Random.seed is identical before and after 1,000 id generations (IC-61)", {
  withr::local_seed(42)
  before = get(".Random.seed", envir = globalenv())
  for (i in 1:1000) id_new("x", 12L)
  invisible(id_entry())
  invisible(id_block())
  invisible(port_candidates())
  expect_identical(get(".Random.seed", envir = globalenv()), before)
})

test_that("with_seed_preserved() restores or removes .Random.seed", {
  withr::local_seed(1)
  before = get(".Random.seed", envir = globalenv())
  expect_identical(with_seed_preserved({
    stats::runif(3)
    "value"
  }), "value")
  expect_identical(get(".Random.seed", envir = globalenv()), before)
  rm(".Random.seed", envir = globalenv())
  with_seed_preserved(stats::runif(1))
  expect_false(exists(".Random.seed", envir = globalenv(), inherits = FALSE))
})

test_that("with_seed_preserved(httpuv::randomPort()) leaves .Random.seed unchanged (IC-61)", {
  skip_if_not_installed("httpuv")
  withr::local_seed(7)
  before = get(".Random.seed", envir = globalenv())
  port = with_seed_preserved(httpuv::randomPort())
  expect_true(is.numeric(port))
  expect_identical(get(".Random.seed", envir = globalenv()), before)
})

test_that("port_candidates() gives distinct RNG-free ports in 49152-65535", {
  ports = port_candidates(50L)
  expect_length(ports, 50L)
  expect_false(anyDuplicated(ports) > 0)
  expect_true(all(ports >= 49152L & ports <= 65535L))
})

test_that("fingerprint() is stable, sensitive to sampled values and cheap on ALTREP", {
  skip_on_cran()
  x = as.numeric(1:1000)
  expect_identical(fingerprint(x), fingerprint(x))
  y = x
  y[1] = 0
  expect_false(identical(fingerprint(x), fingerprint(y)))
  expect_match(fingerprint(mtcars), "^[0-9a-f]{64}$")
  big = 1:1e9
  elapsed = system.time(fingerprint(big))[["elapsed"]]
  expect_lt(elapsed, 5)
  df = data.frame(a = 1:3, b = c("x", "y", "z"))
  expect_false(identical(fingerprint(df), fingerprint(transform(df, a = a + 1L))))
  expect_match(fingerprint(new.env()), "^[0-9a-f]{64}$")
})

test_that("fingerprint() samples numbers by value, not by their printed text", {
  x = as.numeric(1:1000)
  y = x
  y[1] = 1 + .Machine$double.eps  # prints as x[1] does
  expect_false(identical(fingerprint_sample(x), fingerprint_sample(y)))
  y[1] = 1
  y[3] = 0                        # not one of the 64 sampled
  expect_identical(fingerprint_sample(x), fingerprint_sample(y))
  expect_false(identical(fingerprint_sample(c(1L, NA)), fingerprint_sample(c(1L, 2L))))
})

test_that("fingerprint() leaves a list's character and numeric elements editable in place", {
  x = list(s = paste0("s", 1:26), n = (1:26) / 2)
  before = c(rlang::obj_address(x$s), rlang::obj_address(x$n))
  expect_identical(fingerprint(x), fingerprint(x))
  expect_identical(c(rlang::obj_address(x$s), rlang::obj_address(x$n)), before)
  x$s[1] = "z"
  x$n[1] = 0
  expect_identical(c(rlang::obj_address(x$s), rlang::obj_address(x$n)), before)
})

test_that("fingerprint() reads latin1 and UTF-8 spellings of the same text alike", {
  skip_if_not(isTRUE(l10n_info()[["UTF-8"]]), "paste() makes latin1 text UTF-8 in a UTF-8 locale")
  x = c("caf\u00e9", "b")
  address = rlang::obj_address(x)
  before = fingerprint(x)
  x[1] = iconv(x[1], "UTF-8", "latin1")
  expect_identical(Encoding(x[1]), "latin1")
  expect_identical(rlang::obj_address(x), address)
  expect_identical(fingerprint(x), before)
})

test_that("the copy-safety harness sees a retained alias as a copy and a plain edit as in place", {
  expect_no_copy(setup = "big = runif(5e6)", action = "invisible(NULL)", label = "baseline")
  expect_failure(expect_no_copy(setup = "big = runif(5e6)", action = "retained = big"))
})

test_that("the leaf functions fingerprint() and save_rds() leave `big` editable in place", {
  expect_no_copy(
    setup = "big = runif(5e6)",
    action = "fp = get('fingerprint', envir = asNamespace('gptr'))(big)",
    label = "fingerprint(big)"
  )
  expect_no_copy(
    setup = "big = list(s = letters, n = runif(5e6))",
    action = "f = get('fingerprint', envir = asNamespace('gptr')); fp = c(f(big), f(big))",
    edit = "big$n[1] = 0", object = "big$n",
    label = "fingerprint() of a list, compiled by its first call"
  )
  expect_no_copy(
    setup = "big = runif(5e6)",
    action = "get('save_rds', envir = asNamespace('gptr'))(big, tempfile())",
    label = "save_rds(big)"
  )
})

test_that("in_run_edit counts copies made by the edit inside the action (IC-41)", {
  script = tracemem_script("big = 1", "act()", "big[1] = 0", "big", in_run_edit = TRUE)
  expect_true(any(grepl("gptr_fake_provider(", script, fixed = TRUE)))
  run_edit = "eval(parse(text = fake$script[[1]]$input$code))"
  expect_no_copy(setup = "big = runif(5e6)", action = run_edit, in_run_edit = TRUE)
  expect_failure(expect_no_copy(
    setup = "big = runif(5e6)", action = paste0("y = big; ", run_edit), in_run_edit = TRUE
  ))
})

test_that("the copy-safety harness requires a successful child exit", {
  expect_failure(
    expect_no_copy(
      setup = "big = runif(10)", action = "invisible(NULL)",
      edit = "cat('GPTR-END\\n'); quit(status = 2)"
    ),
    "status 2"
  )
})

test_that("the copy-safety harness reads CRLF markers and still detects copies", {
  output = paste0("GPTR-ACTION-START\r\nGPTR-ACTION-END\r\n", "GPTR-END\r\n")
  local_mocked_bindings(run = function(...) {
    list(status = 0L, stdout = output, stderr = "")
  }, .package = "processx")
  expect_identical(expect_no_copy("big = 1", "invisible(NULL)"), 0L)
  output = paste0("GPTR-ACTION-START\r\nGPTR-ACTION-END\r\n",
                  "tracemem[0x01 -> 0x02]:\r\nGPTR-END\r\n")
  expect_failure(expect_no_copy("big = 1", "invisible(NULL)"), "1 copies")
})

test_that("identifier generation does not format the caller calendar", {
  scope = new.env(parent = environment(id_new))
  scope$the = new.env(parent = emptyenv())
  scope$the$id_count = 0
  scope$id_salt = function() "fixed-private-salt"
  scope$Sys.time = function() .POSIXct(1789430400.125, tz = "UTC")
  scope$Sys.getpid = function() 17L
  scope$format = function(...) stop("calendar formatting is not allowed in identifiers")
  make_id = id_new
  environment(make_id) = scope
  testthat::expect(identical(formals(make_id), formals(id_new)),
    "the identifier constructor retains its formals")
  before = get0(".Random.seed", envir = globalenv(), inherits = FALSE)
  first = tryCatch(make_id("s", 10L), error = identity)
  after = get0(".Random.seed", envir = globalenv(), inherits = FALSE)
  testthat::expect(identical(before, after), "identifier generation preserves the caller seed")
  testthat::expect(!inherits(first, "condition"),
    "identifiers must be constructed without calendar formatting")
  if (!inherits(first, "condition")) {
    expected = function(count) {
      paste0("s", substr(cli::hash_sha256(paste(
        "1789430400.125000", 17L, count, "fixed-private-salt")), 1L, 10L))
    }
    testthat::expect(identical(first, expected(1)),
      "the numeric clock is hashed with count and salt")
    second = make_id("s", 10L)
    testthat::expect(identical(second, expected(2)),
      "a second identifier advances only its counter")
    testthat::expect(grepl("^s[0-9a-f]{10}$", second), "the opaque identifier shape is unchanged")
    testthat::expect(!identical(first, second), "successive identifiers remain distinct")
  }
})
