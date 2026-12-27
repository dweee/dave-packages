# nixpkgs' Tauon currently includes Linux-only PipeWire unconditionally.
{
  lib,
  stdenvNoCC,
  fetchurl,
  undmg,
}:
stdenvNoCC.mkDerivation {
  pname = "tauon";
  version = "15.2.0";
  src = fetchurl {
    url = "https://github.com/Taiko2k/Tauon/releases/download/v15.2.0/Tauon.dmg";
    hash = "sha256-p7SQZu7g98atZvRfQ9NUYJQW/U9eBlxowQhBPOTPkZI=";
  };
  nativeBuildInputs = [undmg];
  sourceRoot = ".";
  installPhase = ''
    runHook preInstall
    mkdir -p $out/Applications
    app=$(find . -maxdepth 2 -type d -name '*.app' -print -quit)
    test -n "$app"
    cp -R "$app" $out/Applications/
    runHook postInstall
  '';
  meta = {
    description = "Music player with local libraries and synchronized lyrics";
    homepage = "https://tauonmusicbox.rocks/";
    license = lib.licenses.gpl3Only;
    platforms = ["aarch64-darwin"];
    sourceProvenance = [lib.sourceTypes.binaryNativeCode];
  };
}
