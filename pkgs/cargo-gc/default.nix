{
  lib,
  rustPlatform,
  fetchFromGitHub,
  cargo,
  rustc,
}:
rustPlatform.buildRustPackage {
  pname = "cargo-gc";
  version = "0.1.0";

  src = fetchFromGitHub {
    owner = "leostera";
    repo = "cargo-gc";
    rev = "378714d7c5a346cc0c4883b19350882ab906c843";
    hash = "sha256-phrFB4dyZJQ8YIIO+4qe0J6g+/81+x0UbEkavwBRpeA=";
  };

  cargoHash = "sha256-5a0Tydk3JhXvsJnVFpPiSPhZWLOM1ifi9/n3tIPnLRc=";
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
