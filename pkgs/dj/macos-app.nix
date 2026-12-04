{
  lib,
  stdenvNoCC,
  fetchurl,
  undmg,
  unzip,
}:

{
  pname,
  version,
  url,
  hash,
  appName,
  description,
  homepage,
  license,
}:

stdenvNoCC.mkDerivation {
  inherit pname version;

  src = fetchurl { inherit url hash; };
  nativeBuildInputs = [ (if lib.hasSuffix ".dmg" url then undmg else unzip) ];
  sourceRoot = ".";
  dontFixup = true;

  installPhase = ''
    runHook preInstall
    mkdir -p "$out/Applications"
    cp -R "${appName}.app" "$out/Applications/"
    runHook postInstall
  '';

  meta = {
    inherit description homepage license;
    platforms = [ "aarch64-darwin" ];
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
  };
}
