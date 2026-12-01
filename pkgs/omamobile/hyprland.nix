# Hyprland with Omamobile's patches (packages/hyprland in Omamobile, from
# Omarchy's hyprland 0.57.0-2 recipe), in the same order as its PKGBUILD:
#  - Omarchy's nvidia-egl-teardown, wl-output-global-grace and
#    monitor-rule-vrr patches;
#  - 0001: retry a refused DPMS commit for up to a second (DPMS off was lost
#    while a client kept a page flip in flight);
#  - 0002: hold the last frame across a rotation (only with
#    OMAMOBILE_ROTATION_HOLD=1 in Hyprland's environment);
#  - 0003: a monitor that is only turned configures its lock surface again.
# Each applies at fuzz 0 to nixpkgs' 0.57.2 as well. Upstream BSD-3-Clause.
{
  lib,
  hyprland,
  callPackage,
  omamobileSource ? callPackage ./source.nix { },
}:
hyprland.overrideAttrs (old: {
  pname = "hyprland-omamobile";
  patches =
    (old.patches or [ ])
    ++ map (name: "${omamobileSource}/packages/hyprland/${name}") [
      "nvidia-egl-teardown.patch"
      "wl-output-global-grace.patch"
      "monitor-rule-vrr.patch"
      "0001-dpms-keep-retrying-a-refused-dpms-commit.patch"
      "0002-render-hold-the-last-frame-across-a-rotation.patch"
      "0003-session-lock-configure-the-lock-surface-on-a-turn.patch"
    ];
  meta = old.meta // {
    description = "${
      old.meta.description or "Hyprland"
    } (Omamobile: DPMS retry, rotation hold, lock surface follows a turn)";
  };
})
