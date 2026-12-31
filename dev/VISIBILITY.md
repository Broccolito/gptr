# gptr visibility: what is done and what is left

> **What this is.** The single list of gptr's search, AI-answer and announcement work: what is live,
> what waits for the owner, and the drafts to post.
> **Status:** Current, 2026-12-04. Update it whenever an item moves.
> **Audience:** the maintainer and any agent picking up gptr's visibility work.

**Plan (maintainer, 2026-12-04).** No more announcements for 1.3.x. gptr 1.5.0 (one number for the
R package and the bridge, D-426) brings the new integrations (the plugin in Claude's directory, a
Codex plugin, notebook improvement loops with `peter(until =)`), and its release is when announcing
starts. Posts already made for 1.3.0 stay as they are; readers find the newer versions. On
2026-12-30 the maintainer made the next release 1.6.0 (D-477), so the steps below name it.

Evidence and earlier notes: the 2026-12-03 baseline (25 queries), research notes and the first
owner checklist are in `/Users/wgu/biorouter-runs/campaign-2026-12-01-master/seo/gptr/`; the
standing skill and the gptr case study are in `/Users/wgu/Desktop/seo-skill` (`Broccolito/seo-skill`).

## Live (done with the maintainer's permission, 2026-12-03/04)

- **Site and package metadata.** PR #135 (f68ec74f, deployed 2026-12-04): page titles, a
  157-character home description, canonical, social card `pkgdown/assets/gptr-card.png`, JSON-LD,
  four retitled guides (`language-models`, `system-one`, `script-as-history`, `mcp`), DESCRIPTION
  wording "large language model (LLM)" and `X-schema.org-keywords`.
- **GitHub.** Description, 16 topics, and the social card as the repository preview image.
- **Homepage repo** `Broccolito/broccolito.github.io`: root `robots.txt` naming the gptr sitemap and a
  current gptr entry on `software.html` (4bb2d66); Search Console file `google82fbc772ba1a1168.html`
  (7497201). Keep that file, or verification lapses.
- **Google Search Console.** `https://broccolito.github.io/` verified, gptr sitemap submitted,
  indexing requested for the home page (never crawled before) and recrawl for the four guides.
- **Bing Webmaster Tools.** Imported from Search Console; gptr sitemap processing.
- **Biorouter.** `biorouter.ucsf.edu/r-and-python.html` and `/faq.html` link to the gptr site
  (Biorouter PR #621, 2026-12-04).
- **R Weekly.** rweekly/rweekly.org#2190 adds gptr 1.3.0 under Updated Packages; open, waiting for
  the editors (weekly freeze Sunday GMT; 1.3.0 eligibility ends about 2026-12-11). No follow-up
  needed either way.

## For the 1.6.0 release

GitHub's Latest release is `v1.6.0` (the R source archive, `gptr.brxt` and `SHA256SUMS`); `v1.5.0`
stays as it was published.

1. **CRAN.** Submit 1.6.0 once CRAN reopens after its winter break (usually about Dec 22 to Jan 7;
   check https://cran.r-project.org/submit.html). The new DESCRIPTION wording, keywords and guide
   titles reach CRAN, its mirrors and rdrr.io only then; they still show the 0.7.0 title.
2. **Announce after CRAN publishes 1.6.0**, with the drafts below checked against NEWS (name
   Claude's directory only once the listing is Published):
   R Weekly (Updated Packages), Posit Community showcase, Bluesky and Mastodon, the
   ReproducibleResearch CRAN Task View issue, and Stack Overflow answers where gptr genuinely fits.
3. **Directories.** The plugin listing in Claude's directory (`claude.ai/directory/manage`, plugin
   bundle from this repository) and the Codex equivalent. Each gets its own listing text; link both
   from the README and the site.
4. **Re-measure** the 25 baseline queries: first on 2027-01-14 (scheduled task
   `gptr-seo-remeasure`, runs only while the Claude app is open), again 4 to 8 weeks after 1.6.0.

## Decisions for the maintainer

- **R Journal package paper.** The strongest citable venue for gptr 1.x; JOSS needs documented
  research use first.
- **A CRAN Task View for LLM packages.** None exists; a proposal needs a scope paragraph, a package
  list, a maintainer team and three editor endorsements, so it is best done with other authors.
- **Personal site hygiene (optional).** The Pages workflow publishes the whole homepage repository,
  so `CLAUDE.md`, `AGENTS.md`, `.claude/`, the sync scripts and `.DS_Store` are served publicly. A
  scan found no secrets.

## Drafts (unposted, for 1.6.0)

### R Weekly, Updated Packages

```
+ [gptr 1.6.0](https://broccolito.github.io/gptr/) - a coding agent inside your R session that works on the objects in memory, with Claude, OpenAI, Gemini, Ollama or a Claude Code or Codex login; typed decisions with probabilities; agent calls recorded as R scripts you can replay without model calls; new: gptr's plugin in Claude's plugin directory and for Codex, and notebook improvement loops (`peter(until =)`).
```

### Posit Community, Community Showcase

Title: gptr: a coding agent inside your R session

> I maintain gptr, a coding agent like Claude Code or Codex that lives inside R; 1.6.0 is now on
> CRAN. `peter()` works in your current R session, on the data frames and models you already have
> in memory, with no export to files first.
>
> - Agents or typed decisions: chat with Claude, OpenAI, Gemini or a local Ollama model, or get one
>   logical, label or score per input with model probabilities.
> - A record you can rerun: agent calls and the R code they ran are written into an R script,
>   R Markdown, Quarto or Jupyter, and replay without model calls.
> - Works with Claude Code and Codex: serve your session over MCP and let them work on the same
>   objects through gptr's plugin, new in Claude's plugin directory and ready for Codex.
> - Notebook improvement loops (new): `peter("...", until = auc >= 0.85)` in the last chunk of an
>   R Markdown, Quarto or Jupyter notebook edits the chunks above, runs them again and stops at
>   the target.
>
> Install with `install.packages("gptr")`; the getting-started guide runs offline:
> https://broccolito.github.io/gptr/articles/getting-started.html
>
> Feedback on what is missing or confusing is very welcome.

### Bluesky and Mastodon (under 300 characters)

```
gptr 1.6.0 is on CRAN: a coding agent inside your R session, with Claude, OpenAI, Gemini, Ollama, or your Claude Code or Codex login. New: gptr's plugin in Claude's directory and for Codex, and notebooks that improve themselves with peter(until =). https://broccolito.github.io/gptr/ #rstats
```

### CRAN Task View ReproducibleResearch (GitHub issue on cran-task-views/ReproducibleResearch)

> **Title:** Suggest gptr for recording and replaying analyses
>
> gptr (https://CRAN.R-project.org/package=gptr) is a coding agent inside R. It records each
> top-level agent call, with the R code it executed, into R scripts, R Markdown and Quarto
> documents or Jupyter notebooks. Recorded R scripts replay without model calls when the inputs
> and packages are available, and can be exported as ordinary R scripts. It may fit the section
> on literate programming or on recording workflows.
>
> Suggested entry: `r pkg("gptr")` records language model agent calls and the R code they execute
> in R scripts, R Markdown, Quarto or Jupyter, and replays recorded scripts without model calls.
>
> Disclosure: I maintain gptr.

Confirm the section against the view's contribution guide when filing.

### Stack Overflow [r]

No draft. Answer existing questions only where gptr genuinely fits (for example
stackoverflow.com/questions/79555518), with a maintainer disclosure in each answer.
