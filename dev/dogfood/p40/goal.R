x = c(5, 3, 9, 1)
y = sort(x)
(ok = identical(y, sort(x, decreasing = TRUE)))
gptr::peter("/goal `ok` is TRUE; edit only the line that makes y",
            model = "claude-cli/claude-haiku-4-5", mode = "auto", budget = list(runs = 2))
