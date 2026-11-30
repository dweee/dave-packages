# DJ performance and rekordbox export

Mixxx is the first choice for live mixing. For an existing rekordbox 6 or 7 library and CDJ USB export, start with rbxport. openDJ is the closest option for doing performance, import and export in one app. Bake'n Deck is the command-line option when you already have rekordbox XML.

| Application | Desktop library and XML | Device Library and OneLibrary | Nix packaging |
| --- | --- | --- | --- |
| Mixxx 2.5.6 | Uses its own library. The manual documents import from prepared rekordbox media. | Reads the legacy Device Library with playlists, grids, hot cues, memory cues and loops. USB writing and OneLibrary are outside the 2.5.6 workflow. | Existing nixpkgs recipe on x86-64 and ARM64 Linux. Upstream app bundle on Apple silicon. |
| rbxport 1.11.0 | Opens the rekordbox desktop library. On Linux, start with a copied library or create a new one. Imports and exports XML. Library Protection controls writes to the desktop library. | Imports from prepared media and writes legacy Device Library and OneLibrary. Serves the library to players over PRO DJ LINK. | Upstream flake's AppImage launcher on x86-64 Linux, with the 1.11.0 release artifact. Upstream app bundle on Apple silicon. |
| openDJ 0.9.6 (pre-1.0) | Imports a rekordbox 6/7 desktop database or XML into its own library. Exports rekordbox XML. | Writes legacy Device Library or OneLibrary, or both. Upstream marks Pioneer and Engine DJ USB export experimental. | Upstream tarball on x86-64 Linux and upstream app bundle on Apple silicon. |
| Bake'n Deck 4.15.2 | Consumes rekordbox XML and can generate analysis from the audio. It leaves the desktop database alone. | Writes legacy Device Library. Add `--onelibrary` to also write OneLibrary. Upstream reports tests on CDJ-3000 and CDJ-2000NXS2 for legacy export and on XDJ-AZ for OneLibrary. | Built from Rust source on x86-64 Linux, ARM64 Linux and Apple silicon. |

Sources and format details are in the [Mixxx library manual](https://manual.mixxx.org/2.5/en/chapters/library.html#using-the-rekordbox-library), [rbxport 1.11.0 source and docs](https://github.com/chrisle/rbxport/tree/v1.11.0/docs), [openDJ 0.9.6 release notes](https://github.com/openwave-studio/opendj/releases/tag/v0.9.6), [openDJ library import guide](https://github.com/openwave-studio/opendj/blob/v0.9.6/website/docs/src/content/docs/guide/music.md), and the [Bake'n Deck export reference](https://github.com/M-Igashi/baken/blob/v4.15.2/docs/expressport.md).

## Nix discovery

Mixxx's `mixxx` package already covers both Linux architectures. rbxport has an [upstream flake](https://github.com/chrisle/rbxport/blob/v1.11.0/flake.nix) with both an x86-64 Linux AppImage wrapper and a source recipe. The release-tag trees for [openDJ](https://github.com/openwave-studio/opendj/tree/v0.9.6) and [Bake'n Deck](https://github.com/M-Igashi/baken/tree/v4.15.2) have no flake, and Nix package and flake searches found no maintained alternative to reuse for those two applications. The catalog already has `pyrekordbox` and `rekordbox-mcp` for scripting. The catalog’s nixpkgs pin supports Apple silicon for macOS. Mixxx on Linux follows nixpkgs, while the macOS artifact has its own release pin.

[Dubplate](https://github.com/GlorifiedVibes/dubplate) is an early performance and export alternative. Its upstream reports software validation of the exported files and has yet to test them on a physical player. [Recordbox](https://github.com/adamsardo/recordbox) is an early macOS preparation app. [Cratelib](https://github.com/lewinfox/cratelib) is a library for developers. [Rau Studio](https://github.com/rauversion/rau-studio) has XML preparation features, but its USB engine is a private dependency. These were outside the packaged shortlist.

## Install with Nix

Import one of `nixosModules.dj`, `darwinModules.dj`, or `homeManagerModules.dj` from this flake. Then enable the module:

```nix
programs.dj.enable = true;
```

The default installs Mixxx, rbxport and Bake'n Deck where available. Override `programs.dj.packages` to select your own list, including openDJ on supported systems. On NixOS the module also makes the selected packages’ udev rules available to supported USB and HID controllers. On Linux with Home Manager alone, use your distribution’s controller access setup if needed. rbxport’s Linux eject action uses `udisksctl` from UDisks, and the drive must already be formatted and mounted. [rbxport on Linux](https://github.com/chrisle/rbxport/blob/v1.11.0/docs/user/linux.md)

To try one package from this checkout, use `nix build .#mixxx`, `nix build .#rbxport`, or `nix build .#opendj`. On Apple silicon, the desktop package contains its `.app` under `result/Applications`. Run `nix run .#baken -- expressport --help` for the export options.

The signed rbxport and openDJ macOS bundles retain their upstream update controls. Update Nix-managed copies through Nix. The in-app updater cannot replace a bundle in the Nix store and can update a writable copy made outside it.

## Check an export

Use an expendable FAT32/MBR USB stick and test it on the intended player and firmware. For example, the CDJ-3000 and CDJ-2000NXS2 use Device Library, and the CDJ-3000X and XDJ-AZ use OneLibrary. For a stick that needs to serve both groups, export both formats. [AlphaTheta’s USB compatibility table](https://rekordbox.com/en/support/usb-export/) For Bake'n Deck, preview the plan with `--dry-run` and run the export again after reviewing it. When starting from XML generated outside rekordbox, use `--generate-analysis` and supply My Settings or use `--no-settings`. Verify that the player sees the playlists, loads the tracks and retains the cues and grids. A successful Nix build establishes what can be installed. USB and controller compatibility still depend on the player and firmware.
