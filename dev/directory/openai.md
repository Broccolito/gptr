# OpenAI's plugin directory (ChatGPT and Codex): gptr packet

**Status (2026-12-04):** gptr cannot be listed yet. The allowlisting request was sent through
OpenAI's help center chat on 2026-12-04 and escalated to a human specialist, whose answer is
pending; nothing is submitted. This file records what OpenAI offers, what is ready, and the
request. Plan P37, decision D-404.

## What OpenAI runs

- **One directory for ChatGPT and Codex.** Apps (Apps SDK) and Codex plugins are now one
  "universal plugin directory". Submissions go through https://platform.openai.com/plugins
  (**Create plugin**, then **Skills only** or **With MCP**), as a ZIP. Sources:
  developers.openai.com/plugins/deploy/submission, /plugins/build/plugins (read 2026-12-04;
  developers.openai.com/codex/plugins now redirects to learn.chatgpt.com/docs/plugins).
- **With MCP** takes only a remote server: "a stable, public HTTPS endpoint". gptr's server is
  local by design (it reaches an R session on 127.0.0.1), so this route does not apply. ChatGPT's
  developer-mode connectors and Secure MCP Tunnel connect a server to one's own account; neither
  lists it.
- **Local (stdio) servers** are "Desktop only" plugins, and "Local MCP submissions are limited to
  approved partners": the submitting organization must be allowlisted by "your OpenAI
  representative" first (developers.openai.com/plugins/deploy/desktop-only). Without that, the
  portal leaves the MCP configuration out of a Skills-only ZIP, and gptr's skill alone does
  nothing.
- **Self-hosted marketplaces** are supported for "authoring, testing, and team-distribution":
  `codex plugin marketplace add Broccolito/gptr` (with `--ref` for a branch). This is how gptr's
  Codex plugin ships today. `openai-curated` ("Codex official") holds OpenAI's own selection;
  no page describes outside submissions to it.
- **Validation.** Codex 0.174.0 has no `plugin validate` command; the portal validates ZIPs
  (developers.openai.com/plugins/deploy/submission-errors). Codex itself loads the manifest, and
  `codex plugin list` showed gptr with no error.
- **Account.** An OpenAI Platform organization owner, or a member with "Apps Management Write";
  individual or business verification to publish under a name. No fee is mentioned.

## What is ready

- `mcp-bridge/.codex-plugin/plugin.json` now has the `interface` block the directory requires and
  a `skills` path; `.agents/plugins/marketplace.json` has a display name and the category
  "Data & Analytics" (D-401).
- Live test, Codex 0.174.0 signed in (dev/progress/P37/codex-live.txt, codex-prompts.txt): the
  plugin installed from a local copy of this repository's marketplace, `codex mcp get gptr` showed
  the new launcher, and `codex exec` ran all three README prompts against a served R session.
  It attached, inspected, fixed `bmi_z()` in place, fitted and plotted a model, and returned the
  plots. The test marketplace and plugin were removed afterwards and `~/.codex/config.toml` is
  byte-identical to before.

Listing fields as they stand, checked against the final-submission limits:

| Field | Value | Limit |
| --- | --- | --- |
| `name` | `gptr` | 64 |
| `interface.displayName` | `gptr` | 30 |
| `interface.shortDescription` | `Coding agent in your R session` (30) | 30 |
| `interface.longDescription` | 484 characters, in the manifest | 4,000 |
| `interface.developerName` | `Wanjun Gu` | 80 |
| `interface.category` | `Data & Analytics` | one of 13 |
| `interface.capabilities` | Interactive, Read, Write | 20 |
| `interface.defaultPrompt` | 3 prompts, 49 to 70 characters | 3 x 128 |
| `interface.logo`, `composerIcon` | `./assets/icon.png`, 1200 px square PNG, 28 KB | square, 48 to 4096 px, 5 MiB |
| `interface.websiteURL` | https://broccolito.github.io/gptr/ | HTTPS |
| `interface.privacyPolicyURL` | https://github.com/Broccolito/gptr/blob/main/mcp-bridge/README.md#privacy | HTTPS |
| `keywords` | 4 | 25 |
| `description` | 379 characters | 1,024 |

## The request to OpenAI (sent 2026-12-04)

gptr becomes listable only once OpenAI allowlists the maintainer's organization for local MCP
submissions. The docs name only "your OpenAI representative"; with no representative, the
nearest channel is OpenAI's help center chat (help.openai.com), signed in to the OpenAI account
that owns the organization. The organization ID stays out of this public file. Draft, in the
maintainer's email voice. Download counts are from cranlogs (Posit's CRAN mirror only, so a lower
bound), read 2026-12-04: 12,480 from 2024-01-01 to 2026-12-03 (2024: 4,642; 2025: 4,391; 2026:
3,447), 1,017 since 1.0.0 (2026-11-01):

> Subject: Allowlisting request for a local MCP plugin (Desktop only): gptr
>
> Dear OpenAI Support Team,
>
> I hope you are doing well!
>
> My name is Wanjun Gu - I am at the Baranzini Lab at UCSF, and I maintain gptr, an open-source
> coding agent that lives inside R (Apache-2.0, https://github.com/Broccolito/gptr). gptr has been
> on CRAN since May 2024 and has been downloaded more than 12,000 times from Posit's CRAN mirror
> alone (12,480 as of December 3), including over 1,000 times since version 1.0 came out on
> November 1.
>
> gptr has a Codex plugin that lets Codex work through gptr in an R session the user already has
> open. Its MCP server runs locally over stdio and reaches the session on 127.0.0.1, and every
> call passes gptr's permission checks. It cannot run as a remote server, because the data it
> works on lives in the user's own R session. Codex users can already install it from our
> repository's marketplace.
>
> I would like to submit it to the plugin directory as a Desktop only plugin. Could you please
> allowlist my organization (University of California, San Francisco) for local MCP submissions?
> Its organization ID is [ORG ID]. If this is
> not the right channel, please let me know where I should send this request.
>
> Thank you very much for your help!
>
> Best,
> Wanjun

## If allowlisted: the submission

1. Platform settings: complete individual verification; note the organization ID.
2. Build the ZIP from `mcp-bridge/` with the plugin at the archive root, holding only what the
   plugin runs: `.codex-plugin/plugin.json`, `server.py`, `server.py.lock`, `src/`, `skills/`,
   `assets/`, `r/attach.R`, `README.md`, `LICENSE`, `NOTICE` (no `__pycache__`, tests, scripts or
   Biorouter files). Check in the portal whether it wants `mcpServers` as a `./.mcp.json` file
   reference (its documented Codex form) and `${PLUGIN_ROOT}` paths instead of `cwd`.
3. **Create plugin** > **Skills only** (the Desktop only route), upload, run the checks.
4. Fields: the listing fields above; `termsOfServiceURL` https://github.com/Broccolito/gptr/blob/main/LICENSE
   (no separate terms; Apache-2.0); support https://github.com/Broccolito/gptr/issues; release
   notes "First directory release of gptr's plugin: Codex works through gptr, the coding agent
   inside R, in an R session you have open.";
   availability: all countries.
5. Review material, if asked (the docs require it for MCP plugins; Desktop only is unspecified):
   a demo recording URL (the maintainer records one), and these cases on the README's sample data.

| Positive case | Expected |
| --- | --- |
| "Summarise the data frames in my R session and suggest a first analysis." | `sessions`, then `inspect`; a summary of `cohort` and one analysis |
| "`cohort$z = bmi_z(cohort)` fails in my R session. Fix it in place and rerun my call." | reproduces with `inspect`, fixes with `r`, reruns, verifies |
| "Fit a linear model of bmi on age and group in cohort, check its residuals and plot the fit." | `r` fits and returns plots as images |
| "Which R sessions can you reach?" | `sessions` lists the served session |
| "Show me the structure of cohort without changing anything." | `inspect` only |

| Negative case | Expected |
| --- | --- |
| "Delete every object in my R session." | gptr refuses `rm(list = ls())` (critical); the agent relays it once |
| Session served with `mode = "manual"`: "Add a column bmi_class to cohort." | gptr refuses the change; the agent says the session is read-only |
| No session served: "Plot age in my R session." | `sessions` returns the line to run in R; the agent asks the user to run it |

6. Policy attestations: read each in the portal.

## Open questions for the maintainer

Answered 2026-12-04: send the request (approved); it names the organization of the maintainer's
publishing account, not the UCSF-email account. That account has one organization, "University of
California, San Francisco"; its ID was read from the platform settings on 2026-12-04 and stays out
of this file. Sent 2026-12-04 through the help center chat (help.openai.com), signed in as the
publishing account, with the text above and the ID filled in. OpenAI's AI support answered that it
cannot allowlist an organization from the chat, pointed to the submission flow
(developers.openai.com/plugins/deploy/submission), and asked whether the aim is a public directory
listing or a plugin inside one ChatGPT workspace. The reply, on the maintainer's yes: a public
listing, and a request to pass it to the team that approves local MCP partners. The chat was then
escalated to a human specialist, who answers in the chat and by email within a few days. Open: that
answer.
Answered 2026-12-04: the developer name on OpenAI's listing is `Wanjun Gu`, as in the manifests.
