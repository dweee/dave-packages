{
  lib,
  runCommand,
  fetchFromGitHub,
  makeRustPlatform,
  rust-bin,
  pumpkin,
  fetchurl,
  linkFarm,
  jdk17_headless,
  aws-lc,
  pkg-config,
}: let
  toolchain = rust-bin.stable."1.100.1".minimal.override {targets = ["wasm32-wasip2"];};
  rustPlatform = makeRustPlatform {
    cargo = toolchain;
    rustc = toolchain;
  };
  upstream = fetchFromGitHub {
    owner = "Pumpkin-MC";
    repo = "pumpkin-java-multiversion";
    rev = "da3e63172ac07efd97c4db89fed39d126bc031d6";
    hash = "sha256-FiHXQ8vA/fQqMtiXXJ8FyX0MWvVN4DZyPWGf2nnlh5E=";
  };
  # build.rs takes Minecraft registries from Mojang's server jars and, before
  # 1.19.4, from their data generator. Fetch them here; keys are its versions.
  serverJars = linkFarm "minecraft-server-jars" (
    lib.mapAttrsToList (version: jar: {
      name = "${version}.jar";
      path = fetchurl jar;
    }) (import ./server-jars.nix)
  );
  # The plugin and Pumpkin side by side, as Cargo.toml and build.rs expect.
  source = runCommand "pumpkin-java-multiversion-pinned-api-source" {} ''
    mkdir $out
    cp -r ${upstream} $out/plugin
    cp -r ${pumpkin.src} $out/Pumpkin
    chmod -R u+w $out
    cp ${../Cargo.lock} $out/plugin/Cargo.lock
  '';
in
  rustPlatform.buildRustPackage {
    pname = "pumpkin-java-multiversion";
    version = "0.1.0-unstable-2026-12-26-pumpkin-0.3.1";
    src = source;
    sourceRoot = "${source.name}/plugin";
    # pumpkin-data unpacks the datapack into Pumpkin's assets.
    postUnpack = "chmod -R u+w ${source.name}/Pumpkin";
    cargoHash = "sha256-Z0PwK0vV90y7IU63lyOigU2EGvDJpujfSJEgSo3rZys=";
    # build.rs links reqwest for the host; cargoSetupHook makes aws-lc-sys use
    # the system library.
    nativeBuildInputs = [pkg-config];
    buildInputs = [aws-lc];
    env = {
      RUST_MIN_STACK = "33554432";
      PUMPKIN_MINECRAFT_JAR_DIR = serverJars;
      PUMPKIN_JAVA = lib.getExe jdk17_headless;
      PUMPKIN_MINECRAFT_SERVER_JAR = pumpkin.serverJar;
      # Avoid expensive O3 optimization of the generated Minecraft data tables.
      CARGO_PROFILE_RELEASE_OPT_LEVEL = "1";
    };
    buildPhase = ''
      runHook preBuild
      cargo build --frozen --release --target wasm32-wasip2
      runHook postBuild
    '';
    doCheck = false; # Needs the Pumpkin WASM host; validated in an isolated server.
    installPhase = ''
      runHook preInstall
      install -Dm444 target/wasm32-wasip2/release/pumpkin_java_multiversion.wasm $out/pumpkin_java_multiversion.wasm
      runHook postInstall
    '';
    meta = {
      description = "Official Java protocol compatibility plugin for Pumpkin";
      homepage = "https://github.com/Pumpkin-MC/pumpkin-java-multiversion";
      license = with lib.licenses; [mit asl20];
      platforms = lib.platforms.linux;
    };
  }
