{
  lib,
  stdenv,
  fetchurl,
  autoPatchelfHook,
  makeWrapper,
  alsa-lib,
  fontconfig,
  libxkbcommon,
  libxcb,
  libx11,
  libxcursor,
  libxi,
  libxrandr,
  vulkan-loader,
  wayland,
  udev,
}:

stdenv.mkDerivation (finalAttrs: {
  pname = "opendj";
  version = "0.9.6";

  src = fetchurl {
    url = "https://github.com/openwave-studio/opendj/releases/download/v${finalAttrs.version}/opendj-${finalAttrs.version}-linux-x86_64.tar.gz";
    hash = "sha256-XOEZJRpPH9mX7LvGAFh9K/Lz2zILnc3rSbgHT3U16gA=";
  };

  nativeBuildInputs = [
    autoPatchelfHook
    makeWrapper
  ];
  buildInputs = [
    alsa-lib
    fontconfig
    libxkbcommon
    stdenv.cc.cc.lib
    udev
  ];

  dontBuild = true;
  dontConfigure = true;

  installPhase = ''
    runHook preInstall
    mkdir -p "$out/lib/udev/rules.d" "$out/share/doc/opendj"
    cp -r bin share "$out/"
    cp LICENSE NOTICE "$out/share/doc/opendj/"
    mv "$out/share/opendj/70-opendj-hid-controllers.rules" "$out/lib/udev/rules.d/"
    wrapProgram "$out/bin/opendj" --prefix LD_LIBRARY_PATH : ${
      lib.makeLibraryPath [
        libx11
        libxcb
        libxcursor
        libxi
        libxkbcommon
        libxrandr
        vulkan-loader
        wayland
      ]
    }
    runHook postInstall
  '';

  meta = {
    description = "Digital DJ mixing software with stems and library import";
    homepage = "https://github.com/openwave-studio/opendj";
    license = lib.licenses.gpl3Only;
    mainProgram = "opendj";
    platforms = [ "x86_64-linux" ];
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
  };
})
