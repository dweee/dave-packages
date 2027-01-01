{
  lib,
  stdenv,
  stdenvAdapters,
  rustPlatform,
  fetchFromGitHub,
  addDriverRunpath,
  cmake,
  makeWrapper,
  pkg-config,
  alsa-lib,
  aws-lc,
  fontconfig,
  pipewire,
  libxkbcommon,
  vulkan-loader,
  libGL,
  sqlite,
  wayland,
  libx11,
  libxcursor,
  libxi,
  libxrandr,
  libxcb,
  python3,
  deno,
  ffmpeg,
}:
let
  python = python3.withPackages (ps: [
    ps.ytmusicapi
    ps.yt-dlp
  ]);
  id = "io.github.yappologistic.sung-next";
  buildRustPackage = rustPlatform.buildRustPackage.override {
    stdenv = if stdenv.hostPlatform.isLinux then stdenvAdapters.useMoldLinker stdenv else stdenv;
  };
in
buildRustPackage rec {
  pname = "sung";
  version = "1.0.1";
  src = fetchFromGitHub {
    owner = "yappologistic";
    repo = "Sung";
    tag = "v${version}";
    hash = "sha256-xCP8axafkGraKxtiaixoSvWpZluUS+KS7JFVblL+Kxk=";
  };
  cargoHash = "sha256-Q8rt2vzQwSqmcWc2DBeqlJSlHL73OEwFFfZbwnbTMDQ=";
  nativeBuildInputs = [
    cmake
    makeWrapper
    pkg-config
    rustPlatform.bindgenHook
  ];
  buildInputs = [
    alsa-lib
    aws-lc
    fontconfig
    pipewire
    libxkbcommon
    sqlite
  ];
  # cmake is only there for a dependency's build script.
  dontUseCmakeConfigure = true;
  cargoBuildFlags = [
    "-p"
    "sung-app"
  ];
  # Upstream's tests want a window and audio devices.
  doCheck = false;
  # `cargo xtask install` ships the sung-rs binary under this name.
  postInstall = ''
    mv $out/bin/sung-rs $out/bin/sung-next
    install -Dm644 packaging/${id}.desktop -t $out/share/applications
    install -Dm644 packaging/${id}.metainfo.xml -t $out/share/metainfo
    install -Dm644 packaging/${id}.svg -t $out/share/icons/hicolor/scalable/apps
    install -Dm644 packaging/${id}-symbolic.svg -t $out/share/icons/hicolor/symbolic/apps
    install -Dm644 packaging/${id}-48.png $out/share/icons/hicolor/48x48/apps/${id}.png
    install -Dm644 packaging/${id}-256.png $out/share/icons/hicolor/256x256/apps/${id}.png
  '';
  # The window system and graphics libraries are loaded at run time.
  postFixup = ''
    patchelf --add-rpath ${addDriverRunpath.driverLink}/lib:${
      lib.makeLibraryPath [
        vulkan-loader
        libGL
        wayland
        libxkbcommon
        libx11
        libxcursor
        libxi
        libxrandr
        libxcb
      ]
    } $out/bin/sung-next
    wrapProgram $out/bin/sung-next \
      --prefix PATH : ${
        lib.makeBinPath [
          python
          deno
          ffmpeg
        ]
      }
  '';
  meta = {
    description = "Native music player for YouTube Music, local files and music servers";
    homepage = "https://github.com/yappologistic/Sung";
    license = lib.licenses.mit;
    platforms = lib.platforms.linux;
    mainProgram = "sung-next";
  };
}
