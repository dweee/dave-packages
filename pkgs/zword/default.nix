{
  lib,
  stdenv,
  fetchurl,
  autoPatchelfHook,
}:
let
  version = "0.2.4";
  releases = {
    x86_64-linux = {
      target = "x86_64-unknown-linux-gnu";
      hash = "sha256-/AvhdrOLRK2S8tuywo9t0CG3XWHr7Ye+wQ2pVFiBHhw=";
    };
    aarch64-linux = {
      target = "aarch64-unknown-linux-gnu";
      hash = "sha256-c9nPsfjkPdfLW2cBAsUKomIJpPIEBraVyYyvEEToZhA=";
    };
    aarch64-darwin = {
      target = "aarch64-apple-darwin";
      hash = "sha256-7U/HO/xAtev2s1kKKkZ3uhcccUdD/kcK5H/mZvlI0Gc=";
    };
  };
  release =
    releases.${stdenv.hostPlatform.system}
      or (throw "zword: unsupported system ${stdenv.hostPlatform.system}");
  archiveRoot = "zword-v${version}-${release.target}";
in
stdenv.mkDerivation {
  pname = "zword";
  inherit version;

  src = fetchurl {
    url = "https://github.com/sai2fast/zword/releases/download/v${version}/${archiveRoot}.tar.gz";
    inherit (release) hash;
  };
  sourceRoot = archiveRoot;

  # The release binaries are the exact qualified upstream artifacts; use them
  # rather than rebuilding the Rust engine in every fleet build.
  dontConfigure = true;
  dontBuild = true;

  nativeBuildInputs = lib.optional stdenv.hostPlatform.isLinux autoPatchelfHook;
  buildInputs = lib.optional stdenv.hostPlatform.isLinux stdenv.cc.cc.lib;

  installPhase = ''
    runHook preInstall
    mkdir -p "$out/bin" "$out/share/zword/skills" "$out/share/doc/zword"
    install -Dm755 zword "$out/bin/zword"
    install -Dm755 zword-mcp "$out/bin/zword-mcp"
    cp -r skills/zword "$out/share/zword/skills/zword"
    cp README.md SECURITY.md CHANGELOG.md LICENSE THIRD-PARTY-NOTICES.txt SHA256SUMS \
      "$out/share/doc/zword/"
    runHook postInstall
  '';

  doInstallCheck = true;
  installCheckPhase = ''
    runHook preInstallCheck
    "$out/bin/zword" --version | grep -F 'zword ${version} '
    "$out/bin/zword-mcp" --version | grep -F 'zword-mcp ${version} '
    test -s "$out/share/zword/skills/zword/SKILL.md"
    runHook postInstallCheck
  '';

  meta = {
    description = "Fast, low-resource reverse engineering engine for agents (CLI and MCP server)";
    homepage = "https://github.com/sai2fast/zword";
    license = lib.licenses.asl20;
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
    mainProgram = "zword";
    platforms = [
      "x86_64-linux"
      "aarch64-linux"
      "aarch64-darwin"
    ];
  };
}
