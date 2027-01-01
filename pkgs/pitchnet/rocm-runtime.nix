# ONNX Runtime with MIGraphX and the parts of ROCm it loads, for the GPUs in gpuTargets.
#
# This repackages the finished builds instead of building ROCm with other options, so
# nothing large is compiled. It has the name of the ONNX Runtime it replaces; see
# nix/rocm-repackage.nix.
{
  lib,
  stdenv,
  callPackage,
  removeReferencesTo,
  rocmPackages,
  # Built with rocmSupport, from this same rocmPackages.
  onnxruntime,
  gpuTargets,
}: let
  rocm = rocmPackages;
  inherit (callPackage ../../nix/rocm-repackage.nix {inherit rocmPackages;}) toolchain compileHeaders replacePaths;

  # Where the libraries below and everything they need are looked up.
  rocmLibraries = with rocm; [
    clr
    hipblaslt
    llvm.llvm.lib
    llvm.openmp
    migraphx
    miopen
    rocblas
    rocm-comgr
    rocm-runtime
    rocprofiler-register
    roctracer
  ];
  # Opened by name at run time, so no library lists them as needed.
  loadedByName = [
    "libonnxruntime_providers_migraphx.so"
    "libonnxruntime_providers_shared.so"
    "libmigraphx_gpu.so"
    "libhiprtc-builtins.so"
    # hiprtc asks it for the GPU to compile for.
    "libamdhip64.so"
  ];
in
  stdenv.mkDerivation {
    inherit (onnxruntime) name version;
    dontUnpack = true;
    dontConfigure = true;
    dontBuild = true;
    dontStrip = true;
    dontPatchELF = true;
    nativeBuildInputs = [removeReferencesTo];
    installPhase =
      replacePaths
      + ''
        runHook preInstall
        lib=$out/lib
        directories=(${onnxruntime}/lib ${lib.concatMapStringsSep " " (package: "${package}/lib") rocmLibraries} ${rocm.migraphx}/lib/migraphx/lib)
        mkdir -p "$lib"
        patchelf --print-rpath ${onnxruntime}/lib/libonnxruntime_providers_migraphx.so | grep -qF ${rocm.migraphx} \
          || { echo "onnxruntime was built with another rocmPackages" >&2; exit 1; }

        # Libraries outside these directories stay where they are, in the RUNPATH.
        wanted=(libonnxruntime.so ${toString loadedByName})
        while [ ''${#wanted[@]} -gt 0 ]; do
          name=''${wanted[0]} wanted=("''${wanted[@]:1}")
          [ ! -e "$lib/$name" ] || continue
          for directory in "''${directories[@]}"; do
            [ -e "$directory/$name" ] || continue
            soname=$(patchelf --print-soname "$directory/$name")
            : "''${soname:=$name}"
            [ -e "$lib/$soname" ] || install -m755 "$directory/$name" "$lib/$soname"
            [ "$soname" = "$name" ] || ln -s "$soname" "$lib/$name"
            mapfile -t needed < <(patchelf --print-needed "$lib/$soname")
            wanted+=("''${needed[@]}")
            break
          done
        done
        for name in ${toString loadedByName}; do
          [ -e "$lib/$name" ] || { echo "$name is missing" >&2; exit 1; }
        done

        # The libraries find these relative to themselves.
        mkdir -p "$lib/rocblas/library" "$lib/hipblaslt/library" "$out/share/miopen/db"
        for target in ${lib.escapeShellArgs gpuTargets}; do
          kernels=(${rocm.rocblas}/lib/rocblas/library/*_"$target".dat)
          [ -e "''${kernels[0]}" ] || { echo "ROCm has no kernels for $target" >&2; exit 1; }
          # hipBLASLt and MIOpen ship nothing for some GPUs, such as gfx1102. rocBLAS
          # then uses its own kernels, and MIOpen compiles what it needs.
          find ${rocm.rocblas}/lib/rocblas/library -name "*$target*" -exec cp -t "$lib/rocblas/library" {} +
          find ${rocm.hipblaslt}/lib/hipblaslt/library -name "*$target*" -exec cp -t "$lib/hipblaslt/library" {} +
          # -d: a precompiled kernel database is a link to a store path of its own.
          find ${rocm.miopen}/share/miopen/db -name "$target*" -exec cp -d -t "$out/share/miopen/db" {} +
        done
        find ${rocm.rocblas}/lib/rocblas/library ! -name '*gfx*' -type f -exec cp -t "$lib/rocblas/library" {} +
        find ${rocm.hipblaslt}/lib/hipblaslt/library ! -name '*gfx*' -type f -exec cp -t "$lib/hipblaslt/library" {} +
        # MIOpen uses the gfx908 model for GPUs without one of their own.
        cp --update=none ${rocm.miopen}/share/miopen/db/*.model "$out/share/miopen/db"
        find "$out" ! -type l -exec chmod u+w {} +

        gcc=$(sed -n 's/^--gcc-toolchain=//p' ${rocm.llvm.rocm-toolchain}/bin/*-linux-gnu.cfg)
        moved=(${onnxruntime} ${toString rocmLibraries} "$gcc" ${rocm.llvm.rocm-toolchain})
        for file in "$lib"/*.so*; do
          [ ! -L "$file" ] || continue
          newPath='$ORIGIN'
          IFS=: read -ra entries <<< "$(patchelf --print-rpath "$file")"
          for entry in "''${entries[@]}"; do
            case $entry in '$ORIGIN'*) continue ;; esac
            for prefix in "''${moved[@]}"; do
              [[ $entry != "$prefix"/* ]] || continue 2
            done
            newPath+=:$entry
          done
          patchelf --set-rpath "$newPath:${lib.makeLibraryPath [stdenv.cc.cc stdenv.cc.libc]}" "$file"
        done

        compile=$(grep -aoEm1 '${builtins.storeDir}/[a-z0-9]{32}-miopen-hiprtc-compile-rocm-path' "$lib/libMIOpen.so.1" | head -n1)
        replacePaths "$lib" \
          ${rocm.llvm.rocm-toolchain} ${toolchain} \
          "$compile" ${compileHeaders} \
          ${onnxruntime} "$out"
        # What is left are source file names in messages, and paths of programs that only
        # offline compilation runs.
        moved+=(${rocm.llvm.clang-unwrapped.lib})
        { printf '%s\n' "''${moved[@]}" | grep -rlZF -f - -- "$lib" || true; } \
          | xargs -0r remove-references-to $(printf -- '-t %s ' "''${moved[@]}")
        runHook postInstall
      '';
    doInstallCheck = true;
    installCheckPhase = ''
      runHook preInstallCheck
      [ -z "$(find "$out" -xtype l)" ] || { echo "dangling links" >&2; exit 1; }
      for file in "$out"/lib/*.so*; do
        ldd "$file" > libraries
        ! grep -F 'not found' libraries || { echo "needed by $file" >&2; exit 1; }
      done
      runHook postInstallCheck
    '';
    disallowedReferences =
      [onnxruntime]
      ++ rocmLibraries
      ++ [rocm.rocrand rocm.llvm.rocm-toolchain rocm.llvm.clang-unwrapped.lib];
    passthru = {
      inherit gpuTargets;
      full = onnxruntime;
    };
    meta = {inherit (onnxruntime.meta) description homepage license platforms;};
  }
