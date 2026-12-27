{
  lib,
  stdenv,
  fetchurl,
  dpkg,
  autoPatchelfHook,
  makeWrapper,
  wrapGAppsHook3,
  gtk3,
  webkitgtk_4_1,
  glib,
  libsoup_3,
  alsa-lib,
  stdenvNoCC,
  unzip,
}:
let
  isLinux = stdenv.hostPlatform.isLinux;
  source =
    if isLinux then
      {
        url = "https://github.com/amll-dev/amll-player/releases/download/main-player-dev/AMLL.Player_0.0.1%2B1138_amd64.deb";
        hash = "sha256-I7DGF/v9SwkBfBBSMaHSKFytS2a4l3fsF2Uzmmr/G2c=";
      }
    else
      {
        url = "https://github.com/amll-dev/amll-player/releases/download/main-player-dev/AMLL.Player_0.0.1%2B1138_aarch64.app.tar.gz";
        hash = "sha256-/gD8KRKus4lhsZZhNWJC1PA8+nXUTt6a1qWxbMvppdE=";
      };
in
stdenvNoCC.mkDerivation {
  pname = "amll-player";
  version = "0.0.1-unstable-1138";
  src = fetchurl source;
  nativeBuildInputs = [
    makeWrapper
  ]
  ++ lib.optionals isLinux [
    dpkg
    autoPatchelfHook
    wrapGAppsHook3
  ]
  ++ lib.optional (!isLinux) unzip;
  buildInputs = lib.optionals isLinux [
    gtk3
    webkitgtk_4_1
    glib
    libsoup_3
    alsa-lib
    stdenv.cc.cc.lib
  ];
  unpackPhase = if isLinux then "dpkg-deb -x $src ." else "tar xzf $src";
  installPhase = ''
    runHook preInstall
  ''
  + (
    if isLinux then
      ''
        mkdir -p $out/bin $out/share
        cp -r usr/share/. $out/share/
        install -m755 usr/bin/amll-player $out/bin/amll-player
      ''
    else
      ''
        mkdir -p $out/Applications $out/bin
        cp -R "AMLL Player.app" $out/Applications/
        makeWrapper "$out/Applications/AMLL Player.app/Contents/MacOS/amll-player" $out/bin/amll-player
      ''
  )
  + ''
    runHook postInstall
  '';

  meta = {
    description = "Apple Music-like timed lyrics and local music player";
    homepage = "https://github.com/amll-dev/amll-player";
    license = lib.licenses.agpl3Only;
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
    platforms = [
      "x86_64-linux"
      "aarch64-darwin"
    ];
    mainProgram = "amll-player";
  };
}
