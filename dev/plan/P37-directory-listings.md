# P37 Directory listings: gptr's plugin in Claude's directory and OpenAI's (2026-12-04)

**Goal:** gptr's plugin is ready for Claude's plugin directory, and the Codex/OpenAI equivalent is
found and prepared. The maintainer (2026-12-04): skip 1.3.x; 1.4.0 carries "a gptr plugin listed
in Claude's official directory plus the Codex equivalent". Agents never submit, save a portal
draft or post; the maintainer submits from https://claude.ai/directory/manage on their Ultra
account after a yes on the exact text.

What the survey of 2026-12-04 found (claude.com/docs/directory/publish and the pages it links,
the Software Directory Terms and Policy, developers.openai.com/plugins):

- A local MCP server reaches Claude's directory only inside a plugin bundle; the directory tracks
  one branch or tag of a public repository, and scans and can publish every commit it picks up.
- The pre-submission checklist blocks `uv run` without `--locked` or `--frozen` and holds a
  local server not started from a file. gptr's launcher, `uv run --no-project --python >=3.11
  --directory ${CLAUDE_PLUGIN_ROOT}/src python -m gptr_mcp_bridge`, failed both; `--frozen` with
  `--no-project` is a no-op in uv.
- `claude plugin validate --profile directory` reported only a missing icon (512 to 2048 px
  square PNG or JPEG, read once, at the first portal save).
- Policy 3B to 3E ask for support and security contacts, documentation with troubleshooting, test
  data and three working prompts; the bridge README mixed user and release text and had no example
  prompts. GitHub private vulnerability reporting is off.
- OpenAI runs one plugin directory for ChatGPT and Codex. It takes remote MCP servers, and local
  (stdio) ones only from allowlisted partners; Codex has no `plugin validate` command.

**Authority:** this plan adds:

| D | Rule | Amends |
|---|---|---|
| D-400 | the plugins start the bridge with `uv run --locked --script server.py` (a PEP 723 script and its uv lock); uv 0.5.23 or later | P34 plugin launch (D-374) |
| D-401 | listing metadata: icon `assets/icon.png`, privacy and support URLs; Codex `interface` and `skills`; Codex marketplace category "Data & Analytics" | P34 manifests |
| D-402 | `mcp-bridge/README.md` is the listing text, for users only; the release steps move to `dev/release/mcp-bridge.md` | - |
| D-403 | accepted 2026-12-04: the directory tracks `plugin-release`, which only fast-forwards to published bridge releases; auto-publish off | - |
| D-404 | OpenAI: no public listing while local MCP is limited to allowlisted partners; Codex users keep the repository's marketplace | - |
| D-405 | proposed: awesome-codex-plugins entry; the bridge on PyPI as `gptragent` and in the MCP Registry as `io.github.Broccolito/gptr` | - |

Next free decision: D-406 (range D-400 to D-409).

**Depends on:** P34 (the plugins), P38 (version-agnostic bridge, same 1.4.0 branch). **Milestone:**
1.4.0. **Owner split:** this plan owns the plugin manifests, the marketplace files,
`mcp-bridge/README.md`, `NOTICE`, `mcp-bridge/skills/` and, for D-405, `mcp-bridge/server.json`,
the wheel's `force-include` and the server.json lines of `mcp-bridge/scripts/`; P38 (gptr-compat) agreed to this plan's
`server.py`, `server.py.lock` and the launcher lines of `mcp-bridge/tests/test_plugins.py`.

## Task 1 - Provenance credits
Cherry-pick 19ef0be6 (`codex/gptr-bridge-provenance`, reviewed): README and NOTICE credit the
gptr dependency. Commit: `docs(bridge): record gptr dependency provenance`.

## Task 2 - Pass the directory's checks
Test first: `test_plugins` asserts the new launch lines and starts the server as each host does
(with `--locked`, a stale lock fails the test). Then `server.py` (PEP 723 header: Python 3.11 or
later, no dependencies) and `server.py.lock` (`uv lock --script server.py`); Claude args
`run --locked --script ${CLAUDE_PLUGIN_ROOT}/server.py`, Codex args `run --locked --script
server.py` with cwd `.`; the icon; `privacyPolicyUrl`, `supportUrl`; Codex `interface` and
`skills`. Acceptance: `claude plugin validate mcp-bridge --profile directory --strict` reports
nothing; the bridge suite passes. Commit: `feat(plugin): pass Claude's plugin directory checks`.

## Task 3 - The README as listing text
Uv floor, where local servers run, sample data and three prompts, what the bridge runs, reads and
sends, privacy, troubleshooting, support and security; release steps to `dev/release/mcp-bridge.md`.
Acceptance: the floors `test_bundle` checks are unchanged; each prompt runs live. Commits:
`docs(bridge): write the README for the plugin directories`, `docs(plugin): sample data for the
README's prompts; Codex marketplace display name`.

## Task 4 - Validate and live-test
Claude Code: install from a local marketplace into an isolated `CLAUDE_CONFIG_DIR`, `claude mcp
list`, and a scripted MCP session through the installed copy against a served R session (the
model-driven run waits for the CLI's weekly limit). Codex: install from the local marketplace,
`codex exec` with the README's prompts, then remove the test install. Evidence in
`dev/progress/P37/`.

## Task 5 - Submission packets
`dev/directory/claude-directory.md` (fields, answers, policy map, reviewer note, tracked branch
proposal, maintainer steps), `dev/directory/openai.md` (what OpenAI offers, the allowlisting
request, the submission if allowed), `dev/directory/install-drafts.md` (pending README and site
text). Commit: `docs(dev): P37 directory submission packets`.

## Task 7 - gptr as an agent of its own
The maintainer (2026-12-04): every description of gptr says that it is a coding agent of its own,
like Claude Code or Codex but inside R, with the model the user chooses (hosted, private or local),
MCP servers and its own permission and privacy settings; short and concise. Rewrite the plugin and
marketplace descriptions, the Codex `interface`, the Biorouter manifest, both READMEs, the Getting
started intro, the site description and DESCRIPTION; draft the GitHub About text. Acceptance: the
validator, the bridge suite and the release checks pass. Commit: `docs: describe gptr as a coding
agent of its own`.

## Task 8 - Community listings
The maintainer (2026-12-04): make gptr as available to Codex users as policy allows. Prepare an
awesome-codex-plugins entry and the MCP Registry entry (D-405): `.github/SECURITY.md`,
`mcp-bridge/server.json`, the README's registry marker, `r/attach.R` in the wheel, server.json in
`version.py` and `build_brxt.py`, the packet `dev/directory/community-listings.md`, the release
step and the install draft. Acceptance: the scanner scores at least 75, server.json validates, a
built wheel serves the three tools, the bridge suite and release checks pass. Commit:
`feat(bridge): P37 prepare the awesome-codex-plugins and MCP Registry listings`.

## Task 6 - The maintainer's decisions (open)
Answered 2026-12-04: the tracked branch `plugin-release` (D-403), bridge 1.5.0, private
vulnerability reporting (on), the contact email, the packet and README text. Open:
OpenAI's answer to the allowlisting request (sent 2026-12-04; developer name Wanjun Gu). Submit to Claude's directory and answer a reviewer when asked; the email to
directory@anthropic.com is drafted and held.
After the listing is Published: apply `install-drafts.md`. D-405: the awesome-codex-plugins pull
request (after this branch reaches `main`), a PyPI account, and the first PyPI and registry publish
at bridge 1.5.0.
