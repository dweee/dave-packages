{
  inputs,
  pkgs,
}:
let
  inherit (pkgs) lib;
  system = pkgs.stdenv.hostPlatform.system;
  pkgsCudaPascal = import pkgs.path {
    inherit system;
    config = pkgs.config // {
      cudaSupport = true;
      cudaCapabilities = [ "6.1" ];
    };
  };
  cudaPackages = pkgsCudaPascal.cudaPackages_12_9;
  cudaPtxArch = lib.head cudaPackages.flags.virtualArches;
  pitchnet-rocm = pkgs.callPackage (inputs.pitchnet + "/nix/package.nix") { rocmSupport = true; };
in
{
  inherit (pkgs) veracrypt ffmpeg-full spotify fladder;
  veracrypt-console = pkgs.callPackage ../pkgs/veracrypt-console { };
  fladder-web = (pkgs.fladder.override { targetFlutterPlatform = "web"; }).overrideAttrs (old: {
    # nixpkgs rewrites <base href> to $out for file://; web servers serve at /.
    postInstall = (old.postInstall or "") + ''
      sed -i "s;base href=\"$out\";base href=\"/\";" "$out/index.html"
    '';
  });
  ffmpeg-full-rocm =
    (import pkgs.path {
      inherit system;
      config = {
        allowUnfree = true;
        rocmSupport = true;
      };
    }).ffmpeg-full;
  nvidia-580 = (pkgs.linuxPackagesFor pkgs.linux-cachyos-server).nvidiaPackages.legacy_580;
  keyguard = pkgs.callPackage ../pkgs/keyguard/package.nix {
    jetbrains = pkgs.jetbrains // {
      jdk-no-jcef-21 = pkgs.jetbrains-jdk-patched;
    };
  };
  inherit pitchnet-rocm;
  pitchnet-rocm-gfx1102-gfx1103 = pkgs.callPackage ../pkgs/pitchnet/rocm-scoped.nix {
    inherit pitchnet-rocm;
    gpuTargets = [
      "gfx1102"
      "gfx1103"
    ];
  };
  stemlab = pkgs.callPackage ../pkgs/stemlab { };
  stemlab-rocm = pkgs.callPackage ../pkgs/stemlab {
    rocmSupport = true;
    backendPython3 =
      (import inputs.stemlab-rocm-nixpkgs {
        inherit system;
        config.allowUnfree = true;
      }).python3;
  };
  retro-rewind-pack = pkgs.callPackage ../pkgs/retro-rewind-pack { };
  flaresolverr-go = pkgs.callPackage ../pkgs/flaresolverr-go { };
  radicle-desktop = pkgs.radicle-desktop.overrideAttrs (old: {
    checkPhase = builtins.replaceStrings [ "npm run test:unit\n" ] [
      "npm run test:unit -- --testTimeout=60000\n"
    ] old.checkPhase;
  });
  jellyfin-ffmpeg-cuda =
    (pkgs.callPackage "${inputs.nixos-jellyfin}/pkgs/jellyfin-ffmpeg" {
      fromCUDA = true;
      inherit cudaPackages;
      ffmpeg_8-full = pkgs.ffmpeg_8-full.override {
        inherit (pkgs) nv-codec-headers-12;
        withCudaNVCC = true;
      };
    }).overrideAttrs
      (old: {
        configureFlags = old.configureFlags ++ [
          "--nvccflags=-gencode=arch=${cudaPtxArch},code=${cudaPtxArch} -O2"
        ];
      });
}
