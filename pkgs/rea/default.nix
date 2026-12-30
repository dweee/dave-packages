{
  lib,
  callPackage,
  stdenv,
  buildNpmPackage,
  fetchFromGitHub,
  fetchurl,
  nodejs_24,
  autoPatchelfHook,
  makeWrapper,
  makeBinaryWrapper,
  procps,
  util-linux,
  swift,
  apple-sdk,
  # See runtime-tools.nix: false uses the Mac's xcrun swiftc at runtime.
  bundleDarwinSwift ? false,
}:
let
  runtimeTools = callPackage ./runtime-tools.nix { inherit bundleDarwinSwift; };
  androidFixture = fetchurl {
    # REA's own independently hashed Android conformance target; never executed.
    url = "https://github.com/appium/android-apidemos/releases/download/v6.0.18/ApiDemos-debug.apk";
    sha256 = "a9eecf37b26cd084855c530db81c2bb1b91f4c1b095a04f47aa7c20e2791f686";
  };
in
buildNpmPackage {
  pname = "rea";
  version = "7.2.0";

  src = fetchFromGitHub {
    owner = "morluto";
    repo = "rea";
    rev = "b945c9c83362fc49e12082378d09f77b2a386544";
    hash = "sha256-nwvTyF9j/Hpo4H+F8xwiWxJoEsqwXTzWeMs17fr4VmU=";
  };

  nodejs = nodejs_24;
  npmDepsHash = "sha256-8W6Gj8JDrbfjJqVOdyD92f45/JFZ9bVh39nibG7YOKI=";
  patches = [
    ./nixos-host.patch
    ./darwin-ps-fallback.patch
  ];
  postPatch = ''
    # Frida's install script downloads a native runtime outside the npm lock.
    # Keep this package reproducible; active Frida instrumentation is optional.
    substituteInPlace package.json package-lock.json \
      --replace-fail '"frida": "17.31.1"' ' '
  '';

  nativeBuildInputs = [
    makeWrapper
  ]
  ++ lib.optionals stdenv.hostPlatform.isDarwin [ makeBinaryWrapper ]
  ++ lib.optionals stdenv.hostPlatform.isLinux [ autoPatchelfHook ];
  buildInputs = lib.optionals stdenv.hostPlatform.isLinux [ stdenv.cc.cc.lib ];
  npmFlags = [
    "--ignore-scripts"
    "--no-audit"
    "--no-fund"
  ];
  npmInstallFlags = lib.optionals stdenv.hostPlatform.isLinux [ "--libc=glibc" ];
  env.HUSKY = "0";

  # Run the same compilation and skill generation without Turbo's task cache.
  buildPhase = ''
    runHook preBuild
    ${lib.optionalString stdenv.hostPlatform.isLinux ''
      # Several optional packages omit npm's libc selector. NixOS uses the GNU
      # variants; do not retain their unusable musl alternatives.
      find node_modules -depth -type d -name '*-musl' -exec rm -rf {} +
      autoPatchelf node_modules
    ''}
    npm run compile
    node scripts/generate-skill-metadata.mjs
    node scripts/generate-skill-metadata.mjs --check
    runHook postBuild
  '';

  # Darwin requires a native executable as a shebang interpreter.
  postInstall = ''
    # lib/node_modules is interpreted as an npm-owned global installation by
    # REA's updater. Nix owns this package and its upgrade path instead.
    mv "$out/lib/node_modules/rea-agents" "$out/lib/rea-agents"
    rmdir "$out/lib/node_modules"
    rm "$out/bin/rea" "$out/bin/rea-agents"
    mkdir -p "$out/libexec" "$out/share/rea/skills"
    ${
      if stdenv.hostPlatform.isDarwin then "makeBinaryWrapper" else "makeWrapper"
    } ${nodejs_24}/bin/node "$out/libexec/rea-node" \
      --prefix PATH : ${
        lib.makeBinPath (
          ([ nodejs_24 ] ++ runtimeTools.paths)
          ++ lib.optionals stdenv.hostPlatform.isLinux [
            procps
            util-linux
          ]
        )
      } \
      ${runtimeTools.wrapperArgs}
    # All entry points, including direct registrations of the dispatcher, must
    # preserve the process-supervision prerequisites in child environments.
    sed -i '1c\#!'"$out/libexec/rea-node" "$out/lib/rea-agents/scripts/rea.mjs"
    chmod +x "$out/lib/rea-agents/scripts/rea.mjs"
    ln -s "$out/lib/rea-agents/scripts/rea.mjs" "$out/bin/rea"
    ln -s "$out/lib/rea-agents/scripts/rea.mjs" "$out/bin/rea-agents"
    rm -rf "$out/lib/rea-agents/node_modules/frida"
    ${lib.optionalString stdenv.hostPlatform.isLinux ''
      find "$out/lib/rea-agents/node_modules" -depth -type d -name '*-musl' -exec rm -rf {} +
    ''}
    ln -s "$out/lib/rea-agents/skills/reverse-engineer-anything" \
      "$out/share/rea/skills/reverse-engineer-anything"
  '';

  doInstallCheck = true;
  installCheckPhase = ''
    runHook preInstallCheck
    ${lib.optionalString (stdenv.hostPlatform.isDarwin && !bundleDarwinSwift) ''
      # The sandbox hides the system compiler that xcrun finds at runtime, so
      # only the smoke test (JADX compiles the process helper) uses Nix swift.
      export REA_DARWIN_SWIFTC_PATH=${swift}/bin/swiftc SDKROOT=${apple-sdk.sdkroot}
    ''}
    ${nodejs_24}/bin/node ${./smoke-test.mjs} "$out" ${androidFixture}
    runHook postInstallCheck
  '';

  passthru = { inherit runtimeTools; };

  meta = {
    description = "CLI and stdio MCP server for evidence-based reverse engineering";
    homepage = "https://github.com/morluto/rea";
    license = lib.licenses.mit;
    mainProgram = "rea";
    platforms = [
      "x86_64-linux"
      "aarch64-linux"
      "x86_64-darwin"
      "aarch64-darwin"
    ];
  };
}
