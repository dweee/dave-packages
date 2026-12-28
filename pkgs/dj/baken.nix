{
  lib,
  stdenv,
  fetchFromGitHub,
  rustPlatform,
  makeWrapper,
  ffmpeg,
  procps,
  pkg-config,
  sqlite,
  util-linux,
}:

rustPlatform.buildRustPackage (finalAttrs: {
  pname = "baken";
  version = "4.20.1";

  src = fetchFromGitHub {
    owner = "M-Igashi";
    repo = "baken";
    tag = "v${finalAttrs.version}";
    hash = "sha256-n2PcBXYAHDFWyscAqr4ZwEIIGzEiL4clV7TkI2rV5iA=";
  };

  cargoHash = "sha256-Roya9AnorZ35hcEgqwWy6e4XHcvYGV9wAV7d1LlOPXM=";

  nativeBuildInputs = [
    makeWrapper
    ffmpeg
    pkg-config
  ];

  # Supply SQLite explicitly for the link on both Linux and macOS.
  buildInputs = [ sqlite ];
  env = {
    LIBSQLITE3_SYS_USE_PKG_CONFIG = "1";
  };

  cargoTestFlags = [ "--workspace" ];
  # Compares baken's own probe with the ffprobe in the sandbox; nixpkgs' ffmpeg
  # reports another nominal bitrate for the Vorbis sample (112 against 32 kbps).
  checkFlags = [ "--skip=probe_says_what_ffprobe_said" ];

  postInstall = ''
    wrapProgram "$out/bin/baken" \
      --set BAKEN_NO_UPDATE_CHECK 1 \
      --prefix PATH : ${
        lib.makeBinPath (
          [ ffmpeg ]
          ++ lib.optionals stdenv.hostPlatform.isLinux [
            procps
            util-linux
          ]
        )
      }
  '';

  meta = {
    description = "Rekordbox XML and CDJ USB preparation toolkit";
    homepage = "https://github.com/M-Igashi/baken";
    license = lib.licenses.mit;
    mainProgram = "baken";
    platforms = lib.platforms.linux ++ lib.platforms.darwin;
  };
})
