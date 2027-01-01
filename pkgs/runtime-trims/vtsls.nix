# vtsls ships the checkout of VS Code's sources it was built from, and tests. The
# server runs from packages/*/dist, which has its copy of the TypeScript extension.
{ callPackage, vtsls }:
callPackage ./repackage.nix { } {
  package = vtsls;
  remove = ''
    packages="$out/lib/vtsls-language-server/packages"
    test -d "$packages/service/vscode"
    rm -rf "$packages/service/vscode"
    find "$packages" -type d \( -name test -o -name tests -o -name __tests__ \) -prune -exec rm -rf {} +
  '';
}
