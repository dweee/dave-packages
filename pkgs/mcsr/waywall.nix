{
  waywall,
  fetchFromGitHub,
}:
waywall.overrideAttrs (_old: {
  version = "wall-unstable-2026-11-16";
  src = fetchFromGitHub {
    owner = "tesselslate";
    repo = "waywall";
    rev = "3a52ddc81403f3cddb7ce5446fd04ce9783770ab";
    hash = "sha256-hkkyq8b8fEclftEaCHSrUeRDJtkZssdYhP4ke9w0ptA=";
  };
})
