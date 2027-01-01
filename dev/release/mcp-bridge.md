# Releasing gptr

Each release is one GitHub release, `vX.Y.Z`, marked Latest, with three assets: the R source
archive `gptr_X.Y.Z.tar.gz`, the bridge bundle `gptr.brxt` (Biorouter's extension `gptr`) and
`SHA256SUMS`. The R package and the bridge (`mcp-bridge/`) share the version number, which
`DESCRIPTION` holds for R and which moves only when the maintainer names a new one (D-430). For a
new version, move the bridge's with `uv run python scripts/version.py X.Y.Z` from `mcp-bridge/`.
Move the rest by hand: `DESCRIPTION`, a new `NEWS.md` section, `cran-comments.md`, the footers of
`pkgdown/assets/cheatsheet.html` (then `dev/release/cheatsheet-pdf.R`), the guide that prints the
version (`dev/release/precompute.R tailor-and-coach`), and the version before it in the
`live-versions` job of `mcp-bridge.yaml`, installed from its tag if CRAN never had it. Then:

Dispatch `Exact source tarball` and `mcp-bridge` on `main` with the approved full commit SHA. The
first builds and checks the R source archive (artifact `exact-source-tarball`). The second reruns
the bridge test matrix and stages `gptr-release-<sha>` (`gptr.brxt`, `SHA256SUMS` and
`provenance.txt`), checked against the `gptr.brxt` of the newest earlier `vX.Y.Z` release that
has one. Use the candidates from those successful runs at the reviewed SHA.

With the maintainer's release approval, create a draft release `vX.Y.Z` targeting that SHA.
Include the source SHA in the release notes and attach `gptr_X.Y.Z.tar.gz`, `gptr.brxt` and
`SHA256SUMS`, the staged file with the archive's line added (`sha256sum gptr_X.Y.Z.tar.gz >>
SHA256SUMS`). Check that the draft targets the reviewed commit, that it contains exactly those
assets, and that the downloaded draft bytes match the staged artifacts before publishing it as
Latest. Then verify the tag resolves to that commit and that
`https://github.com/team-peter/gptr/releases/latest/download/gptr.brxt` serves the staged bytes.

A fix without a new version updates the current release (D-430). Merge it to `main` and dispatch
both workflows on the new commit as above. Biorouter pins the digest of `gptr.brxt`, which also
packs the bridge's README: when the staged bundle's bytes differ from the published one, tell
Biorouter's maintainers before replacing it; otherwise keep the published bundle and its line in
`SHA256SUMS`. Move the tag to the new commit (`git push --force origin <commit>:refs/tags/vX.Y.Z`),
replace the changed assets and `SHA256SUMS` on the same release (`gh release upload --clobber`),
update the source SHA in the notes, and verify the public bytes as above. A number CRAN already
has takes no fix: CRAN needs a new version, which the maintainer names.

After verifying the public bytes, fast-forward `plugin-release`, the branch Claude's plugin
directory tracks (D-403), to the release commit: `git push origin <release commit>:refs/heads/plugin-release`,
never a force push. The branch is protected (no force push, maintainer only). The directory
validates and scans the new commit; with auto-publish off, select **Publish** at
https://claude.ai/directory/manage after reading the result.

Once D-405 is accepted, publish the same commit to PyPI and the MCP Registry. From `mcp-bridge/`:
`uv build`, then `uv publish` to PyPI as `gptr`; then `mcp-publisher login github --token <token>` and
`mcp-publisher publish`, which reads `server.json`. The name belongs to the organization, so the token
must be an owner's and able to read the organization (classic token: `read:org`); without a token the
registry only gives the personal name. Check the entry at
`https://registry.modelcontextprotocol.io/v0.1/servers?search=io.github.team-peter/gptr`.
