# Redlib

`default.nix` builds the maintained fork <https://github.com/Nachtalb/redlib>,
pinned by commit and hash, with one local patch. The fork replaces the vendored
copy of `redlib-org/redlib` that used to live in `vendor/redlib`; the local geo
filter, Giphy, RSS and video changes carried there are already in the fork.

## named-feeds.patch

The fork has no named multireddits. The patch adds `REDLIB_DEFAULT_FEEDS`
(`name:sub+sub;name2:sub+sub`), the cookie-backed MAIN FEEDS list, the settings
form and "Save as feed". It puts `feeds` in `Preferences` at revision 6. If the
fork takes revision 6 itself, move `feeds` to the next one; settings codes
exported before that move will then not decode correctly.

Settings codes exported by the old vendored build (0.36.0-unstable-2026-04-24-feeds)
do not restore correctly either: its feeds land in the region filter. Export a new
code after upgrading. Browser cookies carry over.

## Moving the pin

1. Read the fork's changes since the pinned commit. Check new outbound hosts, the
   session cookie code (`src/client.rs`, `src/backends/cookied_json.rs`) and what
   it changes on the Reddit account.
2. Set `rev`, `version`, `hash` and `cargoHash` in `default.nix`.
3. Re-apply `named-feeds.patch` and regenerate it if it no longer applies.
4. `nix build .#redlib`. `checkFlags` lists the tests that need Reddit.
