# torch and torchvision cut down to what running a model needs.
#
# This repackages the finished nixpkgs builds instead of building torch with other
# options, so both still come from cache.nixos.org. Each package here has the name of
# the one it replaces: the store paths then have the same length, and can be replaced
# inside binaries.
#
# Removed: C++ headers and CMake files, the compiler paths in torch.utils.cpp_extension,
# and Triton and NetworkX, which only torch.compile uses. With ROCm also the kernels and
# databases for every GPU outside gpuTargets.
{
  lib,
  pkgs,
  stdenv,
  runCommand,
  removeReferencesTo,
  python,
  toPythonModule,
  torch,
  torchvision,
  filelock,
  fsspec,
  jinja2,
  numpy,
  packaging,
  pillow,
  pybind11,
  sympy,
  typing-extensions,
  gpuTargets,
}: let
  site = python.sitePackages;
  rocm = torch.rocmPackages;

  # Every library that libtorch_hip.so loads, directly or not.
  rocmLibraries = with rocm; [
    aqlprofile
    clr
    hipblas
    hipblaslt
    hipfft
    hiprand
    hipsolver
    hipsparse
    llvm.llvm.lib
    llvm.openmp
    miopen
    pkgs.magma-hip
    rccl
    rocblas
    rocfft
    rocm-comgr
    rocm-runtime
    rocm-smi
    rocprofiler-register
    rocprofiler-sdk
    rocrand
    rocsolver
    rocsparse
    roctracer
  ];

  # MIOpen and rocFFT compile kernels on first use. comgr does that in-process, but
  # reads the C and C++ headers through this directory's config file.
  toolchain = runCommand "rocm-toolchain" {} ''
    old=${rocm.llvm.rocm-toolchain}
    config=$(basename "$old"/bin/*-linux-gnu.cfg)
    resources=$(sed -n 's/^-resource-dir=//p' "$old/bin/$config")
    gcc=$(sed -n 's/^--gcc-toolchain=//p' "$old/bin/$config")
    mkdir -p "$out/bin" "$out/lib/clang" "$out/gcc/lib"
    cp -rL --no-preserve=mode "$gcc/include" "$out/gcc/include"
    cp -rL --no-preserve=mode "$gcc/lib/gcc" "$out/gcc/lib/gcc"
    find "$out/gcc/lib/gcc" -type f ! -name 'crt*.o' ! -path '*/include/*' -delete
    ln -s . "$out/gcc/${stdenv.hostPlatform.config}"
    install -d "$out/lib/clang/$(basename "$resources")"
    cp -rL --no-preserve=mode "$resources/include" "$out/lib/clang/$(basename "$resources")/include"
    cat > "$out/bin/$config" <<EOF
    -resource-dir=$out/lib/clang/$(basename "$resources")
    --gcc-toolchain=$out/gcc
    EOF
  '';
  compileHeaders = runCommand "miopen-hiprtc-compile-rocm-path" {} ''
    old=$(grep -aoEm1 '${builtins.storeDir}/[a-z0-9]{32}-miopen-hiprtc-compile-rocm-path' ${rocm.miopen}/lib/libMIOpen.so | head -n1)
    mkdir -p "$out"
    cp -rL --no-preserve=mode "$old/include" "$out/include"
  '';

  # On a Mac whose store was compressed (applesauce, afsctool), a plain cp clones the
  # compressed file, and Nix empties it by clearing its flags when it registers the output.
  copyData = lib.optionalString stdenv.hostPlatform.isDarwin ''
    cp() { command cp --reflink=never "$@"; }
  '';

  # Replaces each OLD path by the NEW one of equal length in all files below DIR.
  functions =
    copyData
    + ''
      replacePaths() {
        local dir=$1 find=() replace=()
        shift
        while [ $# -gt 0 ]; do
          [ ''${#1} = ''${#2} ] || { echo "$1 and $2 differ in length" >&2; exit 1; }
          find+=(-e "$1") replace+=(-e "s|$1|$2|g")
          shift 2
        done
        { grep -rlZF "''${find[@]}" -- "$dir" || true; } | xargs -0r sed -i "''${replace[@]}"
      }
      # A changed Mach-O file needs a new signature.
      signLibraries() {
        ${lib.optionalString stdenv.hostPlatform.isDarwin ''
        find "$@" -type f \( -name '*.dylib' -o -name '*.so' -o -name torch_shm_manager \) -print0 \
          | xargs -0r -n1 ${lib.getExe' pkgs.darwin.sigtool "codesign"} -f -s -
      ''}
        :
      }
    '';
  common = {
    dontUnpack = true;
    dontConfigure = true;
    dontBuild = true;
    dontStrip = true;
    dontPatchELF = true;
    nativeBuildInputs = [removeReferencesTo];
  };

  torchRuntime = stdenv.mkDerivation (common
    // {
      inherit (torch) name version;
      outputs = ["out" "lib"];
      propagatedBuildInputs = [filelock fsspec jinja2 packaging sympy typing-extensions];
      installPhase =
        functions
        + ''
          runHook preInstall
          mkdir -p "$out/${site}" "$lib"
          cp -r --no-preserve=ownership ${torch}/${site}/. "$out/${site}"
          cp -r --no-preserve=ownership ${lib.getLib torch}/lib "$lib/lib"
          chmod -R u+w "$out" "$lib"
          rm -rf "$out/${site}/torch"/{include,share,lib} "$out/${site}/torch/bin"/protoc*
          ln -s "$lib/lib" "$out/${site}/torch/lib"
        ''
        + lib.optionalString torch.rocmSupport ''
          # torch has no flash attention for RX 7000 cards unless it is asked for by
          # environment variable, so these images are never opened.
          rm -rf "$lib/lib/aotriton.images"
          ln -sf "$(basename "$lib"/lib/libaotriton_v2.so.*)" "$lib/lib/libaotriton_v2.so"

          for package in ${toString rocmLibraries}; do
            for library in "$package"/lib/*.so*; do
              name=$(basename "$library")
              [ "$(patchelf --print-soname "$library" 2>/dev/null)" = "$name" ] || continue
              [ -e "$lib/lib/$name" ] || install -m755 "$library" "$lib/lib/$name"
              # Some are loaded without the version.
              [ -e "$lib/lib/''${name%%.so*}.so" ] || ln -s "$name" "$lib/lib/''${name%%.so*}.so"
            done
          done
          # The libraries find these relative to themselves.
          mkdir -p "$lib/lib/rocblas/library" "$lib/lib/hipblaslt/library" "$lib/share/miopen/db"
          for target in ${toString gpuTargets}; do
            cp ${rocm.rocblas}/lib/rocblas/library/*"$target"* "$lib/lib/rocblas/library"
            cp ${rocm.hipblaslt}/lib/hipblaslt/library/*"$target"* "$lib/lib/hipblaslt/library" 2>/dev/null || true
          done
          find ${rocm.rocblas}/lib/rocblas/library ! -name '*gfx*' -type f -exec cp -t "$lib/lib/rocblas/library" {} +
          find ${rocm.hipblaslt}/lib/hipblaslt/library ! -name '*gfx*' -type f -exec cp -t "$lib/lib/hipblaslt/library" {} +
          cp ${rocm.miopen}/share/miopen/db/*.model "$lib/share/miopen/db"
          # Without its kernel cache, which has nothing for gfx1102: rocFFT compiles there anyway.
          for helper in ${rocm.rocfft}/lib/rocfft/*/rocfft_rtc_helper; do
            install -Dm755 "$helper" "$lib''${helper#${rocm.rocfft}}"
          done
          chmod -R u+w "$lib"

          gcc=$(sed -n 's/^--gcc-toolchain=//p' ${rocm.llvm.rocm-toolchain}/bin/*-linux-gnu.cfg)
          moved=(${toString rocmLibraries} "$gcc" ${rocm.llvm.rocm-toolchain} ${rocm.aotriton} ${torch.rocmtoolkit_joined} ${rocm.llvm.openmp.dev} ${lib.getLib torch})
          while IFS= read -r -d "" file; do
            oldPath=$(patchelf --print-rpath "$file" 2>/dev/null) || continue
            newPath='$ORIGIN'
            [ "$(dirname "$file")" = "$lib/lib" ] || newPath='$ORIGIN/'$(realpath --relative-to="$(dirname "$file")" "$lib/lib")
            IFS=: read -ra entries <<< "$oldPath"
            for entry in "''${entries[@]}"; do
              case $entry in '$ORIGIN'*) continue ;; esac
              for prefix in "''${moved[@]}"; do
                [[ $entry != "$prefix"/* ]] || continue 2
              done
              newPath+=:$entry
            done
            patchelf --set-rpath "$newPath:${lib.makeLibraryPath [stdenv.cc.cc stdenv.cc.libc]}" "$file"
          done < <(find "$lib/lib" -type f \( -name '*.so*' -o -name rocfft_rtc_helper \) -print0)

          compile=$(grep -aoEm1 '${builtins.storeDir}/[a-z0-9]{32}-miopen-hiprtc-compile-rocm-path' "$lib/lib/libMIOpen.so.1" | head -n1)
          replacePaths "$lib/lib" \
            ${rocm.llvm.rocm-toolchain} ${toolchain} \
            "$compile" ${compileHeaders}
          # What is left are source file names in messages, and paths of programs that
          # only offline compilation runs.
          unset 'moved[-1]'
          moved+=(${rocm.llvm.clang-unwrapped.lib})
          { printf '%s\n' "''${moved[@]}" | grep -rlZF -f - -- "$lib" || true; } \
            | xargs -0r remove-references-to $(printf -- '-t %s ' "''${moved[@]}")
        ''
        + ''
          find "$out/${site}/torch/_inductor" "$out/${site}/torch/utils" "$lib/lib" -maxdepth 2 -type f \
            \( -name 'config*' -o -name 'cpp_extension*' -o -name 'libtorch_cpu.*' \) -exec \
            remove-references-to -t ${torch.stdenv.cc} -t ${torch.stdenv.cc.bintools} -t ${pybind11} {} +
          replacePaths "$out" ${lib.getLib torch} "$lib" ${torch} "$out"
          replacePaths "$lib" ${lib.getLib torch} "$lib" ${torch} "$out"
          signLibraries "$out" "$lib"
          runHook postInstall
        '';
      doInstallCheck = true;
      nativeInstallCheckInputs = [python];
      installCheckPhase = ''
        PYTHONPATH="$out/${site}:$PYTHONPATH" HOME=$TMPDIR python -c '
        import torch, torch.nn.functional
        assert torch.ones(2, 2).matmul(torch.ones(2, 2)).sum() == 8
        ${lib.optionalString torch.rocmSupport ''assert torch.version.hip, "torch was built without ROCm"''}
        '
      '';
      disallowedReferences =
        [torch torch.dev (lib.getLib torch) torch.stdenv.cc pybind11]
        ++ lib.optionals torch.rocmSupport (rocmLibraries
          ++ [torch.rocmtoolkit_joined rocm.aotriton rocm.llvm.rocm-toolchain rocm.llvm.clang-unwrapped.lib]);
      passthru = {inherit (torch) rocmSupport cudaSupport;} // {full = torch;};
      meta = {inherit (torch.meta) description homepage license platforms;};
    });

  torchvisionRuntime = stdenv.mkDerivation (common
    // {
      inherit (torchvision) name version;
      propagatedBuildInputs = [numpy pillow (toPythonModule torchRuntime)];
      installPhase =
        functions
        + ''
          runHook preInstall
          mkdir -p "$out/${site}"
          cp -r --no-preserve=ownership ${torchvision}/${site}/. "$out/${site}"
          chmod -R u+w "$out"
          replacePaths "$out" ${torch} ${torchRuntime} ${lib.getLib torch} ${lib.getLib torchRuntime} ${torchvision} "$out"
          signLibraries "$out"
          runHook postInstall
        '';
      disallowedReferences = [torch torch.dev (lib.getLib torch) torchvision];
      meta = {inherit (torchvision.meta) description homepage license platforms;};
    });
in {
  torch = toPythonModule torchRuntime;
  torchvision = toPythonModule torchvisionRuntime;
}
