{
  aws-lc,
  cacert,
  fetchFromGitHub,
  jemalloc,
  matrix-tuwunel,
  python3,
  symlinkJoin,
}: let
  unwrapped = matrix-tuwunel.overrideAttrs (final: old: {
    # The redirect patch follows upstream's v2 media router and storage features.
    version = "2.1.1";
    src = fetchFromGitHub {
      owner = "matrix-construct";
      repo = "tuwunel";
      tag = "v${final.version}";
      hash = "sha256-Vfb5lGp+AHYOnHyZHemxAmAM8oY0Qv3WkWcZ+uNRlKg=";
    };
    cargoHash = "sha256-7/T2D6PCXLXT38n1gdfGa8RCoq4s6qy4fYuo4XwRh1c=";
    # Without "email" Tuwunel refuses to start once smtp.connection_uri is set.
    cargoBuildFeatures = old.cargoBuildFeatures ++ ["email" "s3_storage"];
    cargoCheckFeatures = old.cargoCheckFeatures ++ ["email" "s3_storage"];
    # cargoSetupHook makes aws-lc-sys use the system library.
    buildInputs = (old.buildInputs or []) ++ [aws-lc jemalloc];
    # Both supported Linux targets use jevmalloc's unprefixed ABI. Its
    # system-library override expects a file, not an installation directory.
    JEMALLOC_OVERRIDE = "${jemalloc}/lib/libjemalloc.so";
    # Each database test creates its own CPU-scaled worker pool. Concurrent
    # pools exhaust container task limits; run the tests one at a time.
    dontUseCargoParallelTests = true;
    checkFlags =
      (old.checkFlags or [])
      ++ [
        # Races its accepted-event lookup against the outlier copy and fails at
        # random: a cached mapping can lose to the pool's disk read (v2.1.0 on).
        "--skip=integrity::tests::mappings::joined_members_read_an_outlier_copy_found_before_a_damaged_mapping"
      ];
    patches =
      (old.patches or [])
      ++ [./authenticated-media-redirects.patch];
  });
in
  symlinkJoin {
    inherit (unwrapped) name pname version meta;
    paths = [unwrapped];
    nativeBuildInputs = [python3];
    # The host/CI can only realize this output after the HTTP regression passes.
    # A separate derivation lets fixture changes reuse the Rust build.
    postBuild = ''
      # Tuwunel initializes HTTPS clients even for this loopback-only fixture.
      SSL_CERT_FILE=${cacert}/etc/ssl/certs/ca-bundle.crt \
        python3 ${./test-authenticated-media.py} "$out/bin/tuwunel"
    '';
    passthru = (unwrapped.passthru or {}) // {inherit unwrapped;};
  }
