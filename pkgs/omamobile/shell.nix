# omamobile-shell: Omamobile's phone profile for Omarchy's QuickShell shell
# (status bar, quick settings, launcher, switcher, home screens and widgets,
# back gesture, on-screen keyboard handling), its user setup and helpers, and
# squeekboard layouts with Omamobile's action row.
#
# Upstream installs into /usr. Here the tree goes to $out, and every path the
# scripts write into a user's home (plugin links, the phone.lua dofile,
# squeekboard layout links) names /run/current-system/sw/share/omamobile, so
# those links follow each system generation instead of pinning one store path.
# The NixOS module (module.nix) links /share/omamobile into the system profile.
{
  lib,
  stdenvNoCC,
  callPackage,
  makeWrapper,
  python3,
  bash,
  coreutils,
  findutils,
  gnugrep,
  gnused,
  gawk,
  procps,
  util-linux,
  which,
  jq,
  iproute2,
  inotify-tools,
  libnotify,
  networkmanager,
  bluez,
  brightnessctl,
  playerctl,
  wireplumber,
  pipewire,
  pulseaudio,
  wl-clipboard,
  wtype,
  wf-recorder,
  squeekboard,
  curl,
  systemd,
  glib,
  gobject-introspection,
  xkeyboard-config,
  mobile-broadband-provider-info,
  omamobileSource ? callPackage ./source.nix { },
}:
let
  python = python3.withPackages (ps: [
    ps.dbus-python
    ps.pygobject3
  ]);
  # Commands the scripts run that a NixOS system does not always have on PATH.
  # Appended, so the session's own PATH (Omarchy's commands, hyprctl, qs)
  # still wins.
  runtimePath = lib.makeBinPath [
    python
    bash
    coreutils
    findutils
    gnugrep
    gnused
    gawk
    procps
    util-linux
    which
    jq
    iproute2
    inotify-tools
    libnotify
    networkmanager
    bluez
    brightnessctl
    playerctl
    wireplumber
    pipewire
    pulseaudio
    wl-clipboard
    wtype
    wf-recorder
    squeekboard
    curl
    systemd
    glib
  ];
  share = "/run/current-system/sw/share";
in
stdenvNoCC.mkDerivation (finalAttrs: {
  pname = "omamobile-shell";
  # Listed, not read from the fetched source (no import from derivation);
  # postPatch fails the build if packages/omamobile-shell/version disagrees.
  version = "0.2.163";
  src = omamobileSource;
  sourceRoot = "${omamobileSource.name}/packages/omamobile-shell";

  nativeBuildInputs = [ makeWrapper ];
  # patchShebangs resolves `env python3` and /bin/bash against these.
  buildInputs = [
    python
    bash
  ];

  postPatch = ''
    if [ "$(cat version)" != "$version" ]; then
      echo "omamobile-shell: version in this recipe ($version) differs from the source ($(cat version))" >&2
      exit 1
    fi
  '';
  dontConfigure = true;
  dontBuild = true;

  installPhase = ''
    runHook preInstall

    stage=$TMPDIR/stage
    bash ./install "$stage"
    mkdir -p $out
    cp -r "$stage"/usr/. $out/

    # /etc/xdg/xdg-desktop-portal/hyprland-portals.conf: kept as data; the
    # module writes the merged hyprland-portals.conf through xdg.portal.config.
    install -Dm644 "$stage"/etc/xdg/xdg-desktop-portal/hyprland-portals.conf \
      $out/share/omamobile/shell/portal/hyprland-portals.conf

    # Arch's vendor .wants links enable the user units for every session; the
    # module enables them only for the Omarchy Mobile session instead.
    rm -r $out/lib/systemd/user/*.target.wants
    # squeekboard's own unit (mobi.phosh.OSK) is Phosh's keyboard unit too:
    # overriding it would change the Phosh session's keyboard. The Omarchy
    # session starts the keyboard from its autostart (omamobile-setup-user).
    mkdir -p $out/share/omamobile/shell/optional
    mv $out/lib/systemd/user/mobi.phosh.OSK.service.d/omamobile.conf \
      $out/share/omamobile/shell/optional/mobi.phosh.OSK-omamobile.conf
    rmdir $out/lib/systemd/user/mobi.phosh.OSK.service.d
    # NFC (neard) is hardware the NixOS hosts do not drive yet; the polkit rule
    # works around Arch Linux ARM's second wheel account. Both stay as data.
    mv $out/lib/systemd/system/omamobile-nfc-open.service $out/share/omamobile/shell/optional/
    rmdir $out/lib/systemd/system
    mv $out/share/polkit-1/rules.d/49-omamobile-admin-self.rules $out/share/omamobile/shell/optional/
    rm -r $out/share/polkit-1
    # Updates come from the NixOS configuration, not pacman.
    rm $out/share/applications/omamobile-update.desktop

    runHook postInstall
  '';

  postFixup = ''
    # Store paths first, then the remaining FHS paths to the system profile.
    find $out -type f -print0 | xargs -0 -r grep -lIZ -e /usr/ -e /etc/xdg/xdg-desktop-portal | while IFS= read -r -d "" f; do
      substituteInPlace "$f" \
        --replace-quiet /usr/bin/omamobile- $out/bin/omamobile- \
        --replace-quiet /usr/share/X11/xkb/ ${xkeyboard-config}/share/X11/xkb/ \
        --replace-quiet /usr/share/mobile-broadband-provider-info/ ${mobile-broadband-provider-info}/share/mobile-broadband-provider-info/ \
        --replace-quiet /usr/lib/systemd/user /etc/systemd/user \
        --replace-quiet '"PATH": "/usr/bin"' '"PATH": "/run/wrappers/bin:/run/current-system/sw/bin"' \
        --replace-quiet '"/usr/bin:/bin"' '"/run/current-system/sw/bin"' \
        --replace-quiet '/usr/local/share:/usr/share' '${share}' \
        --replace-quiet /usr/share/ ${share}/
    done

    # A seeded profile must stay writable: the shell and setup rewrite it.
    substituteInPlace $out/bin/omamobile-setup-user \
      --replace-fail 'cp "$share/profile/shell.json" "$config/shell.json"' \
                     'install -m644 "$share/profile/shell.json" "$config/shell.json"' \
      --replace-fail 'cp "$voxdefault" "$voxconf"' 'install -m644 "$voxdefault" "$voxconf"'

    # The phone profile without the pacman update sheet.
    jq '.plugins |= map(select(.id != "omamobile.update"))' \
      $out/share/omamobile/shell/profile/shell.json > shell.json
    install -m644 shell.json $out/share/omamobile/shell/profile/shell.json
    rm -r $out/share/omamobile/shell/plugins/omamobile.update

    patchShebangs $out/bin $out/share/omamobile/shell
    for program in $out/bin/*; do
      wrapProgram "$program" \
        --suffix PATH : ${runtimePath} \
        --prefix GI_TYPELIB_PATH : ${glib.out}/lib/girepository-1.0:${gobject-introspection}/lib/girepository-1.0
    done
  '';

  nativeInstallCheckInputs = [ jq ];
  # Upstream's test/all needs Arch's QML test runner and Omarchy's tree; the
  # install check covers what this recipe changes.
  doInstallCheck = true;
  installCheckPhase = ''
    runHook preInstallCheck
    for manifest in $out/share/omamobile/shell/plugins/*/manifest.json; do
      jq -e '.id | startswith("omamobile.")' "$manifest" >/dev/null
    done
    jq -e '.plugins | length > 0' $out/share/omamobile/shell/profile/shell.json >/dev/null
    test -s $out/share/omamobile/squeekboard/keyboards/terminal/us.yaml
    if grep -rIl '/usr/share/omamobile' $out/bin $out/lib $out/share/omamobile/shell/hypr; then
      echo "FHS omamobile paths remain" >&2
      exit 1
    fi
    grep -q 'OMAMOBILE_SHELL_SHARE:-${share}/omamobile/shell}' $out/bin/.omamobile-setup-user-wrapped
    runHook postInstallCheck
  '';

  passthru = {
    inherit python;
    src = omamobileSource;
  };

  meta = {
    description = "Omamobile's phone profile for the Omarchy shell: bar, quick settings, launcher, home screens, keyboard";
    homepage = "https://github.com/derekross/omamobile";
    # MIT; the squeekboard layouts are GPL-3.0-or-later (from squeekboard).
    license = with lib.licenses; [
      mit
      gpl3Plus
    ];
    platforms = lib.platforms.linux;
  };
})
