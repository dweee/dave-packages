# The finished ROCm PitchNet, using a runtime with kernels for gpuTargets only.
{
  lib,
  stdenv,
  callPackage,
  pitchnet-rocm,
  gpuTargets,
}: let
  onnxruntime = lib.findFirst (input: lib.getName input == "onnxruntime") (throw "pitchnet-rocm has no onnxruntime") pitchnet-rocm.buildInputs;
  # Sorted, so the same GPUs in another order are the same package.
  targets = lib.unique (lib.naturalSort gpuTargets);
  runtime = callPackage ./rocm-runtime.nix {
    # The build input is the dev output.
    onnxruntime = onnxruntime.out;
    gpuTargets = targets;
  };
  inherit (callPackage ../../nix/rocm-repackage.nix {}) replacePaths;
in
  assert lib.assertMsg (targets != []) "pitchnet: gpuTargets is empty; use pitchnet-rocm for every GPU";
    stdenv.mkDerivation {
      # The same name keeps the store paths inside the binaries at the same length.
      inherit (pitchnet-rocm) name version;
      dontUnpack = true;
      dontConfigure = true;
      dontBuild = true;
      dontStrip = true;
      dontPatchELF = true;
      installPhase =
        replacePaths
        + ''
          runHook preInstall
          cp -r --no-preserve=ownership ${pitchnet-rocm} "$out"
          chmod -R u+w "$out"
          replacePaths "$out" ${pitchnet-rocm} "$out" ${runtime.full} ${runtime}
          runHook postInstall
        '';
      doInstallCheck = true;
      installCheckPhase = ''
        runHook preInstallCheck
        for file in "$out/bin/pitchnet" "$out"/lib/vst3/PitchNet.vst3/Contents/*/PitchNet.so; do
          ldd "$file" > libraries
          grep -F ${runtime}/lib/libonnxruntime.so libraries
          ! grep -F 'not found' libraries
        done
        runHook postInstallCheck
      '';
      disallowedReferences = [pitchnet-rocm runtime.full];
      passthru = {
        inherit runtime;
        gpuTargets = targets;
        full = pitchnet-rocm;
      };
      inherit (pitchnet-rocm) meta;
    }
