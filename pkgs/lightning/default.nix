{
  lib,
  aws-lc,
  sqlite,
  qt6,
  kdePackages,
  bzip2,
  tesseract,
  vulkan-headers,
  removeReferencesTo,
  stdenv,
  buildPackages,
  writeText,
}: let
  pin = lib.importJSON ./pin.json;
  # An immutable evaluator fetch keeps upstream's recipe/Cargo.lock available
  # without a build-time import or another independently pinned nixpkgs.
  source =
    (builtins.fetchTree {
      type = "github";
      owner = "lightning-matrix";
      repo = "lightning";
      rev = pin.revision;
      narHash = pin.hash;
    }).outPath;
  isDarwin = stdenv.hostPlatform.isDarwin;
  darwinKdePackages = kdePackages.overrideScope (_: kp:
    lib.genAttrs ["extra-cmake-modules" "karchive" "kimageformats"] (name:
      kp.${name}.overrideAttrs (old:
        {meta = old.meta // {platforms = lib.unique (old.meta.platforms ++ lib.platforms.darwin);};}
        // lib.optionalAttrs (name == "karchive") {
          buildInputs = old.buildInputs ++ [bzip2];
        })));
  # Lightning downloads and manages its own .traineddata models at runtime and
  # never reads nixpkgs' ~1.0 GiB multi-language share/tessdata tree; the
  # wrapper only requires "eng" to exist.
  tesseractMinimal = tesseract.override {enableLanguages = ["eng"];};
  upstream = qt6.callPackage "${source}/nix/package.nix" ({
      version = pin.version;
      tesseract = tesseractMinimal;
    }
    // lib.optionalAttrs isDarwin {
      pipewire = null;
      qt6 = qt6 // {qtwayland = null;};
      kdePackages = darwinKdePackages;
    });
  appName = "Lightning";
  infoPlist = writeText "Info.plist" (lib.generators.toPlist {escape = true;} {
    CFBundleDevelopmentRegion = "en";
    CFBundleDisplayName = appName;
    CFBundleExecutable = appName;
    CFBundleIconFile = appName;
    CFBundleIdentifier = "net.smetonis.lightning";
    CFBundlePackageType = "APPL";
    CFBundleShortVersionString = pin.version;
    CFBundleVersion = pin.version;
    LSMinimumSystemVersion = stdenv.hostPlatform.darwinMinVersion;
    LSApplicationCategoryType = "public.app-category.social-networking";
    NSHighResolutionCapable = true;
    NSHumanReadableCopyright = "Copyright (C) 2026 Rokas Smetonis. GPL-3.0-or-later.";
    NSMicrophoneUsageDescription = "Lightning needs the microphone to record voice messages.";
    NSAudioCaptureUsageDescription = "Lightning captures system audio only when you share your screen with sound.";
    NSCameraUsageDescription = "Lightning needs the camera only if you attach a photo or video you capture.";
  });
in
  upstream.overrideAttrs (old: let
    bergamotPrefix = lib.findFirst (p: (p.pname or "") == "bergamot-translator-prefix") null (old.buildInputs or []);
  in
    {
      # aws-lc-sys uses the installed headers, shared libraries and generated
      # Rust bindings through pkg-config's split-output layout.
      buildInputs = (old.buildInputs or []) ++ [aws-lc sqlite];
      nativeBuildInputs = (old.nativeBuildInputs or []) ++ lib.optionals (!isDarwin) [removeReferencesTo];
      patches =
        (old.patches or [])
        ++ [
          (builtins.path {
            path = ./native-rust-link-libraries.patch;
            name = "lightning-native-rust-link-libraries.patch";
          })
        ];
      passthru = (old.passthru or {}) // {inherit source;};
      meta = old.meta // {platforms = ["x86_64-linux" "aarch64-linux" "aarch64-darwin"];};
    }
    // lib.optionalAttrs (!isDarwin) {
      # Bergamot is statically linked; its prefix and CMake compiler/header paths
      # (gcc-wrapper, gcc compiler out, vulkan-headers) are build-only and leak
      # ~360 MiB into the runtime closure via XDG_DATA_DIRS wrappers and CMake
      # strings in $out/libexec/lightning/.lightning-ai-bergamot-wrapped.
      disallowedReferences =
        [
          stdenv.cc
          stdenv.cc.cc
          vulkan-headers
        ]
        ++ lib.optional (bergamotPrefix != null) bergamotPrefix;
      postFixup =
        (old.postFixup or "")
        + ''
          for dir in "$out/bin" "$out/libexec"; do
            [ -d "$dir" ] || continue
            while IFS= read -r -d "" f; do
              remove-references-to \
                -t ${stdenv.cc} \
                -t ${stdenv.cc.cc} \
                -t ${vulkan-headers} \
                ${lib.optionalString (bergamotPrefix != null) "-t ${bergamotPrefix}"} \
                "$f"
            done < <(find "$dir" -type f -print0)
          done
        '';
    }
    // lib.optionalAttrs isDarwin {
      nativeBuildInputs = old.nativeBuildInputs ++ [buildPackages.libicns];
      postInstall =
        (old.postInstall or "")
        + ''
          contents=$out/Applications/${appName}.app/Contents
          mkdir -p "$contents/MacOS" "$contents/Resources"
          mv "$out/bin/lightning-matrix" "$contents/MacOS/${appName}"
          cp ${infoPlist} "$contents/Info.plist"
          png2icns "$contents/Resources/${appName}.icns" ${lib.concatMapStringsSep " " (size: "$out/share/icons/hicolor/${size}x${size}/apps/lightning.png") ["16" "32" "48" "128" "256" "512"]}
        '';
      postFixup =
        (old.postFixup or "")
        + ''
          ln -s "$out/Applications/${appName}.app/Contents/MacOS/${appName}" "$out/bin/lightning-matrix"
        '';
    })
