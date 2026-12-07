# Omamobile's Omarchy patch series (packages/omamobile-omarchy/patches, for
# the Omarchy 4.5 family) applied to a packaged Omarchy tree.
#
# This catalog does not package Omarchy itself. Pass a derivation built from
# Omarchy's source with its tree under share/omarchy, such as nixarchy's
# `omarchy` (github:olafkfreund/nixarchy, which vendors basecamp/omarchy).
# On Arch the series is re-applied over /usr/share/omarchy after each upgrade;
# here it is part of the build, applied to the unpacked source before the
# recipe's own install phase, so the recipe's substitutions see patched files.
# Every patch applies at fuzz 0 to Omarchy v4.5.0; 4.6 needs a new series.
{
  lib,
  omarchy,
  callPackage,
  runtimeShell,
  # omarchy-update (Omamobile: its phone wrapper; nixarchy: `nh os switch`
  # on /etc/nixos) is replaced by this message: a phone running this is
  # built and activated from its configuration elsewhere.
  updateMessage ? "This device is updated from its NixOS configuration, not from here.",
  omamobileSource ? callPackage ./source.nix { },
}:
let
  # The series is listed, not read from the directory: `readDir` on a fetched
  # source forces the fetch during evaluation (an import from derivation),
  # which pure CI evaluation refuses. checks.omamobile-series fails if this
  # list and the pinned source's directory diverge (0002 and 0004 do not
  # exist upstream); update the list when omamobileSource is bumped.
  seriesNames = [
    "0001-first-run-let-a-platform-skip-the-keybindings-welcome.patch"
    "0003-lock-number-pad-for-touch-only-devices.patch"
    "0005-touch-swipe-the-image-picker-and-hold-the-desktop-for-style.patch"
    "0006-screensaver-restore-the-cursor-and-hide-the-on-screen-keyboard.patch"
    "0007-idle-lock-when-the-user-returns-to-the-screensaver.patch"
    "0008-brightness-panels-with-bl-power-follow-dpms.patch"
    "0009-lock-ipc-wake-for-hardware-keys.patch"
    "0010-polkit-leave-the-on-screen-keyboard-usable.patch"
    "0011-lock-and-polkit-pin-or-password-input.patch"
    "0012-update-hand-omarchy-update-to-the-phone-wrapper.patch"
    "0013-idle-wake-a-locked-display-through-the-lock.patch"
    "0014-lock-emergency-call-button-for-touch-devices.patch"
    "0015-notifications-inline-reply.patch"
    "0016-pacman-a-phone-refuses-the-channel-switch-and-pacman-refresh.patch"
    "0017-notifications-swipe-to-dismiss-and-a-touch-close-button.patch"
    "0018-menu-a-back-button-and-swipe-right-to-go-back.patch"
    "0019-notifications-forget-one-notification-by-ipc.patch"
    "0020-notifications-touch-phrasing-for-keyboard-and-click-hints.patch"
    "0021-sleep-turn-the-display-off-before-suspend.patch"
    "0022-lock-fingerprint-only-when-a-finger-is-enrolled.patch"
    "0023-lock-a-glance-view-for-touch-only-devices.patch"
    "0024-app-icons-keep-the-largest-size.patch"
    "0025-launch-no-toast-for-shell-surfaces.patch"
    "0026-lock-battery-status.patch"
    "0027-lock-media-controls.patch"
    "0028-show-logo-a-stacked-logo-for-a-narrow-terminal.patch"
    "0029-lock-double-tap-to-wake-for-touch-only-devices.patch"
    "0030-about-the-logo-above-the-modules-in-a-narrow-terminal.patch"
    "0031-first-run-skip-units-that-are-not-installed.patch"
    "0032-idle-re-arm-the-monitor-when-the-timeout-changes.patch"
    "0033-network-panel-one-detail-a-row-on-a-narrow-card.patch"
    "0034-launch-shell-a-device-environment-for-the-shell.patch"
    "0035-bluetooth-a-disconnected-device-stays-disconnected.patch"
    "0036-background-keep-the-wallpaper-through-a-screen-turn.patch"
    "0037-lock-recover-a-stranded-lock-after-a-shell-crash.patch"
  ];
  seriesDir = "${omamobileSource}/packages/omamobile-omarchy/patches";
  series = map (name: "${seriesDir}/${name}") seriesNames;
  # nixarchy carries its own notification patch (903-notification-delegate),
  # applied in its install phase, whose IPC hunk sits on the line after
  # `ping()`, the line 0019 also adds `forget()` after. The `forget()` line is
  # taken out before that install phase and put back after it, so both apply.
  forgetLine = "    function forget(name: string): string { return service.forgetNotification(name) }";
  pingLine = "    function ping(): string { return \"ok\" }";
  service = "shell/plugins/notifications/Service.qml";
  # Not lib.hasInfix: its regex overflows the stack on an install phase this long.
  nixarchyDelegate =
    let
      phase = omarchy.installPhase or "";
    in
    builtins.replaceStrings [ "903-notification-delegate.patch" ] [ "" ] phase != phase;
in
assert lib.assertMsg (
  lib.versions.majorMinor omarchy.version == "4.5"
) "omamobile's Omarchy patch series is for Omarchy 4.5, not ${omarchy.version}";
omarchy.overrideAttrs (old: {
  pname = "omarchy-omamobile";
  patches = (old.patches or [ ]) ++ series;
  patchFlags = [
    "-p1"
    "--fuzz=0"
  ];
  preInstall =
    (old.preInstall or "")
    + lib.optionalString nixarchyDelegate ''
      substituteInPlace ${service} --replace-fail $'${forgetLine}\n\n' ""
    '';
  postInstall =
    lib.optionalString nixarchyDelegate ''
      substituteInPlace $out/share/omarchy/${service} \
        --replace-fail $'${pingLine}\n' $'${pingLine}\n\n${forgetLine}\n'
    ''
    + ''
      update=$out/share/omarchy/bin/omarchy-update
      rm "$update"
      cat >"$update" <<'EOF'
      #!${runtimeShell}
      # omarchy:summary=Update the system (from its NixOS configuration)
      echo ${lib.escapeShellArg updateMessage} >&2
      exit 1
      EOF
      chmod +x "$update"
    ''
    + (old.postInstall or "");
  passthru = (old.passthru or { }) // {
    omamobileSeries = series;
    omamobileSeriesNames = seriesNames;
    inherit omamobileSource;
  };
  meta = (old.meta or { }) // {
    description = "Omarchy with Omamobile's touch and phone patches";
  };
})
