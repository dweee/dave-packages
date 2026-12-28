# dweee/Ha-hub (fork of Uni-Dev-Hub/Ha-hub). Needs kdePackages.qtwebsockets at runtime.
{
  lib,
  stdenvNoCC,
  fetchFromGitHub,
  jq,
}:
stdenvNoCC.mkDerivation {
  pname = "ha-hub-plasmoid";
  version = "1.1.0-beta1-unstable-2026-11-27";

  src = fetchFromGitHub {
    owner = "dweee";
    repo = "Ha-hub";
    rev = "a6dfdfcccf9bdc06e517bb62da8898967388cf3c";
    hash = "sha256-y59yn2D6mK86+34E/J4rUJ7qcEB6ulMn0/88nucpdTg=";
  };

  nativeBuildInputs = [ jq ];

  dontBuild = true;

  installPhase = ''
    runHook preInstall
    pluginId=$(jq -er '.KPlugin.Id' metadata.json)
    dest="$out/share/plasma/plasmoids/$pluginId"
    mkdir -p "$dest"
    # Avoid auto-enabling the widget in the system tray when installed globally.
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
