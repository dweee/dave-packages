{
  lib,
  stdenv,
  rustc,
  fetchpatch,
  ladybird,
  mesa,
  intel-media-driver,
  closureInfo,
  symlinkJoin,
  makeWrapper,
  callPackage,
}:
let
  vaapiDrivers = [
    mesa
  ]
  ++ lib.optionals stdenv.hostPlatform.isx86_64 [ intel-media-driver ];
  # Drivers dlopen dependencies and read immutable data files (libdrm/amdgpu.ids,
  # drirc.d) after Landlock is installed. Keep permitted paths tied to this exact
  # driver closure, rather than /nix/store.
  gpuClosure = closureInfo { rootPaths = vaapiDrivers; };
  vaapiDriversPath = lib.makeSearchPath "lib/dri" vaapiDrivers;
  patched = ladybird.overrideAttrs (old: {
    patches =
      (old.patches or [ ])
      ++ [ ./nixos-sandbox.patch ]
      # Cargo 1.100 puts build script output elsewhere. Ladybird's own fix; drop it
      # once nixpkgs' Ladybird is newer than 2026-11-16.
      ++ lib.optional (lib.versionAtLeast rustc.version "1.100") (fetchpatch {
        url = "https://github.com/LadybirdBrowser/ladybird/commit/349b655820f958dafc6db8b41b5690cd4ace96de.patch";
        includes = [ "Meta/CMake/sync_rust_ffi_header.cmake" ];
        hash = "sha256-23SJGp4n/BVlu2+8BiBOb4tGwb/ceg6rn4l+B4rA+CE=";
      });
    postPatch = (old.postPatch or "") + ''
      substituteInPlace Libraries/LibSandbox/GpuDriverPaths.cpp \
        --replace-fail '@nixMesaShare@' '${mesa}/share'
      while IFS= read -r dependency; do
        printf '    TRY(add_landlock_path_if_exists(paths, "%s/lib"sv, LandlockPath::Access::ReadOnly));\n' "$dependency"
        for subdir in share/libdrm share/drirc.d; do
          if [ -d "$dependency/$subdir" ]; then
            printf '    TRY(add_landlock_path_if_exists(paths, "%s/%s"sv, LandlockPath::Access::ReadOnly));\n' "$dependency" "$subdir"
          fi
        done
      done < ${gpuClosure}/store-paths > Libraries/LibSandbox/NixGpuRuntimePaths.inc
    '';
  });
  wrapped = symlinkJoin {
    name = "${ladybird.name}-nixos";
    paths = [ patched ];
    nativeBuildInputs = [ makeWrapper ];
    postBuild = ''
      # Match Vulkan and VA-API discovery to the immutable manifests and driver
      # directories allowed by the patch. Explicit VK_DRIVER_FILES,
      # VK_ICD_FILENAMES, and LIBVA_DRIVERS_PATH remain authoritative.
      rm "$out/bin/Ladybird"
      makeWrapper ${patched}/bin/Ladybird "$out/bin/Ladybird" \
        --prefix XDG_DATA_DIRS : ${mesa}/share \
        --suffix LIBVA_DRIVERS_PATH : "${vaapiDriversPath}"
    '';
    passthru = (ladybird.passthru or { }) // {
      unwrapped = patched;
      tests = {
        sandbox-fontconfig = callPackage ./test.nix { ladybird = wrapped; };
      };
    };
    inherit (ladybird) meta;
  };
in
wrapped
