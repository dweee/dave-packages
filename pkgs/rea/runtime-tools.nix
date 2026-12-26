# Keep engine selection in the package so CLI aliases, direct dispatcher and MCP
# clients work without an ambient user profile. Callers can override each default.
{
  lib,
  stdenv,
  darwin,
  swift,
  apple-sdk,
  # The Nix Swift toolchain plus its SDK is ~7 GiB of the closure. On a Mac
  # with Xcode or the Command Line Tools, REA's own xcrun fallback finds the
  # system swiftc instead; pass false there to leave both out.
  bundleDarwinSwift ? true,
  fetchurl,
  fetchFromGitHub,
  wabt,
  openssl,
  sigrok-cli,
  python3,
  mitmproxy,
  unicorn,
  jdk21,
  apktool,
  android-tools,
  ilspycmd,
  dotnetCorePackages,
  binutils,
  rizin,
  gdb,
  binwalk,
  unblob,
  unar,
  gnustep-base,
  clangStdenv,
  fetchpatch,
  wireshark-cli,
  util-linux,
}:
let
  # The .NET source bootstrap on Linux ARM64 lacks its stage0 SDK directory
  # for both 10 and 11. Use the pinned nixpkgs binary SDKs and runtimes only
  # for ILSpy here. Keep the same ILSpy sources and tests on every platform.
  ilspyForRea =
    if stdenv.hostPlatform.system == "aarch64-linux" then
      ilspycmd.override {
        dotnetCorePackages = dotnetCorePackages // {
          sdk_10_0 = dotnetCorePackages.sdk_10_0-bin;
          sdk_11_0 = dotnetCorePackages.sdk_11_0-bin;
          runtime_10_0 = dotnetCorePackages.runtime_10_0-bin;
          runtime_11_0 = dotnetCorePackages.runtime_11_0-bin;
        };
      }
    else
      ilspycmd;

  # REA requires the metadata bridge classes in this fat JAR, not the JADX CLI.
  # Matches upstream REA's android/JadxRelease.ts; the release asset is hashed.
  jadxMcpJar = fetchurl {
    url = "https://github.com/1013503897/jadx-headless-mcp/releases/download/v0.8.0/jadx-headless-mcp-0.8.0-all.jar";
    sha256 = "4b9a01c23845c123c217840182d2b5f2c26a7ca20dec3d08810b310fc80a2372";
    meta = {
      license = lib.licenses.asl20;
      sourceProvenance = [ lib.sourceTypes.binaryBytecode ];
    };
  };
  # REA 7.2 enforces these versions; nixpkgs has WABT 1.0.41 and
  # an incompatible sigrok-cli 0.8 development snapshot.
  wabtForRea = wabt.overrideAttrs (old: {
    version = "1.0.42";
    # Only the CLI tools are needed. Use system OpenSSL for SHA256 and avoid
    # fetching libwasm/test-only Git submodules.
    buildInputs = (old.buildInputs or [ ]) ++ [ openssl ];
    cmakeFlags = (old.cmakeFlags or [ ]) ++ [ "-DBUILD_LIBWASM=OFF" ];
    src = fetchFromGitHub {
      owner = "WebAssembly";
      repo = "wabt";
      tag = "1.0.42";
      hash = "sha256-z0y8pCLTpgPc8vkmfuF/bEdjcdcNxSGKlq3RtNzQJlc=";
    };
  });
  sigrokForRea = sigrok-cli.overrideAttrs {
    version = "0.7.2";
    src = fetchFromGitHub {
      owner = "sigrokproject";
      repo = "sigrok-cli";
      tag = "sigrok-cli-0.7.2";
      hash = "sha256-KwycQcJzQmhw5/GXh2FkqJh59TDjITwrUJuaTrmlkd8=";
    };
  };
  unicornForRea = unicorn.overrideAttrs {
    version = "2.1.2";
    src = fetchFromGitHub {
      owner = "unicorn-engine";
      repo = "unicorn";
      tag = "2.1.2";
      hash = "sha256-qA84xBztyWmt/rUExhhZMkQzvDPx0UE9MAIPG/Su3iE=";
    };
  };
  pwntoolsPython =
    (python3.override {
      packageOverrides = self: super: {
        pyelftools = super.pyelftools.overridePythonAttrs {
          version = "0.33";
          src = fetchFromGitHub {
            owner = "eliben";
            repo = "pyelftools";
            tag = "v0.33";
            hash = "sha256-NqF5A6PRl4uncwNS9j44fIV7ovlljiucvV2Msv0LK/w=";
          };
        };
        unicorn = (super.unicorn.override { unicorn = unicornForRea; }).overridePythonAttrs (old: {
          build-system = old.build-system ++ [ self.versioningit ];
          # GitHub archives have no .git metadata; use the pinned release tag.
          postPatch = (old.postPatch or "") + ''
                        substituteInPlace pyproject.toml \
                          --replace-fail '[tool.versioningit]' '[tool.versioningit]
            default-version = "2.1.2"'
          '';
        });
      };
    }).withPackages
      (p: [ p.pwntools ]);
  # REA accepts exactly this version (src/browser/history/CaptureProviderIdentities.ts).
  mitmproxyForRea =
    if mitmproxy.version == "12.3.1" then
      mitmproxy
    else
      mitmproxy.overridePythonAttrs {
        version = "12.3.1";
        src = fetchFromGitHub {
          owner = "mitmproxy";
          repo = "mitmproxy";
          tag = "v12.3.1";
          hash = "sha256-Hd8Nk9ycd74aXHodiPKMRGWArpduiAchtxscVZq4W1M=";
        };
        # 12.3.2's QUIC code, for the aioquic 1.9 that nixpkgs has beside it.
        patches =
          let
            fromUpstream =
              rev: hash:
              fetchpatch {
                url = "https://github.com/mitmproxy/mitmproxy/commit/${rev}.patch";
                includes = [
                  "mitmproxy/*"
                  "test/*"
                ];
                inherit hash;
              };
          in
          [
            (fromUpstream "18fdbb1288e854d90bab4efc3fa7757fe3903aa9" "sha256-3TWrTqy7VEyBJYp0RWiUi3gMuvWXp0AQThrJ9EZthHQ=")
            (fromUpstream "5d732750fd090e28009278c5100ba484cc57021a" "sha256-NG+f9rTyZ34TgPE34rOBw3lXaFuLkumc/CJmhPpjx5Q=")
            (fromUpstream "d05d6645e42fcc7688f174c8e64687f8a8cce72c" "sha256-hlZYHRdnwDV3W4c2X2Ql1pTm3W3o78Rv/snFkyy8sbQ=")
            (fromUpstream "046618526875cad96d23043bef78b3ffd422b033" "sha256-ppl3AaAVK5rsP/D5jsN7dVdnB3he/K6mQ8ftyZWYT98=")
            # test_emudhra fails in 12.3.1; this is upstream's rewrite of it (test only).
            (fetchpatch {
              url = "https://github.com/mitmproxy/mitmproxy/commit/992052ee92d7ff4d240eafbe1afdf87c94b3f080.patch";
              includes = [ "test/mitmproxy/addons/test_tlsconfig.py" ];
              hash = "sha256-kxCt72m8G+yoAWe8xsXjt1U6B2Sh02u8MCFiqi18lng=";
            })
          ];
      };
  # nixpkgs renames this application, and since 2026-12 its metadata check rejects
  # a name that differs from the Python distribution. Use it without the rename.
  binwalkForRea = binwalk.override {
    uefi-firmware-parser = python3.pkgs.toPythonApplication python3.pkgs.uefi-firmware;
  };
  # gnustep-base 1.29.0 does not configure with Clang 23. These are the two patches
  # of nixpkgs#607236; drop this once the locked nixpkgs has them.
  gnustepForRea = gnustep-base.overrideAttrs (old: {
    patches = old.patches ++ [
      (fetchpatch {
        url = "https://github.com/gnustep/libs-base/commit/bace6f54fd5fb882cb3adc79c87cc82d5c6d9c70.patch";
        hash = "sha256-+dYOpMulyB2A4O2yILrE0EhrerEmhmN1jY4xwgdxcYo=";
      })
      (fetchpatch {
        url = "https://github.com/gnustep/libs-base/commit/4a61eee44f537e5f83f68d447c29a6e5b6e40fdc.patch";
        hash = "sha256-f3v4JxHnUnIoyfecXx4B051OKyWXLLpHrUZbP9N4WYI=";
      })
    ];
  });
  unblobForRea =
    if
      stdenv.hostPlatform.isLinux
      && lib.versionAtLeast clangStdenv.cc.version "23"
      && !lib.any (patch: lib.hasPrefix "bace6f54" (patch.name or "")) gnustep-base.patches
    then
      unblob.override { unar = unar.override { gnustep-base = gnustepForRea; }; }
    else
      unblob;
  apktoolSupported = lib.elem stdenv.hostPlatform.system [
    "x86_64-linux"
    "aarch64-darwin"
  ];
  defaults = {
    REA_WABT_BIN_DIRECTORY = "${wabtForRea}/bin";
    JAVA_HOME = jdk21.home;
    REA_JADX_MCP_JAR = toString jadxMcpJar;
    REA_ADB_PATH = "${android-tools}/bin/adb";
    REA_ILSPY_CMD_PATH = lib.getExe ilspyForRea;
    REA_OBJDUMP_COMMAND = "${binutils}/bin/objdump";
    REA_RIZIN_COMMAND = lib.getExe rizin;
  }
  // lib.optionalAttrs (stdenv.hostPlatform.isDarwin && bundleDarwinSwift) {
    # Owned subprocesses (including JADX) compile REA's Darwin token reader.
    # xcrun cannot discover a compiler in an isolated Nix environment.
    REA_DARWIN_SWIFTC_PATH = "${swift}/bin/swiftc";
    SDKROOT = apple-sdk.sdkroot;
  }
  // lib.optionalAttrs apktoolSupported { REA_APKTOOL_COMMAND = lib.getExe apktool; }
  // lib.optionalAttrs stdenv.hostPlatform.isLinux {
    REA_MITMDUMP_COMMAND = "${mitmproxyForRea}/bin/mitmdump";
    REA_SIGROK_COMMAND = lib.getExe sigrokForRea;
    REA_GDB_COMMAND = lib.getExe gdb;
    REA_BINWALK_COMMAND = lib.getExe binwalkForRea;
    REA_UNBLOB_COMMAND = lib.getExe unblobForRea;
    REA_TSHARK_COMMAND = "${wireshark-cli}/bin/tshark";
    REA_CAPINFOS_COMMAND = "${wireshark-cli}/bin/capinfos";
    # PATH is insufficient: these providers default to /usr/bin/prlimit.
    REA_EVM_PRLIMIT_COMMAND = "${util-linux}/bin/prlimit";
    REA_FIRMWARE_PRLIMIT_COMMAND = "${util-linux}/bin/prlimit";
    REA_JAVASCRIPT_PRLIMIT_COMMAND = "${util-linux}/bin/prlimit";
    REA_SIGROK_PRLIMIT_COMMAND = "${util-linux}/bin/prlimit";
    REA_TSHARK_PRLIMIT_COMMAND = "${util-linux}/bin/prlimit";
  }
  // lib.optionalAttrs (stdenv.hostPlatform.system == "x86_64-linux") {
    REA_PWNTOOLS_PYTHON = "${pwntoolsPython}/bin/python3";
  };
in
{
  inherit
    defaults
    jadxMcpJar
    wabtForRea
    sigrokForRea
    pwntoolsPython
    mitmproxyForRea
    ;
  paths = [
    jdk21
    wabtForRea
    android-tools
    ilspyForRea
    binutils
    rizin
  ]
  ++ lib.optionals stdenv.hostPlatform.isDarwin [ darwin.ps ]
  ++ lib.optional apktoolSupported apktool
  ++ lib.optionals stdenv.hostPlatform.isLinux [
    gdb
    sigrokForRea
    binwalkForRea
    unblobForRea
    wireshark-cli
  ];
  wrapperArgs = lib.concatStringsSep " \\\n      " (
    lib.mapAttrsToList (name: value: "--set-default ${name} ${lib.escapeShellArg value}") defaults
  );
}
