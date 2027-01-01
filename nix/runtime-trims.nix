# Dead files removed from finished builds (pkgs/runtime-trims): source maps, musl
# binaries, tests and help languages. Nothing is rebuilt from source.
# libreoffice.override { helpLanguages = [ ... ]; } selects the help to keep.
#
# Linux only, and the package unchanged elsewhere: the copy rewrites its own store
# path inside binaries, and a changed Mach-O file would need a new signature,
# which this does not make.
final: prev:
let
  linux = prev.stdenv.hostPlatform.isLinux;
  # callPackage fills arguments from the final set, which would be the copy itself.
  trimmed =
    name:
    if linux then
      prev.callPackage (../pkgs/runtime-trims + "/${name}.nix") { ${name} = prev.${name}; }
    else
      prev.${name};
  libreoffice =
    package:
    if linux then
      prev.callPackage ../pkgs/runtime-trims/libreoffice.nix { libreoffice = package; }
    else
      package;
in
{
  seerr = trimmed "seerr";
  mermaid-cli = trimmed "mermaid-cli";
  vtsls = trimmed "vtsls";
  libreoffice = libreoffice prev.libreoffice;
  libreoffice-qt = libreoffice prev.libreoffice-qt;
}
