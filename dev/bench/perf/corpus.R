# The classifier's answers to 1,624 code strings of the tests, as D-470 left them on macOS
# (corpus.json): the level and flag rows of each in a workspace that holds a few objects and in an
# empty one, and its targets. A change that means to keep the answers prints none that moved.
#   Rscript --vanilla dev/bench/perf/corpus.R [--update]

source(file.path("dev", "bench", "common.R"))
file = normalizePath(file.path("dev", "bench", "perf", "corpus.json"))
bench_load_gptr(".")
Sys.setenv(HOME = "/nohome/me")
root = path_norm(tempfile("project-"))
dir.create(root)
setwd(root)
options(gptr.project_root = root)
pkgs = as.environment("package:stats")
envs = list(list2env(list(df = mtcars, x = 1:10, big = numeric(10),
                          f = function(p) writeLines("a", p)), parent = pkgs),
            new.env(parent = pkgs))
answer = function(code) {
  risks = vapply(envs, function(e) {
    r = risk_classify_r(code, e, root)
    f = r$flagged
    paste(c(r$level, paste(f$fn, f$level, f$category, f$path_class, f$path)), collapse = "; ")
  }, "")
  tg = Filter(length, ckpt_predict(code))
  paste(c(unique(risks), paste(names(tg), vapply(tg, paste, "", collapse = ","), sep = "=",
                               recycle0 = TRUE)), collapse = " || ")
}
old = unlist(jsonlite::read_json(file))
new = vapply(names(old), function(code) {
  tryCatch(answer(code), error = function(e) paste("error:", conditionMessage(e)))
}, "")
for (p in unique(c(root, path_norm(tempdir()), tempdir()))) {
  new = gsub(p, "<tmp>", new, fixed = TRUE)
}
for (code in names(old)[old != new]) {
  cat(encodeString(code), "\n  was ", old[[code]], "\n  is  ", new[[code]], "\n", sep = "")
}
cat(sum(old != new), "of", length(old), "answers moved\n")
if ("--update" %in% commandArgs(TRUE)) {
  jsonlite::write_json(as.list(new), file, auto_unbox = TRUE, pretty = TRUE)
}
