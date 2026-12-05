# Install-from-directory text: drafts

**PENDING.** Apply none of this until gptr's listing in Claude's directory shows **Published**
in https://claude.ai/directory/manage. OpenAI has no listing to point to (see `openai.md`), so the
Codex text stays as it is. Each draft replaces the text named above it. The last section is
separate from the listing.

## README.Rmd, section "Work from Claude Code, Codex or Biorouter"

Replaces the sentence "Then install gptr's plugin in Claude Code or Codex, or gptr Agent from
Biorouter's marketplace:" and the code block after it (then knit README.md):

````markdown
Then add gptr's plugin from Claude's plugin directory (on claude.ai or in the Claude desktop app,
**Customize > Plugins**; in Claude Code, `/plugin directory`), install it in Codex, or install
gptr Agent from Biorouter's marketplace:

``` bash
codex plugin marketplace add Broccolito/gptr && codex plugin add gptr@gptr
```

Claude Code can also install it from this repository:
`claude plugin marketplace add Broccolito/gptr && claude plugin install gptr@gptr`.
````

## vignettes/mcp.Rmd, section "Work from Claude Code, Codex or Biorouter"

Replaces "Install it once in the agent you use:" and the code block after it:

````markdown
Install it once in the agent you use. For Claude Code, add **gptr** from Claude's plugin
directory: on claude.ai or in the Claude desktop app under **Customize > Plugins**, or with
`/plugin directory` in Claude Code. Claude Code then loads it as `gptr@synced` when you sign in
with your claude.ai account. Or install it from gptr's repository:

```bash
# Claude Code
claude plugin marketplace add Broccolito/gptr
claude plugin install gptr@gptr
# Codex (start a new thread afterwards)
codex plugin marketplace add Broccolito/gptr
codex plugin add gptr@gptr
```
````

Separately, and not a directory change: the same section says the bridge "ships with each gptr
release" and that Biorouter "updates it with each gptr release". Since the bridge is versioned and
released apart from the R package, the owner of the vignette may want "ships with each bridge
release".

## mcp-bridge/README.md, "Install > Claude Code"

Replaces the section's first paragraph and code block:

````markdown
Add **gptr** from Claude's plugin directory: on claude.ai or in the Claude desktop app under
**Customize > Plugins**, or with `/plugin directory` in Claude Code. In Claude Code it loads as
`gptr@synced` when you sign in with your claude.ai account. Or install it from this repository:

```bash
claude plugin marketplace add Broccolito/gptr
claude plugin install gptr@gptr
```
````

The rest of the section stays. Its tool names (`mcp__plugin_gptr_gptr__...`) are those of the
repository install; check the names a synced install shows (`claude mcp list`) before publishing
this text.

## mcp-bridge/README.md, "Install > Other MCP clients"

After the first PyPI and MCP Registry publish (D-405, `community-listings.md`), add after
"Install > Codex":

````markdown
### Other MCP clients

Any client that starts local (stdio) MCP servers runs the bridge from PyPI with `uvx gptragent`,
for example:

```json
{"mcpServers": {"gptr": {"command": "uvx", "args": ["gptragent"]}}}
```

Allow long tool calls if the client has a limit; the plugins use 300 seconds.
````

## pkgdown site

The site renders README.md and the vignette, so the two drafts above cover it. No `_pkgdown.yml`
change is needed.

## Other descriptions of gptr, outside the repository

Independent of the listing. They follow the maintainer's
direction of 2026-12-04: gptr is a coding agent of its own that lives inside R.

- Applied 2026-12-04 on the maintainer's yes: GitHub's About box (a repository setting, 283 of
  350 characters), replacing "R-native AI
  agent harness for scientific computing: LLM agents in your live R session with Claude, OpenAI,
  Gemini, Ollama, Claude Code or Codex; typed decisions, runnable records and MCP.":

  > A coding agent that lives inside your R session, for scientific computing. Works on objects in memory with Claude, OpenAI, Gemini, private or local models and MCP servers, under its own permission checks; typed decisions and runnable records. Also a plugin for Claude Code and Codex.

- Biorouter's BAAM listing of gptr Agent: if its text is entered by hand rather than read from the
  bundle, use the `description` of `mcp-bridge/manifest.json`.
