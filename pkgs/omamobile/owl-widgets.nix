# omamobile-owl-widgets: the home screen's built-in OWL widgets and its Store
# tab, from Simon Schubert's omarchy-widgets (MIT) at Omamobile's pinned
# commit, filtered and indexed by Omamobile (index.json, overrides/).
{
  lib,
  stdenvNoCC,
  callPackage,
  fetchFromGitHub,
  python3,
  omamobileSource ? callPackage ./source.nix { },
}:
let
  store = fetchFromGitHub {
    owner = "SimonSchubert";
    repo = "omarchy-widgets";
    # packages/omamobile-owl-widgets/PKGBUILD: _commit=b63886b
    rev = "b63886b75e02ccef1a8a11baeef2d6eff7a374af";
    hash = "sha256-5wHiUdmsugapa2ERFaWxEMWpve9aeWGcQ4PoPm8hYbg=";
  };
in
stdenvNoCC.mkDerivation {
  pname = "omamobile-owl-widgets";
  version = lib.fileContents "${omamobileSource}/packages/omamobile-owl-widgets/version";
  src = omamobileSource;
  sourceRoot = "${omamobileSource.name}/packages/omamobile-owl-widgets";

  nativeBuildInputs = [ python3 ];
  dontConfigure = true;
  dontBuild = true;

  # install checks every widget against index.json's sha256.
  installPhase = ''
    runHook preInstall
    stage=$TMPDIR/stage
    bash ./install "$stage" ${store}
    mkdir -p $out
    cp -r "$stage"/usr/. $out/
    runHook postInstall
  '';

  passthru = { inherit store; };

  meta = {
    description = "Omamobile's OWL home-screen widgets from the omarchy-widgets store";
    homepage = "https://github.com/SimonSchubert/omarchy-widgets";
    license = lib.licenses.mit;
    platforms = lib.platforms.all;
  };
}
