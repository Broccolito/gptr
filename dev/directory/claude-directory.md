# Claude's plugin directory: gptr submission packet

**Status (2026-12-04):** ready for the maintainer's review. Nothing is submitted and no portal
draft is saved. The maintainer submits from https://claude.ai/directory/manage on their Ultra
account, after approving the text below. Plan P37, decisions D-400 to D-404.

## What is submitted

| | |
| --- | --- |
| Kind | Plugin bundle (a local MCP server must ship as a plugin; MCP connectors need a remote server and desktop-extension listings are closed) |
| Repository | `Broccolito/gptr` (public) |
| Plugin path | `mcp-bridge` |
| Tracked branch | `plugin-release` (accepted, D-403; see "Tracked branch") |
| Listing name | `gptr` (`name` in `mcp-bridge/.claude-plugin/plugin.json`; no `displayName`) |
| Short description | the manifest's `description`, quoted below |
| Long description | `mcp-bridge/README.md`; the directory shows the README as the listing text |
| Icon | `mcp-bridge/assets/icon.png`, the gptr logo padded to a 1200 px transparent square |
| Category | none; the plugin form has no category field |
| Screenshots | none; plugin listings take none (screenshots exist only for MCP Apps on connector listings) |
| Privacy policy | https://github.com/Broccolito/gptr/blob/main/mcp-bridge/README.md#privacy (`privacyPolicyUrl`) |
| Support | https://github.com/Broccolito/gptr/issues (`supportUrl`) |
| Licence | Apache-2.0 (`license`, `mcp-bridge/LICENSE`, `mcp-bridge/NOTICE`) |

Short description, as the listing shows it:

> gptr is a coding agent that lives inside R, with the model you choose (hosted, private or
> local), the MCP servers you add and its own permission checks. This plugin lets you work
> through gptr in an R session you already have open: inspect, analyse, plot and fix the objects
> in memory without reloading data, with gptr's checks on every call. Needs R with the gptr
> package and uv.

Where it runs: Claude Code (terminal, IDE, the desktop app's Code tab). Claude's chat on the web,
desktop or mobile ignores local MCP servers, so a user who adds gptr on claude.ai gets the tools in
Claude Code, where it loads as `gptr@synced`. Cowork loads local servers only for sessions on the
user's computer; untested here.

## Validation

- `claude plugin validate mcp-bridge --profile directory --strict` (Claude Code 2.1.323):
  "These checks found nothing to report". This runs part of the portal's checks; the portal's
  **Validate** button runs the rest.
- Against the full pre-submission checklist (claude.com/docs/plugins/pre-submission-checklist),
  expected: **no Blocks**, and these reviewer holds, which every plugin of this kind gets:
  - **Runs a pinned npx or uvx package**: the server starts with `uv run --locked --script
    ${CLAUDE_PLUGIN_ROOT}/server.py`. The checklist holds every `uv run`, even with `--locked`.
    The lock (`server.py.lock`) pins Python 3.11 or later and no packages.
  - **Scripts the validator couldn't follow**: `server.py` is Python; the validator reads only
    shell scripts. The code is plain, readable, standard-library Python in `server.py` and `src/`.
  - Possibly a name hold: "gptr" contains "gpt". The reviewer note below explains the name.
- Before this work the launcher was `uv run --no-project ... python -m gptr_mcp_bridge`, which
  the checklist blocks ("Run `uv run` with `--locked` or `--frozen`") and holds (not started from
  a file). D-400 records the change.
- Repository limits: about 2,500 files, 47 MB uncompressed (`git archive`), no LFS, `export-ignore` or
  `filter` attributes, no OS metadata files; the plugin folder has 31 files, all text or PNG,
  each under 256 KiB.

## Before submitting (the maintainer)

1. Done 2026-12-04: the maintainer approved this packet's text and the README as of fc071e4f.
2. Release bridge 1.5.0 from a commit that contains P37 and P38. `bridge-v1.4.0` (693340f3,
   published 2026-12-03) predates the new launcher and listing fields, and installed copies use
   `version` to see an update. The version moves to 1.5.0 once, at integration.
3. Create the tracked branch at the 1.5.0 release commit, on the maintainer's word:
   `git push origin <bridge release commit>:refs/heads/plugin-release`. Protect it: no force
   push, maintainer only.
4. Done 2026-12-04: private vulnerability reporting is on for `Broccolito/gptr` (GitHub's API
   reports it enabled). The directory terms require a way to receive vulnerability reports, and
   the README sends reporters to the Security tab.
5. Sign in to claude.ai with the maintainer's publishing account (the personal Gmail one, which
   holds the Anthropic and OpenAI accounts), then connect the GitHub account that can push to `Broccolito/gptr`; allow the Claude
   GitHub App and source upload when the portal asks.
6. The icon is read only the first time the plugin is saved or submitted, so save nothing in the
   portal before the tracked branch has `mcp-bridge/assets/icon.png`.

## Tracked branch (accepted, D-403)

Every commit the directory picks up on the tracked branch is validated and scanned, and a passing
one can be published to every user. `main` carries unreleased bridge and R work between releases,
and the bridge keeps its version until a release, so new installs could get unreleased code under
a released version. The maintainer accepted on 2026-12-04:

- The directory tracks **`plugin-release`**, a branch that only fast-forwards to the commit of a
  published `bridge-vX.Y.Z` release. Nothing else is ever pushed to it; protect it (no force push,
  maintainer only).
- Updates: **GitHub push webhook**. **Auto-publish passing versions: off**, so the maintainer
  reads each scan result and selects **Publish**.
- Per bridge release: raise the version (`scripts/version.py`), release as now, then fast-forward
  `plugin-release` to the release commit. The bridge release steps (`dev/release/mcp-bridge.md`)
  carry this step.
- Optional, same branch for the self-hosted marketplaces: `claude plugin marketplace add
  Broccolito/gptr@plugin-release` and `codex plugin marketplace add Broccolito/gptr --ref
  plugin-release` would give marketplace users released bridges only. The README keeps `main` until
  the maintainer decides.

Alternatives: track the release tag itself (exact, but the portal's **Tracked branch or tag**
must be edited for every release, and not while a version is in review), or `main` (no extra
branch, but every merge is scanned and publishable).

## Form, field by field

**Start.** Developer portal https://claude.ai/directory/manage > **Submit new** > **What would you
like to submit?** > **Plugin bundle**.

**Step 1, Source**

| Field | Proposed value |
| --- | --- |
| Repository | `Broccolito/gptr` |
| Plugin path (optional) | `mcp-bridge` |
| Branch or tag (optional) | `plugin-release` |

Select **Validate**. Expect no Blocks and the holds listed under Validation.

**Step 2, Listing details** (read-only, from `plugin.json` and the README): check name `gptr`, the
short description above and the icon.

**Step 3, Data handling**

| Question | Proposed answer |
| --- | --- |
| Does the plugin read or store personal data? | Reads: yes, only what the user asks the agent to look at in their own R session (object summaries, printed output, plots), which can include personal data the user loaded. Stores: no. gptr, the R package the user runs, keeps the calls it ran in the user's session and, when the user binds one, in a local R script. |
| Does it send data to services other than its declared connectors? | No. It connects only to R sessions on 127.0.0.1 on the user's computer. On first run uv may download a Python 3.11 or later from uv's default Python source when the computer has none; no user data is sent. |
| How long does it keep data? | It keeps none. A served session's discovery record (port and token) exists while the session is served and is deleted when serving stops or R exits. |
| Is it intended for people under 18? | No. |

**Step 4, Compliance**

| Field | Proposed value |
| --- | --- |
| Contact email | `wanjun.gu@ucsf.edu` (confirmed by the maintainer 2026-12-04; already public in `mcp-bridge/pyproject.toml`) |
| Four acknowledgements | read each in the portal before ticking; the docs do not list their text. The notes below map gptr to the policy. |

**Step 5, Review and submit**

| Field | Proposed value |
| --- | --- |
| How new versions reach the directory | GitHub push webhook (set it up under **Settings > Updates**) |
| Auto-publish passing versions | Off |

Then **Submit for review**. Statuses: Scanning, In review (names the hold), Approved, Published.
Only Published is installable. Contact: **Get help** in the portal or directory@anthropic.com.

## How gptr meets the directory policy

| Policy | gptr |
| --- | --- |
| 1C No circumvention of safeguards | Every call passes gptr's permission gate in the mode the user served; `r` is annotated destructive, so Claude Code asks before it runs unless the user allowed it. The plugin changes no Claude permission setting. |
| 1E, 1G Data minimisation | Returns only what a call asks for; collects no conversation data; no telemetry. |
| 2A, 2B Accurate tool descriptions | Three tools (`sessions`, `inspect`, `r`); `r` says it runs any R code. |
| 2F, 2G No remote or hidden instructions | The one skill, `skills/gptr-live-r/SKILL.md`, is plain text in the plugin. |
| 3A Privacy policy | README "Privacy", linked as `privacyPolicyUrl`. |
| 3B Contact and support | Issues; private vulnerability reports (on since 2026-12-04). |
| 3C Documentation | README: what it does, setup, what it runs, reads and sends, troubleshooting, limits. |
| 3D Test account with sample data | No account exists (local only); the README's "Try it" creates the sample data. Reviewer note below. |
| 3E Three working prompts | README "Try it"; all three ran live in Codex (dev/progress/P37/). |
| 3F Endpoints it controls | Only R sessions on 127.0.0.1 that the user serves. |
| 5A, 5C, 5E MCP server | Errors return as text with the next step; tool names are 1 to 8 characters; each tool sets `title`, `readOnlyHint`, `destructiveHint`, `idempotentHint`, `openWorldHint`. |
| 5G Current dependencies | Python standard library only, Python 3.11 or later. |

High-risk areas (1A, 1B): gptr is a general R analysis tool and can be used on clinical data. The
human in the loop is the user's approval of each `r` call and gptr's mode; the README's Privacy
section tells users that tool results go to the model provider.

## Reviewer note

Send only if a reviewer asks how to test (through **Get help**), after the maintainer approves:

> gptr is a coding agent that lives inside R. Its plugin lets Claude Code work through gptr in an
> R session the user already has open on the same computer; it has no hosted service or account. To test: install R 4.2 or later, then
> `install.packages(c("gptr", "httpuv", "later", "openssl"))` in R, and uv 0.5.23 or later. In an
> interactive R (a terminal or RStudio), run the sample-data lines in the README's "Try it"
> section, then `gptr::gptr_mcp_serve(advertise = TRUE, mode = "auto")`. In Claude Code, ask the
> README's three prompts. `gptr::gptr_mcp_serve(stop = TRUE)` stops serving.
>
> The name: gptr is an R package on CRAN since 2024, by the same author. It reads as g + ptr, a
> grammar for Peter, after Peter Naur (Backus-Naur form) and Peter Wason (System 1 and System 2
> reasoning); its entry point is `peter()`. It is not affiliated with OpenAI's GPT models.

## After publication

- Users add gptr on claude.ai or in the Claude desktop app under **Customize > Plugins** (select
  gptr, then **Add**), or with `/plugin directory` in Claude Code 2.1.287 or later. Claude Code
  then loads it as `gptr@synced` in sessions signed in with a claude.ai account.
- Updates reach users automatically once published. The docs ask to raise `version` with every
  release; one page says claude.ai records its own version for synced plugins, so keep raising it.
- The README and site install text in `dev/directory/install-drafts.md` go live once the listing
  is Published.

## Open questions for the maintainer

Answered 2026-12-04: track `plugin-release`; bridge 1.5.0 carries P37 and P38; private
vulnerability reporting is on; the contact email is `wanjun.gu@ucsf.edu`; the packet and README
text are approved; submit, and answer a reviewer when asked. The email below is drafted and held.
Nothing is open here.

## Email to directory@anthropic.com (drafted, held)

From the maintainer's publishing account (personal Gmail), only on the maintainer's word. The
listing's contact email stays `wanjun.gu@ucsf.edu`.

> Subject: Reviewing a plugin that needs a local R session: gptr
>
> Dear Claude Directory Team,
>
> I hope you are doing well!
>
> My name is Wanjun Gu - I am at the Baranzini Lab at UCSF, and I maintain gptr, an open-source
> coding agent that lives inside R (an R package on CRAN, Apache-2.0). I am preparing to submit
> its plugin to Claude's plugin directory from https://github.com/Broccolito/gptr (folder
> mcp-bridge).
>
> The plugin lets Claude Code work through gptr in an R session the user already has open. Its
> MCP server runs locally and reaches that session on 127.0.0.1, so there is no hosted service or
> account to test with. A reviewer would need R with gptr and uv - the README's "Try it" section
> creates sample data, and three example prompts exercise all three tools.
>
> Would this setup work for your review, or would you like something else with the submission,
> such as a recorded demo? Please let me know!
>
> Thank you very much for your time!
>
> Best,
> Wanjun
