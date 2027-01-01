
<!-- README.md is generated from README.Rmd by dev/release/precompute.R; edit README.Rmd. -->

# gptr <picture><source media="(prefers-color-scheme: dark)" srcset="https://raw.githubusercontent.com/team-peter/gptr/main/man/figures/logo-dark.png"/><img src="https://raw.githubusercontent.com/team-peter/gptr/main/man/figures/logo.png" align="right" width="120" height="139" alt="gptr logo"/></picture>

gptr is a coding agent, like Claude Code or Codex, that lives inside
your R session. It works with the model you choose and the MCP servers
you add, under its own permission and privacy settings. The agent
analyzes objects already in memory and creates R objects that you can
inspect, reuse or modify.

- **Work with live R objects.** Continue an analysis across prompts
  using the same data and intermediate results.
- **Use agents or typed decisions.** Conversational models return an
  agent session; decision models return R vectors of logical answers,
  labels or scores.
- **Keep a record you can rerun.** Record agent calls and their executed
  R code alongside your analysis, then replay the code with the required
  inputs and packages.
- **Improve the agent on your own task.** Models revise the agent's
  instructions from runs of your task; gptr keeps only revisions that
  pass its checks and any of yours, round after round.

## Installation

gptr needs R 4.2 or later. Install it from CRAN:

``` r
install.packages("gptr")
```

Or install the development version from GitHub:

``` r
pak::pak("team-peter/gptr")
```

## Connect a model

``` r
library(gptr)
gptr_setup("openai")
peter()
```

`gptr_setup()` asks whether your prompts and session context may go to
the provider, then for your API key. It checks the key, stores it on
your computer and offers a default model. `peter()` opens the chat, and
`/exit` leaves it.

`gptr_setup()` without a name lists every choice: hosted providers such
as Anthropic, OpenAI and Google, a signed-in Claude Code or Codex, and
Ollama, which needs no key. In the chat, type `/setup`. [Language
models](https://team-peter.github.io/gptr/articles/language-models.html)
covers each provider and use in scripts.

## Run an analysis

``` r
library(gptr)
session = peter("Fit mpg on wt in mtcars and store the model as fit.", mtcars)
session |> peter("Store the residuals of fit as res. Which cars have the largest?")
session$text
coef(fit)
```

The pipe continues the same conversation, and `fit` stays in your
workspace.

By default, agent code runs without asking, except for critical actions,
such as deleting files outside the project, and reads of registered
secrets. `mode = "manual"` asks before every change. These checks are
advisory and provide no sandbox, so read [Security
considerations](https://team-peter.github.io/gptr/reference/gptr_security.html)
(`?gptr_security`).

## Record and replay an analysis

``` r
gptr_doc("analysis.R")
session = peter("Fit mpg on wt in mtcars and store the model as fit.")
session |> peter("Summarize the residuals in fit.")
gptr_doc(FALSE)
```

gptr writes your prompts and the R code the agent ran into `analysis.R`.
Rerun that code in a new R session:

``` r
library(gptr)
gptr_source("analysis.R", replay = "replay")
```

Replay makes no model calls. It needs the same input data, files and
packages. See [Record, replay and
export](https://team-peter.github.io/gptr/articles/script-as-history.html).

## Return typed decisions

A decision model returns one answer per input. This example uses Jev, a
hosted one:

``` r
gptr_setup("jev")
abstracts = c("We randomized 200 adults to drug or placebo.",
              "We followed 5000 nurses for 20 years.")
is_rct = peter("Is this a randomized trial?", abstracts, model = "jev")
is_rct
gptr_prob(is_rct)
```

`is_rct` is a logical vector, and `gptr_prob()` returns the model's
probability of `TRUE`. Compare it with labeled examples before you read
it as accuracy. gptr calls decision models **System 1** and
conversational agents **System 2**. See [Typed
decisions](https://team-peter.github.io/gptr/articles/system-one.html).

## A peter of your own

`gptr_tailor()` makes your own version of `peter()`, with fixed settings
and rules. `gptr_coach()` improves its instructions by running your task
several times, and keeps a change only when the new run passes your
`check` and gptr's own.

``` r
auto_peter = gptr_tailor(peter, mode = "auto")
slope_peter = gptr_coach(
  "Regress mpg on wt in mtcars; store the slope as b.", mtcars,
  harness = auto_peter,
  check = function(r) is.numeric(r$objects$b)
)
slope_peter("Regress mpg on hp in mtcars; store the slope as b.", mtcars)
```

Coaching makes 4 runs and 3 coach sessions by default, which takes
minutes. Rules and coaching never loosen permission checks. See
[Harnesses and
coaching](https://team-peter.github.io/gptr/articles/tailor-and-coach.html).

## Work from Claude Code, Codex or Biorouter

Serve your session, and another agent works on the same objects:

``` r
gptr_mcp_serve(advertise = TRUE, mode = "auto")
```

Install the gptr plugin once in the agent you use. It needs
[uv](https://docs.astral.sh/uv/). For Biorouter, use its marketplace or
first download
[`gptr.brxt`](https://github.com/team-peter/gptr/releases/latest/download/gptr.brxt):

``` bash
claude plugin marketplace add team-peter/gptr && claude plugin install gptr@gptr
codex plugin marketplace add team-peter/gptr && codex plugin add gptr@gptr
biorouter extension install gptr.brxt
```

Every call passes your permission settings. With `mode = "manual"` the
agent can only read. See
[MCP](https://team-peter.github.io/gptr/articles/mcp.html).

## Learn more

- [Getting
  started](https://team-peter.github.io/gptr/articles/getting-started.html),
  or `vignette("getting-started", package = "gptr")`. Its examples run
  offline with a scripted `gptr_fake_provider()`.
- [Interactive
  console](https://team-peter.github.io/gptr/articles/interactive-console.html)
- [Configuration](https://team-peter.github.io/gptr/articles/configuration.html)
- [Extending
  gptr](https://team-peter.github.io/gptr/articles/extending-gptr.html)
- [Function
  reference](https://team-peter.github.io/gptr/reference/index.html)
- [Cheat sheet](https://team-peter.github.io/gptr/cheatsheet.html)
- [What changed](https://github.com/team-peter/gptr/blob/main/NEWS.md)

## Why Peter?

gptr reads as a grammar for Peter: g for grammar, as in ggplot2's
grammar of graphics, and ptr for Peter, your agent in R. The name honors
two Peters. Peter Naur edited the [ALGOL 60
report](https://doi.org/10.1145/366193.366201), whose readable notation
is now called Backus-Naur Form, and in that spirit gptr records sessions
as runnable documents. Peter Cathcart Wason studied human reasoning, and
his [dual-process account](https://doi.org/10.1016/0010-0277(74)90017-1)
with Jonathan Evans inspires gptr's System 1 and System 2.

## License

gptr is licensed under the Apache License 2.0. Third-party notices are
in
[inst/COPYRIGHTS](https://github.com/team-peter/gptr/blob/main/inst/COPYRIGHTS).
gptr is not affiliated with or endorsed by Anthropic, OpenAI, Google,
TypeSafe AI, Ollama or the vendors of the command-line tools.
