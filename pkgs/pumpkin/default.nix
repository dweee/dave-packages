# nixpkgs' recipe with an explicit source: its 0.3.0+26.4-26.70 package still
# fetches the 0.2.0+26.3-26.51 tag with that tag's hashes.
{
  aws-lc,
  cacert,
  fetchFromGitHub,
  fetchurl,
  pumpkin,
  rustPlatform,
  rustfmt,
}:
let
  version = "0.3.1+26.4.1-26.70";
  # pumpkin-data's build script takes the vanilla datapack from this jar, which
  # it cannot download in the sandbox. URL and hash follow upstream's flake.nix;
  # keep them in step with MC_VERSION in crates/pumpkin-data/build.rs.
  serverJar = fetchurl {
    url = "https://piston-data.mojang.com/v1/objects/20079a472e74225dc17f924ae69eb7710b372f58/server.jar";
    hash = "sha256-yp/2obJ+YD1KuzZg6wCIQBlnVHH4z+maT0ZZ0sef+pY=";
  };
in
pumpkin.overrideAttrs (
  finalAttrs: old: {
    inherit version;
    # cargoSetupHook makes aws-lc-sys use the system library.
    buildInputs = old.buildInputs ++ [ aws-lc ];
    # A test regenerates the packet bindings and formats them.
    nativeCheckInputs = (old.nativeCheckInputs or [ ]) ++ [ rustfmt ];
    env = old.env // {
      PUMPKIN_MINECRAFT_SERVER_JAR = serverJar;
    };
    passthru = old.passthru // {
      inherit serverJar;
    };
    src = fetchFromGitHub {
      owner = "Pumpkin-MC";
      repo = "Pumpkin";
      tag = "${version}";
      hash = "sha256-M9hWIvx4i0BT7/iZsa3BwtMryrRtH55RCXFMOPSGUWk=";
    };
    cargoDeps = rustPlatform.fetchCargoVendor {
      inherit (finalAttrs) src;
      name = "pumpkin-0.3.1-vendor";
      hash = "sha256-qC7hggbYEMBtUGpBsgEg0PrNCbTjtzOOu07tnd5rUTE=";
    };
    checkFlags = (old.checkFlags or [ ]) ++ [
      # These build a fixture for wasm32-wasip3, whose standard library this
      # toolchain lacks. The plugins are built for that target on their own.
      "--skip=async_handler_awaits_a_host_import_while_other_calls_proceed"
      "--skip=component_declares_the_mixed_v0_2_world"
      "--skip=sdk_helpers_and_registered_callbacks_run_in_a_component"
      # Checks right after a hot reload whether every plugin is back: failed on
      # one platform and passed on the other from the same source.
      "--skip=plugin::tests::hot_reloaded_owner_brings_back_a_child_depending_on_a_later_one"
    ];
    # Tests and the server build HTTPS clients, which need a certificate store.
    preCheck = (old.preCheck or "") + ''
      export SSL_CERT_FILE=${cacert}/etc/ssl/certs/ca-bundle.crt
    '';
    # nixpkgs once shipped an older source under a newer version. The server has
    # no --version and prints nothing without a terminal, so look in the binary.
    doInstallCheck = true;
    installCheckPhase = ''
      runHook preInstallCheck
      grep -qaF ${version} "$out/bin/pumpkin"
      runHook postInstallCheck
    '';
  }
)
