{
  lib,
  runCommand,
  fetchFromGitHub,
  makeRustPlatform,
  rust-bin,
  pumpkin,
}: let
  toolchain = rust-bin.stable.latest.minimal.override {
    targets = ["wasm32-wasip2"];
  };
  rustPlatform = makeRustPlatform {
    cargo = toolchain;
    rustc = toolchain;
  };
  upstream = fetchFromGitHub {
    owner = "PingGai";
    repo = "Pumpkin-TPSBar";
    tag = "v0.3+0.2.1";
    hash = "sha256-kIVJ2ANYdKxJwDUzwEZeZ9Ww9ZWygeBOASp+y8UyrBc=";
  };
  # Upstream pins a different API revision. Compile against precisely the
  # server's API and WIT files; the 0.1 version alone does not ensure compatibility.
  source = runCommand "pumpkin-tpsbar-pinned-api-source" {} ''
    cp -r ${upstream} $out
    chmod -R u+w $out
    substituteInPlace $out/Cargo.toml \
      --replace-fail 'version = "0.2.0", git = "https://github.com/Pumpkin-MC/Pumpkin.git", rev = "224f9f8144ca53a8d0800acb87607d714196e2a6", package = "pumpkin-plugin-api"' \
      'path = "${pumpkin.src}/crates/pumpkin-plugin-api"'
    cp ${../Cargo.lock} $out/Cargo.lock
  '';
in
  rustPlatform.buildRustPackage {
    pname = "pumpkin-tpsbar";
    version = "0.3.0-pumpkin-0.2";
    src = source;
    cargoHash = "sha256-Qhj/QrF5cqoS5e4DOO4dN1R1RQe08f7TY+SwFx5gsiU=";
    buildPhase = ''
      runHook preBuild
      cargo build --frozen --release --target wasm32-wasip2
      runHook postBuild
    '';
    doCheck = false; # Component needs Pumpkin's host imports; integration-tested there.
    installPhase = ''
      runHook preInstall
      install -Dm444 target/wasm32-wasip2/release/tpsbar.wasm $out/tpsbar.wasm
      runHook postInstall
    '';
    meta = {
      description = "TPS/MSPT/ping BossBar rebuilt for the pinned Pumpkin API";
      homepage = "https://github.com/PingGai/Pumpkin-TPSBar";
      license = lib.licenses.asl20;
      platforms = lib.platforms.linux;
    };
  }
