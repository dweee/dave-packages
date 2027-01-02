{
  description = "Dave's portable third-party Nix packages";
  inputs = {
    llama-cpp-inkling = {
      url = "github:ggml-org/llama.cpp/29b52d398b294509746ec0a3f28948a3107c0213";
      flake = false;
    };
    nixpkgs.url = "github:nixos/nixpkgs/cdaea047fcab9e534ffff5011e32872ec500665d";
    nix-zed-extensions = {
      url = "github:SwornSystems/nix-zed-extensions/32545a259f5428f7c4a73d65482a4082f72f9944";
      flake = false;
    };
    mcp-nix = {
      url = "github:felixdorn/mcp-nix/d9cfbbf0cb80e1bb55c58b7bbbcab9040dddb560";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.pyproject-nix.follows = "pyproject-nix";
      inputs.uv2nix.follows = "uv2nix";
      inputs.pyproject-build-systems.follows = "pyproject-build-systems";
    };
    pyproject-nix = {
      url = "github:pyproject-nix/pyproject.nix/d43f0e74444c1f266c640fc49ce6ce6fb69d33c3";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    uv2nix = {
      url = "github:pyproject-nix/uv2nix/c361746c7d630d98b972378290547c8d35542a7a";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.pyproject-nix.follows = "pyproject-nix";
    };
    pyproject-build-systems = {
      url = "github:pyproject-nix/build-system-pkgs/bdbc5f8dd2ad6136bb2ccecb14f6ec343965b194";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.pyproject-nix.follows = "pyproject-nix";
      inputs.uv2nix.follows = "uv2nix";
    };
    openlogi-src = {
      url = "github:dweee/OpenLogi/3d1d89527919cb07b60ebc98a3a0df18e484d492";
      flake = false;
    };
    pitchnet = {
      url = "git+https://github.com/dweee/PitchNet.git?ref=master&rev=efe2b991b471aa3b00f1a4ae2bd33253016559a2&submodules=1";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    handy-src = {
      url = "github:cjpais/Handy/bd77b22ee33231114da09aff91b37810b9d0e955";
      flake = false;
    };
    # Preserve the toolchain used to build Handy 0.10.0.
    handy-nixpkgs.url = "github:NixOS/nixpkgs/40aa5a0e9ff16a78d4b5d5c39e72f0382cb44061";
    bun2nix = {
      url = "github:nix-community/bun2nix/c843f477b15f51151f8c6bcc886954699440a6e1";
      inputs.nixpkgs.follows = "handy-nixpkgs";
      # bun2nix 2.0.8 evaluates formatters for all listed systems.
      inputs.systems.url = "github:nix-systems/triplet/6de7bc09397911ce03636afbcf6118745ab2cda0";
    };
    # Preserve the upstream runner toolchain for reproducible cache outputs.
    virby.url = "github:quinneden/virby-nix-darwin/a52216470a97ef5970939acf697a00ec61beb0c6";
    mcp-nixos = {
      url = "github:utensils/mcp-nixos/e100dba6e3114d1bc7a304c6eaa676c19d94ba84";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    # Retain the packaging flake's Node/pnpm pin and fixed dependency hashes.
    nixos-jellyfin = {
      url = "github:matt1432/nixos-jellyfin/c93abed0d744ab1a5cd9369ced8e523b8108a9b8";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    rust-overlay = {
      url = "github:oxalica/rust-overlay/88bc42d9c5909c2ef279c8231f6f128805dae3a8";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    pumpkin-nixpkgs.url = "github:NixOS/nixpkgs/ae49e5fd710b7d3df8718ec382ed45b3afa5317b";
    audio = {
      url = "github:polygon/audio.nix/bccd94ebd0e122b9c5fb2b61e2c3c595fdfa09f6";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    nixos-avf = {
      url = "github:nix-community/nixos-avf/d0a62c3f64b45a39570fde31a3a490b214bf19ee";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    nix-cachyos-kernel.url = "github:xddxdd/nix-cachyos-kernel/73c09620860c58b860d58d54a8cf42c46c68ce89";
    darwin = {
      url = "github:nix-darwin/nix-darwin/01dde221faa09bec1d8a34520c7dfba645eacb13";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    kopuz = {
      url = "git+https://github.com/dweee/kopuz.git?ref=tested&rev=4880d085c8aa852c003690545ede5e258f488e4d";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    paneru = {
      url = "git+https://github.com/dweee/paneru.git?ref=tested&rev=93a67e5b2de998b7bda660b2d173de3464cfbc3e";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.nix-darwin.follows = "darwin";
    };
    # Match the standalone native workflow instead of overriding its toolchain.
    tabrix = {
      url = "git+https://github.com/dweee/tabrix.git?ref=tested&rev=a4c032978a917be03d5b3ea067fcfb6d1fd21603";
    };
    sonora = {
      url = "git+https://github.com/dweee/sonora.git?ref=flakey&rev=93b00ff28a8449fa410e2b978a75aea5469dee0b";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    rekordbox-mcp = {
      url = "git+https://github.com/dweee/rekordbox-mcp.git?ref=tested&rev=34bc1fb3679c27ecc5ccbefeb2991fa9b69bd2e9";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    kuna-src = {
      url = "github:Noelo-Lab/kuna/5e8f99d69ea16ba9064c5769cb9459dafd8e8de0";
      flake = false;
    };
    slskd-mcp = {
      url = "github:abl030/slskd-mcp/08e4373f41fddcceff8ea3240323e0c6258a373e";
      flake = false;
    };
    prowlarr-mcp = {
      url = "github:arr-mcps/prowlarr-mcp/7f7ead51f5184be9710f8ec7a921c69a651c1b41";
      flake = false;
    };
    ghidra-mcp = {
      url = "github:bethington/ghidra-mcp/34486bfd6dc3ef9479ed6ea265762ae29c12dae3";
      flake = false;
    };
    # Jellarr's own flake: consumers take its NixOS module from this same pin.
    jellarr = {
      url = "github:venkyr77/jellarr/de530bc0117eb4018598a67245e748623a6ce6dc";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    wiicompiled = {
      url = "git+https://github.com/patchzyy/Wiicompiled.git?ref=main&rev=8f0997b1de2a3d459a675395c36cfb3f33757040&submodules=1";
      flake = false;
    };
    hookshot-src = {
      url = "git+https://github.com/ItsNotRexed/Hookshot.git?ref=main&rev=38b90dfe70abcd9e9a9c09d17b70808c16f0153d";
      flake = false;
    };
    mkw-recomp-src = {
      url = "github:adriadam10/mkw-recomp/c0923754193632fb51a7bebc106b390f38069c22";
      flake = false;
    };
    # Swift and SwiftPM 6.2.4+ are required by Pared.
    pared-nixpkgs.url = "github:NixOS/nixpkgs/04906337b6d53e8bb0eaf0470ae9f070a4d4eb55";
    # Held: Pared 2.3.0 and later require Swift 6.4 and macOS 27, and hosts using
    # this catalogue still run macOS 26. No newer release supports macOS 26.
    pared = {
      url = "github:4evy/pared/26c34ec7df3d39924650b852e8d8aab57874e9ee";
      inputs.nixpkgs.follows = "pared-nixpkgs";
    };
    # Held at the 0.36.0-dev.17 release. pkgs/patchbay checks the built tool and modkit jars against
    # that release's RELEASE-MANIFEST.json, so a source move is only valid together with the newer
    # manifest's hashes, which only a full build can confirm. Move source and hashes together.
    patchbay-src = {
      url = "github:shaboogen-dev/Patchbay/2dd780331657a2ef41c326143e8c8a7c836c5cd4";
      flake = false;
    };
    rbxport = {
      url = "github:chrisle/rbxport/54a81211c634cdeb2b263f94e4947c443046d513";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    gdb-mcp = {
      url = "github:birdeclipse/gdb-mcp/8ea9afb62a94e3942e50ee5d850c7cad2c7df6b7";
      flake = false;
    };
    coreinject-src = {
      url = "github:Sumandora/CoreInject/5a7b38cdf70022c4f9536add89224323586d3034";
      flake = false;
    };
    # Omarchy for omarchy-omamobile: nixarchy's package recipes at its tag
    # v4.5.0-4 (not its flake or modules) and the Omarchy release they vendor.
    nixarchy-src = {
      url = "github:olafkfreund/nixarchy/199b3f69a41c695f2a7ab3cdb38b822b34b19748";
      flake = false;
    };
    omarchy-src = {
      url = "github:basecamp/omarchy/ac2690cd7be4f47e4a255f5e2e78d904d436b068";
      flake = false;
    };
    wizarr-src = {
      url = "github:wizarrrr/wizarr/v2026.12.2";
      flake = false;
    };
    # Held ROCm torch pin for stemlab-rocm: Hydra does not always finish torchWithRocm.
    stemlab-rocm-nixpkgs.url = "github:nixos/nixpkgs/23bf3288d87fd6d46b0f2ef6e7050b770839f5d6";
  };
  outputs =
    inputs@{ self, nixpkgs, ... }:
    # GitHub builders must never need the private fleet's source credentials.
    assert builtins.all (
      node: builtins.match ".*git[.]monke[.]fail.*" (node.locked.url or "") == null
    ) (builtins.attrValues (builtins.fromJSON (builtins.readFile ./flake.lock)).nodes);
    let
      platforms = builtins.fromJSON (builtins.readFile ./nix/platforms.json);
      systems = builtins.attrNames platforms;
      buildOnlyPackages = builtins.fromJSON (builtins.readFile ./nix/build-only-packages.json);
      cacheOnlyPlatforms = builtins.fromJSON (builtins.readFile ./nix/cache-only-platforms.json);
      packageOverlay = final: prev: import ./nix/package-set.nix { inherit inputs final prev; };
      overlay = nixpkgs.lib.composeManyExtensions [
        inputs.rust-overlay.overlays.default
        (import ./nix/xorg-compat.nix)
        packageOverlay
      ];
      # The modules choose from the catalog's own Horizon builds, so a host gets
      # the binary cache's outputs; pkgs.horizonPackages (the overlay) or
      # horizon.packageSet still override them.
      horizonModule =
        module:
        { lib, pkgs, ... }:
        {
          imports = [ module ];
          horizon.packageSet = lib.mkOverride 1100 (
            pkgs.horizonPackages or self.legacyPackages.${pkgs.stdenv.hostPlatform.system}.horizonPackages
          );
        };
      openlogiModule =
        module:
        { lib, pkgs, ... }:
        {
          imports = [ module ];
          programs.openlogi.package = lib.mkDefault self.packages.${pkgs.stdenv.hostPlatform.system}.openlogi;
        };
      handyModule =
        namespace: module:
        { lib, pkgs, ... }:
        {
          imports = [ module ];
          ${namespace}.handy.package = lib.mkDefault self.packages.${pkgs.stdenv.hostPlatform.system}.handy;
        };
      patchbayModule =
        module:
        { lib, pkgs, ... }:
        {
          imports = [ module ];
          programs.patchbay.package = lib.mkDefault (
            pkgs.patchbay or self.packages.${pkgs.stdenv.hostPlatform.system}.patchbay
          );
        };
      pitchnetModule =
        module:
        {
          config,
          lib,
          pkgs,
          ...
        }:
        let
          cfg = config.programs.pitchnet;
          system = pkgs.stdenv.hostPlatform.system;
        in
        {
          imports = [ module ];
          options.programs.pitchnet.gpuTargets = lib.mkOption {
            type = lib.types.listOf lib.types.str;
            default = [ ];
            example = [
              "gfx1102"
              "gfx1103"
            ];
            description = ''
              The AMD GPUs to keep ROCm kernels for when rocmSupport is on. Every
              other GPU's are left out, which saves several GiB. Empty keeps them all.
            '';
          };
          config.programs.pitchnet.package = lib.mkDefault (
            if cfg.rocmSupport && cfg.gpuTargets != [ ] then
              (pkgs.pitchnet-rocm-gfx1102-gfx1103
                or self.cacheOnlyPackages.${system}.pitchnet-rocm-gfx1102-gfx1103
              ).override
                { inherit (cfg) gpuTargets; }
            else if cfg.rocmSupport then
              (pkgs.pitchnet-rocm or self.cacheOnlyPackages.${system}.pitchnet-rocm)
            else
              (pkgs.pitchnet or self.packages.${system}.pitchnet)
          );
        };
      # Packages, Horizon modules and checks share the same pure package set.
      # A plain function would rebuild the bootstrap/fixed point on every call.
      pkgsBySystem = nixpkgs.lib.genAttrs systems (
        system:
        import nixpkgs {
          inherit system;
          config.allowUnfree = false;
          overlays = [ overlay ];
        }
      );
      pkgsFor = system: pkgsBySystem.${system};
    in
    {
      nixosModules.dj = import ./pkgs/dj/module.nix {
        inherit (self) packages;
        packageTarget = [
          "environment"
          "systemPackages"
        ];
        installUdevRules = true;
      };
      darwinModules.dj = import ./pkgs/dj/module.nix {
        inherit (self) packages;
        packageTarget = [
          "environment"
          "systemPackages"
        ];
      };
      homeManagerModules.dj = import ./pkgs/dj/module.nix {
        inherit (self) packages;
        packageTarget = [
          "home"
          "packages"
        ];
      };

      overlays.default = overlay;
      overlays.freebsd-desktop = import ./nix/freebsd-desktop.nix;
      overlays.freebsd-server = import ./nix/freebsd-server.nix;
      # Mopidy 4 and its extensions (nix/mopidy-4.nix), including mopidyPackages,
      # for consumers that build Mopidy environments from their own package set.
      overlays.mopidy-4 = import ./nix/mopidy-4.nix;
      # Finished builds without their dead files (nix/runtime-trims.nix): seerr,
      # mermaid-cli, vtsls, libreoffice and libreoffice-qt from the consumer's
      # own package set.
      overlays.runtime-trims = import ./nix/runtime-trims.nix;
      # Deliberately excluded from packages/checks and every public artifact matrix.
      # Only the trusted cache-only workflow evaluates these unfree closures.
      cacheOnlyPackages = nixpkgs.lib.genAttrs systems (
        system:
        let
          pkgs = import nixpkgs {
            inherit system;
            config = {
              allowUnfree = true;
              permittedInsecurePackages = [ "radicle-node-1.11.0" ];
            };
            overlays = [ overlay ];
          };
          definitions = import ./nix/cache-only-packages.nix { inherit inputs pkgs; };
        in
        nixpkgs.lib.genAttrs (cacheOnlyPlatforms.${system} or [ ]) (name: definitions.${name})
      );
      nixosModules.hookshot = import ./pkgs/hookshot/modules/nixos.nix self;
      homeManagerModules.hookshot = import ./pkgs/hookshot/modules/home-manager.nix self;
      darwinModules.hookshot = import ./pkgs/hookshot/modules/darwin.nix self;
      nixosModules.mkw-recomp = import ./pkgs/mkw-recomp/modules/nixos.nix self;
      homeManagerModules.mkw-recomp = import ./pkgs/mkw-recomp/modules/home-manager.nix self;
      darwinModules.mkw-recomp = import ./pkgs/mkw-recomp/modules/darwin.nix self;
      lib.trimCodexDesktop =
        pkgs: package: pkgs.callPackage ./pkgs/codex-desktop { codex-desktop = package; };
      lib.wiicompiled = import ./pkgs/wiicompiled/recipes.nix;
      nixosModules.wiicompiled = import ./pkgs/wiicompiled/module.nix {
        inherit overlay;
        publicPackages = self.packages;
      };
      homeManagerModules.wiicompiled = import ./pkgs/wiicompiled/hm-module.nix {
        inherit overlay;
        publicPackages = self.packages;
      };
      darwinModules.wiicompiled = import ./pkgs/wiicompiled/darwin-module.nix {
        inherit overlay;
        publicPackages = self.packages;
      };
      nixosModules.android-avf-kernel-patches = import ./nix/android-avf/kernel-patches.nix;
      # Horizon (pkgs/horizon/README.md): the launcher, the game and a server.
      nixosModules.horizon = horizonModule ./pkgs/horizon/modules/nixos.nix;
      darwinModules.horizon = horizonModule ./pkgs/horizon/modules/darwin.nix;
      homeManagerModules.horizon = horizonModule ./pkgs/horizon/modules/home-manager.nix;
      nixosModules.openlogi = {
        # The fork's module also starts the agent with the graphical session.
        # Only one module can declare programs.openlogi.enable and .package. Newer
        # OpenLogi sources (AprilNEA/OpenLogi#2587) leave both to nixpkgs' module
        # when it exists, so disable that one only for a source that does not.
        disabledModules = nixpkgs.lib.optional (
          !nixpkgs.lib.hasInfix "modulesPath" (
            builtins.readFile (inputs.openlogi-src + "/packaging/linux/nixos-module.nix")
          )
        ) "programs/openlogi.nix";
        imports = [ (openlogiModule (inputs.openlogi-src + "/packaging/linux/nixos-module.nix")) ];
      };
      darwinModules.openlogi = openlogiModule ./pkgs/openlogi/darwin.nix;
      nixosModules.handy = handyModule "programs" ./pkgs/handy/modules/nixos.nix;
      darwinModules.handy = handyModule "programs" ./pkgs/handy/modules/darwin.nix;
      homeManagerModules.handy = handyModule "services" ./pkgs/handy/modules/home-manager.nix;
      nixosModules.patchbay = patchbayModule ./pkgs/patchbay/modules/system.nix;
      # Omamobile's phone session on Omarchy and Hyprland (pkgs/omamobile/README.md).
      nixosModules.omarchy-mobile = import ./pkgs/omamobile/module.nix { inherit self; };
      darwinModules.patchbay = patchbayModule ./pkgs/patchbay/modules/system.nix;
      homeManagerModules.patchbay = patchbayModule ./pkgs/patchbay/modules/home-manager.nix;
      nixosModules.pitchnet = pitchnetModule inputs.pitchnet.nixosModules.default;
      homeManagerModules.pitchnet = pitchnetModule inputs.pitchnet.homeManagerModules.default;
      # Every Horizon channel and variant, built as `packages` are.
      legacyPackages = nixpkgs.lib.genAttrs systems (system: {
        inherit ((pkgsFor system)) horizonPackages;
      });

      packages = nixpkgs.lib.genAttrs systems (
        system:
        let
          pkgs = pkgsFor system;
        in
        nixpkgs.lib.genAttrs platforms.${system} (name: pkgs.${name})
      );
      checks = nixpkgs.lib.genAttrs systems (
        system:
        removeAttrs self.packages.${system} (buildOnlyPackages.${system} or [ ])
        // {
          freebsd-overlays = import ./nix/freebsd-overlays-check.nix { pkgs = pkgsFor system; };
          kuna-ghidra-headless = (pkgsFor system).callPackage ./pkgs/ghidra-kuna/smoke-test.nix { };
          rea-ghidra-headless = (pkgsFor system).callPackage ./pkgs/ghidra-kuna/smoke-test.nix {
            ghidra-kuna = (pkgsFor system).rea-kuna.ghidra-kuna;
            openjdk25 = (pkgsFor system).jdk25;
          };
        }
        // nixpkgs.lib.optionalAttrs (self.packages.${system} ? ladybird) {
          ladybird-sandbox-fontconfig = self.packages.${system}.ladybird.tests.sandbox-fontconfig;
        }
        // nixpkgs.lib.optionalAttrs (self.packages.${system} ? omarchy-omamobile) {
          omamobile-series = (pkgsFor system).callPackage ./pkgs/omamobile/series-check.nix { };
        }
        // nixpkgs.lib.optionalAttrs (self.packages.${system} ? hookshot) {
          hookshot-prerequisites = (pkgsFor system).callPackage ./pkgs/hookshot/checks.nix { };
        }
        // nixpkgs.lib.optionalAttrs (self.packages.${system} ? mkw-recomp) (
          import ./pkgs/mkw-recomp/checks.nix {
            inherit self nixpkgs;
            pkgs = pkgsFor system;
          }
        )
        // {
          pared-activation = (pkgsFor system).callPackage ./pkgs/pared/activation-check.nix {
            source = inputs.pared.outPath;
          };
        }
        // import ./pkgs/horizon/checks.nix {
          inherit self inputs system;
          pkgs = pkgsFor system;
        }
        // (
          let
            mcpStdioSmoke = (pkgsFor system).callPackage ./nix/mcp-stdio-smoke.nix { };
            available = name: self.packages.${system} ? ${name};
          in
          nixpkgs.lib.optionalAttrs (available "gdb-mcp") {
            gdb-mcp-stdio = mcpStdioSmoke {
              package = self.packages.${system}.gdb-mcp;
              tools = [
                "dbg_start"
                "dbg_terminate"
                "dbg_raw_command"
              ];
            };
          }
          // nixpkgs.lib.optionalAttrs (available "ghidra-mcp") {
            ghidra-mcp-compatibility = (pkgsFor system).callPackage ./pkgs/ghidra-mcp/compatibility-test.nix {
              extension = self.packages.${system}.ghidra-mcp.extension;
            };
            ghidra-mcp-stdio = mcpStdioSmoke {
              package = self.packages.${system}.ghidra-mcp;
              # Static tools only; schema tools need a running Ghidra.
              tools = [
                "connect_instance"
                "list_instances"
                "import_file"
              ];
            };
          }
        )
      );
      devShells.x86_64-linux.package-updates =
        let
          pkgs = pkgsFor "x86_64-linux";
        in
        pkgs.mkShell {
          packages = [
            pkgs.git
            pkgs.gh
            pkgs.python3
            pkgs.nix-update
            pkgs.nix-prefetch-git
            pkgs.yq-go
          ];
        };
      formatter = nixpkgs.lib.genAttrs systems (system: (pkgsFor system).nixfmt);
    };
}
