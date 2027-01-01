{
  lib,
  rustPlatform,
  fetchFromGitHub,
  pkg-config,
  openssl,
  sqlite,
  zstd,
  coreutils,
  cacert,
  python3,
  versionCheckHook,
}:
rustPlatform.buildRustPackage (finalAttrs: {
  pname = "tokscale";
  version = "4.28.0";

  __structuredAttrs = true;

  src = fetchFromGitHub {
    owner = "junhoyeo";
    repo = "tokscale";
    tag = "v${finalAttrs.version}";
    hash = "sha256-LJTJ2xLzeRURB7a7mv7c7dz/ikj+hx6sxrS85nL1Fk8=";
  };

  cargoHash = "sha256-rOmCQf/hZ0hVAMG6IfTGO1hatxj2q7KS45NyeDrC46k=";

  nativeBuildInputs = [pkg-config];
  # The pinned Cargo hook selects system zstd; zstd-sys requests --static.
  buildInputs = [openssl sqlite (zstd.override {enableStatic = true;})];

  env.OPENSSL_NO_VENDOR = true;

  # The tests expect sleep, cat and kill in /bin or /usr/bin, which the build
  # sandbox does not have, and write under HOME.
  postPatch = ''
    substituteInPlace crates/tokscale-cli/src/antigravity.rs \
      --replace-fail 'Command::new("sleep")' 'Command::new("${coreutils}/bin/sleep")'
    # The fake amp and security commands call these by their FHS paths.
    substituteInPlace crates/tokscale-cli/tests/amp_sync.rs \
      --replace-fail /bin/sleep ${coreutils}/bin/sleep \
      --replace-fail /bin/cat ${coreutils}/bin/cat
    substituteInPlace crates/tokscale-cli/tests/helpers/tui_startup_probe.py \
      --replace-fail /bin/sleep ${coreutils}/bin/sleep
    substituteInPlace crates/tokscale-cli/src/commands/usage/antigravity.rs \
      --replace-fail '"/usr/bin:/bin"' '"${coreutils}/bin:/bin"'
  '';
  preCheck = ''
    export HOME="$TMPDIR"
    export SSL_CERT_FILE=${cacert}/etc/ssl/certs/ca-bundle.crt
  '';

  checkFlags = [
    # Assert systemd unit paths that are not set up on darwin builders
    "--skip=commands::autosubmit::tests::systemd_spec_honors_xdg_config_home"
    "--skip=commands::autosubmit::tests::systemd_spec_uses_autosubmit_run"
    # Resolve the host timezone, which the build sandbox does not provide
    "--skip=test_auto_pinning_never_overwrites_a_settings_file_it_could_not_read"
    "--skip=test_auto_pinning_recovers_from_a_bucket_timezone_that_names_no_zone"
    "--skip=test_first_run_pins_the_host_timezone_without_changing_its_own_output"
    "--skip=test_graph_single_day_filter_uses_local_timezone_boundaries"
    "--skip=test_submit_dry_run_preserves_local_date_ahead_of_utc"
    "--skip=test_unpinned_first_scan_still_buckets_by_the_host_timezone"
    # Wall-clock-dependent TUI test that flakes in the build sandbox
    "--skip=usage_reset_button_renders_when_credit_available"
  ];

  # The macOS terminal tests drive the binary from a Python script.
  nativeCheckInputs = [python3];

  nativeInstallCheckInputs = [versionCheckHook];
  doInstallCheck = true;

  meta = {
    description = "Token usage and cost tracker for Claude Code, Codex, OpenCode and other agent CLIs";
    homepage = "https://tokscale.ai";
    changelog = "https://github.com/junhoyeo/tokscale/releases/tag/v${finalAttrs.version}";
    license = lib.licenses.mit;
    mainProgram = "tokscale";
  };
})
