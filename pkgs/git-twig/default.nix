{
  lib,
  stdenv,
  rustPlatform,
  fetchFromGitHub,
  git,
  versionCheckHook,
}:
rustPlatform.buildRustPackage {
  pname = "git-twig";
  version = "0.6.0";

  src = fetchFromGitHub {
    owner = "leostera";
    repo = "git-twig";
    rev = "458b7130b6f024e286d45f5687b3f9cd7a083d47";
    hash = "sha256-5S8GKjyvskp/UXn7sHE6oM0YPcA/VCyr6YM/0f2j6Hg=";
  };

  cargoHash = "sha256-0xfBc0LUaaBwnVVzkFd25B4uRdv6XsmGEKjzIVWCK3I=";
  cargoBuildFlags = [
    "-p"
    "git-twig"
  ];
  cargoTestFlags = [
    "-p"
    "git-twig"
  ];
  patches = lib.optionals stdenv.hostPlatform.isDarwin [ ./darwin-compaction-probe.patch ];

  postPatch = ''
    substituteInPlace crates/git-twig/tests/cases/staging_cleanup.rs \
      --replace-fail '"/bin/sh"' '"sh"' --replace-fail '"/bin/cat"' '"cat"'
  ''
  + lib.optionalString stdenv.hostPlatform.isDarwin ''
    # The affected tests need Darwin ACL, flags, and extended attribute tools.
    for fixture in adopt adopt_compact staging_cleanup; do
      substituteInPlace "crates/git-twig/tests/cases/$fixture.rs" \
        --replace-quiet 'command("chmod",' 'command("/bin/chmod",' \
        --replace-quiet 'command("ls",' 'command("/bin/ls",' \
        --replace-quiet 'command("xattr",' 'command("/usr/bin/xattr",' \
        --replace-quiet 'command("chflags",' 'command("/usr/bin/chflags",' \
        --replace-quiet 'command("touch",' 'command("/usr/bin/touch",'
    done
  '';

  # Linux sandbox build users cannot exercise setgid inheritance here.
  checkFlags = lib.optionals stdenv.hostPlatform.isLinux [
    "--skip=destination_setgid_directories_match_git"
  ];

  postInstall = ''
    install -Dm644 crates/git-twig/man/git-twig.1 "$out/share/man/man1/git-twig.1"
  '';

  nativeCheckInputs = [ git ];
  nativeInstallCheckInputs = [ versionCheckHook ];
  doInstallCheck = true;

  meta = {
    description = "Copy-on-write Git worktrees";
    homepage = "https://github.com/leostera/git-twig";
    license = lib.licenses.mit;
    mainProgram = "git-twig";
  };
}
