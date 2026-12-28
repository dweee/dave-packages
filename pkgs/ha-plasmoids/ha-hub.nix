# dweee/Ha-hub (fork of Uni-Dev-Hub/Ha-hub).
# Runtime deps: kdePackages.qtwebsockets, kdePackages.knotifications,
# kdePackages.plasma5support, kdePackages.kwallet, dbus, coreutils.
{
  lib,
  stdenvNoCC,
  fetchFromGitHub,
  jq,
}:
stdenvNoCC.mkDerivation {
  pname = "ha-hub-plasmoid";
  version = "1.2.0";

  src = fetchFromGitHub {
    owner = "dweee";
    repo = "Ha-hub";
    rev = "a3be57ef89f74b4e9c2d8277897ae6f90109e799";
    hash = "sha256-vDeO5eArsq/LjehxiCZ4ONgEhMqqXFiGi3XTZXzldHo=";
  };

  nativeBuildInputs = [ jq ];

  dontBuild = true;

  installPhase = ''
    runHook preInstall
    pluginId=$(jq -er '.KPlugin.Id' metadata.json)
    dest="$out/share/plasma/plasmoids/$pluginId"
    mkdir -p "$dest"
    # Ensure the widget does not auto-enable in the system tray when installed globally.
    jq 'del(.KPlugin.EnabledByDefault)' metadata.json > "$dest/metadata.json"
    cp -a contents "$dest/"
    runHook postInstall
  '';

  meta = {
    description = "Native KDE Plasma 6 Home Assistant hub widget (dweee fork)";
    homepage = "https://github.com/dweee/Ha-hub";
    license = lib.licenses.gpl3Plus;
    platforms = lib.platforms.linux;
  };
}
