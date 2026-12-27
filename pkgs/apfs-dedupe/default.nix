{
  lib,
  stdenvNoCC,
  fetchFromGitHub,
  makeWrapper,
  fclones,
  python3,
  gzip,
}:
stdenvNoCC.mkDerivation (_finalAttrs: {
  pname = "apfs-dedupe";
  version = "0.5.7";

  src = fetchFromGitHub {
    owner = "curlewlabs-com";
    repo = "apfs-dedupe";
    tag = "v0.5.7";
    hash = "sha256-i/l1zVquE41/lk4t2DUTJs4nSQO1JhkFTZA41yvtim8=";
  };

  nativeBuildInputs = [ makeWrapper ];

  dontConfigure = true;
  dontBuild = true;

  installPhase = ''
    runHook preInstall
    mkdir -p $out/libexec/apfs-dedupe
    cp -a apfs-dedupe.sh lib $out/libexec/apfs-dedupe/
    chmod +x $out/libexec/apfs-dedupe/apfs-dedupe.sh
    makeWrapper $out/libexec/apfs-dedupe/apfs-dedupe.sh $out/bin/apfs-dedupe \
      --prefix PATH : ${
        lib.makeBinPath [
          fclones
          python3
          gzip
        ]
      }
    runHook postInstall
  '';

  meta = {
    description = "Crash-safe APFS clone deduplication using fclones for detection";
    homepage = "https://github.com/curlewlabs-com/apfs-dedupe";
    license = lib.licenses.mit;
    platforms = lib.platforms.darwin;
    mainProgram = "apfs-dedupe";
  };
})
