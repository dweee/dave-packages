{
  lib,
  stdenv,
  fetchFromGitHub,
  callPackage,
  python3,
  ffmpeg,
  makeWrapper,
  makeDesktopItem,
  copyDesktopItems,
  qt6,
  # Run separation on an AMD GPU through ROCm instead of the CPU (Linux only).
  rocmSupport ? false,
  # Python package set for the separation backend. A set whose ROCm torch is in
  # a binary cache can be held here while the GUI follows the caller's nixpkgs:
  # compiling that torch takes hours, and Hydra does not always finish it.
  backendPython3 ? python3,
}:
assert lib.assertMsg (rocmSupport -> stdenv.hostPlatform.isLinux) "stemlab: rocmSupport needs Linux";
let
  # Every supported preset runs in torch alone, so onnxruntime stays the CPU one.
  # Taking nixpkgs' own torchWithRocm keeps torch and ROCm on their cached builds.
  backendPython =
    if rocmSupport
    then
      backendPython3.override {
        packageOverrides = _: _: {torch = backendPython3.pkgs.torchWithRocm;};
      }
    else backendPython3;
  backend = (callPackage ./audio-separator.nix {python3 = backendPython;}).overridePythonAttrs (old:
    lib.optionalAttrs rocmSupport {
      # MIOpen's default search compiles and times many kernels for every new layer
      # shape. That made the Fast preset over seven times slower on an RX 7700S.
      makeWrapperArgs = old.makeWrapperArgs ++ ["--set-default" "MIOPEN_FIND_MODE" "FAST"];
      # A CPU torch would import and separate just as well, only far more slowly.
      postInstall = ''
        python -c 'import torch; assert torch.version.hip, "torch was built without ROCm"'
      '';
    });
  guiPython = python3.withPackages (py: [py.pyside6]);
in
  stdenv.mkDerivation {
    pname = "stemlab";
    version = "0.2.0-alpha.1-unstable-2026-10-15";
    src = fetchFromGitHub {
      owner = "808SGN-Labs";
      repo = "stem-separator";
      rev = "a30f6f8ff85e5142c6374496efd0624443976ada";
      hash = "sha256-xwqRpSc4NW9gg6kugSwxXkIHu9CnO1J5UE0/lhBiJ6k=";
    };
    patches = [./case-sensitive-test.patch];
    # These interpreters occur inside generated fixture scripts, so the normal
    # patchShebangs hook cannot see them. NixOS sandboxes lack /usr/bin/env.
    postPatch = ''
      substituteInPlace tests/test_producer_queue.py \
        --replace-fail '#!/usr/bin/env python3' '#!${guiPython}/bin/python' \
        --replace-fail '#!/bin/sh' '#!${stdenv.shell}'
    '';
    nativeBuildInputs =
      [makeWrapper qt6.wrapQtAppsHook]
      ++ lib.optionals stdenv.hostPlatform.isLinux [copyDesktopItems];
    buildInputs = [qt6.qtbase qt6.qtmultimedia];
    dontWrapQtApps = true;
    dontBuild = true;
    doCheck = true;
    nativeCheckInputs = [guiPython ffmpeg];
    checkPhase = ''
      runHook preCheck
      export HOME="$TMPDIR/stemlab-test-home"
      mkdir -p "$HOME"
      export QT_QPA_PLATFORM=offscreen
      ${guiPython}/bin/python -m unittest discover -s tests -p test_offline_wrapper.py -v
      ${guiPython}/bin/python -m unittest discover -s tests -p test_producer_queue.py -v
      runHook postCheck
    '';
    desktopItems = lib.optionals stdenv.hostPlatform.isLinux [
      (makeDesktopItem {
        name = "stemlab";
        desktopName = "StemLab";
        comment = "Separate music into local WAV stems";
        exec = "stemlab";
        categories = ["AudioVideo" "Audio"];
        terminal = false;
      })
    ];
    installPhase =
      ''
        runHook preInstall
        mkdir -p "$out/lib/stemlab/gui" "$out/lib/stemlab/scripts" "$out/bin"
        install -m644 gui/producer_qt.py "$out/lib/stemlab/gui/producer_qt.py"
        install -m755 scripts/stem-separate "$out/lib/stemlab/scripts/stem-separate"
        substituteInPlace "$out/lib/stemlab/scripts/stem-separate" \
          --replace-fail 'SEPARATOR="$VENV/bin/audio-separator"' 'SEPARATOR="${lib.getExe backend}"' \
          --replace-fail '  STEM_LAB_VENV      Override the virtual environment path' '  Backend is managed by Nix; no virtual environment setup is needed.'
        patchShebangs "$out/lib/stemlab/scripts/stem-separate"
        makeWrapper "$out/lib/stemlab/scripts/stem-separate" "$out/bin/stem-separate" \
          --prefix PATH : ${lib.makeBinPath [ffmpeg]}
        makeWrapper ${guiPython}/bin/python "$out/bin/stemlab" \
          --add-flags "$out/lib/stemlab/gui/producer_qt.py" \
          --prefix PATH : ${lib.makeBinPath [ffmpeg]} \
          "''${qtWrapperArgs[@]}"
        install -Dm644 LICENSE-CODE "$out/share/licenses/stemlab/LICENSE-CODE"
      ''
      + lib.optionalString stdenv.hostPlatform.isDarwin ''
        mkdir -p "$out/Applications/StemLab.app/Contents/MacOS"
        ln -s "$out/bin/stemlab" "$out/Applications/StemLab.app/Contents/MacOS/stemlab"
        cat > "$out/Applications/StemLab.app/Contents/Info.plist" <<'EOF'
        <?xml version="1.0" encoding="UTF-8"?>
        <!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
        <plist version="1.0"><dict>
          <key>CFBundleName</key><string>StemLab</string>
          <key>CFBundleIdentifier</key><string>com.808sgn.stemlab</string>
          <key>CFBundleExecutable</key><string>stemlab</string>
          <key>CFBundlePackageType</key><string>APPL</string>
          <key>NSHighResolutionCapable</key><true/>
        </dict></plist>
        EOF
      ''
      + ''
        runHook postInstall
      '';
    passthru = {
      inherit backend guiPython;
      inherit (backendPython.pkgs) torch;
    };
    meta = {
      description = "Local music stem separation with a producer queue and WAV preview";
      homepage = "https://github.com/808SGN-Labs/stem-separator";
      license = lib.licenses.mit;
      platforms = ["x86_64-linux" "aarch64-darwin"];
      mainProgram = "stemlab";
    };
  }
