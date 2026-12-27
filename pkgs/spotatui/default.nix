# Upstream release binaries include all sources; nixpkgs' default build does not.
{
  lib,
  stdenv,
  stdenvNoCC,
  fetchurl,
  autoPatchelfHook,
  pipewire,
  alsa-lib,
  openssl,
  makeWrapper,
  yt-dlp,
  ffmpeg,
}: let
  isLinux = stdenv.hostPlatform.isLinux;
  source =
    if isLinux
    then {
      url = "https://github.com/LargeModGames/spotatui/releases/download/v0.50.0/spotatui-linux-x86_64.tar.gz";
      hash = "sha256-iih/gxltrSHdUCOBrCH5bD1m9vSDG635XZR53DXnRW0=";
    }
    else {
      url = "https://github.com/LargeModGames/spotatui/releases/download/v0.50.0/spotatui-macos-aarch64.tar.gz";
      hash = "sha256-ipDbYAX3lhf+NNT/CTUWrM5wQHjxFtlyK+hbBmf+m9o=";
    };
in
  stdenvNoCC.mkDerivation {
    pname = "spotatui";
    version = "0.50.0";
    src = fetchurl source;
    nativeBuildInputs = [makeWrapper] ++ lib.optional isLinux autoPatchelfHook;
    buildInputs = lib.optionals isLinux [pipewire alsa-lib openssl stdenv.cc.cc.lib];
    sourceRoot = ".";
    dontStrip = true;
    installPhase = ''
      runHook preInstall
      install -Dm755 spotatui $out/bin/spotatui
      wrapProgram $out/bin/spotatui --prefix PATH : ${lib.makeBinPath [yt-dlp ffmpeg]}
      runHook postInstall
    '';
    meta = {
      description = "Terminal player with synced lyrics and Spotify, local, YouTube and Qobuz sources";
      homepage = "https://github.com/LargeModGames/spotatui";
      license = lib.licenses.mit;
      platforms = ["x86_64-linux" "aarch64-darwin"];
      sourceProvenance = [lib.sourceTypes.binaryNativeCode];
      mainProgram = "spotatui";
    };
  }
