# Releasing the MCP bridge

The bridge (`mcp-bridge/`) has its own GitHub releases, apart from the R package's. At a joint
release both get the same version number, which `DESCRIPTION` holds for R; a fix to only the
bridge moves just its patch number, and a published version is never reused. Move its version
with `uv run python scripts/version.py X.Y.Z` from `mcp-bridge/`, then:

With `GPTR_NAMED_BUNDLE` enabled, dispatch `mcp-bridge` on `main` with the approved full commit
SHA. The workflow reruns the bridge test matrix and stages `gptr-bridge-release-<sha>` after
checking the pinned legacy archive and any preceding named archive. Use the candidate from that
successful run at the reviewed SHA.

With the maintainer's release approval, create a draft prerelease for `bridge-vX.Y.Z` targeting
that SHA. Include the source SHA in the release notes and attach `gptr.brxt`, `gptr-X.Y.Z.brxt`
and `SHA256SUMS`. Check that the draft targets the reviewed commit, that it contains exactly
those assets, and that the downloaded draft bytes match the staged artifact before publishing
with Latest disabled. Then verify the tag resolves to that commit, verify the public bytes and
record the tag and digest before any Biorouter catalog change. The catalog switch also requires a
compatible Biorouter release and the maintainer's approval.

After verifying the public bytes, fast-forward `plugin-release`, the branch Claude's plugin
directory tracks (D-403), to the release commit: `git push origin <release commit>:refs/heads/plugin-release`,
never a force push. The branch is protected (no force push, maintainer only). The directory
validates and scans the new commit; with auto-publish off, select **Publish** at
https://claude.ai/directory/manage after reading the result.

Once D-405 is accepted, publish the same commit to PyPI and the MCP Registry. From `mcp-bridge/`:
`uv build`, then `uv publish` to PyPI as `gptragent`; then `mcp-publisher login github` and
`mcp-publisher publish`, which reads `server.json`. Check the entry at
`https://registry.modelcontextprotocol.io/v0.1/servers?search=io.github.Broccolito/gptr`.

Keep `v1.3.1` as the GitHub Latest release while older Biorouter clients use `/releases/latest`
and install its first `.brxt`. The R package has its own full `vX.Y.Z` releases with Latest
disabled and no bridge assets. Verify `/releases/latest` still resolves to `v1.3.1` after either
release.
