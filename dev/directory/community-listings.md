# Community listings: awesome-codex-plugins and the MCP Registry

> **What this is.** Two more places where Codex and other MCP users find gptr, each prepared and
> waiting for the maintainer's yes: a one-line entry in awesome-codex-plugins and the official MCP
> Registry entry. Decision D-405 (proposed).
> **Status:** Prepared, 2026-12-04. Nothing posted or published.

## awesome-codex-plugins

[hashgraph-online/awesome-codex-plugins](https://github.com/hashgraph-online/awesome-codex-plugins)
(about 1,650 stars, active) is a curated list that is also a Codex marketplace: users add it with
`codex plugin marketplace add` or, in the desktop app and IDE extension, **Plugins > +Add More...**,
and install the listed plugins from there. A submission is one README line in a pull request. The
list's generator then mirrors the plugin bundle from our default branch.

| Requirement (their CONTRIBUTING.md) | gptr |
|---|---|
| Centralized scan, normalized score of at least 75 | plugin-scanner 3.61.0 (wheel SHA-256 matches the list's reviewed hash): 86/100 (B) on this branch and on `main`; no critical, high or medium findings |
| `plugin.json` | `mcp-bridge/.codex-plugin/plugin.json`, display name `gptr` |
| `SECURITY.md` | `.github/SECURITY.md`, on this branch |
| `LICENSE`, `README.md` | `mcp-bridge/LICENSE` (Apache-2.0), `mcp-bridge/README.md` |
| No secrets or dangerous MCP commands; SHA-pinned Actions; lockfiles | yes; yes; `uv.lock`, `server.py.lock` |

The scan's remaining notes are low or info: no Dependabot, no `.codexignore`, and the optional
`termsOfServiceURL` and `screenshots` interface fields are not declared.

**When:** after this branch reaches `main`, so that the mirrored bundle carries `SECURITY.md` and
the current descriptions.

**The pull request** (from the maintainer's GitHub account): add this line to `README.md` under
**Community Plugins > Tools & Integrations**, between "Global Database" and "Groundsocial":

```
- [gptr](https://github.com/team-peter/gptr) - Work through gptr, a coding agent that lives inside R, in an R session you already have open: inspect, analyse, plot and fix the objects in memory without reloading data, with gptr's permission checks on every call.
```

Title: `Add gptr`. Body:

```
Adds gptr, a Codex plugin for working in an R session you already have open through gptr, a coding agent that lives inside R (CRAN package gptr).

- Repository: https://github.com/team-peter/gptr (the plugin is in mcp-bridge/, Codex manifest mcp-bridge/.codex-plugin/plugin.json)
- Local scan: plugin-scanner 3.61.0, 86/100 (B), no critical, high or medium findings
- Needs R with the gptr package and uv. The MCP server is local (stdio) and reaches only an R session on the same computer.
```

After it merges, the list offers an optional, free claim of the listing on hol.org (owner badge and
a dashboard) and paid checkmarks. Both are the maintainer's choice; neither changes the listing.

## The MCP Registry

[registry.modelcontextprotocol.io](https://registry.modelcontextprotocol.io) is the official
registry of MCP servers. It holds metadata only, and several MCP directories copy from it. A server
is listed through a package on a public registry. The bridge is already a Python project with no
dependencies, so the route is PyPI. `gptr` is free there (checked 2026-12-05). Once
published, any MCP client starts the bridge with `uvx gptr`. The registry also takes `.mcpb`
bundles from GitHub releases, but the bridge ships `.brxt` (Biorouter's format), and the asset URL
must contain "mcp", so that route would need a second bundle format.

Prepared on this branch:

- `mcp-bridge/server.json`: name `io.github.team-peter/gptr`, package `pypi` `gptr`, stdio. It
  is valid against the 2025-12-11 schema. `scripts/version.py` moves its versions and
  `scripts/build_brxt.py` checks them.
- `mcp-bridge/README.md` (the PyPI description) carries the hidden ownership marker
  `<!-- mcp-name: io.github.team-peter/gptr -->`.
- The wheel includes `r/attach.R` (the helper for gptr 1.0 and 1.1), so a PyPI install equals the
  bundle. A built wheel installed in a clean venv answers `initialize` and lists `sessions`,
  `inspect` and `r`.

**The first publish** is the next one the maintainer approves; `main` has `server.json` and the marker.
The steps are in `dev/release/mcp-bridge.md`. Done once by the maintainer: create a PyPI account
(the account and email are the maintainer's choice), and sign in to the registry as an owner of
`team-peter`, with a token that can read the organization. After the first publish, apply the install lines in `install-drafts.md`.
