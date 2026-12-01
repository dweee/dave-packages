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
  seriesDir = "${omamobileSource}/packages/omamobile-omarchy/patches";
  series = map (name: "${seriesDir}/${name}") (
    lib.sort lib.lessThan (
      lib.filter (lib.hasSuffix ".patch") (lib.attrNames (builtins.readDir seriesDir))
    )
  );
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
  };
  meta = (old.meta or { }) // {
    description = "Omarchy with Omamobile's touch and phone patches";
  };
})
