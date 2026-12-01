# Omarchy 4.5 for NixOS, from nixarchy's recipe (github:olafkfreund/nixarchy,
# MIT), which vendors basecamp/omarchy (MIT) as a store tree with NixOS paths.
#
# Only nixarchy's package recipes are used, from a non-flake source: its
# NixOS and Home Manager modules configure a whole desktop distribution, and
# its flake pins Hyprland from hyprwm's branch. Here the recipe is called as
# nixarchy's overlay calls it (flake.nix, `overlays.nixarchy`), with this
# package set's Hyprland and QuickShell instead.
{
  lib,
  newScope,
  nix-update,
  quickshell,
  qt6,
  hyprland,
  tesseract,
  # Omarchy's screenshot text recognition (omasnap). nixpkgs' tesseract
  # carries every language, about 1 GiB.
  ocrLanguages ? [ "eng" ],
  nixarchySource,
  omarchySource,
  # nixarchy's tag v4.5.0-4 pins Omarchy v4.5.0 at this revision.
  omarchyVersion ? "4.5.0",
}:
let
  callPackage = newScope {
    nix-update = nix-update.overrideAttrs (o: {
      patches = (o.patches or [ ]) ++ [ "${nixarchySource}/pkgs/nix-update-archive.patch" ];
    });
  };
  ocr = tesseract.override { enableLanguages = ocrLanguages; };
  app = name: callPackage "${nixarchySource}/pkgs/apps/${name}.nix" { };
  # The apps nixarchy v4.5.0-4's overlay passes to the recipe.
  apps =
    lib.genAttrs [
      "disktree"
      "ttfx"
      "omarchy-speedtest"
      "omarchy-screensaver"
    ] app
    // {
      omasnap = callPackage "${nixarchySource}/pkgs/apps/omasnap.nix" { tesseract = ocr; };
    };
  # nixarchy's floor (flake.nix): quickshell 0.3.2's WlSessionLock::unlock()
  # never emits lockStateChanged, so every lock after the first is a no-op;
  # and qtimageformats for WebP backgrounds.
  shell =
    (
      if quickshell.version == "0.3.2" then
        quickshell.overrideAttrs (old: {
          patches = (old.patches or [ ]) ++ [ "${nixarchySource}/pkgs/quickshell/unlock-signal.patch" ];
        })
      else
        quickshell
    ).overrideAttrs
      (old: {
        buildInputs = (old.buildInputs or [ ]) ++ [ qt6.qtimageformats ];
      });
in
callPackage "${nixarchySource}/pkgs/omarchy" (
  {
    src = omarchySource;
    version = omarchyVersion;
    inherit hyprland;
    tesseract = ocr;
    quickshell = shell;
  }
  // apps
)
