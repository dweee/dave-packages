# Maintained package updates

`package-updates.yml` runs every six hours and can be dispatched on `main`.
The read-only preparation job resolves each handler's upstream once, then
regenerates its exact pins from that frozen snapshot. It exports only a JSON
proposal containing the base commit, pin bytes, SHA256 hashes and results.

The separate publisher executes canonical automation code, checks the proposal
against its fresh base and declared generated-file scope, and maintains one
`automation/package-updates` PR. It preserves previous branch ancestry and the
current canonical base through ordinary forward-only pushes. Manual source or
pin commits, changed PR heads, active checks and ambiguous routine PRs stop an
update. It never force-pushes, closes another PR, enables auto-merge or changes
repository protections. Native build/check/cache/channel gates remain required.

Current package handlers:

- `geoip`: the newest stable dated releases for Byparr's exact ZIP asset and
  Trawl's exact City database asset. Both selections are frozen before either
  pin changes; canonical asset URLs and official SHA256 digests are required.
  Public recursive graphs and actual Nix fixed-output fetches gate publication.
  The daily GeoIP caller uses this publisher; `cache_only` still caches the
  current pins separately. An unincorporated legacy GeoIP PR blocks a replacement,
  while its ancestry already on the canonical base permits the next update.
  Upstream can still delete older releases: this is regular refresh, not a
  permanent-retention guarantee.
- `horizon`: the newest Nightly and launcher semver from the signed releases list
  at `dl.playhorizon.dev`, and main's source from GitHub; one frozen list/API/raw
  snapshot, Nix-generated source/vendor hashes, the list's SHA-256 pins for the
  Nightly source archive and the prebuilt archives, and the mixins revision from the
  selected new launcher. Unsupported binary platform pairs remain absent. Nightly
  expiry still requires regular updates.

- `lightning`: the newest stable `Mizerd/lightning` release, its exact peeled
  tag commit and Nix-generated source NAR hash. Release/source versions must
  agree; downgrades and moved release tags require review. The small Qt 6
  wrapper retains upstream Rust, Cargo, LTO and test policy while providing
  system AWS-LC. Native callers check version/help, image decoders, call-media,
  spelling, dynamic linkage and upstream Python contracts. Declared platforms
  are x86_64-linux, aarch64-linux and aarch64-darwin; registration does not
  establish native success or promote a channel.
- `codexbar-cli`: stable upstream release, its exact peeled tag commit, the
  Nix source NAR hash and the SwiftPM dependency hash, all computed with Nix
  before the pin changes. The CLI is built from that source with the patches in
  `pkgs/codexbar/patches`; a patch that stops applying fails the update PR. The
  KDE plasmoid and nixpkgs Darwin application are separate owners.
- `retro-rewind-pack`: the official full-install pointer, an exact ZIP version
  and its Nix hash. This unfree payload uses `cacheOnlyPackages` and is excluded
  from the public artifact inventory.
- `yaas`: upstream `master`, exact source and nested Cargo hashes through
  `nix-update`, plus Flutter lock JSON generated from that same source with
  pinned `yq`. The mutable nightly release is not selected.
- `blackglass`: upstream `master` and a Git-verified source NAR hash. The
  package installs optional Plasma 6, Aurorae, Kvantum, SDDM and wallpaper
  assets into their proper data directories; it does not select a theme.

For a reproducible local preparation on a clean owning-repository checkout:

```sh
nix develop .#package-updates --command python3 ci/package-updates.py prepare \
  --proposal /tmp/package-update-proposal.json
```

Each handler supports `--write-snapshot FILE`, `--snapshot FILE` and `--apply`.
Reuse a directory of `<handler-name>.json` snapshots with `prepare --snapshots`
to validate or resume a frozen target set. Add `--handler geoip` to prepare only
that handler without querying other package owners. Discovery does not require a write
token. Publication uses the existing repository-scoped automation identity,
with credentials confined to temporary Git configuration. Preparation never
receives that write identity, and the publisher never evaluates candidate Nix
or executes candidate package code.

The existing `UPDATE_TOKEN` fallback must have repository contents, pull-request
and Actions permissions for publication and explicit native-check dispatch.
Without it, the repository's workflow token needs the corresponding permitted
operations. No caller extracts credentials or bypasses repository protections.

Source changes and handler implementations belong in ordinary reviewed source
PRs. The routine branch accepts only the explicitly classified generated pin
files, not helper edits, workflows or application patches.
