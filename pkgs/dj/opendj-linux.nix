{
  lib,
  stdenv,
  fetchurl,
  autoPatchelfHook,
  alsa-lib,
  dbus,
  fontconfig,
  libglvnd,
  libxkbcommon,
  libxcb,
  libx11,
  libxcursor,
  libxi,
  libxrandr,
  vulkan-loader,
  wayland,
  udev,
  pipewire,
  version,
}:

stdenv.mkDerivation (finalAttrs: {
  pname = "opendj";
  inherit version;

  src = fetchurl {
    url = "https://github.com/openwave-studio/opendj/releases/download/v${finalAttrs.version}/opendj-${finalAttrs.version}-linux-x86_64.tar.gz";
    hash = "sha256-pUaslpQ8InnBbcu0VelOI0bWqi2KvGZqEL96dimSyBE=";
  };

  nativeBuildInputs = [ autoPatchelfHook ];
  buildInputs = [
    alsa-lib
    dbus
    fontconfig
    pipewire
    libxkbcommon
    stdenv.cc.cc.lib
    udev
  ];

  # The renderer and window backends load these libraries at runtime.
  runtimeDependencies = map lib.getLib [
    libglvnd
    libx11
    libxcb
    libxcursor
    libxi
    libxkbcommon
    libxrandr
    vulkan-loader
    wayland
  ];

  dontBuild = true;
  dontConfigure = true;

  installPhase = ''
    runHook preInstall
    mkdir -p "$out/lib/udev/rules.d" "$out/share/doc/opendj"
    cp -r bin share "$out/"
    cp LICENSE NOTICE "$out/share/doc/opendj/"
    mv "$out/share/opendj/70-opendj-hid-controllers.rules" "$out/lib/udev/rules.d/"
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
