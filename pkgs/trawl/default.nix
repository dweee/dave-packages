# Native TRAWL API (germondai/trawl). Bun workspace; Camoufox is a separate FOD zip.
# The layout and environment follow upstream's apps/api/Dockerfile.
# MITM proxy (:8192) is left off — the API listens on PORT (module default 8193).
{
  lib,
  stdenv,
  fetchFromGitHub,
  fetchurl,
  bun,
  cacert,
  buildGoModule,
  rustPlatform,
  ffmpeg-headless,
  makeWrapper,
  wrapGAppsHook3,
  autoPatchelfHook,
  gtk3,
  xvfb,
  callPackage,
  coreutils,
}: let
  version = "2.0.1";
  src = fetchFromGitHub {
    owner = "germondai";
    repo = "trawl";
    tag = "v${version}";
    hash = "sha256-JtdpgA658m6OUmShFb3LdcMwQnbBvY08MdWu+qtVS2w=";
  };

  camoufox-bin = callPackage ./camoufox-bin.nix {trawlSrc = src;};

  # The version tools/wafmeow/go.mod requires.
  wafmeowSrc = fetchFromGitHub {
    owner = "Lu1sDV";
    repo = "wafmeow";
    tag = "v3.1.0";
    hash = "sha256-eCUviZKUz8/hWsAvOx59uKhy56Wl0YM+Tx768W4LHJU=";
  };

  # Helper process that classifies WAF responses (WAFMEOW_PATH).
  wafmeow = buildGoModule {
    pname = "trawl-waf";
    inherit version src;
    sourceRoot = "${src.name}/tools/wafmeow";
    vendorHash = "sha256-fOmNnxzhnWGiSQcb8vCw7e5qcHJQz3WmXu2SetxUY4U=";
    env.CGO_ENABLED = 0;
    ldflags = ["-s" "-w"];
    # `go mod vendor` leaves out the module's data file, so take it from its source.
    postInstall = ''
      mv $out/bin/wafmeow $out/bin/trawl-waf
      cp ${wafmeowSrc}/cmd/wafmeow/resources/waf-fingerprints.json $out/bin/
    '';
  };

  # Native proof-of-work solver loaded through bun:ffi (POWSOLVE_LIB).
  powsolve = rustPlatform.buildRustPackage {
    pname = "powsolve";
    inherit version src;
    sourceRoot = "${src.name}/native/powsolve";
    cargoHash = "sha256-KITzJE4m35Bfc04HL9xLDF4LKkZUPUOEJjlgpfnzqrk=";
  };

  # The pinned fingerprint model that camoufox's fpgen-js would download.
  fpgenModel = fetchurl {
    name = "fpgen-model-release.zip";
    url = "https://github.com/scrapfly/fingerprint-generator/releases/download/model-2/2026/model-release.zip";
    hash = "sha256-ZTC4MizapOwEKSHI2aA2mg5uAmm6Y2wBpyA+Si8QmTY=";
  };

  # Network-only: bun install with scripts skipped so the FOD has no store refs
  # from compiled addons. better-sqlite3 is rebuilt in the main derivation.
  nodeModules = stdenv.mkDerivation {
    pname = "trawl-node-modules";
    inherit version src;

    nativeBuildInputs = [bun cacert];

    impureEnvVars = lib.fetchers.proxyImpureEnvVars;

    SSL_CERT_FILE = "${cacert}/etc/ssl/certs/ca-bundle.crt";
    NIX_SSL_CERT_FILE = "${cacert}/etc/ssl/certs/ca-bundle.crt";

    dontConfigure = true;
    dontFixup = true;
    dontPatchShebangs = true;

    outputHashAlgo = "sha256";
    outputHashMode = "recursive";
    outputHash =
      {
        # Frozen source/bun.lock, installed with the pinned Bun.
        x86_64-linux = "sha256-erjmCTiGrryjDGFh0qy4ho/tqucsPrWE+Y2n1jXIaC4=";
      }.${
        stdenv.hostPlatform.system
      } or (throw "trawl: bun node_modules FOD hash is only recorded for x86_64-linux");

    buildPhase = ''
      runHook preBuild
      export HOME=$TMPDIR
      export BUN_INSTALL_CACHE_DIR=$TMPDIR/bun-cache
      bun install --frozen-lockfile --filter '@trawl/api' --production --omit=dev --linker=hoisted --ignore-scripts
      runHook postBuild
    '';

    installPhase = ''
      runHook preInstall
      mkdir -p $out
      cp -a node_modules $out/
      # Workspaces may keep their own copies of a conflicting version.
      find apps packages -maxdepth 3 -type d -name node_modules -exec cp -a --parents {} $out/ \;
      # Keep the glibc x86-64 builds of the native addons only.
      rm -rf \
        $out/node_modules/impit-linux-arm64-* \
        $out/node_modules/impit-linux-x64-musl \
        $out/node_modules/impit-darwin-* \
        $out/node_modules/impit-win32-* \
        $out/node_modules/@node-wreq/darwin-* \
        $out/node_modules/@node-wreq/linux-arm64-* \
        $out/node_modules/@node-wreq/linux-x64-musl \
        $out/node_modules/@node-wreq/win32-*
      # Workspace links point outside this output; the main build recreates them.
      rm -rf $out/node_modules/@trawl
      find $out -xtype l -delete
      runHook postInstall
    '';
  };
in
  stdenv.mkDerivation {
    pname = "trawl";
    inherit version src;

    nativeBuildInputs = [
      bun
      makeWrapper
      wrapGAppsHook3
      autoPatchelfHook
    ];

    buildInputs = [
      gtk3
      stdenv.cc.cc.lib
    ];

    dontWrapGApps = true;
    dontConfigure = true;
    dontBuild = true;

    # Only patch native addons, not Camoufox (separate drv).
    autoPatchelfIgnoreMissingDeps = [
      "libcuda.so.1"
      "libc.musl-x86_64.so.1"
    ];

    installPhase = ''
      runHook preInstall

      mkdir -p $out/lib/trawl/{apps,packages} $out/bin $out/share/trawl
      cp package.json bun.lock $out/lib/trawl/
      cp -a packages/{types,config,telemetry,browser,tiers} $out/lib/trawl/packages/
      cp -a apps/api $out/lib/trawl/apps/
      cp -a ${nodeModules}/. $out/lib/trawl/
      chmod -R u+w $out/lib/trawl

      mkdir -p $out/lib/trawl/node_modules/@trawl
      for name in types config telemetry browser tiers; do
        ln -s ../../packages/$name $out/lib/trawl/node_modules/@trawl/$name
      done
      ln -s ../../apps/api $out/lib/trawl/node_modules/@trawl/api

      # Unpack and verify the model now, so that it can stay read-only.
      (
        cd $out/lib/trawl
        HOME=$TMPDIR bun -e '
          const {ensureModel} = await import("fpgen-js")
          await ensureModel({
            dir: process.env.out + "/share/trawl/fpgen",
            fetchImpl: async () => new Response(await Bun.file("${fpgenModel}").arrayBuffer()),
          })
        '
      )

      # camoufox reads its GeoIP database from the user cache: link the pinned
      # MaxMind City file there under the default source's name (same fields).
      makeShellWrapper ${lib.getExe bun} $out/bin/trawl \
        --run 'geoip="''${XDG_CACHE_HOME:-$HOME/.cache}/camoufox/geoip"' \
        --run '${coreutils}/bin/mkdir -p "$geoip/mmdb"' \
        --run '${coreutils}/bin/ln -sfn ${camoufox-bin}/GeoLite2-City.mmdb "$geoip/mmdb/geoip aio by daijro-combined.mmdb"' \
        --add-flags "run" \
        --add-flags "$out/lib/trawl/apps/api/src/index.ts" \
        --chdir "$out/lib/trawl" \
        --prefix PATH : ${lib.makeBinPath [bun xvfb ffmpeg-headless]} \
        --set CAMOUFOX_INSTALL_DIR ${camoufox-bin} \
        --set CAMOUFOX_EXECUTABLE_PATH ${camoufox-bin}/camoufox \
        --set CAMOUFOX_GEOIP_AUTO_UPDATE 0 \
        --set CAMOUFOX_FPGEN_DATA $out/share/trawl/fpgen \
        --set POWSOLVE_LIB ${powsolve}/lib/libpowsolve.so \
        --set WAFMEOW_PATH ${wafmeow}/bin/trawl-waf \
        --set BUN_DISABLE_CJS 1 \
        --set BUN_DEBUG 0 \
        --set BUN_DISABLE_SOURCEMAPS 1 \
        --set BUN_HTTP_KEEPALIVE 0 \
        --set BUN_AGENT_DISABLE 1 \
        --set BUN_INSPECT 0 \
        --set BUN_LOCKFILE_MIGRATION false \
        --set MIMALLOC_PURGE_DELAY 0 \
        --set NODE_NO_WARNINGS 1 \
        "''${gappsWrapperArgs[@]}"

      runHook postInstall
    '';

    passthru = {
      inherit camoufox-bin nodeModules wafmeow powsolve;
      srcRev = src.rev;
    };

    meta = {
      description = "Self-hosted scraping engine (FlareSolverr-compatible /v1)";
      homepage = "https://github.com/germondai/trawl";
      license = lib.licenses.agpl3Only;
      platforms = ["x86_64-linux"];
      mainProgram = "trawl";
    };
  }
