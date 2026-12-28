# neiam/home-assistant-plasmoid. Pure QML/REST Plasma 6 Home Assistant widget.
{
  lib,
  stdenvNoCC,
  fetchFromGitHub,
}:
stdenvNoCC.mkDerivation {
  pname = "home-assistant-plasmoid";
  version = "2.0.1-unstable-2025-07-06";

  src = fetchFromGitHub {
    owner = "neiam";
    repo = "home-assistant-plasmoid";
    rev = "217e3aae64f27af211160a54512b598413bc615a";
    hash = "sha256-FK8nGImoJymatOlgsPUmDuEj3PNbE9N++3gRNSqQov4=";
  };

  dontBuild = true;

  installPhase = ''
    runHook preInstall
    dest=$out/share/plasma/plasmoids/org.neiam.kde.homeassistant
    mkdir -p "$dest"
    cp -a metadata.json contents "$dest/"
    runHook postInstall
  '';

  meta = {
    description = "KDE Plasma 6 widget for controlling Home Assistant entities (neiam)";
    homepage = "https://github.com/neiam/home-assistant-plasmoid";
    license = lib.licenses.gpl3Plus;
    platforms = lib.platforms.linux;
  };
}
