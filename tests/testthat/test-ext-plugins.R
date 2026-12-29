# Tests of R/ext-plugins.R (plan P17). Task 1: names, frontmatter, resource groups, places.

write_file = function(path, lines) {
  dir.create(dirname(path), recursive = TRUE, showWarnings = FALSE)
  writeLines(lines, path, useBytes = TRUE)
  path
}

test_that("res_norm lower-cases and maps _ and . to - (IC-42)", {
  expect_identical(res_norm(c("single_cell", "High.Performance_R", "x")),
                   c("single-cell", "high-performance-r", "x"))
})

test_that("res_match prefers exact names and flags ambiguous normalised ones", {
  skip_on_cran()
  expect_identical(res_match("my-skill", c("my-skill", "my_skill"), "skill"), "my-skill")
  expect_identical(res_match("single_cell", c("single-cell", "other"), "skill"), "single-cell")
  expect_identical(res_match("none", c("a", "b"), "skill"), character())
  cnd = expect_error(res_match("my-plug", c("my_plug", "my.plug"), "plugin"),
                     class = "gptr_error_invalid_identifier")
  expect_identical(cnd$candidates, c("my_plug", "my.plug"))
})

test_that("frontmatter_parse follows Pi's rules: BOM, CRLF, trimmed body", {
  skip_on_cran()
  txt = paste0(intToUtf8(0xFEFFL), "---\r\nname: crlf\r\ndescription: BOM and CRLF\r\n",
               "---\r\n\r\nbody line\r\n")
  fm = frontmatter_parse(txt)
  expect_true(fm$has_frontmatter)
  expect_identical(fm$meta$name, "crlf")
  expect_identical(fm$meta$description, "BOM and CRLF")
  expect_identical(fm$body, "body line")
  none = frontmatter_parse("# just markdown\n")
  expect_false(none$has_frontmatter)
  expect_identical(none$meta, list())
  expect_identical(none$body, "# just markdown")
  expect_false(frontmatter_parse("---\nname: x\nno end")$has_frontmatter)
})

test_that("folded scalars parse and unquoted colons are repaired (report 05 section 5.2)", {
  folded = paste("---", "name: pdf-tools", "description: >", "  Extract text: tables and forms",
                 "  from PDF files.", "metadata:", "  version: \"1.0\"", "---", "body", sep = "\n")
  expect_identical(frontmatter_parse(folded)$meta$description,
                   "Extract text: tables and forms from PDF files.\n")
  colon = frontmatter_parse("---\nname: colon\ndescription: Use this skill when: asked\n---\nx")
  expect_true(colon$repaired)
  expect_identical(colon$meta$description, "Use this skill when: asked")
  expect_match(frontmatter_parse("---\nname: [unclosed\n---\nx")$error, "invalid YAML frontmatter")
})

test_that("string keys keep their source text against YAML 1.1 coercion (IC-71)", {
  skip_on_cran()
  fm = frontmatter_parse(paste("---", "name: on", "version: 1.0", "description: yes",
                               "argument-hint: 12", "model: null",
                               "disable-model-invocation: true", "---", "", sep = "\n"))
  expect_identical(fm$meta$name, "on")
  expect_identical(fm$meta$version, "1.0")
  expect_identical(fm$meta$description, "yes")
  expect_identical(fm$meta[["argument-hint"]], "12")
  expect_null(fm$meta$model)
  expect_true(isTRUE(fm$meta[["disable-model-invocation"]]))
})

test_that("frontmatter never evaluates !expr tags", {
  withr::local_envvar(GPTR_PWNED = "")
  fm = frontmatter_parse("---\nname: x\ndescription: !expr Sys.setenv(GPTR_PWNED = 'yes')\n---\n")
  expect_identical(Sys.getenv("GPTR_PWNED"), "")
  expect_type(fm$meta$description, "character")
})

test_that("fm_chr_list accepts comma strings, space strings and arrays", {
  skip_on_cran()
  expect_identical(fm_chr_list("Read, Grep"), c("Read", "Grep"))
  expect_identical(fm_chr_list("a b"), c("a", "b"))
  expect_identical(fm_chr_list(list("x", "y")), c("x", "y"))
  expect_identical(fm_chr_list("Bash(git diff *), Read", ","), c("Bash(git diff *)", "Read"))
  expect_null(fm_chr_list(NULL))
  expect_null(fm_chr_list(""))
})

test_that("rdepends_missing reads DESCRIPTION versions and loads nothing", {
  expect_identical(rdepends_missing(c("stats", "utils (>= 1.0)")), character())
  expect_identical(rdepends_missing("stats (>= 999.0)"), "stats (>= 999.0)")
  expect_identical(rdepends_missing("notapkg.p17"), "notapkg.p17")
})

test_that("res_register rewrites a group only when its signature changes", {
  withr::defer(res_unregister("test:group"))
  specs = list(gptr_command("p17-cmd-a", function(args, ctx) "a"))
  expect_true(res_register("test:group", specs, source = "user", rank = 3L, sig = "s1"))
  expect_false(res_register("test:group", specs, source = "user", rank = 3L, sig = "s1"))
  expect_false(is.null(registry_get("command", "p17-cmd-a")))
  expect_true(res_register("test:group", list(), source = "user", rank = 3L, sig = "s2"))
  expect_null(registry_get("command", "p17-cmd-a"))
})

test_that("res_cached parses a file again only after it changes", {
  skip_on_cran()
  f = withr::local_tempfile(fileext = ".md")
  writeLines("one", f)
  count = new.env()
  count$n = 0L
  parser = function(p) {
    count$n = count$n + 1L
    readLines(p, encoding = "UTF-8")
  }
  expect_identical(res_cached(f, parser, "t"), "one")
  expect_identical(res_cached(f, parser, "t"), "one")
  expect_identical(count$n, 1L)
  writeLines(c("one", "two"), f)
  expect_identical(res_cached(f, parser, "t"), c("one", "two"))
  expect_identical(count$n, 2L)
})

test_that("a file signature follows time and size, without a calendar conversion", {
  dir = withr::local_tempdir()
  f = file.path(dir, c("a.md", "b.md"))
  for (p in f) writeLines("one", p)
  Sys.setFileTime(f, as.POSIXct(1.7e9, origin = "1970-01-01"))
  local_mocked_bindings(with_calendar_preserved = function(expr) stop("a calendar conversion"))
  sig = res_file_sig(f)
  expect_identical(res_file_sig(f), sig)
  expect_match(sig, paste0(f[1L], ":1700000000.000000:", file.size(f[1L]), "|"), fixed = TRUE)
  Sys.setFileTime(f[2L], as.POSIXct(1.7e9 + 1, origin = "1970-01-01"))
  later = res_file_sig(f)
  expect_false(identical(later, sig))
  writeLines("other", f[2L])
  Sys.setFileTime(f[2L], as.POSIXct(1.7e9 + 1, origin = "1970-01-01"))
  expect_false(identical(res_file_sig(f), later))
  expect_identical(res_file_sig(file.path(dir, "none.md")),
                   paste0(file.path(dir, "none.md"), ":NA:NA"))
  expect_identical(res_file_sig(character()), "")
})

test_that("res_project_dirs walks from the working directory up to the project root", {
  skip_on_cran()
  p = local_project()
  dir.create(file.path(p, ".agents", "skills"), recursive = TRUE)
  dir.create(file.path(p, "sub", ".claude", "skills"), recursive = TRUE)
  withr::local_dir(file.path(p, "sub"))
  expect_identical(res_project_dirs(c(".agents/skills", ".claude/skills")),
                   c(path_norm(file.path(p, "sub", ".claude", "skills")),
                     path_norm(file.path(p, ".agents", "skills"))))
  expect_true(path_inside(file.path(p, "sub", "x.R"), project_root()))
  expect_false(path_inside(tempdir(), project_root()))
})

test_that("plugin_type_paths honours Claude manifest component keys and refuses escapes", {
  skip_on_cran()
  b = withr::local_tempdir()
  write_file(file.path(b, "extra-skills", "x", "SKILL.md"), "---\nname: x\ndescription: X.\n---\n")
  write_file(file.path(b, "cmds", "st.md"), "Status of $1")
  write_file(file.path(b, "skills", "y", "SKILL.md"), "---\nname: y\ndescription: Y.\n---\n")
  manifest = list(name = "mapped", skills = list("./extra-skills/"),
                  commands = list(status = list(source = "./cmds/st.md")),
                  agents = list("../outside"))
  p = list(kind = "claude-plugin", name = "mapped", path = path_norm(b), manifest = manifest)
  expect_identical(plugin_type_paths(p, "skills"),
                   file.path(p$path, c("skills", "extra-skills")))
  cm = plugin_type_paths(p, "commands")
  expect_identical(names(cm), "status")
  expect_identical(unname(cm), file.path(p$path, "cmds", "st.md"))
  expect_identical(plugin_type_paths(p, "agents"), character())
  msgs = gptr_registry(diagnostics = TRUE)$message
  expect_true(any(grepl("a path outside the plugin was ignored: ../outside", msgs, fixed = TRUE)))
  expect_null(plugin_rel(p$path, "..\\outside"))
  g = list(kind = "directory", name = "g", path = path_norm(b), manifest = list())
  expect_identical(plugin_type_paths(g, "skills"), file.path(p$path, "skills"))
  expect_identical(plugin_type_paths(g, "prompts"), character())
})

test_that("res_prune removes stale groups and copes with none", {
  st = res_state()
  old = st$groups
  withr::defer({
    st$groups = old
  })
  st$groups = list()
  expect_identical(res_prune("skills:", character()), character())
  res_register("test:a", list(), source = "user", rank = 3L, sig = "a")
  res_register("test:b", list(), source = "user", rank = 3L, sig = "b")
  expect_identical(res_prune("test:", "test:a"), "test:b")
  expect_identical(names(st$groups), "test:a")
})

# Task 1 adaptations (D-072): behaviour the plan-literal code lacked.

test_that("plugin_type_paths reads a gptr manifest's array of paths (D-072)", {
  b = withr::local_tempdir()
  dir.create(file.path(b, "extra-skills"))
  dir.create(file.path(b, "skills"))
  dir.create(file.path(b, "tpl"))
  m = list(skills = list("extra-skills", "../outside-array"), prompts = list("./tpl/"))
  g = list(kind = "directory", name = "g", path = path_norm(b), manifest = m)
  expect_identical(plugin_type_paths(g, "skills"), file.path(g$path, "extra-skills"))
  expect_identical(plugin_type_paths(g, "prompts"), file.path(g$path, "tpl"))
  msgs = gptr_registry(diagnostics = TRUE)$message
  expect_true(any(grepl("a path outside the plugin was ignored: ../outside-array", msgs,
                        fixed = TRUE)))
  g$manifest = list(skills = "extra-skills")
  expect_identical(plugin_type_paths(g, "skills"), file.path(g$path, "extra-skills"))
})

test_that("rdepends_missing reports an unparseable version as missing (D-072)", {
  expect_identical(rdepends_missing("stats (>= 1.)"), "stats (>= 1.)")
  expect_identical(rdepends_missing(c("stats", "utils (>= 1..2)", "stats (>= 1.0)")),
                   "utils (>= 1..2)")
})

test_that("res_match ignores NA candidates and repeated names (D-072)", {
  expect_identical(res_match("a", c(NA, "a", "a"), "skill"), "a")
  expect_identical(res_match("a_b", c(NA, "a-b", "a-b"), "skill"), "a-b")
  expect_identical(res_match("zz", NA_character_, "skill"), character())
})

test_that("res_register skips the NULL of an invalid spec without a diagnostic (D-072)", {
  withr::defer(res_unregister("test:null-spec"))
  specs = list(NULL, gptr_command("p17-cmd-null", function(args, ctx) "n"))
  expect_true(res_register("test:null-spec", specs, source = "plugin:p17-null-spec", rank = 5L,
                           sig = "n1"))
  expect_length(res_state()$groups[["test:null-spec"]]$ids, 1L)
  expect_false(is.null(registry_get("command", "p17-cmd-null")))
  diag = gptr_registry(diagnostics = TRUE)
  expect_false(any(diag$source == "plugin:p17-null-spec"))
})

# Task 2 review round 1 (D-074): R yaml's NA spellings stay text in the string keys.

test_that("frontmatter string keys keep R yaml's NA spellings as text (IC-71, D-074)", {
  skip_on_cran()
  fm = frontmatter_parse(c("---", "name: .na.character", "description: .na", "version: .na.real",
                           "model: .na.integer", "license: .na.character", "---", "Body"))
  expect_null(fm$error)
  expect_identical(fm$meta$name, ".na.character")
  expect_identical(fm$meta$description, ".na")
  expect_identical(fm$meta$version, ".na.real")
  expect_identical(fm$meta$model, ".na.integer")
  expect_identical(fm$meta$license, NA_character_)
})

# Task 2 review round 3 (D-074): YAML aliases never expand without bound. At most 4 references
# to anchors reach yaml, so the text cap bounds what they expand to (D-151).

fm_alias_chain = function(levels) {
  out = "x0: &a0 [a, b, c, d, e, f, g, h, i]"
  for (i in seq_len(levels)) {
    refs = paste(rep(sprintf("*a%d", i - 1L), 9L), collapse = ", ")
    out = c(out, sprintf("x%d: &a%d [%s]", i, i, refs))
  }
  out
}

test_that("frontmatter whose YAML aliases expand too far is an error string (D-074)", {
  skip_on_cran()
  small = frontmatter_parse(c("---", "name: x", "description: d", "base: &b [read, r]",
                              "allowed-tools: *b", "also: *b", "---", "x"))
  expect_null(small$error)
  expect_identical(fm_chr_list(small$meta[["allowed-tools"]]), c("read", "r"))
  bomb = frontmatter_parse(c("---", "name: bomb", "description: d", fm_alias_chain(7L),
                             "metadata: *a7", "---", "x"))
  expect_null(bomb$meta)
  expect_match(bomb$error %||% "", "too many merge keys, tags and aliases", fixed = TRUE)
  many = paste0("x0: &a0 [", paste(rep("a", 8000L), collapse = ","), "]")
  wide = frontmatter_parse(c("---", "name: wide", "description: d", many,
                             "x1: [*a0, *a0, *a0, *a0]", "---", "x"))
  expect_null(wide$error)
  expect_identical(lengths(wide$meta$x1), rep(8000L, 4L))
})

test_that("fm_chr_list takes only flat values and never flattens nested lists (D-074)", {
  skip_on_cran()
  expect_identical(fm_chr_list(list("read", 1L, NULL)), c("read", "1"))
  expect_identical(fm_chr_list(c("a", "b")), c("a", "b"))
  expect_null(fm_chr_list(list(list("a", "b"), "c")))
  expect_null(fm_chr_list(list(c("a", "b"))))
  nested = letters[1:9]
  for (i in 1:6) nested = rep(list(nested), 9L)
  expect_null(fm_chr_list(nested))
})

# Task 2 review round 4 (D-074 item 9): text that would make yaml slow never reaches yaml.

test_that("frontmatter YAML that would make yaml slow is refused before yaml runs (D-074)", {
  skip_on_cran()
  fm = function(...) c("---", "name: x", "description: d", ..., "---", "Body")
  ok = frontmatter_parse(fm(paste0("note: ", strrep("z", 15000L)), "tools: [read, r]",
                            "metadata: {a: [1, [2, [3]]], b: {c: d}}", "base: &b {k: 1}",
                            "merged: {<<: *b, j: 2}", "list:", "  - - a"))
  expect_null(ok$error)
  expect_identical(ok$meta$merged, list(k = 1L, j = 2L))
  expect_identical(unlist(ok$meta$list), "a")
  local_mocked_bindings(fm_load = function(...) stop("yaml must not run"))
  # Round 6: the limit is 16,384 bytes, so a 20 KB text is refused too.
  big = frontmatter_parse(fm(paste0("note: ", strrep("z", 20000L))))
  expect_null(big$meta)
  expect_identical(big$error, "invalid YAML frontmatter: too large (more than 16384 bytes)")
  deep = list(paste0("x: ", strrep("[", 1001L), strrep("]", 1001L)),
              paste0("x: ", strrep("{a: ", 1001L), "b", strrep("}", 1001L)),
              paste0("x: ", strrep("[\"]\", ", 1001L), "z", strrep("]", 1001L)),
              c("x:", paste0("  ", strrep("- ", 65L), "a")),
              c("x:", paste0("  ", strrep("? ", 65L), "a")))
  for (d in deep) {
    res = frontmatter_parse(fm(d))
    expect_null(res$meta)
    expect_match(res$error %||% "", "invalid YAML frontmatter: too deeply nested", fixed = TRUE)
  }
  merges = frontmatter_parse(fm("base: &b {k: 1}", "m: {<<: [*b, *b, *b, *b, *b]}"))
  expect_null(merges$meta)
  expect_match(merges$error %||% "", "invalid YAML frontmatter: too many merge keys, tags and",
               fixed = TRUE)
})

# Task 2 review round 5 (D-074 item 9): at most 4 references to anchors reach yaml, however the
# key or merge is spelt.

test_that("frontmatter with more than 4 references to its anchors never reaches yaml (D-074)", {
  skip_on_cran()
  fm = function(...) c("---", "name: x", "description: d", ..., "---", "Body")
  four = c("a0: &a0 [a, b]", "a1: &a1 [*a0, *a0, *a0, *a0]")
  ok = frontmatter_parse(fm(four))
  expect_null(ok$error)
  expect_identical(ok$meta$a1, rep(list(c("a", "b")), 4L))
  # Round 6: merge keys and references count together (at most 4 in all), so 2 of each here.
  merged = frontmatter_parse(fm("note: Use *args, *kwargs and **bold** text *freely*.",
                                "base: &base {k: 1}", "m: {<<: *base, j: 2}",
                                "mm:", "  ? <<", "  : *base"))
  expect_null(merged$error)
  expect_identical(merged$meta$m, list(k = 1L, j = 2L))
  expect_identical(merged$meta$mm, list(k = 1L))
  expect_identical(merged$meta$note, "Use *args, *kwargs and **bold** text *freely*.")
  local_mocked_bindings(fm_load = function(...) simpleError("yaml ran"))
  refused = "invalid YAML frontmatter: too many merge keys, tags and aliases (more than 4 in all)"
  b = "base: &b {k: 1}"
  five = "[*b, *b, *b, *b, *b]"
  bad = list(c(four, "m:", "  ? *a1", "  : 1"), c(four, "m:", "  *a1 : 1"),
             c(four, "m: {*a1 : 1}"), c(four, "m: [*a1]"),
             c(fm_alias_chain(7L), "m:", "  ? *a7", "  : 1"),
             c(b, paste0("m: {<<: ", five, "}")), c(b, "m:", "  ? <<", paste0("  : ", five)),
             c(b, paste0("m: {!!merge x: ", five, "}")),
             c(b, paste0("m: {!<tag:yaml.org,2002:%6Derge> x: ", five, "}")),
             c(b, "m: {<<: [*b,*b,*b,*b,*b]}"),
             c(b, paste0("m: [*b, *b, *b, *b,", intToUtf8(0x2028L), "*b]")))
  for (d in bad) {
    res = frontmatter_parse(fm(d))
    expect_null(res$meta)
    expect_identical(res$error, refused)
  }
  latin = rawToChar(as.raw(c(0x61, 0x3a, 0x20, 0x26, 0x62, 0x20, 0xe9, 0x0a, 0x63, 0x3a, 0x20,
                             0x2a, 0x62)))
  expect_silent(expect_null(fm_text_problem(latin)))
})

# Task 2 review round 6 (D-074 item 9): yaml merges a map under a `<<` key, under any key tagged
# merge (`!!merge`, `!merge`, `!<merge>`, ...) and under an alias of an anchored merge key, each
# merge costing about the square of the merged map's size. At most 4 merge keys, tags and
# references to anchors in all reach yaml.

test_that("frontmatter with more than 4 merge keys, tags and aliases never reaches yaml (D-074)", {
  skip_on_cran()
  fm = function(...) c("---", "name: x", "description: d", ..., "---", "Body")
  ok = frontmatter_parse(fm("note: Wow! Use it! Really!! (yes!)", "a: !!str 1.0",
                            "m: {<<: {k: 1}, j: 2}", "t: {!!merge x: {k: 2}}",
                            "base: &b {k: 3}", "u: [*b]"))
  expect_null(ok$error)
  expect_identical(ok$meta$note, "Wow! Use it! Really!! (yes!)")
  expect_identical(ok$meta$a, "1.0")
  expect_identical(ok$meta$m, list(k = 1L, j = 2L))
  expect_identical(ok$meta$t, list(k = 2L))
  expect_identical(ok$meta$u, list(list(k = 3L)))
  chain = frontmatter_parse(fm("chain:", "  <<:", "    <<: {k: 1}", "    j: 2", "  i: 3"))
  expect_null(chain$error)
  expect_identical(chain$meta$chain, list(k = 1L, j = 2L, i = 3L))
  local_mocked_bindings(fm_load = function(...) simpleError("yaml ran"))
  refused = "invalid YAML frontmatter: too many merge keys, tags and aliases (more than 4 in all)"
  nest = function(open, n) paste0("m: ", strrep(open, n), "{a: 1}", strrep("}", n))
  block = c("m:", vapply(1:4, function(i) paste0(strrep("  ", i), "<<:"), ""),
            paste0(strrep("  ", 5L), "<<: {a: 1}"))
  breaks = intToUtf8(c(0x2028L, 0x85L, 0x2029L, 0x2028L, 0x2028L), multiple = TRUE)
  tops = paste0(breaks, "!!merge ", c("v", "w", "x", "z", "u"), ": {b: 1}", collapse = "")
  bad = list(nest("{<<: ", 5L), block, nest("{!!merge x: ", 5L), nest("{!merge x: ", 5L),
             nest("{!<merge> x: ", 5L), nest("{!<tag:yaml.org,2002:merge> x: ", 5L),
             nest("{! <<: ", 3L), nest("{?!!merge x: ", 5L), paste0("a: 1", tops),
             c("k: &m <<", "m: {*m : {*m : {*m : {*m : {a: 1}}}}}"),
             c("base: &b {k: 1}", "m: {<<: *b, !!merge x: {j: 1}}",
               "o: {<<: {i: 1}, !!merge x: {h: 1}}"))
  for (d in bad) {
    res = frontmatter_parse(fm(d))
    expect_null(res$meta)
    expect_identical(res$error, refused)
  }
})

# Task 9: plugin resolution.

test_that("plugin_resolve finds a directory plugin by path and a project plugin by name", {
  skip_on_cran()
  d = withr::local_tempdir()
  write_file(file.path(d, "plugin.json"),
             '{"name": "dirplug", "version": "0.2.0", "gptr": {"api": ">= 1.0, < 2"}}')
  p = plugin_resolve(d)
  expect_identical(p$kind, "directory")
  expect_identical(p$name, "dirplug")
  expect_identical(p$path, path_norm(d))
  expect_identical(p$version, "0.2.0")
  expect_identical(p$api, ">= 1.0, < 2")
  files = list()
  files[[".gptr/plugins/clinical-trials/skills/ct/SKILL.md"]] =
    "---\nname: ct\ndescription: Trials.\n---\nx"
  local_project(trust = TRUE, files = files)
  q = plugin_resolve("clinical_trials")
  expect_identical(q$name, "clinical-trials")
  expect_identical(q$kind, "directory")
})

test_that("plugin_resolve finds Claude bundles by path and installed Claude plugins by name", {
  b = withr::local_tempdir()
  write_file(file.path(b, ".claude-plugin", "plugin.json"), '{"name": "deploy-tools"}')
  expect_identical(plugin_resolve(b)$kind, "claude-plugin")
  inst = file.path(user_home(), ".claude", "plugins", "installed_plugins.json")
  entry = list(scope = "user", installPath = b, lastUpdated = "2026-09-01T00:00:00.000Z")
  installed = list(version = 2L, plugins = list("deploy-tools@market" = list(entry)))
  write_file(inst, json_encode(installed))
  withr::defer(unlink(inst))
  r = plugin_resolve("deploy_tools")
  expect_identical(r$kind, "claude-plugin")
  expect_identical(r$path, path_norm(b))
})

test_that("a marketplace root points to a plugin directory instead of enabling an empty bundle", {
  d = withr::local_tempdir()
  write_file(file.path(d, ".claude-plugin", "marketplace.json"),
             '{"name": "catalog", "plugins": [{"name": "tools", "source": "./plugins/tools"}]}')
  write_file(file.path(d, "plugins", "tools", ".claude-plugin", "plugin.json"),
             '{"name": "tools"}')
  expect_null(plugin_from_dir(d))
  expect_error(plugin_resolve(d), "marketplace.*plugin directory")
  # A repository can be both a marketplace and a plugin, with its own resources or manifest.
  write_file(file.path(d, ".claude-plugin", "plugin.json"), '{"name": "catalog-tools"}')
  expect_identical(plugin_resolve(d)$name, "catalog-tools")
  unlink(file.path(d, ".claude-plugin", "plugin.json"))
  expect_error(plugin_resolve(d), "marketplace")
  write_file(file.path(d, ".mcp.json"), "{}")
  expect_identical(plugin_resolve(d)$kind, "claude-plugin")
  unlink(file.path(d, ".mcp.json"))
  write_file(file.path(d, "skills", "s", "SKILL.md"), "---\nname: s\ndescription: S.\n---\nx")
  expect_identical(plugin_resolve(d)$kind, "claude-plugin")
})

test_that("a bare plugin name is not blocked by a same-named folder in the working directory", {
  skip_on_cran()
  root = local_gw()
  write_file(file.path(root, ".gptr", "plugins", "docs9", "skills", "a", "SKILL.md"),
             "---\nname: a\ndescription: A.\n---\nx")
  write_file(file.path(root, "docs9", "notes.md"), "notes")
  expect_identical(plugin_resolve("docs9")$path,
                   path_norm(file.path(root, ".gptr", "plugins", "docs9")))
  expect_error(plugin_resolve("./docs9"), "not a plugin directory")
  unlink(file.path(root, ".gptr", "plugins"), recursive = TRUE)
  expect_error(plugin_resolve("docs9"), "No plugin with this name")
  # A same-named marketplace clone is explained only when nothing else resolves the name.
  write_file(file.path(root, "docs9", ".claude-plugin", "marketplace.json"), '{"name": "docs9"}')
  expect_error(plugin_resolve("docs9"), "plugin marketplace")
  write_file(file.path(root, ".gptr", "plugins", "docs9", "skills", "a", "SKILL.md"),
             "---\nname: a\ndescription: A.\n---\nx")
  expect_identical(plugin_resolve("docs9")$path,
                   path_norm(file.path(root, ".gptr", "plugins", "docs9")))
})

test_that("an installed Claude plugin whose install root is a marketplace resolves by its name", {
  skip_on_cran()
  mk = withr::local_tempdir()
  write_file(file.path(mk, ".claude-plugin", "marketplace.json"),
             '{"name": "mkt9", "plugins": [{"name": "toolkit9", "source": "./", "strict": false}]}')
  inst = file.path(user_home(), ".claude", "plugins", "installed_plugins.json")
  entry = list(scope = "user", installPath = mk, lastUpdated = "2026-09-01T00:00:00.000Z")
  write_file(inst, json_encode(list(version = 2L, plugins = list("toolkit9@mkt9" = list(entry)))))
  withr::defer(unlink(inst))
  expect_null(plugin_from_dir(mk))
  r = plugin_resolve("toolkit9")
  expect_identical(r$kind, "claude-plugin")
  expect_identical(r$name, "toolkit9")
  expect_true("toolkit9" %in% gptr_plugins()$name)
  expect_error(plugin_resolve(mk), "marketplace")
})

test_that("plugin_resolve rejects unknown names and ambiguous normalised names", {
  skip_on_cran()
  expect_error(plugin_resolve("no-such-plugin-p17"), class = "gptr_error_invalid_argument")
  expect_error(plugin_resolve("./no/such/dir"), class = "gptr_error_invalid_argument")
  files = list()
  files[[".gptr/plugins/my_plug/skills/a/SKILL.md"]] = "---\nname: a\ndescription: A.\n---\nx"
  files[[".gptr/plugins/my.plug/skills/b/SKILL.md"]] = "---\nname: b\ndescription: B.\n---\nx"
  local_project(trust = TRUE, files = files)
  expect_error(plugin_resolve("my-plug"), class = "gptr_error_invalid_identifier")
})

test_that("plugin_from_package reads DESCRIPTION fields without loading the package", {
  expect_null(plugin_from_package("stats"))
  expect_null(plugin_from_package("no.such.pkg.p17"))
})

# Task 9 adaptations (D-088): behaviour the plan-literal code lacked.

test_that("a plugin manifest that is not a JSON object is a diagnostic, never an error (D-088)", {
  skip_on_cran()
  bodies = c(string = '"hello"', number = "42", array = "[1, 2]", null = "null", broken = "{")
  for (k in names(bodies)) {
    d = file.path(withr::local_tempdir(), paste0("p17-man-", k))
    write_file(file.path(d, "plugin.json"), bodies[[k]])
    p = plugin_from_dir(d)
    expect_identical(p$kind, "directory")
    expect_identical(p$name, paste0("p17-man-", k))
    expect_identical(p$manifest, list())
    msgs = gptr_registry(diagnostics = TRUE)$message
    expect_true(any(grepl(paste0("p17-man-", k, "/plugin.json: "), msgs, fixed = TRUE)))
  }
  cb = file.path(withr::local_tempdir(), "p17-man-claude")
  write_file(file.path(cb, ".claude-plugin", "plugin.json"), "true")
  expect_identical(plugin_resolve(cb)$kind, "claude-plugin")
  expect_null(plugin_manifest_read(file.path(cb, ".claude-plugin", "plugin.json")))
  msgs = gptr_registry(diagnostics = TRUE)$message
  expect_true(any(grepl("plugin.json: the manifest is not a JSON object", msgs, fixed = TRUE)))
})

test_that("installed Claude plugins use the newest existing path and skip bad entries (D-088)", {
  skip_on_cran()
  old = withr::local_tempdir()
  mid = withr::local_tempdir()
  write_file(file.path(mid, ".claude-plugin", "plugin.json"), '{"name": "p17-ship"}')
  gone = file.path(withr::local_tempdir(), "removed")
  inst = file.path(user_home(), ".claude", "plugins", "installed_plugins.json")
  withr::defer(unlink(inst))
  ship = list(
    list(scope = "user", installPath = old, lastUpdated = "2026-01-01T00:00:00.000Z"),
    list(scope = "user", installPath = gone, lastUpdated = "2026-09-01T00:00:00.000Z"),
    list(scope = "user", installPath = mid, lastUpdated = "2026-05-01T00:00:00.000Z"))
  plugins = list("p17-ship@market" = ship,
                 "p17-text@market" = "not a list of entries",
                 "p17-object@market" = list(installPath = old, lastUpdated = "2026-01-01"),
                 "p17-odd@market" = list("x", list(installPath = old, lastUpdated = list(1, 2))))
  write_file(inst, json_encode(list(version = 2L, plugins = plugins)))
  cl = plugin_claude_installed()
  expect_identical(sort(names(cl)), c("p17-odd", "p17-ship"))
  expect_identical(unname(cl["p17-ship"]), mid)
  expect_identical(unname(cl["p17-odd"]), old)
  r = plugin_resolve("p17_ship")
  expect_identical(r$kind, "claude-plugin")
  expect_identical(r$path, path_norm(mid))
  expect_error(plugin_resolve("p17-object"), class = "gptr_error_invalid_argument")
  write_file(inst, '"not an object"')
  expect_identical(plugin_claude_installed(), character())
  expect_error(plugin_resolve("p17-ship"), class = "gptr_error_invalid_argument")
  write_file(inst, '{"version": 2, "plugins": ["a", "b"]}')
  expect_identical(plugin_claude_installed(), character())
})

test_that("a ~ path is expanded with user_home(), never R's own expansion (IC-63, D-088)", {
  alt = withr::local_tempdir()
  write_file(file.path(alt, "p17-home-plugin", "plugin.json"), '{"name": "p17-home"}')
  local_mocked_bindings(user_home = function() alt)
  p = plugin_resolve("~/p17-home-plugin")
  expect_identical(p$name, "p17-home")
  expect_identical(p$path, path_norm(file.path(alt, "p17-home-plugin")))
  expect_error(plugin_resolve("~/p17-no-such-plugin"), class = "gptr_error_invalid_argument")
})

test_that("a package plugin is read from its installed DESCRIPTION without loading it", {
  skip_on_cran()
  lib = withr::local_tempdir()
  write_file(file.path(lib, "p17fakeplug", "DESCRIPTION"),
             c("Package: p17fakeplug", "Version: 0.3.1", "Config/gptr/plugin: true",
               "Config/gptr/api: >= 1.0, < 2"))
  write_file(file.path(lib, "p17.dirplug", "DESCRIPTION"),
             c("Package: p17.dirplug", "Version: 1.2.0", "Config/gptr/api: >= 9"))
  write_file(file.path(lib, "p17.dirplug", "gptr", "plugin.json"),
             '{"name": "dirplug", "gptr": {"api": ">= 1.0"}}')
  withr::local_libpaths(lib, action = "prefix")
  p = plugin_resolve("p17fakeplug")
  expect_identical(p$kind, "package")
  expect_identical(p$name, "p17fakeplug")
  expect_identical(p$version, "0.3.1")
  expect_identical(p$api, ">= 1.0, < 2")
  expect_identical(p$manifest$gptr$api, ">= 1.0, < 2")
  expect_identical(p$package_path, path_norm(file.path(lib, "p17fakeplug")))
  q = plugin_resolve("p17_dirplug")
  expect_identical(q$kind, "package")
  expect_identical(q$package, "p17.dirplug")
  expect_identical(q$api, ">= 1.0")
  expect_identical(q$path, path_norm(file.path(lib, "p17.dirplug", "gptr")))
  expect_false(isNamespaceLoaded("p17fakeplug"))
  expect_false(isNamespaceLoaded("p17.dirplug"))
})

test_that("an installed Claude plugin without a manifest name is named by its key (D-088)", {
  skip_on_cran()
  cache = file.path(withr::local_tempdir(), "cache", "mk")
  skill = "---\nname: s\ndescription: S.\n---\nx"
  docs = file.path(cache, "doc-skills", "3b600518a637")
  write_file(file.path(docs, ".claude-plugin", "marketplace.json"),
             '{"name": "mk", "owner": {"name": "T"}, "plugins": []}')
  write_file(file.path(docs, "skills", "s", "SKILL.md"), skill)
  empty = file.path(cache, "p17-empty", "0a1b2c3d4e5f")
  dir.create(file.path(empty, ".claude-plugin"), recursive = TRUE)
  bare = file.path(cache, "p17-bare", "1.0.0")
  write_file(file.path(bare, "skills", "s", "SKILL.md"), skill)
  odd = file.path(cache, "p17-odd-name", "2.0.0")
  write_file(file.path(odd, ".claude-plugin", "plugin.json"), '{"name": 42, "version": "2.0.0"}')
  plain = file.path(cache, "p17-plain", "9.9.9")
  dir.create(plain, recursive = TRUE)
  named = file.path(cache, "p17-named", "abc123")
  write_file(file.path(named, ".claude-plugin", "plugin.json"), '{"name": "p17-named-tools"}')
  paths = c("doc-skills" = docs, "p17-empty" = empty, "p17-bare" = bare,
            "p17-odd-name" = odd, "p17-plain" = plain, "p17-named" = named)
  when = "2026-09-11T06:30:08.840Z"
  entry = function(p) list(list(scope = "user", installPath = p, lastUpdated = when))
  plugins = stats::setNames(lapply(paths, entry), paste0(names(paths), "@mk"))
  inst = file.path(user_home(), ".claude", "plugins", "installed_plugins.json")
  withr::defer(unlink(inst))
  write_file(inst, json_encode(list(version = 2L, plugins = plugins)))
  for (k in setdiff(names(paths), "p17-named")) {
    r = plugin_resolve(k)
    expect_identical(r$kind, "claude-plugin")
    expect_identical(r$name, k)
    expect_identical(r$path, path_norm(paths[[k]]))
  }
  expect_identical(plugin_resolve("doc_skills")$name, "doc-skills")
  expect_identical(plugin_resolve("p17-empty")$manifest, list())
  expect_identical(plugin_resolve("p17-odd-name")$version, "2.0.0")
  expect_identical(plugin_resolve("p17-named")$name, "p17-named-tools")
})

# Task 10: enabling plugins: declarative resources, code, trust gating, session scope.

claude_fixture = function(root) {
  write_file(file.path(root, ".claude-plugin", "plugin.json"),
             '{"name": "deploy-tools", "version": "1.2.0"}')
  write_file(file.path(root, "skills", "deploy-check", "SKILL.md"),
             c("---", "name: deploy-check", "description: Check a deployment before release.",
               "---", "Run the checklist."))
  write_file(file.path(root, "commands", "status.md"),
             c("---", "description: Show the deployment status", "argument-hint: \"[env]\"",
               "---", "Show the status of $ARGUMENTS."))
  write_file(file.path(root, "agents", "deploy-reviewer.md"),
             c("---", "name: deploy-reviewer", "description: Reviews deployments",
               "tools: Read, Grep, Bash", "---", "Review the deployment."))
  mcp = paste0('{"mcpServers": {"deploy-api": {"command": "node", ',
               '"args": ["${CLAUDE_PLUGIN_ROOT}/server.js"]}}}')
  write_file(file.path(root, ".mcp.json"), mcp)
  write_file(file.path(root, "hooks", "hooks.json"), '{"hooks": {}}')
  root
}

command_ext = function(name, value) {
  paste0("function(gptr) gptr$register(gptr::gptr_command(\"", name,
         "\", function(args, ctx) ", value, "))")
}

test_that("a .claude-plugin bundle contributes a skill, a command, an agent and an MCP entry", {
  skip_on_cran()
  b = claude_fixture(withr::local_tempdir())
  sid = "s00000000a7"
  expect_true(plugin_enable(b, 0L, session = sid))
  expect_false(is.null(registry_get("skill", "deploy-check", session = sid)))
  cmd = registry_get("command", "deploy-tools:status", session = sid)
  expect_identical(cmd$handler("prod", NULL), list(prompt = "Show the status of prod."))
  # P14's console turns "/deploy-tools:status prod" into the command deploy-tools, "status prod"
  disp = registry_get("command", "deploy-tools", session = sid)
  expect_identical(disp$handler("status prod", NULL), list(prompt = "Show the status of prod."))
  expect_false(is.null(registry_get("prompt_template", "deploy-tools:status", session = sid)))
  expect_identical(registry_get("agent", "deploy-reviewer", session = sid)$tools,
                   c("read", "grep", "r"))
  srv = registry_get("mcp_server", "deploy-api", session = sid)
  expect_identical(srv$command, "node")
  expect_identical(srv$args, file.path(path_norm(b), "server.js"))
  expect_identical(srv$source, "plugin:deploy-tools")
  expect_null(registry_get("skill", "deploy-check"))
  msgs = gptr_registry(diagnostics = TRUE)$message
  expect_true(any(grepl("Claude plugin hooks are not imported", msgs, fixed = TRUE)))
})

test_that("plugin_mcp_specs reads .mcp.json and a manifest mcpServers path of Claude bundles", {
  b = withr::local_tempdir()
  write_file(file.path(b, ".mcp.json"), '{"mcpServers": {"one": {"command": "a"}}}')
  write_file(file.path(b, "extra.json"), '{"two": {"url": "https://example.org/mcp"}}')
  p = list(kind = "claude-plugin", name = "mcp-kit", path = path_norm(b),
           manifest = list(name = "mcp-kit", mcpServers = "./extra.json"))
  specs = plugin_mcp_specs(p)
  nm = vapply(specs, function(s) s[["name"]], "")
  expect_setequal(nm, c("one", "two"))
  expect_identical(specs[[match("two", nm)]][["transport"]], "http")
})

test_that("project plugin code and resources are ignored until gptr_trust()", {
  skip_on_cran()
  files = list()
  files[[".gptr/plugins/localplug/plugin.json"]] = '{"name": "localplug"}'
  files[[".gptr/plugins/localplug/extensions/hi.R"]] = command_ext("p17-hi-local", "\"hi\"")
  files[[".gptr/plugins/localplug/skills/local-skill/SKILL.md"]] =
    "---\nname: local-skill\ndescription: A local skill.\n---\nBody"
  proj = local_project(trust = FALSE, files = files)
  sid = "s00000000b7"
  expect_false(plugin_enable("localplug", 0L, session = sid))
  expect_null(registry_get("command", "p17-hi-local", session = sid))
  expect_null(registry_get("skill", "local-skill", session = sid))
  gptr_trust(proj, TRUE)
  expect_true(plugin_enable("localplug", 0L, session = sid))
  expect_identical(registry_get("command", "p17-hi-local", session = sid)$handler("", NULL), "hi")
  expect_false(is.null(registry_get("skill", "local-skill", session = sid)))
})

test_that("gptr_plugins lists a plugin's usable entry before an earlier untrusted one", {
  skip_on_cran()
  files = list()
  files[["lab/plugin.json"]] = '{"name": "stale-lab"}'
  files[["lab/skills/stale-units/SKILL.md"]] =
    "---\nname: stale-units\ndescription: Report units.\n---\nBody"
  proj = local_project(trust = FALSE, files = files)
  lab = file.path(proj, "lab")
  withr::defer(plugin_forget(lab))
  expect_false(plugin_enable(lab, 0L, session = "s00000000d1"))
  gptr_trust(proj, TRUE)
  expect_true(plugin_enable(lab, 0L, session = "s00000000d2"))
  pl = gptr_plugins()
  pl = pl[pl$name == "stale-lab", , drop = FALSE]
  expect_identical(list(pl$enabled, pl$state), list(TRUE, "active"))
})

test_that("the untrusted-plugin notice names the call that trusts the project", {
  local_gptr_options(quiet = FALSE)
  files = list()
  files[[".gptr/plugins/quietplug/plugin.json"]] = '{"name": "quietplug"}'
  proj = local_project(trust = FALSE, files = files)
  withr::defer(plugin_forget(file.path(proj, ".gptr", "plugins", "quietplug")))
  expect_message(plugin_enable("quietplug", 0L, session = "s00000000e1"),
                 "gptr_trust(\".\", trust = TRUE)", fixed = TRUE)
})

test_that("an unmet API requirement disables the plugin with a diagnostic", {
  skip_on_cran()
  d = withr::local_tempdir()
  write_file(file.path(d, "plugin.json"), '{"name": "future-plug", "gptr": {"api": ">= 2.0"}}')
  write_file(file.path(d, "extensions", "f.R"), command_ext("p17-future", "NULL"))
  sid = "s00000000c7"
  expect_warning(plugin_enable(d, 0L, session = sid), class = "gptr_warning_plugin")
  expect_null(registry_get("command", "p17-future", session = sid))
  diag = gptr_registry(diagnostics = TRUE)
  expect_true(any(grepl("requires gptr extension API >= 2.0", diag$message, fixed = TRUE)))
  write_file(file.path(d, "plugin.json"), '{"name": "future-plug", "gptr": {"api": "about one"}}')
  expect_warning(plugin_enable(d, 0L, session = "s00000000c8"), class = "gptr_warning_plugin")
})

test_that("missing rDepends disable a plugin", {
  d = withr::local_tempdir()
  write_file(file.path(d, "plugin.json"),
             '{"name": "needs-pkg", "rDepends": ["notapkg.p17 (>= 1.0)"]}')
  write_file(file.path(d, "skills", "np-skill", "SKILL.md"),
             c("---", "name: np-skill", "description: Needs a package.", "---", "x"))
  sid = "s00000000d7"
  expect_warning(plugin_enable(d, 0L, session = sid), class = "gptr_warning_plugin")
  expect_null(registry_get("skill", "np-skill", session = sid))
})

test_that("a Claude bundle with no usable components is failed with an actionable diagnostic", {
  d = withr::local_tempdir()
  write_file(file.path(d, ".claude-plugin", "plugin.json"), '{"name": "hooks-only"}')
  write_file(file.path(d, "hooks", "hooks.json"), '{"hooks": {}}')
  withr::defer(plugin_forget(d))
  expect_warning(expect_false(plugin_enable(d, 3L)), "no supported resources")
  row = gptr_plugins()[gptr_plugins()$name == "hooks-only", , drop = FALSE]
  expect_false(row$enabled)
  expect_identical(row$state, "failed")
  diag = gptr_registry(diagnostics = TRUE)
  expect_true(any(diag$source == "plugin:hooks-only" &
                    grepl("no supported resources", diag$message, fixed = TRUE)))
  expect_false(plugin_enable(d, 3L))
})

test_that("a plugin R factory can intentionally register no components", {
  d = withr::local_tempdir()
  write_file(file.path(d, "plugin.json"), '{"name": "empty-factory"}')
  write_file(file.path(d, "extensions", "empty.R"), "function(gptr) invisible(NULL)")
  withr::defer(plugin_forget(d))
  withr::defer(ext_unload("plugin:empty-factory"))
  expect_true(plugin_enable(d, 3L))
  row = gptr_plugins()[gptr_plugins()$name == "empty-factory", , drop = FALSE]
  expect_true(row$enabled)
  expect_identical(row$state, "active")
})

test_that("plugin_enable is idempotent and is the plugin.enable service", {
  skip_on_cran()
  b = claude_fixture(withr::local_tempdir())
  sid = "s00000000e7"
  plugin_enable(b, 0L, session = sid)
  n1 = length(registry_names("skill", session = sid))
  ext_service_get("plugin.enable")(b, rank = 0L, session = sid)
  expect_identical(length(registry_names("skill", session = sid)), n1)
  hits = vapply(res_state()$plugins, function(e) {
    identical(e$path, path_norm(b)) && identical(e$session, sid)
  }, NA)
  expect_identical(sum(hits), 1L)
  pe = plugins_enabled(sid)
  expect_true("deploy-tools" %in% pe$name)
  expect_false("deploy-tools" %in% plugins_enabled()$name)
  expect_true(plugin_enable("gptr", 0L, session = sid))
})

test_that("a plugin whose records were removed (its package unloaded) is enabled again", {
  skip_on_cran()
  d = withr::local_tempdir()
  write_file(file.path(d, "plugin.json"), '{"name": "revive-plug"}')
  write_file(file.path(d, "skills", "revive-skill", "SKILL.md"),
             c("---", "name: revive-skill", "description: Comes back.", "---", "x"))
  withr::defer(plugin_forget(d))
  expect_true(plugin_enable(d, 3L))
  key = path_key(d)
  for (e in res_state()$plugins) {
    if (identical(path_key(e$path), key)) for (id in e$ids) registry_remove(id)
  }
  expect_null(registry_get("skill", "revive-skill"))
  expect_true(plugin_enable(d, 3L))
  expect_false(is.null(registry_get("skill", "revive-skill")))
})

test_that("named extensions resolve from .gptr/extensions of a trusted project", {
  skip_on_cran()
  files = list()
  files[[".gptr/extensions/p17_named.R"]] = command_ext("p17-named", "\"named\"")
  proj = local_project(trust = TRUE, files = files)
  sid = "s00000000f6"
  expect_true(plugin_enable("p17-named", 0L, session = sid))
  expect_identical(registry_get("command", "p17-named", session = sid)$handler("", NULL), "named")
})

test_that("a plugin passed with plugins = is invisible to the next peter() call (IC-69)", {
  skip_on_cran()
  d = withr::local_tempdir()
  write_file(file.path(d, "plugin.json"), '{"name": "scoped-plug"}')
  write_file(file.path(d, "skills", "scoped-skill", "SKILL.md"),
             c("---", "name: scoped-skill", "description: Only for one session.", "---", "x"))
  fake = local_fake_provider(list("ok"))
  peter("hello", plugins = d, model = fake, envir = new.env())
  s2 = peter("hello again", model = fake, envir = new.env())
  reqs = fake_requests(fake)
  expect_match(reqs[[1]]$system$t1, "scoped-skill", fixed = TRUE)
  expect_false(grepl("scoped-skill", reqs[[2]]$system$t1, fixed = TRUE))
  expect_null(registry_get("skill", "scoped-skill", session = s2$id))
})

test_that("gptr_skills() and gptr_agents() list a live session's peter(plugins =) plugin", {
  skip_on_cran()
  d = withr::local_tempdir()
  write_file(file.path(d, "plugin.json"), '{"name": "listed-plug"}')
  write_file(file.path(d, "skills", "listed-skill", "SKILL.md"),
             c("---", "name: listed-skill", "description: Listed.", "---", "x"))
  write_file(file.path(d, "agents", "listed-agent.md"),
             c("---", "name: listed-agent", "description: Listed.", "---", "x"))
  withr::defer(plugin_forget(d))
  expect_false("listed-skill" %in% gptr_skills()$name)
  s = peter("hello", plugins = d, model = local_fake_provider(list("ok")), envir = new.env())
  sk = gptr_skills()
  expect_identical(sk$source[sk$name == "listed-skill"], "plugin:listed-plug")
  expect_true("listed-agent" %in% gptr_agents()$name)
  plugins_session_end(s)
  expect_false("listed-skill" %in% gptr_skills()$name)
  expect_false("listed-agent" %in% gptr_agents()$name)
})

test_that("gptr_skills() lists settings plugins before any session, running none of their code", {
  skip_on_cran()
  d = withr::local_tempdir()
  mark = file.path(d, "ran")
  write_file(file.path(d, "plugin.json"), '{"name": "unsynced-plug"}')
  write_file(file.path(d, "extensions", "m.R"),
             c(paste0("cat(\"x\", file = ", deparse(mark), ")"), "function(gptr) NULL"))
  write_file(file.path(d, "skills", "unsynced-skill", "SKILL.md"),
             c("---", "name: unsynced-skill", "description: From the settings.", "---", "x"))
  files = list()
  files[["lab/plugin.json"]] = '{"name": "lab-plug"}'
  files[["lab/skills/lab-skill/SKILL.md"]] = "---\nname: lab-skill\ndescription: Lab.\n---\nx"
  p = local_project(files = files)
  local_gptr_options(plugins = c(d, file.path(p, "lab")))
  sk = gptr_skills()
  expect_identical(sk$source[sk$name == "unsynced-skill"], "plugin:unsynced-plug")
  expect_true(sk$visible[sk$name == "unsynced-skill"])
  # a plugin inside an untrusted project is not enabled, so it is not listed either
  expect_false("lab-skill" %in% sk$name)
  expect_false(file.exists(mark))
})

test_that("after gptr_reload() declarative records are rebuilt once and code is not rerun", {
  skip_on_cran()
  d = withr::local_tempdir()
  count = file.path(d, "count")
  write_file(file.path(d, "plugin.json"),
             '{"name": "reload-plug", "extension": {"activation": "eager"}}')
  ext = c("function(gptr) {",
          paste0("  cat(\"x\", file = ", deparse(count), ", append = TRUE)"),
          "  gptr$register(gptr::gptr_command(\"p17-reload-cmd\", function(args, ctx) \"r\"))",
          "}")
  write_file(file.path(d, "extensions", "r.R"), ext)
  withr::defer(for (r in registry_candidates("command", "p17-reload-cmd", NULL)) registry_remove(r$id))
  write_file(file.path(d, "skills", "reload-skill", "SKILL.md"),
             c("---", "name: reload-skill", "description: Rebuilt after a reload.", "---", "x"))
  withr::defer(plugin_forget(d))
  expect_true(plugin_enable(d, 3L))
  gptr_reload()
  expect_true(plugin_enable(d, 3L))
  expect_identical(readLines(count, warn = FALSE), "x")
  reg = gptr_registry("skill")
  expect_identical(sum(reg$name == "reload-skill"), 1L)
  expect_identical(registry_get("command", "p17-reload-cmd")$handler("", NULL), "r")
})

test_that("NS-10: skills = c(single_cell, plotting) and plugins = clinical_trials (e2e)", {
  skip_on_cran()
  withr::defer(res_prune("skills:", character()))
  skill = function(name, desc, body) {
    paste(c("---", paste0("name: ", name), paste0("description: ", desc), "---", body),
          collapse = "\n")
  }
  manifest = paste0(
    "{\"name\": \"clinical-trials\", \"extension\": {\"activation\": \"lazy\",",
    " \"provides\": {\"tool\": [\"trials/search\"]},",
    " \"declarations\": {\"trials/search\": {\"signature\": \"search(condition: string)\",",
    " \"description\": \"Search trials for a condition\"}}}}"
  )
  factory = paste(
    "function(gptr) gptr$register(gptr::gptr_tool(\"search\", namespace = \"trials\",",
    "  description = \"Search trials for a condition.\",",
    "  parameters = list(type = \"object\", required = I(\"condition\"),",
    "                    properties = list(condition = list(type = \"string\"))),",
    "  fun = function(condition) data.frame(condition = condition), exposure = \"r\"))",
    sep = "\n"
  )
  files = list()
  files[[".gptr/skills/single-cell/SKILL.md"]] =
    skill("single-cell", "Single-cell work in R.", "Use Seurat v5 layers.")
  files[[".gptr/skills/plotting/SKILL.md"]] =
    skill("plotting", "Plots for reports.", "Use ggplot2 with theme_minimal().")
  files[[".gptr/plugins/clinical-trials/plugin.json"]] = manifest
  files[[".gptr/plugins/clinical-trials/extensions/trials.R"]] = factory
  files[[".gptr/plugins/clinical-trials/skills/trial-appraisal/SKILL.md"]] =
    skill("trial-appraisal", "Appraise clinical trials.", "Check the randomisation.")
  files[[".gptr/plugins/clinical-trials/mcp.json"]] =
    "{\"mcpServers\": {\"ctgov\": {\"command\": \"ctgov-mcp\", \"enabled\": false}}}"
  local_project(trust = TRUE, files = files)
  fake = local_fake_provider(list("Done."))
  e = new.env()
  e$pbmc = data.frame(cluster = 1:3)
  e$indication = "asthma"
  s1 = local(peter("Annotate these clusters", pbmc, skills = c(single_cell, plotting),
                  model = fake, envir = e), envir = e)
  s2 = local(peter("Find trials for this indication", indication, plugins = clinical_trials,
                  model = fake, envir = e), envir = e)
  reqs = fake_requests(fake)
  expect_match(reqs[[1]]$system$t1,
               "- single-cell: Single-cell work in R. [skill:single-cell/SKILL.md]", fixed = TRUE)
  expect_match(reqs[[1]]$system$t1, "- plotting: Plots for reports.", fixed = TRUE)
  first = paste(unlist(reqs[[1]]$messages[[1]]$content), collapse = "\n")
  expect_match(first, "Use Seurat v5 layers.", fixed = TRUE)
  expect_match(first, "Use ggplot2 with theme_minimal().", fixed = TRUE)
  expect_match(reqs[[2]]$system$t1, "- trial-appraisal: Appraise clinical trials.", fixed = TRUE)
  expect_match(reqs[[2]]$system$t1, "search(condition: string)", fixed = TRUE)
  expect_false(is.null(registry_get("mcp_server", "ctgov", session = s2$id)))
  expect_false(grepl("trial-appraisal", reqs[[1]]$system$t1, fixed = TRUE))
})

test_that("a ~ extension path is expanded with user_home() (IC-63)", {
  skip_on_cran()
  alt = withr::local_tempdir()
  write_file(file.path(alt, "p17_home.R"), command_ext("p17-home", "\"home\""))
  write_file(file.path(alt, "p17_bad.R"), "x = 1")
  local_mocked_bindings(user_home = function() alt)
  ext = extension_resolve("~/p17_home.R")
  expect_identical(ext$path, path_norm(file.path(alt, "p17_home.R")))
  expect_identical(ext$scope, "user")
  fake = local_fake_provider(list("ok"))
  expect_error(peter("hi", extensions = "~/p17_bad.R", model = fake, envir = new.env()),
               "p17_bad.R", fixed = TRUE, class = "gptr_error_invalid_argument")
})

test_that("a malformed manifest disables the plugin before anything is registered", {
  skip_on_cran()
  check = function(ext) {
    d = withr::local_tempdir()
    withr::defer(plugin_forget(d))
    write_file(file.path(d, "plugin.json"), paste0('{"name": "bad-plug", "extension": ', ext, "}"))
    write_file(file.path(d, "skills", "bad-skill", "SKILL.md"),
               c("---", "name: bad-skill", "description: Never registered.", "---", "x"))
    expect_warning(expect_false(plugin_enable(d, 3L)), class = "gptr_warning_plugin")
    expect_false(plugin_enable(d, 3L))
    expect_null(registry_get("skill", "bad-skill"))
  }
  check('"m1pkg::plugin"')
  check('{"declarations": {"x": "x()"}}')
  expect_identical(plugin_manifest_provides(list(extension = "m1pkg::plugin")), character())
})

test_that("an activated lazy plugin is lazy again when enabled after gptr_reload()", {
  skip_on_cran()
  d = withr::local_tempdir()
  write_file(file.path(d, "plugin.json"),
             '{"name": "relazy-plug", "extension": {"provides": {"command": ["p17-relazy"]}}}')
  write_file(file.path(d, "extensions", "z.R"), command_ext("p17-relazy", "\"z\""))
  withr::defer(for (r in registry_candidates("command", "p17-relazy", NULL)) registry_remove(r$id))
  withr::defer(plugin_forget(d))
  key = paste("directory", path_norm(d), 3L, "", sep = "|")
  expect_true(plugin_enable(d, 3L))
  expect_identical(registry_get("command", "p17-relazy")$handler("", NULL), "z")
  expect_identical(res_state()$plugins[[key]]$code_state, "active")
  gptr_reload()
  expect_true(plugin_enable(d, 3L))
  expect_identical(res_state()$plugins[[key]]$code_state, "lazy")
})

# Task 11: listing, rollback, lazy activation and the toy plugin package (acceptance 3).

toy_package = function(root) {
  pkg = file.path(root, "gptrpanel")
  desc = c(
    "Package: gptrpanel",
    "Title: Toy Plugin for the gptr Tests",
    "Version: 0.1.0",
    "Authors@R: person(\"Toy\", \"Author\", email = \"toy@example.org\",",
    "    role = c(\"aut\", \"cre\"))",
    "Description: A toy plugin package used by the gptr test suite.",
    "License: Apache License (== 2.0)",
    "Encoding: UTF-8",
    "Suggests: gptr",
    "Config/gptr/plugin: true",
    "Config/gptr/api: >= 1.0, < 2"
  )
  write_file(file.path(pkg, "DESCRIPTION"), desc)
  write_file(file.path(pkg, "NAMESPACE"), "export(panel_plugin)")
  code = c(
    "panel_plugin = function(gptr) {",
    "  gptr$register(gptr::gptr_tool(",
    "    name = \"search\", namespace = \"trials\",",
    "    description = \"Search trials for a condition. Returns a data frame.\",",
    "    parameters = list(type = \"object\", required = I(\"condition\"),",
    "                      properties = list(condition = list(type = \"string\"))),",
    "    fun = function(condition) data.frame(id = \"NCT001\", condition = condition),",
    "    exposure = \"r\", annotations = list(read_only = TRUE)))",
    "  invisible(NULL)",
    "}"
  )
  write_file(file.path(pkg, "R", "plugin.R"), code)
  manifest = c(
    "{\"name\": \"gptrpanel\", \"version\": \"0.1.0\", \"gptr\": {\"api\": \">= 1.0, < 2\"},",
    " \"skills\": \"skills\",",
    " \"extension\": {\"entry\": \"gptrpanel::panel_plugin\", \"activation\": \"lazy\",",
    "   \"provides\": {\"tool\": [\"trials/search\"]},",
    "   \"declarations\": {\"trials/search\": {\"signature\": \"search(condition: string)\",",
    "     \"description\": \"Search trials for a condition\"}}}}"
  )
  write_file(file.path(pkg, "inst", "gptr", "plugin.json"), manifest)
  skill = c("---", "name: clinical-trials",
            "description: Find and appraise clinical trials for an indication.", "---",
            "Call peter$trials$search(condition) inside r.")
  write_file(file.path(pkg, "inst", "gptr", "skills", "clinical-trials", "SKILL.md"), skill)
  pkg
}

local_toy_install = function(env = parent.frame()) {
  skip_on_cran()
  src = toy_package(withr::local_tempdir(.local_envir = env))
  lib = withr::local_tempdir(.local_envir = env)
  suppressMessages(utils::install.packages(src, lib = lib, repos = NULL, type = "source",
                                           quiet = TRUE))
  withr::local_libpaths(lib, action = "prefix", .local_envir = env)
  withr::defer(if ("gptrpanel" %in% loadedNamespaces()) unloadNamespace("gptrpanel"),
               envir = env)
  lib
}

test_that("a failing factory rolls back and is reported in the diagnostics (acceptance 3)", {
  skip_on_cran()
  d = withr::local_tempdir()
  write_file(file.path(d, "plugin.json"),
             '{"name": "badplug", "extension": {"activation": "eager"}}')
  bad = c("function(gptr) {",
          "  gptr$register(gptr::gptr_command(\"p17-bad-one\", function(args, ctx) NULL))",
          "  stop(\"boom\")",
          "}")
  write_file(file.path(d, "extensions", "bad.R"), bad)
  sid = "s00000000f7"
  ok = suppressWarnings(plugin_enable(d, 0L, session = sid))
  expect_false(ok)
  expect_null(registry_get("command", "p17-bad-one", session = sid))
  diag = gptr_registry(diagnostics = TRUE)
  expect_true(any(diag$source == "plugin:badplug" & grepl("boom", diag$message, fixed = TRUE)))
  pl = gptr_plugins()
  expect_identical(pl$state[pl$name == "badplug"], "failed")
})

test_that("a lazy directory plugin runs its extension files only on first use", {
  skip_on_cran()
  d = withr::local_tempdir()
  flag = file.path(d, "ran")
  manifest = c("{\"name\": \"lazyplug\", \"extension\": {\"activation\": \"lazy\",",
               "  \"provides\": {\"command\": [\"p17-lazy-cmd\"]}}}")
  write_file(file.path(d, "plugin.json"), manifest)
  lazy = c("function(gptr) {",
           paste0("  file.create(", deparse(flag), ")"),
           "  gptr$register(gptr::gptr_command(\"p17-lazy-cmd\", function(args, ctx) \"lazy ok\"))",
           "}")
  write_file(file.path(d, "extensions", "lazy.R"), lazy)
  sid = "s00000000a8"
  expect_true(plugin_enable(d, 0L, session = sid))
  expect_false(file.exists(flag))
  pl = gptr_plugins()
  expect_identical(pl$state[pl$name == "lazyplug"], "lazy")
  cmd = registry_get("command", "p17-lazy-cmd", session = sid)
  expect_true(file.exists(flag))
  expect_identical(cmd$handler("", NULL), "lazy ok")
  pl = gptr_plugins()
  expect_identical(pl$state[pl$name == "lazyplug"], "active")
})

test_that("gptr_plugins lists enabled plugins with the contract columns", {
  skip_on_cran()
  d = withr::local_tempdir()
  write_file(file.path(d, "plugin.json"), '{"name": "listed-plug", "version": "0.3.0"}')
  write_file(file.path(d, "skills", "listed-skill", "SKILL.md"),
             c("---", "name: listed-skill", "description: Listed.", "---", "x"))
  plugin_enable(d, 0L, session = "s00000000b9")
  pl = gptr_plugins()
  expect_s3_class(pl, "gptr_plugins")
  expect_named(pl, c("name", "version", "api", "kind", "enabled", "state", "provides", "tokens",
                     "path"))
  row = pl[pl$name == "listed-plug", , drop = FALSE]
  expect_true(row$enabled)
  expect_identical(row$state, "active")
  expect_identical(row$version, "0.3.0")
  expect_identical(row$kind, "directory")
  expect_match(row$provides, "skill:listed-skill", fixed = TRUE)
  expect_gt(row$tokens, 0)
  expect_error(gptr_plugins(installed = "yes"), class = "gptr_error_invalid_argument")
})

test_that("gptr_plugins lists settings plugins and candidates, and a plugin enabled twice once", {
  skip_on_cran()
  files = list()
  files[[".gptr/plugins/proj-plug/plugin.json"]] = '{"name": "proj-plug"}'
  local_project(files = files)
  b = withr::local_tempdir()
  write_file(file.path(b, ".claude-plugin", "plugin.json"), '{"name": "claude-listed"}')
  inst = file.path(user_home(), ".claude", "plugins", "installed_plugins.json")
  entry = list(scope = "user", installPath = b, lastUpdated = "2026-09-01T00:00:00.000Z")
  write_file(inst, json_encode(list(version = 2L, plugins = list("claude-listed@m" = list(entry)))))
  withr::defer(unlink(inst))
  s = withr::local_tempdir()
  write_file(file.path(s, "plugin.json"), '{"name": "setting-plug"}')
  local_gptr_options(plugins = list(s, "-setting-plug", "+x"))
  expect_identical(plugins_setting(), s)
  # lazy for the process, active in a session that used it: the process entry is listed
  d = withr::local_tempdir()
  write_file(file.path(d, "plugin.json"),
             '{"name": "twice-plug", "extension": {"provides": {"command": ["p17-twice"]}}}')
  write_file(file.path(d, "extensions", "t.R"), command_ext("p17-twice", "\"t\""))
  withr::defer(ext_unload("plugin:twice-plug"))
  withr::defer(plugin_forget(d))
  expect_true(plugin_enable(d, 0L, session = "s00000000c1"))
  registry_get("command", "p17-twice", session = "s00000000c1")
  expect_true(plugin_enable(d, 3L))
  pl = gptr_plugins()
  row = function(n) {
    r = pl[pl$name == n, , drop = FALSE]
    list(kind = r$kind, enabled = r$enabled, state = r$state)
  }
  expect_identical(row("twice-plug"), list(kind = "directory", enabled = TRUE, state = "lazy"))
  expect_identical(row("setting-plug"), list(kind = "directory", enabled = TRUE, state = "lazy"))
  expect_identical(row("proj-plug"),
                   list(kind = "directory", enabled = FALSE, state = "disabled"))
  expect_identical(row("claude-listed"),
                   list(kind = "claude-plugin", enabled = FALSE, state = "disabled"))
})

test_that("configured marketplace paths explain their omission before plugin activation", {
  root = local_gw()
  marketplace = '{"name": "catalog", "plugins": [{"name": "tools", "source": "./tools"}]}'
  for (dir in c("downloads/posit-skills", ".gptr/plugins/passive-marketplace")) {
    write_file(file.path(root, dir, ".claude-plugin", "marketplace.json"), marketplace)
  }
  write_file(file.path(root, "downloads", "feature-dev", ".claude-plugin", "plugin.json"),
             '{"name": "feature-dev"}')
  write_file(file.path(root, "downloads", "feature-dev", "extensions", "never.R"),
             'function(gptr) stop("plugin code ran during listing")')
  gptr_config(plugins = c("./downloads/posit-skills", "./downloads/feature-dev"),
              .scope = "session")
  gptr_reload()
  before = nrow(gptr_registry(diagnostics = TRUE))
  pl = gptr_plugins()
  row = pl[pl$name == "feature-dev", , drop = FALSE]
  expect_identical(row$state, "lazy")
  expect_true(row$enabled)
  expect_false(any(pl$name %in% c("posit-skills", "passive-marketplace")))
  diag = gptr_registry(diagnostics = TRUE)
  expect_identical(nrow(diag), before + 1L)
  expect_identical(tail(diag$source, 1L), "user")
  msg = paste(tail(diag$message, 1L), collapse = "")
  expect_match(msg, "downloads/posit-skills", fixed = TRUE)
  expect_match(msg, "Name one plugin directory", fixed = TRUE)
  out = paste(utils::capture.output(print(pl)), collapse = "\n")
  expect_match(out, "gptr_registry(diagnostics = TRUE)", fixed = TRUE)
  expect_identical(attr(gptr_plugins(), "footer"), attr(pl, "footer"))
  expect_identical(nrow(gptr_registry(diagnostics = TRUE)), nrow(diag))
  gptr_config(plugins = "./downloads/feature-dev", .scope = "session")
  expect_null(attr(gptr_plugins(), "footer"))
  expect_identical(nrow(gptr_registry(diagnostics = TRUE)), nrow(diag))
})

test_that("a configured marketplace path is recorded once, with its path, at every start", {
  skip_on_cran()
  root = local_gw()
  write_file(file.path(root, "downloads", "mkt", ".claude-plugin", "marketplace.json"),
             '{"name": "catalog", "plugins": []}')
  write_file(file.path(root, "tools2", "helper.R"), "function(gptr) NULL")
  gptr_config(plugins = c("./downloads/mkt", "./tools2/helper.R"), .scope = "session")
  gptr_reload()
  before = nrow(gptr_registry(diagnostics = TRUE))
  for (i in 1:3) plugins_sync()
  pl = gptr_plugins()
  plugins_sync()
  diag = gptr_registry(diagnostics = TRUE)
  expect_identical(nrow(diag), before + 1L)
  expect_match(tail(diag$message, 1L), "downloads/mkt: This path is a plugin marketplace",
               fixed = TRUE)
  expect_match(attr(pl, "footer"), "^# 1 configured plugin skipped")
})

test_that("an installed toy plugin package is discovered, lazy and activated on use", {
  local_toy_install()
  pl = gptr_plugins(installed = TRUE)
  row = pl[pl$name == "gptrpanel", , drop = FALSE]
  expect_identical(row$kind, "package")
  expect_identical(row$api, ">= 1.0, < 2")
  expect_false(row$enabled)
  expect_false("gptrpanel" %in% loadedNamespaces())
  sid = "s00000000b8"
  expect_true(plugin_enable("gptrpanel", 0L, session = sid))
  expect_false("gptrpanel" %in% loadedNamespaces())
  expect_false(is.null(registry_get("skill", "clinical-trials", session = sid)))
  spec = registry_get("tool", "trials/search", session = sid)
  expect_true("gptrpanel" %in% loadedNamespaces())
  expect_identical(spec$fun("asthma")$condition, "asthma")
})

test_that("declarations reach the frozen prompt before activation; first use activates (e2e)", {
  local_toy_install()
  # no P11 mode policy yet: the IC-53 escape hatch, as in test-tool-r.R
  local_gptr_options(unsafe_no_permissions = TRUE)
  fake = local_fake_provider(list("Two trials found."))
  peter("Find trials", plugins = "gptrpanel", model = fake, envir = new.env())
  t1 = fake_requests(fake)[[1]]$system$t1
  expect_match(t1, "search(condition: string)", fixed = TRUE)
  expect_match(t1, "clinical-trials", fixed = TRUE)
  expect_false("gptrpanel" %in% loadedNamespaces())
  e = new.env()
  script = list(fake_tool("r", code = "res = peter$trials$search(\"asthma\")"), "Done.")
  fake2 = local_fake_provider(script, name = "fake2")
  peter("Look up asthma trials", plugins = "gptrpanel", model = fake2, envir = e, mode = "auto")
  expect_true("gptrpanel" %in% loadedNamespaces())
  expect_identical(e$res$condition, "asthma")
})

# Task 12: settings plugins, extension directories, resources_discover, session start.

test_that("settings plugins and user extension files are enabled by plugins_sync()", {
  skip_on_cran()
  d = withr::local_tempdir()
  write_file(file.path(d, "plugin.json"), '{"name": "settings-plug", "version": "0.3.0"}')
  write_file(file.path(d, "skills", "settings-skill", "SKILL.md"),
             c("---", "name: settings-skill", "description: From a settings plugin.", "---", "x"))
  withr::defer(plugin_forget(d))
  local_gptr_options(plugins = d)
  pl = gptr_plugins()
  expect_identical(pl$state[pl$name == "settings-plug"], "lazy")
  ext_dir = file.path(gptr_user_dir("config"), "extensions")
  write_file(file.path(ext_dir, "p17-user-ext.R"),
             command_ext("p17-user-ext", "\"from user ext\""))
  withr::defer({
    unlink(file.path(ext_dir, "p17-user-ext.R"))
    for (r in registry_candidates("command", "p17-user-ext", NULL)) registry_remove(r$id)
  })
  plugins_sync()
  expect_false(is.null(registry_get("skill", "settings-skill")))
  expect_identical(registry_get("command", "p17-user-ext")$handler("", NULL), "from user ext")
  pl = gptr_plugins()
  row = pl[pl$name == "settings-plug", , drop = FALSE]
  expect_true(row$enabled)
  expect_identical(row$state, "active")
  expect_identical(row$version, "0.3.0")
})

test_that("a project's extension files load at rank 1 only when it is trusted", {
  skip_on_cran()
  files = list()
  files[[".gptr/extensions/p17-proj-ext.R"]] = command_ext("p17-proj-ext", "\"project\"")
  local_project(trust = FALSE, files = files)
  plugins_sync()
  expect_null(registry_get("command", "p17-proj-ext"))
  files = list()
  files[[".gptr/extensions/p17-tp-ext.R"]] = command_ext("p17-tp-ext", "\"trusted\"")
  local_project(trust = TRUE, files = files)
  plugins_sync()
  reg = gptr_registry("command")
  withr::defer(for (r in registry_candidates("command", "p17-tp-ext", NULL)) registry_remove(r$id))
  expect_identical(as.list(reg[reg$name == "p17-tp-ext", c("source", "rank")]),
                   list(source = "project", rank = 1L))
})

test_that("resources_discover adds skill paths at start-up and after gptr_reload()", {
  skip_on_cran()
  root = withr::local_tempdir()
  write_file(file.path(root, "disc-skill", "SKILL.md"),
             c("---", "name: disc-skill", "description: Found through a hook.", "---", "x"))
  seen = new.env()
  seen$reasons = character()
  hook = gptr_hook("resources_discover", function(event, ctx) {
    seen$reasons = c(seen$reasons, event$reason)
    list(skill_paths = root)
  })
  off = gptr_register(hook)
  withr::defer(off())
  st = res_state()
  old = st$discovered
  withr::defer({
    st$discovered = old
  })
  st$sync_root = NULL
  plugins_sync()
  expect_true(path_norm(root) %in% st$discovered$skill_paths)
  expect_true("disc-skill" %in% gptr_skills("packages")$name)
  plugins_sync()
  gptr_reload()
  plugins_sync()
  expect_identical(seen$reasons, c("startup", "reload"))
  local_project()
  plugins_sync()
  expect_identical(seen$reasons, c("startup", "reload", "startup"))
})

test_that("the session_start hooks enable plugins before syncing", {
  skip_on_cran()
  withr::defer(res_prune("skills:", character()))
  d = withr::local_tempdir()
  write_file(file.path(d, "plugin.json"), '{"name": "hook-plug"}')
  write_file(file.path(d, "prompts", "hook-tpl.md"), "Hooked $1.")
  withr::defer(plugin_forget(d))
  local_gptr_options(plugins = d)
  prompts_on_session_start(list(type = "session_start"), list(session = NULL))
  expect_identical(registry_get("command", "hook-tpl")$handler("x", NULL),
                   list(prompt = "Hooked x."))
})

test_that("session start enables settings plugins and syncs skills (e2e)", {
  skip_on_cran()
  withr::defer(res_prune("skills:", character()))
  d = withr::local_tempdir()
  write_file(file.path(d, "plugin.json"), '{"name": "start-plug"}')
  write_file(file.path(d, "skills", "start-skill", "SKILL.md"),
             c("---", "name: start-skill", "description: Enabled at session start.", "---", "x"))
  withr::defer(plugin_forget(d))
  local_gptr_options(plugins = d)
  p = local_project(trust = TRUE)
  write_file(file.path(p, ".gptr", "skills", "hook-skill", "SKILL.md"),
             c("---", "name: hook-skill", "description: Synced at session start.", "---", "x"))
  fake = local_fake_provider(list("ok"))
  peter("hello", model = fake, envir = new.env())
  t1 = fake_requests(fake)[[1]]$system$t1
  expect_match(t1, "- start-skill: Enabled at session start.", fixed = TRUE)
  expect_match(t1, "- hook-skill: Synced at session start.", fixed = TRUE)
})

test_that("a session's plugin entries are forgotten at session_shutdown", {
  skip_on_cran()
  d = withr::local_tempdir()
  write_file(file.path(d, "plugin.json"), '{"name": "ended-plug"}')
  write_file(file.path(d, "prompts", "ended.md"), "A session-scoped prompt.")
  sid = "s00000000c9"
  plugin_enable(d, 0L, session = sid)
  expect_true("ended-plug" %in% gptr_plugins()$name)
  expect_true("ended-plug" %in% plugins_enabled(sid)$name)
  skills_on_session_shutdown(list(type = "session_shutdown", session = sid),
                             list(session = NULL))
  expect_false("ended-plug" %in% gptr_plugins()$name)
  hooks = Filter(function(h) identical(h[["event"]], "session_shutdown"), registry_all("hook"))
  expect_true(any(vapply(hooks, function(h) identical(h$handler, skills_on_session_shutdown),
                         NA)))
})

test_that("a user skill wins over a settings plugin's skill of the same name (F-113)", {
  skip_on_cran()
  withr::defer(res_prune("skills:", character()))
  local_user_dirs()
  d = withr::local_tempdir()
  write_file(file.path(d, "plugin.json"), '{"name": "tie-plug"}')
  write_file(file.path(d, "skills", "p17-tie", "SKILL.md"),
             c("---", "name: p17-tie", "description: The plugin's.", "---", "plugin body"))
  write_file(file.path(gptr_user_dir("config"), "skills", "p17-tie", "SKILL.md"),
             c("---", "name: p17-tie", "description: The user's.", "---", "user body"))
  withr::defer(plugin_forget(d))
  local_gptr_options(plugins = d)
  plugins_sync()
  skill_sync()
  expect_match(skill_body("p17-tie")$text, "user body", fixed = TRUE)
  sk = gptr_skills()
  expect_identical(sk$source[sk$visible & sk$name == "p17-tie"], "user")
})

test_that("a relative plugins entry is found from the project root (F-118)", {
  skip_on_cran()
  files = list()
  files[[".gptr/settings.json"]] = '{"plugins": ["./tools/labplug"]}'
  files[["tools/labplug/plugin.json"]] = '{"name": "labplug"}'
  files[["tools/labplug/skills/lab-rel/SKILL.md"]] =
    "---\nname: lab-rel\ndescription: Found from the root.\n---\nx"
  proj = local_project(trust = TRUE, files = files)
  withr::defer(plugin_forget(file.path(proj, "tools", "labplug")))
  dir.create(file.path(proj, "analysis"))
  withr::local_dir(file.path(proj, "analysis"))
  plugins_sync()
  expect_false(is.null(registry_get("skill", "lab-rel")))
  expect_true("labplug" %in% gptr_plugins()$name)
})

test_that("filter entries are skipped and a failing settings plugin is a diagnostic", {
  local_gptr_options(plugins = c("-builtin:mcp", "+plugin:x"))
  expect_identical(plugins_setting(), character())
  expect_silent(plugins_sync())
  local_gptr_options(plugins = "p17-no-such-plugin")
  expect_silent(plugins_sync())
  diag = gptr_registry(diagnostics = TRUE)
  expect_identical(diag$source[nrow(diag)], "user")
})
