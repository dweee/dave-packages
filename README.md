# dave-packages

Portable Nix packages and patches for Apple Silicon macOS, x86 Linux and ARM Linux.

## Use

```sh
nix build .#spank
nix build .#packages.aarch64-darwin.paneru
nix build .#packages.x86_64-linux.infrared
nix eval --json .#packages.aarch64-linux --apply builtins.attrNames
```

Use `overlays.default` with the pinned nixpkgs to consume the packages from
NixOS, nix-darwin or Home Manager. The current pin supports Apple Silicon Darwin
and both Linux architectures; Intel Darwin is not exposed.

## OpenLogi

The catalog builds the OpenLogi fork on all three platforms. Its input
tracker follows `dweee/OpenLogi` on `flakey` and records an exact revision
in the flake. The native jobs build the CLI, desktop app, agent and overlay.

Import `nixosModules.openlogi` on NixOS or `darwinModules.openlogi` on
nix-darwin, then set `programs.openlogi.enable = true;`. Both modules start
the user agent at graphical login by default. Set
`programs.openlogi.launchAtLogin = false;` for manual startup. On Linux
enable `hardware.uinput` for remapping and avoid running another device
manager on the same receiver. On macOS grant the app and agent their
requested input permissions.

## Reverse engineering

`kuna` supplies the standalone source-built CLI and agent skill. `zword` supplies
the upstream agent-first engine, MCP server and skill for fast whole-image triage.
`rea` supplies plain REA 7.2.0 and its generated skill; `ghidra-kuna` supplies a
separate Ghidra 12.2 installation with Kuna's native core. `rea-kuna` combines
these for stdio MCP use and supports both headless Ghidra and the direct Kuna
provider.

```sh
nix shell .#kuna .#zword .#rea-kuna
nix build .#checks.x86_64-linux.kuna-ghidra-headless .#checks.x86_64-linux.rea-ghidra-headless
```

Install `kuna`, `zword` and `rea-kuna` for agent use; the wrapper retains Ghidra
without changing an ordinary GUI command. zword MCP should use `--tools compact`
with a dedicated store and import root. See [the zword notes](pkgs/zword/README.md)
and [the launcher notes](pkgs/rea-kuna/README.md)
for client registration, complete skill directories, environment overrides and
backend limitations. Package installation does not edit client configuration.
Raw REA's install check covers MCP initialization, tool discovery and native PTY
creation. The composed headless check also compiles and executes recovered C.

On Darwin the overlay's `spotify` excludes `favicon.ico` from LLVM stripping:
the strip tool mistakes its ICO header for COFF and corrupts/expands the icon.
Spicetify inherits the exclusion. This unfree package is exposed through
`cacheOnlyPackages.aarch64-darwin.spotify`, outside public runtime exports.

## Horizon

`horizon` (the game), `horizon-server` (its dedicated server, aarch64 Linux
included) and `horizon-launcher` build from source in three channels: no suffix
and `-unstable` for the newest Nightly in Horizon's signed releases list
(`dl.playhorizon.dev`), and `-git` for upstream main. `-bin` packages wrap the
prebuilt x86 Linux and macOS archives that list pins. `nixosModules.horizon`, `darwinModules.horizon` and
`homeManagerModules.horizon` configure the launcher, the game and a declarative
server, with content mods, datapacks and native mods. See
[the package notes](pkgs/horizon/README.md).

## Hookshot and mkw-recomp

`nix build .#hookshot` builds the x86-64 Linux Hookshot builder and Vulkan
renderer. `nix build .#mkw-recomp` builds the Linux start screen and setup tools
on x86-64 and AArch64. Both use a player-supplied copy of the game at runtime and
write the compiled game to a writable directory outside the Nix store.

On x86-64 Linux, `nix build .#hookshot-windows` cross-compiles the Vulkan DLL,
static dav1d and bootstrap installer. The installer downloads the managed
builder at runtime. `nix build .#mkw-recomp-windows` cross-compiles `mkw.exe`
and assembles its setup folder. Copy that output to a writable directory on
Windows before running it. CI builds the Windows mkw-recomp package without
exporting its closure, which includes Microsoft Visual C++ redistributables.

The flake exports NixOS and Home Manager modules under `hookshot` and
`mkw-recomp`. The corresponding nix-darwin modules provide options for shared
configurations. Both projects currently build for Linux and Windows.

mkw-recomp obtains NVIDIA's unfree `nvdisasm` and `ptxas` during local setup.
On NixOS, enable `programs.nix-ld` to use the upstream binaries. For an opt-in
Nix build, apply the catalog overlay, allow the unfree package
`mkw-recomp-nvidia-tools` with `nixpkgs.config.allowUnfreePredicate`, and use
`pkgs.mkw-recomp.override { withNvidiaTools = true; }`. Public builds use the
default package without those tools in its closure.

## Omamobile

`nixosModules.omarchy-mobile` adds Omamobile's phone shell as a NixOS session:
Omarchy 4.5 from nixarchy's recipe with Omamobile's Omarchy patches, Hyprland
with its patches, the omamobile-shell plugins and squeekboard layouts. See
[the package notes](pkgs/omamobile/README.md).

## FreeBSD overlays

`overlays.freebsd-desktop` and `overlays.freebsd-server` apply only to FreeBSD
targets and are kept separate from the default overlay and native package
matrix. Consumers can import `nix/freebsd-desktop.nix` and
`nix/freebsd-server.nix` directly against their pinned nixpkgs.

The [desktop overlay](pkgs/mesa-freebsd/README.md) supports software-rendered
Sway sessions. The server overlay adjusts restic and libfuse platform support,
supplies the FreeBSD libraries for node exporter's devstat collector, links
mkpasswd against gettext, enables CGO in Tailscale, and removes Caddy's systemd
units.

Run `nix build .#checks.x86_64-linux.freebsd-overlays` to check that both
overlays are inert on Linux and evaluate the x86_64 FreeBSD cross derivations.
The check uses NixBSD's nixpkgs revision from `nix/freebsd-overlays-check.nix`.
Update that compatibility pin with its NixBSD counterpart. Native FreeBSD
runtime checks are maintained separately.

## Package ownership

The catalog owns portable recipes and small patches. Application source and
larger changes live in the Kopuz, Paneru, Sonora, Tabrix and Rekordbox MCP
forks. `nix/forks.json` and `flake.lock` record their exact source revisions.
Each application fork owns its build workflows; the catalog excludes those
packages from its CI matrix. Fork inputs use public GitHub sources.

SchildiChat Revenge is parked: it is neither built nor exported here, and it has no
flake input or `nix/forks.json` entry. The code stays in the
`git+https://github.com/dweee/schildi-revenge.git` fork (last pinned revision
`0633d5e8c0149f28a333fd7d8a5c2da8e1f6c8ba`). To re-enable, restore the flake input
(`ref=tested&submodules=1`, `nixpkgs.follows`), the `package-set.nix` export, the
`forks.json` entry, the `platforms.json`/`channels.json` targets and the
`tracking-inputs.json` entry.

HA-MCP uses the upstream release from nixpkgs, with local compatibility patches
and bundled skills in `pkgs/ha-mcp`. The listener-order patch includes the
regression test for stable IPv4-first wildcard binding.

## CI and binary cache

`.github/workflows/darwin-actions.yml` builds native Apple Silicon packages;
`.github/workflows/others-actions.yml` builds native x86 and ARM Linux packages.
Pushes, pull requests and manual dispatch build the selected native packages.
The repository gate is `DAVE_PACKAGES_CI_ENABLED=true`.

Select one package or `all`. `ci/matrix.py` reads `nix/platforms.json` and excludes
fork-owned outputs. Builders use the pinned Nix Quick Install action. Trusted
pushes publish to the private Niks3 cache from a separate Linux publisher through
GitHub OIDC; no cache credential is stored in the repository.

## Platform inventory

| Package | Apple Silicon macOS | x86 Linux | ARM Linux |
| --- | --- | --- | --- |
| apfs-dedupe | yes | - | - |
| applesauce | yes | - | - |
| baken | yes | yes | yes |
| bitwig-theme-editor | yes | yes | yes |
| byparr | - | yes | yes |
| cartographer | - | yes | - |
| codexbar-cli | - | yes | yes |
| codexbar-plasmoid | - | yes | yes |
| cursaves | yes | yes | yes |
| eel-extension | yes | yes | yes |
| gdb-mcp | yes | yes | yes |
| ghidra-mcp | yes | yes | yes |
| ghidra-kuna | yes | yes | yes |
| gpu-screen-recorder-ui | - | yes | yes |
| horizon | yes | yes | yes |
| horizon-bin | yes | yes | - |
| horizon-git | yes | yes | yes |
| horizon-launcher | yes | yes | yes |
| horizon-launcher-bin | yes | yes | - |
| horizon-launcher-git | yes | yes | yes |
| horizon-mixins | yes | yes | yes |
| horizon-server | yes | yes | yes |
| horizon-server-bin | yes | yes | - |
| horizon-server-git | yes | yes | yes |
| horizon-server-unstable | yes | yes | yes |
| horizon-unstable | yes | yes | yes |
| hyprland-omamobile | - | yes | yes |
| infrared | yes | yes | yes |
| jellarr | - | yes | yes |
| kuna | yes | yes | yes |
| kopuz | yes | yes | yes |
| lg-webos-dashboard | yes | yes | yes |
| mermaid-filter | yes | yes | yes |
| mixxx | yes | yes | yes |
| modcheck | - | yes | yes |
| omamobile-owl-widgets | - | yes | yes |
| omamobile-shell | - | yes | yes |
| omarchy-omamobile | - | yes | yes |
| opendj | yes | yes | - |
| openghub | - | yes | yes |
| openlogi | yes | yes | yes |
| paceman-tracker | - | yes | yes |
| paneru | yes | - | - |
| paneru-lua | yes | - | - |
| photogimp | - | yes | yes |
| prowlarr-mcp | yes | yes | yes |
| pyrekordbox | yes | yes | yes |
| rbxport | yes | yes | - |
| rea | yes | yes | yes |
| rea-kuna | yes | yes | yes |
| rekordbox-mcp | yes | - | - |
| sable-desktop | - | yes | yes |
| slopbro | yes | yes | yes |
| slskd-mcp | yes | yes | yes |
| sof-tplg-adl-rt1019 | - | yes | - |
| sonora | yes | yes | yes |
| spank | yes | - | - |
| squeekboard | - | yes | yes |
| tabrix | yes | yes | yes |
| tabrix-extension | yes | yes | yes |
| tokscale | yes | yes | yes |
| trawl | - | yes | - |
| waywall | - | yes | yes |
| wheelwizard | yes | yes | yes |
| yaas | - | yes | - |
| zword | yes | yes | yes |

## Licenses

See [NOTICE](NOTICE). Recipes retain upstream source locations and license
metadata; application forks retain their own licenses and author history.

Every successful build retains a downloadable Nix closure archive for one day,
independently of cache publication.

## Generation 2 refresh (2026-11-18)

The custom Caddy binary is exported on Apple Silicon Darwin as well as Linux,
using the plugin graph from PR #134. YAAS follows upstream master at the exact
2026-11-15 revision; its maintained updater refreshes the nested Cargo hash and
checks the generated Flutter lock. Native builds and tested-channel promotion
remain required before fleet adoption.

See the [DJ performance and rekordbox export guide](pkgs/dj/README.md) for compatibility and opt-in modules.
