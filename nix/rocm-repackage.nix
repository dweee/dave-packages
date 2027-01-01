# Pieces shared by the recipes that repackage finished ROCm builds for a few GPUs:
# pkgs/stemlab/torch-runtime.nix and pkgs/pitchnet/rocm-runtime.nix.
#
# A replacement has the name of the package it replaces: the store paths then have the
# same length, and can be replaced inside binaries.
{
  runCommand,
  stdenv,
  rocmPackages,
}: {
  # MIOpen, MIGraphX and rocFFT compile kernels on first use. comgr does that in-process,
  # but reads the C and C++ headers through this directory's config file.
  toolchain = runCommand "rocm-toolchain" {} ''
    old=${rocmPackages.llvm.rocm-toolchain}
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
    old=$(grep -aoEm1 '${builtins.storeDir}/[a-z0-9]{32}-miopen-hiprtc-compile-rocm-path' ${rocmPackages.miopen}/lib/libMIOpen.so | head -n1)
    mkdir -p "$out"
    cp -rL --no-preserve=mode "$old/include" "$out/include"
  '';

  # Shell function: replaces each OLD path by the NEW one of equal length in all files
  # below DIR.
  replacePaths = ''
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
  '';
}
