{
  lib,
  runCommand,
  fetchFromGitHub,
  makeRustPlatform,
  rust-bin,
  pumpkin,
}: let
  toolchain = rust-bin.stable."1.100.1".minimal.override {
    targets = ["wasm32-wasip3"];
  };
  rustPlatform = makeRustPlatform {
    cargo = toolchain;
    rustc = toolchain;
  };
  upstream = fetchFromGitHub {
    owner = "PingGai";
    repo = "Pumpkin-TPSBar";
    tag = "v0.5+0.3.0";
    hash = "sha256-ITEp8Yq5JSPvwq7/VunUOZ8noyUEYUF7z/ipGWrRzWA=";
  };
  # Upstream pins a different API revision. Compile against precisely the
  # server's API and WIT files; the 0.1 version alone does not ensure compatibility.
  source = runCommand "pumpkin-tpsbar-pinned-api-source" {} ''
    cp -r ${upstream} $out
    chmod -R u+w $out
    substituteInPlace $out/Cargo.toml \
      --replace-fail 'version = "0.3.0", git = "https://github.com/Pumpkin-MC/Pumpkin.git", rev = "6f6321a824462476d958f854b29c11bf005e6993", package = "pumpkin-plugin-api"' \
      'path = "${pumpkin.src}/crates/pumpkin-plugin-api"'
    cp ${../Cargo.lock} $out/Cargo.lock
  '';
in
  rustPlatform.buildRustPackage {
    pname = "pumpkin-tpsbar";
    version = "0.5.0-pumpkin-0.3.1";
    src = source;
    cargoHash = "sha256-26DP6TxAJcbbpQqjxjHKIaYVLYG6AFIjhqLmES2QjZ8=";
    buildPhase = ''
      runHook preBuild
      cargo build --frozen --release --target wasm32-wasip3
      runHook postBuild
    '';
    doCheck = false; # Component needs Pumpkin's host imports; integration-tested there.
    installPhase = ''
      runHook preInstall
      install -Dm444 target/wasm32-wasip3/release/tpsbar.wasm $out/tpsbar.wasm
      runHook postInstall
    '';
    meta = {
      description = "TPS/MSPT/ping BossBar rebuilt for the pinned Pumpkin API";
      homepage = "https://github.com/PingGai/Pumpkin-TPSBar";
      license = lib.licenses.asl20;
      platforms = lib.platforms.linux;
    };
  }
