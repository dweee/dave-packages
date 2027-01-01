{ callPackage, seerr }:
callPackage ./repackage.nix { } {
  package = seerr;
  remove = ''
    removeSourceMaps "$out"
    removeMuslBinaries "$out"
  '';
}
