{
  lib,
  stdenvNoCC,
  fetchFromGitHub,
  python3,
  makeWrapper,
  ffmpeg,
}:
let
  # Optional microphone recognition dependencies are unnecessary for Music Assistant.
  python = python3.withPackages (
    ps: with ps; [
      quart
      pillow
      requests
      python-benedict
      numpy
      fonttools
      colorama
      pyyaml
      mutagen
      urllib3
      python-dotenv
      hypercorn
      zeroconf
      spotipy
      cryptography
      music-assistant-client
    ]
  );
in
stdenvNoCC.mkDerivation rec {
  pname = "synclyrics";
  version = "2.5.0";
  src = fetchFromGitHub {
    owner = "AnshulJ999";
    repo = "SyncLyrics";
    tag = "v${version}";
    hash = "sha256-Dm83CcZdLVRmIoo9+zE0FluPZZYU7Cbd+opxiHqPm78=";
  };
  nativeBuildInputs = [ makeWrapper ];
  dontBuild = true;
  doCheck = true;
  checkPhase = ''
    ${python}/bin/python3 -m py_compile lyrics.py
  '';
  installPhase = ''
    runHook preInstall
    mkdir -p $out/share/synclyrics $out/bin
    cp *.py LICENSE $out/share/synclyrics/
    cp -r audio_recognition providers resources system_utils $out/share/synclyrics/
    makeWrapper ${python}/bin/python3 $out/bin/synclyrics \
      --add-flags "$out/share/synclyrics/sync_lyrics.py" \
      --prefix PATH : ${lib.makeBinPath [ ffmpeg ]} \
      --set PYTHONDONTWRITEBYTECODE 1 \
      --run 'data="''${SYNCLYRICS_DATA_DIR:-''${XDG_DATA_HOME:-$HOME/.local/share}/synclyrics}"; mkdir -p "$data"; export SYNCLYRICS_DATA_DIR="$data"' \
      --run 'export SYNCLYRICS_SETTINGS_FILE="''${SYNCLYRICS_SETTINGS_FILE:-$data/settings.json}" SYNCLYRICS_STATE_FILE="''${SYNCLYRICS_STATE_FILE:-$data/state.json}" SYNCLYRICS_LYRICS_DB="''${SYNCLYRICS_LYRICS_DB:-$data/lyrics_database}" SYNCLYRICS_ALBUM_ART_DB="''${SYNCLYRICS_ALBUM_ART_DB:-$data/album_art_database}" SYNCLYRICS_SPICETIFY_DB="''${SYNCLYRICS_SPICETIFY_DB:-$data/spicetify_database}" SYNCLYRICS_CACHE_DIR="''${SYNCLYRICS_CACHE_DIR:-$data/cache}" SYNCLYRICS_LOGS_DIR="''${SYNCLYRICS_LOGS_DIR:-$data/logs}" SYNCLYRICS_CERTS_DIR="''${SYNCLYRICS_CERTS_DIR:-$data/certs}" SPOTIPY_CACHE_PATH="''${SPOTIPY_CACHE_PATH:-$data/.spotify_cache}"' \
      --run 'mkdir -p "$SYNCLYRICS_LYRICS_DB" "$SYNCLYRICS_ALBUM_ART_DB" "$SYNCLYRICS_SPICETIFY_DB" "$SYNCLYRICS_CACHE_DIR" "$SYNCLYRICS_LOGS_DIR" "$SYNCLYRICS_CERTS_DIR"'
    runHook postInstall
  '';
  passthru.python = python;
  meta = {
    description = "Music Assistant-compatible word-synchronized lyrics display and library browser";
    homepage = "https://github.com/AnshulJ999/SyncLyrics";
    license = lib.licenses.mkLicense {
      shortName = "MIT-Commons-Clause";
      fullName = "MIT License with Commons Clause";
      url = "https://github.com/AnshulJ999/SyncLyrics/blob/main/LICENSE";
      free = false;
      redistributable = true;
    };
    platforms = lib.platforms.linux ++ lib.platforms.darwin;
    mainProgram = "synclyrics";
  };
}
