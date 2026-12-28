# korapp/plasma-homeassistant. Needs kdePackages.qtwebsockets, dbus-send, and KWallet6 at runtime.
{
  lib,
  stdenvNoCC,
  fetchFromGitHub,
}:
stdenvNoCC.mkDerivation (finalAttrs: {
  pname = "plasma-homeassistant";
  version = "1.6.1";

  src = fetchFromGitHub {
    owner = "korapp";
    repo = "plasma-homeassistant";
    tag = "v${finalAttrs.version}";
    fetchSubmodules = true;
    hash = "sha256-zzSHqKLXDNRFjLd0lDdSR2/cKQEKsHAVsYH1073o/sU=";
  };

  dontBuild = true;

  installPhase = ''
    runHook preInstall
    dest=$out/share/plasma/plasmoids/com.github.korapp.homeassistant
    mkdir -p "$dest"
    cp -a package/metadata.json package/contents "$dest/"
    runHook postInstall
  '';

  meta = {
    description = "KDE Plasma 6 widget for Home Assistant (korapp)";
    homepage = "https://github.com/korapp/plasma-homeassistant";
    license = lib.licenses.gpl3Only;
    platforms = lib.platforms.linux;
  };
})
