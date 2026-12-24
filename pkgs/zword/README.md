# zword

This package installs the qualified upstream release binaries and agent skill for
[zword](https://github.com/sai2fast/zword) 0.2.4, the agent-first reverse
engineering engine and MCP server. The release archive is pinned per platform
with the SHA-256 from the release's external `SHA256SUMS`; the same archive
contains `zword`, `zword-mcp`, and `skills/zword`.

Use it alongside Kuna rather than as a drop-in replacement. zword is faster on
whole-image sweeps and handles headerless Qualcomm firmware images that Kuna's
discovery currently reduces to one function, while Kuna remains stronger on
switch-heavy command tables and resolved PLT/import names. zword's own skill
documents tool choice, status handling, and byte evidence.

```sh
nix shell .#zword
zword --version
zword-mcp --version
```

The skill is installed at `share/zword/skills/zword`. To wire the MCP server,
prefer `--tools compact` (22 tools instead of the full 171) with a dedicated
`--store` and `--import-root`; the package does not edit client configuration.
The release binaries are Linux glibc 2.34+ or macOS builds; on Linux the package
patches the interpreter and library paths with `autoPatchelfHook`.

The package install check verifies both CLI aliases and the bundled skill. The
upstream engine and its source are Apache-2.0; retained third-party notices are
installed under `share/doc/zword`.
