{
  lib,
  stdenv,
  rustPlatform,
  openlogi,
  source,
  sqlite,
  pkg-config,
  fetchgit,
  ps,
}:
let
  themes = fetchgit {
    url = "https://github.com/longbridge/gpui-kit";
    rev = "99576db58ec8103417c41a092e891b4022d24e7e";
    hash = "sha256-pynML4ywHoqD95/HYpBUDDUGtABYI48AtTAIab4EZug=";
  };
in
# Keep nixpkgs' Darwin bundle, runtime Metal shaders and Linux wrappers.
openlogi.overrideAttrs (old: {
  src = source;
  version =
    (builtins.fromTOML (builtins.readFile (source + "/Cargo.toml"))).workspace.package.version;
  cargoDeps = rustPlatform.importCargoLock {
    lockFile = source + "/Cargo.lock";
    outputHashes = {
      "appicon-0.1.0" = "sha256-XY8NS2qrpPbUXZ3xCPGjZbbT0tSVpapbcTbgA2H5+/I=";
      "gpui-tcc-0.1.1" = "sha256-UvEzrdEkW1G59WmQcBdFWmiYbPUiVC2vSkjIyuYCuco=";
      "gpui-kit-0.8.1" = themes.outputHash;
    };
  };
  # Options+ profile import uses rusqlite. Nix links the system library.
  buildInputs = (old.buildInputs or [ ]) ++ [ sqlite ];
  nativeBuildInputs = old.nativeBuildInputs ++ lib.optional stdenv.hostPlatform.isDarwin pkg-config;
  env = old.env // {
    LIBSQLITE3_SYS_USE_PKG_CONFIG = "1";
    OPENLOGI_THEMES_DIR = "${themes}/themes";
    RUST_MIN_STACK = "16777216";
    # The upstream single-unit fat LTO profile also applies to every
    # workspace test binary when buildRustPackage runs release checks.
    CARGO_PROFILE_RELEASE_LTO = "off";
    CARGO_PROFILE_RELEASE_CODEGEN_UNITS = "16";
    # Keep the GPUI desktop and its release test binary within runner memory.
    CARGO_PROFILE_RELEASE_OPT_LEVEL = "1";
  };
  # Compiling GPUI crates side by side exhausts a 16 GiB builder.
  preBuild =
    (old.preBuild or "")
    + lib.optionalString stdenv.hostPlatform.isLinux ''
      if [ "$NIX_BUILD_CORES" -gt 2 ]; then export NIX_BUILD_CORES=2; fi
    '';
  # The desktop crate's tests find elements by debug selectors, which GPUI only
  # records with debug assertions.
  cargoCheckType = "debug";
  preCheck = (old.preCheck or "") + ''
    export CARGO_PROFILE_DEV_DEBUG=0
  '';
  postPatch = ''
    grep -Fq 'longbridge/gpui-kit?tag=v0.8.1#${themes.rev}' Cargo.lock
    substituteInPlace .cargo/config.toml --replace-fail 'runner = ".cargo/run-macos.sh"' ""
  ''
  + lib.optionalString stdenv.hostPlatform.isDarwin ''
    substituteInPlace crates/openlogi-agent/src/binary_watch/relaunch.rs \
      --replace-fail '"/bin/ps"' '"${lib.getExe' ps "ps"}"'
  '';
  postInstall =
    (old.postInstall or "")
    + lib.optionalString stdenv.hostPlatform.isLinux ''
      mkdir -p "$out/share/kwin/scripts"
      cp -r crates/openlogi-hook/kwin-script/openlogi-frontmost "$out/share/kwin/scripts/"
      test -f "$out/share/kwin/scripts/openlogi-frontmost/contents/code/main.js"
    '';
  meta = old.meta // {
    homepage = "https://github.com/dweee/OpenLogi";
  };
})
