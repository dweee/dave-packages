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
  # Listed, not read from the fetched source (no import from derivation);
  # postPatch fails the build if packages/omamobile-owl-widgets/version disagrees.
  version = "0.1.3";
  src = omamobileSource;
  sourceRoot = "${omamobileSource.name}/packages/omamobile-owl-widgets";

  nativeBuildInputs = [ python3 ];
  postPatch = ''
    if [ "$(cat version)" != "$version" ]; then
      echo "omamobile-owl-widgets: version in this recipe ($version) differs from the source ($(cat version))" >&2
      exit 1
    fi
  '';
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
