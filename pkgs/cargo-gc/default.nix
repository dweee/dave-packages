{
  lib,
  rustPlatform,
  fetchFromGitHub,
  cargo,
  rustc,
}:
rustPlatform.buildRustPackage {
  pname = "cargo-gc";
  version = "0.2.0";

  src = fetchFromGitHub {
    owner = "leostera";
    repo = "cargo-gc";
    tag = "v0.2";
    hash = "sha256-4aojN1tzzj4bRm+SgMIw5BtJ32PDSbdpJbNMFCzeSQQ=";
  };

  cargoHash = "sha256-OTm+31X5nPWkskcJYh1CzZrHhpZR+X+XwyALM1cxD6I=";
  cargoBuildFlags = [
    "-p"
    "cargo-gc"
  ];
  cargoTestFlags = [
    "-p"
    "cargo-gc"
  ];
  postPatch = ''
    # The fixtures assume Cargo's default target/debug layout.
    substituteInPlace crates/cargo-gc/tests/cargo_gc.rs \
      --replace-fail '.env_remove("CARGO_BUILD_BUILD_DIR")' \
        '.env_remove("CARGO_BUILD_BUILD_DIR").env_remove("CARGO_BUILD_TARGET")'

    # Test the fixture's configuration order independently of the build home.
    substituteInPlace crates/cargo-gc/src/config.rs \
      --replace-fail 'files(&member, Some(&home)),' \
        'files(&member, Some(&home)).into_iter().filter(|path| path.starts_with(&root)).collect::<Vec<_>>(),' \
      --replace-fail 'files(&member, Some(&root.join(".cargo"))).len()' \
        'files(&member, Some(&root.join(".cargo"))).iter().filter(|path| path.starts_with(&root)).count()'
  '';

  nativeCheckInputs = [
    cargo
    rustc
  ];

  meta = {
    description = "Generational garbage collection for Cargo build artifacts";
    homepage = "https://github.com/leostera/cargo-gc";
    license = lib.licenses.mit;
    mainProgram = "cargo-gc";
  };
}
