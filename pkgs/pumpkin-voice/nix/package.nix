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
    owner = "hmdnnrmn";
    repo = "PumpkinVoice";
    rev = "a2ea7e74b38025e945b3096d4d5259228d87487d"; # tag 1.3.0
    hash = "sha256-TNDG7V1tbO/wmuKVzKCKGVRHcrjkc/gUp8jU5PzhjuA=";
  };
  # Release WASM imports an incompatible WIT interface despite the same 0.1
  # version number. Recompile against precisely the server's API and WIT files.
  source = runCommand "pumpkin-voice-pinned-api-source" {} ''
    cp -r ${upstream} $out
    chmod -R u+w $out
    substituteInPlace $out/Cargo.toml \
      --replace-fail 'pumpkin-plugin-api = "=0.3.0"' \
      'pumpkin-plugin-api = { path = "${pumpkin.src}/crates/pumpkin-plugin-api" }'
    cp ${../Cargo.lock} $out/Cargo.lock
  '';
in
  rustPlatform.buildRustPackage {
    pname = "pumpkin-voice";
    version = "1.3.0-pumpkin-0.3.1";
    src = source;
    cargoHash = "sha256-da7sqjZcUK0tkhK72Q8wUurwc+MB6QGviObOteUjv+w=";
    buildPhase = ''
      runHook preBuild
      cargo build --frozen --release --target wasm32-wasip3
      runHook postBuild
    '';
    doCheck = false; # Component needs Pumpkin's host imports; integration-tested there.
    installPhase = ''
      runHook preInstall
      install -Dm444 target/wasm32-wasip3/release/pumpkin_voice.wasm $out/pumpkin_voice.wasm
      runHook postInstall
    '';
    meta = {
      description = "Simple Voice Chat backend rebuilt for the pinned Pumpkin API";
      homepage = "https://github.com/hmdnnrmn/PumpkinVoice";
      license = lib.licenses.gpl3Only;
      platforms = lib.platforms.linux;
    };
  }
