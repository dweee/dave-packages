{
  lib,
  stdenv,
  fetchurl,
  unzip,
  wrapGAppsHook3,
  glib,
  libgtop,
  autoPatchelfHook,
}:
stdenv.mkDerivation rec {
  pname = "bxt-launcher";
  version = "0.2";
  # Release asset (not the source tarball): fetchurl hashes the zip blob; stdenv unpacks it.
  src = fetchurl {
    name = "bxt-launcher-${version}.zip";
    url = "https://github.com/YaLTeR/bxt-launcher/releases/download/v${version}/bxt-launcher.zip";
    hash = "sha256-4K4G/TdJwWTvbr1z8+LcMgtx1HmTHe3DtXAsnxAqF8E=";
  };

  nativeBuildInputs = [
    unzip
    wrapGAppsHook3
    autoPatchelfHook
  ];

  # Flat zip (no top-level directory): default stdenv unpack fails with
  # "unpacker appears to have produced no directories".
  unpackPhase = ''
    runHook preUnpack
    unzip -q "$src"
    runHook postUnpack
  '';

  postUnpack = ''
    sourceRoot=$PWD
  '';

  buildInputs = [
    glib
    libgtop
  ];

  installPhase = ''
    runHook preInstall
    install -m755 -D bxt-launcher $out/bin/bxt-launcher
    cp libBunnymodXT.so gschemas.compiled $out/bin/
    runHook postInstall
  '';

  env.NIX_CFLAGS_COMPILE = lib.optionalString stdenv.cc.isClang "-Wno-error=int-conversion";

  meta = {
    description = "GUI launcher for Bunnymod XT on Linux ";
    homepage = "https://github.com/YaLTeR/bxt-launcher";
    platforms = lib.platforms.linux;
  };
}
