# vtsls ships a checkout of VS Code's sources, with its tests.
{ callPackage, vtsls }:
callPackage ./repackage.nix { } {
  package = vtsls;
  remove = ''
    find "$out/lib/vtsls-language-server/packages" -type d \
      \( -name test -o -name tests -o -name __tests__ \) -prune -exec rm -rf {} +
  '';
}
