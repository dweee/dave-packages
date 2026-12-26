{
  dbus,
  lib,
}:
# gsr-ui tracks the cursor on KDE Wayland by walking every DRM card's planes
# every 100 ms, so a discrete GPU can never runtime-suspend. The patch adds a
# KWin tracker (asks KWin for activeOutputName on demand) and makes the DRM
# fallback skip cards with no connected connector (sysfs, no ioctl).
#
# This returns an overrideAttrs function rather than a package, so the result
# keeps gpu-screen-recorder-ui's own `.override` (the NixOS module passes
# `wrapperDir` through it).
old: {
  # 2.0.3 moved tracker selection from src/Overlay.cpp to src/App.cpp and keeps
  # DRM state in DrmGpu. 2.0.4 skips cards without a connected display itself, so
  # its patch only adds the KWin tracker.
  patches = (old.patches or [ ]) ++ [
    (
      if lib.versionAtLeast old.version "2.0.4" then
        ./gsr-ui-kwin-cursor-tracker-2.0.4.patch
      else if lib.versionAtLeast old.version "2.0.3" then
        ./gsr-ui-kwin-cursor-tracker-2.0.3.patch
      else
        ./gsr-ui-kwin-cursor-tracker-2.0.1.patch
    )
  ];
  postPatch = (old.postPatch or "") + ''
    substituteInPlace src/CursorTracker/CursorTrackerKwin.cpp \
      --replace-fail '"dbus-send"' '"${lib.getExe' dbus "dbus-send"}"'
  '';
}
