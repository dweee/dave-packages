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
  version = "4.15.2";

  src = fetchFromGitHub {
    owner = "M-Igashi";
    repo = "baken";
    tag = "v${finalAttrs.version}";
    hash = "sha256-zG8cPCnL+sw7uVqG2YGa5mqKUnLevZ9jON9HUc1yV6w=";
  };

  cargoHash = "sha256-aSYIbZF6Lw7CjuXY9JfM8MRd1o23jpMvo4KK7HtUMnA=";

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
