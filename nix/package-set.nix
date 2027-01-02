{
  inputs,
  final,
  prev,
}:
let
  inherit (prev) lib;
  system = prev.stdenv.hostPlatform.system;
  platforms = builtins.fromJSON (builtins.readFile ./platforms.json);
  fixes = import ./host-fixes.nix final prev;
  mopidy = import ./mopidy-4.nix final prev;
  wii = import ../pkgs/wiicompiled/packages.nix {
    inherit final;
    root = /. + builtins.unsafeDiscardStringContext inputs.wiicompiled.outPath;
  };
  avfSystem = inputs.nixpkgs.lib.nixosSystem {
    system = "aarch64-linux";
    modules = [
      inputs.nixos-avf.nixosModules.avf
      ./android-avf/kernel-patches.nix
    ];
  };
  cachyos = (prev.extend inputs.nix-cachyos-kernel.overlays.pinned).cachyosKernels;
  horizon = final.callPackage ../pkgs/horizon { };
  audioPackage =
    recipe: args:
    let
      path = "${inputs.audio}/${recipe}";
    in
    final.callPackage path (
      builtins.intersectAttrs (builtins.functionArgs (import path)) ({ pcre = final.pcre2; } // args)
    );
  hookshotVersion = (lib.importJSON "${inputs.hookshot-src}/.release-please-manifest.json").".";
  mkwVersion =
    lib.head (
      lib.concatMap (
        line:
        let
          match = builtins.match "## ([0-9][0-9.]*).*" line;
        in
        lib.optional (match != null) (lib.head match)
      ) (lib.splitString "\n" (builtins.readFile "${inputs.mkw-recomp-src}/CHANGELOG.md"))
    )
    + "-${inputs.mkw-recomp-src.shortRev}";
  macosDjApp = final.callPackage ../pkgs/dj/macos-app.nix { };
  rbxportVersion = (lib.importJSON "${inputs.rbxport}/src-tauri/tauri.conf.json").version;
  opendjVersion = "0.9.8";
  definitions = {
    baken = final.callPackage ../pkgs/dj/baken.nix { };
    mixxx =
      if prev.stdenv.hostPlatform.isDarwin then
        macosDjApp rec {
          pname = "mixxx";
          version = "2.5.6";
          url = "https://downloads.mixxx.org/releases/${version}/mixxx-${version}-macosarm.dmg";
          hash = "sha256-9yTNiwBIpglj8RaUrL/7JDionBz3MhF1WawwMfhIbic=";
          appName = "Mixxx";
          description = "Digital DJ mixing software";
          homepage = "https://mixxx.org";
          license = lib.licenses.gpl2Plus;
        }
      else
        prev.mixxx;
    opendj =
      if prev.stdenv.hostPlatform.isDarwin then
        macosDjApp rec {
          pname = "opendj";
          version = opendjVersion;
          url = "https://github.com/openwave-studio/opendj/releases/download/v${version}/openDJ-${version}-macos.zip";
          hash = "sha256-YPJLzpWeCu9TE5eYus+pDaRYGupyJPJlf2XfR3JWwxo=";
          appName = "openDJ";
          description = "Digital DJ mixing software with stems and library import";
          homepage = "https://github.com/openwave-studio/opendj";
          license = lib.licenses.gpl3Only;
        }
      else
        final.callPackage ../pkgs/dj/opendj-linux.nix { version = opendjVersion; };
    rbxport =
      if prev.stdenv.hostPlatform.isDarwin then
        macosDjApp rec {
          pname = "rbxport";
          version = rbxportVersion;
          url = "https://download.rbxport.com/rbxport-${version}-darwin-aarch64.dmg";
          hash = "sha256-xEZoruBAwi5YIf73V6hVh2tF3PKnZzVBaG3G57sPwOM=";
          appName = "rbxport";
          description = "Rekordbox-compatible export-mode library manager";
          homepage = "https://rbxport.com";
          license = lib.licenses.gpl2Plus;
        }
      else
        # A tagged flake can still pin the previous AppImage. Reuse its NixOS
        # launcher with the release artifact matching the source version.
        (inputs.rbxport.packages.${system}.default.override {
          appimage = final.fetchurl {
            url = "https://download.rbxport.com/rbxport-${rbxportVersion}-linux-x86_64.AppImage";
            hash = "sha256-5+meWv1RnQXbe4E2Siqc/QZx/BZGmA0lssicoFFXEwU=";
          };
        }).overrideAttrs
          { version = rbxportVersion; };

    inherit (fixes) remmina;
    inherit (prev) squeekboard;
    git-twig = final.callPackage ../pkgs/git-twig { };
    cargo-gc = final.callPackage ../pkgs/cargo-gc { };
    llama-cpp-inkling = import ../pkgs/llama-cpp-inkling {
      pkgs = prev;
      upstream = inputs.llama-cpp-inkling;
    };
    llama-cpp-inkling-vulkan = import ../pkgs/llama-cpp-inkling {
      pkgs = prev;
      upstream = inputs.llama-cpp-inkling;
      useVulkan = true;
    };
    hookshot = final.callPackage ../pkgs/hookshot {
      src = inputs.hookshot-src;
      version = hookshotVersion;
      rev = inputs.hookshot-src.shortRev;
    };
    hookshot-windows = final.callPackage ../pkgs/hookshot/windows.nix {
      src = inputs.hookshot-src;
      version = hookshotVersion;
      rev = inputs.hookshot-src.shortRev;
    };
    mkw-recomp = final.callPackage ../pkgs/mkw-recomp {
      src = inputs.mkw-recomp-src;
      version = mkwVersion;
      inherit (final.llvmPackages) stdenv;
    };
    mkw-recomp-windows = final.callPackage ../pkgs/mkw-recomp/windows.nix {
      src = inputs.mkw-recomp-src;
      version = mkwVersion;
    };
    virby-vm-runner = inputs.virby.packages.${system}.vm-runner;
    ha-mcp = prev.callPackage ../pkgs/ha-mcp { inherit (prev) ha-mcp; };
    ladybird = prev.callPackage ../pkgs/ladybird { inherit (prev) ladybird; };
    linkwarden = prev.callPackage ../pkgs/linkwarden { inherit (prev) linkwarden; };
    atuin = prev.callPackage ../pkgs/atuin { inherit (prev) atuin; };
    glances = prev.callPackage ../pkgs/glances { inherit (prev) glances; };
    pared = (inputs.pared.packages.${system}.pared).overrideAttrs (old: {
      patches = (old.patches or [ ]) ++ [ ../pkgs/pared/gui-state-test.patch ];
      preCheck = (old.preCheck or "") + ''
        swiftc -typecheck Sources/Pared/gui/components/components.swift Tests/gui-state/gui-state.swift
      '';
    });
    patchbay = final.callPackage ../pkgs/patchbay { source = inputs.patchbay-src.outPath; };
    handy =
      let
        handyPkgs = import inputs.handy-nixpkgs {
          inherit system;
          overlays = [ inputs.bun2nix.overlays.default ];
        };
      in
      handyPkgs.callPackage ../pkgs/handy { source = inputs.handy-src.outPath; };
    mcp-nixos = import ../pkgs/mcp-nixos {
      pkgs = final;
      upstream = inputs.mcp-nixos;
    };
    # nixpkgs removed `pcre`; the audio.nix recipes take it as an argument until
    # they drop it (chow-phaser already has), so pass pcre2 only to the recipes
    # that still declare it. Passing an argument a recipe lacks is an error.
    chow-phaser = audioPackage "chow/chow-phaser.nix" { };
    chow-centaur = final.callPackage "${inputs.audio}/chow/chow-centaur.nix" { };
    chow-kick =
      (audioPackage "chow/chow-kick.nix" { gtk2-x11 = null; }).overrideAttrs
        (old: {
          patches = (old.patches or [ ]) ++ [ ../pkgs/chow/rectangle-dimensions.patch ];
          # The pinned chowdsp_wdf subproject still declares CMake 3.1 policies.
          cmakeFlags = (old.cmakeFlags or [ ]) ++ [ "-DCMAKE_POLICY_VERSION_MINIMUM=3.5" ];
        });
    chow-tape-model =
      (audioPackage "chow/chow-tape-model.nix" { }).overrideAttrs
        (old: {
          # The bundled RTNeural still declares CMake 3.1 policies.
          cmakeFlags = (old.cmakeFlags or [ ]) ++ [ "-DCMAKE_POLICY_VERSION_MINIMUM=3.5" ];
          # Backport JUCE ce8aff22c31c4d932a8414bc6f6185381dc970db for std::exchange.
          postPatch = (old.postPatch or "") + ''
            substituteInPlace modules/JUCE/modules/juce_core/system/juce_StandardHeader.h \
              --replace-fail '#include <unordered_set>' $'#include <unordered_set>\n#include <utility>'
          '';
        });
    chow-multitool =
      (audioPackage "chow/chow-multitool.nix" { }).overrideAttrs
        (old: {
          patches = (old.patches or [ ]) ++ [ ../pkgs/chow/rectangle-dimensions.patch ];
          cmakeFlags = (old.cmakeFlags or [ ]) ++ [ "-DCMAKE_POLICY_VERSION_MINIMUM=3.5" ];
        });
    papu = audioPackage "vst/papu.nix" { };
    paulxstretch = audioPackage "vst/paulxstretch.nix" { };

    inherit (fixes) redlib dorion rustdesk-flutter;
    jellarr = final.callPackage ../pkgs/jellarr { src = inputs.jellarr; };
    gpu-screen-recorder-ui = prev.gpu-screen-recorder-ui.overrideAttrs (
      import ../pkgs/gpu-screen-recorder-ui { inherit (final) dbus lib; }
    );
    jetbrains-jdk-patched = prev.jetbrains.jdk-no-jcef-21.overrideAttrs (old: {
      patches = (old.patches or [ ]) ++ [ ../pkgs/keyguard/jdk-8312488-jpackage-exit-crash.patch ];
      # nixpkgs cdaea047 passes its own vendor and version flags to every JDK.
      # They override JetBrains' values, so the runtime reports vendor "NixOS"
      # and the wrong version, and Gradle no longer accepts it as a JetBrains
      # toolchain. The brackets in "(NixOS)" also break JetBrains' script.
      # Drop them; the version check still needs a vendor string it can match.
      preBuild = (old.preBuild or "") + ''
        configureFlags+=("--with-jobs=''${NIX_BUILD_CORES}")
      '' + prev.lib.optionalString (builtins.elem "--with-vendor-version-string=(NixOS)" (old.configureFlags or [ ])) ''
        keptFlags=()
        for flag in "''${configureFlags[@]}"; do
          case "$flag" in
            --with-vendor-*|--with-version-string=*) ;;
            *) keptFlags+=("$flag") ;;
          esac
        done
        configureFlags=("''${keptFlags[@]}" '--with-vendor-version-string="nix/JBR-${old.version}"')
      '';
    });
    homeassistant-base = prev.home-assistant.overrideAttrs (_: {
      doInstallCheck = false;
    });
    homeassistant = import ../pkgs/homeassistant/package.nix { pkgs = prev; };
    # Publish build tools separately from the extensions that use them.
    zed-rust-toolchain = final.cargo-auditable-cargo-wrapper.override {
      cargo = final.rust-bin.stable.latest.minimal.override {
        targets = [ "wasm32-wasip2" ];
      };
    };
    wasi-sdk = prev.callPackage ../pkgs/wasi-sdk { };
    mcp-nix = inputs.mcp-nix.packages.${system}.default;
    zed-nix-extension = import ../pkgs/zed-nix-extension {
      pkgs = final;
      inherit inputs;
    };
    tauon = final.callPackage ../pkgs/tauon-darwin.nix { };
    splayer-next = final.callPackage ../pkgs/splayer-next-darwin { };
    spotatui = final.callPackage ../pkgs/spotatui { };
    jellyfin-web = inputs.nixos-jellyfin.packages.${system}.jellyfin-web.override {
      forceEnableBackdrops = true;
      forceDisablePreferFmp4 = true;
    };
    caddy-custom = (prev.caddy.withPlugins {
      plugins = [
        "github.com/caddyserver/transform-encoder@v0.0.0-20261214190648-aa38ba9fac31"
        "github.com/caddy-dns/porkbun@v0.3.1"
        "github.com/mholt/caddy-webdav@v0.0.0-20260127042217-fa2f366b0d75"
        "github.com/caddy-dns/njalla@v1.0.0"
        "github.com/tailscale/caddy-tailscale@v0.0.0-20261209051128-6aee672bb174"
        "github.com/caddyserver/cache-handler@v0.17.0"
        "github.com/darkweak/storages/simplefs/caddy@v0.0.23"
      ];
      hash = "sha256-y/iPEDbw5dd3UKaEgkdgbPsRvCENqxSK0cm+BMP0ahw=";
    }).overrideAttrs (old: {
      # xcaddy writes the exact Go version into go.mod, which changed the hash above
      # with every Go patch release. Write the highest version that a module asks for,
      # or this Go's first patch release if that is newer.
      src = old.src.overrideAttrs (src: {
        installPhase = ''
          (
            cd buildenv*
            have=${prev.caddy.go.version}
            need=$(sed -nE 's/^## (explicit; )?go //p' vendor/modules.txt | sort -V | tail -n 1)
            if [ -z "$need" ] || [ "$(printf '%s\n' "$need" "$have" | sort -V | tail -n 1)" != "$have" ]; then
              echo "vendored modules ask for Go '$need', but the toolchain is $have" >&2
              exit 1
            fi
            go mod edit -go="$(printf '%s\n' "$need" ${prev.lib.versions.majorMinor prev.caddy.go.version}.0 | sort -V | tail -n 1)"
          )
        '' + src.installPhase;
      });
    });
    lightning-matrix-client = final.qt6.callPackage ../pkgs/lightning { };
    matrix-tuwunel = final.callPackage ../pkgs/matrix-tuwunel {
      inherit (prev) matrix-tuwunel;
    };
    mlx-audio-separator = final.callPackage ../pkgs/mlx-audio-separator { };
    pumpkin =
      let
        pumpkinPkgs = inputs.pumpkin-nixpkgs.legacyPackages.${system};
      in
      (final.callPackage ../pkgs/pumpkin {
        inherit (pumpkinPkgs) aws-lc cacert pumpkin rustPlatform rustfmt;
      }).overrideAttrs (old: {
        nativeBuildInputs = (old.nativeBuildInputs or [ ]) ++ [ pumpkinPkgs.pkg-config ];
        # zstd-sys probes the system library with pkg-config's static mode.
        buildInputs = (old.buildInputs or [ ]) ++ [
          (pumpkinPkgs.zstd.override { enableStatic = true; })
        ];
        # Rust 1.99 needs more compiler stack for Pumpkin's generated registry data.
        env = (old.env or { }) // {
          RUST_MIN_STACK = "33554432";
        };
      });
    pumpkin-voice = final.callPackage ../pkgs/pumpkin-voice/nix/package.nix { };
    pumpkin-tpsbar = final.callPackage ../pkgs/pumpkin-tpsbar/nix/package.nix { };
    pumpkin-java-multiversion = final.callPackage ../pkgs/pumpkin-java-multiversion/nix/package.nix { };
    linux-android-avf = avfSystem.config.boot.kernelPackages.kernel;
    linux-cachyos-server = cachyos.linuxPackages-cachyos-server.kernel;
    inherit (wii)
      wiicompiled-native-prebuilt
      wiicompiled-translator
      wiicompiled-setup
      ;
    wiicompiled-setup-unwrapped = wii.wiicompiled-setup.setupUnwrapped;

    kopuz = inputs.kopuz.packages.${system}.kopuz;
    sonora = inputs.sonora.packages.${system}.sonora;
    applesauce = final.callPackage ../pkgs/applesauce { };
    apfs-dedupe = final.callPackage ../pkgs/apfs-dedupe { };
    spank = final.callPackage ../pkgs/spank { };
    tokscale = final.callPackage ../pkgs/tokscale { };
    wheelwizard = final.callPackage ../pkgs/wheelwizard { };
    retro-rewind-pack = final.callPackage ../pkgs/retro-rewind-pack { };
    blackglass = final.callPackage ../pkgs/blackglass { };
    cursaves = final.callPackage ../pkgs/cursaves { };
    bitwig-theme-editor = final.callPackage ../pkgs/bitwig-theme-editor { };
    pyrekordbox = final.python3Packages.callPackage ../pkgs/pyrekordbox { };
    mermaid-filter = final.callPackage ../pkgs/mermaid-filter { };
    inherit (import ./runtime-trims.nix final prev) seerr mermaid-cli vtsls;
    infrared = final.callPackage ../pkgs/infrared { };
    eel-extension = final.callPackage ../pkgs/eel-extension { };
    slopbro = final.callPackage ../pkgs/slopbro { };
    lg-webos-dashboard = final.callPackage ../pkgs/lg-webos-mqtt { };
    byparr = final.callPackage ../pkgs/byparr { };
    openlogi = prev.callPackage ../pkgs/openlogi {
      inherit (prev) openlogi;
      source = inputs.openlogi-src.outPath;
    };
    openghub = final.callPackage ../pkgs/openghub { };
    yaas = final.callPackage ../pkgs/yaas { };
    trawl = final.callPackage ../pkgs/trawl { };
    sof-tplg-adl-rt1019 = final.callPackage ../pkgs/sof-tplg-adl-rt1019 { };
    sable-desktop = final.callPackage ../pkgs/sable-desktop { };
    sable-desktop-legacy = final.callPackage ../pkgs/sable-desktop-legacy { };
    qobuzify = final.callPackage ../pkgs/qobuzify { };
    codexbar-cli = final.callPackage ../pkgs/codexbar/cli.nix { };
    codexbar-plasmoid = final.callPackage ../pkgs/codexbar/plasmoid.nix { };
    ha-hub-plasmoid = final.callPackage ../pkgs/ha-plasmoids/ha-hub.nix { };
    home-assistant-plasmoid = final.callPackage ../pkgs/ha-plasmoids/home-assistant-plasmoid.nix { };
    plasma-homeassistant = final.callPackage ../pkgs/ha-plasmoids/plasma-homeassistant.nix { };
    photogimp = final.callPackage ../pkgs/photogimp { };
    modcheck = final.callPackage ../pkgs/mcsr/modcheck.nix { };
    paceman-tracker = final.callPackage ../pkgs/mcsr/paceman.nix { };
    waywall = prev.callPackage ../pkgs/mcsr/waywall.nix { inherit (prev) waywall; };
    cartographer = final.callPackage ../pkgs/cartographer {
      inherit (final.linuxPackages) kernel;
      kernelModuleMakeFlags = final.linuxPackages.kernelModuleMakeFlags;
    };
    slskd-mcp = final.callPackage ../pkgs/slskd-mcp {
      pythonPackages = import ../pkgs/mcp-nixos/python.nix {
        pkgs = final;
        upstream = inputs.mcp-nixos;
      };
      src = inputs.slskd-mcp;
    };
    prowlarr-mcp = final.callPackage ../pkgs/prowlarr-mcp {
      pythonPackages = import ../pkgs/mcp-nixos/python.nix {
        pkgs = final;
        upstream = inputs.mcp-nixos;
      };
      src = inputs.prowlarr-mcp;
    };
    ghidra-mcp = final.callPackage ../pkgs/ghidra-mcp { src = inputs.ghidra-mcp; };
    kuna = final.callPackage ../pkgs/kuna { src = inputs.kuna-src.outPath; };
    rea = final.callPackage ../pkgs/rea { };
    ghidra-kuna = final.callPackage ../pkgs/ghidra-kuna { };
    rea-kuna = final.callPackage ../pkgs/rea-kuna { };
    zword = final.callPackage ../pkgs/zword { };
    gdb-mcp = final.callPackage ../pkgs/gdb-mcp { src = inputs.gdb-mcp; };
    corecli = final.callPackage ../pkgs/corecli { src = inputs.coreinject-src; };
    # Omamobile on NixOS (pkgs/omamobile/README.md).
    omamobile-shell = final.callPackage ../pkgs/omamobile/shell.nix { };
    omamobile-owl-widgets = final.callPackage ../pkgs/omamobile/owl-widgets.nix { };
    hyprland-omamobile = final.callPackage ../pkgs/omamobile/hyprland.nix { };
    omarchy-omamobile = final.callPackage ../pkgs/omamobile/omarchy.nix {
      omarchy = final.callPackage ../pkgs/omamobile/nixarchy-omarchy.nix {
        hyprland = final.hyprland-omamobile;
        nixarchySource = inputs.nixarchy-src;
        omarchySource = inputs.omarchy-src;
      };
    };
    rekordbox-mcp = inputs.rekordbox-mcp.packages.${system}.rekordbox-mcp;
    pitchnet = final.callPackage (inputs.pitchnet + "/nix/package.nix") (
      lib.optionalAttrs final.stdenv.hostPlatform.isDarwin {
        # microsoft-gsl's tests fail under Darwin Clang's -Werror,-Wlifetime-safety-intra-tu-suggestions.
        onnxruntime = final.onnxruntime.override {
          microsoft-gsl = final.microsoft-gsl.overrideAttrs (_: {
            cmakeFlags = [ "-DGSL_TEST:BOOL=FALSE" ];
            doCheck = false;
          });
        };
      }
    );
    paneru = inputs.paneru.packages.${system}.paneru;
    paneru-lua = inputs.paneru.packages.${system}.paneru-lua;
    tabrix = inputs.tabrix.packages.${system}.tabrix;
    tabrix-extension = inputs.tabrix.packages.${system}.tabrix-extension;
    sung = final.callPackage ../pkgs/sung { };
    wizarr = final.callPackage ../pkgs/wizarr {
      inherit (inputs) uv2nix pyproject-nix pyproject-build-systems;
      src = inputs.wizarr-src;
    };
  }
  // horizon.packages;
in
lib.genAttrs (platforms.${system} or [ ]) (
  name:
  if builtins.hasAttr name definitions then
    definitions.${name}
  else if builtins.hasAttr name mopidy then
    mopidy.${name}
  else
    prev.${name}
)

// {
  # Every channel and variant, for the Horizon modules (pkgs/horizon/modules).
  horizonPackages = horizon;
}
# Not exported; Home Assistant's Python set takes it. aiohttp-sse's tests turn
# pytest-asyncio 1.5's warning about this unset option into an error before any of
# them runs (nixpkgs cdaea047).
// {
  pythonPackagesExtensions = prev.pythonPackagesExtensions ++ [
    (_: pyPrev: {
      aiohttp-sse =
        if lib.versionAtLeast pyPrev.pytest-asyncio.version "1.5" then
          pyPrev.aiohttp-sse.overridePythonAttrs (old: {
            pytestFlags = (old.pytestFlags or [ ]) ++ [
              "--override-ini=asyncio_default_fixture_loop_scope=function"
            ];
          })
        else
          pyPrev.aiohttp-sse;
    })
  ];
}
# The baked game stays outside public packages, checks and CI.
// lib.optionalAttrs (builtins.hasAttr system platforms) {
  inherit (wii) wiicompiled;
}
// lib.optionalAttrs prev.stdenv.hostPlatform.isDarwin {
  inherit (fixes) spotify fastfetch;
}
