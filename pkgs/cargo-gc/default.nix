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
  # Nix's Cargo hook adds a config file above the test's temporary workspace.
  checkFlags = [
    "--skip=config::tests::cargo_reads_the_files_above_the_current_directory_then_its_home"
  ];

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
