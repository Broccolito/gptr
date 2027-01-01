test_that("pkgdown_yaml() lists every page once, secondary group members never", {
  parsed = yaml::yaml.load(paste(pkgdown_yaml(root = gptr_root()), collapse = "\n"))
  expect_identical(parsed$url, "https://team-peter.github.io/gptr/")
  expect_identical(parsed$repo$branch, "main")
  listed = unlist(lapply(parsed$reference, `[[`, "contents"))
  expect_false(anyDuplicated(listed) > 0L)
  expect_false(any(c("gptr_logout", "gptr_agents", "gptr_mcp_remove", "gptr_resume",
                     "gptr_last", "gptr_checkpoints") %in% listed))
  expect_length(listed, 68L - 6L + 4L)
  expect_true(all(c("peter", "gptr_login", "gptr_sessions", "gptr_export",
                    "gptr_security") %in% listed))
  expect_setequal(unlist(lapply(parsed$articles, `[[`, "contents")), rel_vignettes())
  # a removed page redirects to a page of the site
  expect_true(all(lengths(parsed$redirects) == 2L))
  to = sub("#.*", "", vapply(parsed$redirects, `[[`, "", 2L))
  expect_true(all(to %in% c("index.html", sprintf("articles/%s.html", rel_vignettes()))))
  expect_identical(parsed$navbar$components$cheatsheet,
                   list(text = "Cheatsheet", href = "cheatsheet.html"))
  # every page leads back to the Team Peter site
  expect_true("team" %in% parsed$navbar$structure$right)
  expect_identical(parsed$navbar$components$team,
                   list(text = "Team Peter", href = "https://team-peter.github.io/peter-landing/"))
  # the Authors page links the three authors to their emails and carries no other text
  expect_identical(names(parsed$authors), c("Wanjun Gu", "Tianlu Zhu", "Gianmarco Bellucci"))
  expect_identical(unname(vapply(parsed$authors, `[[`, "", "href")),
                   c("mailto:wanjun.gu@ucsf.edu", "mailto:tianluz2013@gmail.com",
                     "mailto:Gianmarco.Bellucci@ucsf.edu"))
  # search snippets and social cards: a short home description, a PNG card, home-only JSON-LD
  # that stays valid once pkgdown fills in the description and version
  assets = file.path(gptr_root(), "pkgdown", "assets")
  expect_lte(nchar(parsed$home$description), 160L)
  expect_true(file.exists(file.path(assets, parsed$template$opengraph$image$src)))
  ld = paste(readLines(file.path(gptr_root(), "pkgdown", "templates", "in-header-home.html")),
             collapse = "\n")
  ld = sub("{{#opengraph}}{{{description}}}{{/opengraph}}", parsed$home$description, ld,
           fixed = TRUE)
  ld = sub("{{#package}}{{version}}{{/package}}", "1.0.0", ld, fixed = TRUE)
  ld = jsonlite::fromJSON(sub('(?s).*<script type="application/ld\\+json">(.*)</script>.*', "\\1",
                              ld, perl = TRUE))
  expect_identical(ld$description, parsed$home$description)
  # the PDF is reached through the HTML sheet's Download PDF link
  sheet = readLines(file.path(assets, "cheatsheet.html"), warn = FALSE)
  expect_true(any(grepl('href="gptr-cheatsheet.pdf"', sheet, fixed = TRUE)))
  expect_true(file.exists(file.path(assets, "gptr-cheatsheet.pdf")))
  # the PDF is printed from this sheet: it carries each of the sheet's links, the harness guide too
  path = file.path(assets, "gptr-cheatsheet.pdf")
  pdf = readBin(path, "raw", file.size(path))
  links = regmatches(sheet, gregexpr('(?<=href=")https://[^"]+', sheet, perl = TRUE))
  links = unique(unlist(links))
  expect_true("https://team-peter.github.io/gptr/articles/tailor-and-coach.html" %in% links)
  for (link in links) expect_true(length(grepRaw(link, pdf, fixed = TRUE)) > 0L, info = link)
  # Learn more opens the site's guides: browseVignettes() lists none when the install built none
  expect_false(any(grepl("<dt>browseVignettes(", sheet, fixed = TRUE)))
  expect_true(any(grepl("team-peter.github.io/gptr/articles", sheet, fixed = TRUE)))
})

test_that("pkgdown_extra() and pkgdown_problems() keep the index complete", {
  db = rd_read_dir(toy_man(list(peter = rd_page("peter"),
                                print.gptr_session = rd_page("print.gptr_session"),
                                hidden = rd_page("hidden", keywords = "internal"))))
  expect_identical(pkgdown_extra(db), "print.gptr_session")
  root = gptr_root()
  expect_identical(pkgdown_problems(pkgdown_yaml("print.gptr_session", root), db, root),
                   character())
  expect_match(pkgdown_problems(pkgdown_yaml(root = root), db, root), "out of date")
})
