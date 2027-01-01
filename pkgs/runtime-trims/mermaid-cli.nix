{ callPackage, mermaid-cli }:
callPackage ./repackage.nix { } {
  package = mermaid-cli;
  remove = ''
    removeSourceMaps "$out"
    removeMuslBinaries "$out"
  '';
}
