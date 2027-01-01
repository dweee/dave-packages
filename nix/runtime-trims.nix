# Dead files removed from finished builds (pkgs/runtime-trims): source maps, musl
# binaries, tests and help languages. Nothing is rebuilt from source.
# libreoffice.override { helpLanguages = [ ... ]; } selects the help to keep.
final: prev:
let
  # Darwin has no wrapper around an unwrapped LibreOffice to rebuild.
  libreoffice =
    package:
    if prev.stdenv.hostPlatform.isLinux then
      prev.callPackage ../pkgs/runtime-trims/libreoffice.nix { libreoffice = package; }
    else
      package;
in
{
  seerr = prev.callPackage ../pkgs/runtime-trims/seerr.nix { inherit (prev) seerr; };
  mermaid-cli = prev.callPackage ../pkgs/runtime-trims/mermaid-cli.nix {
    inherit (prev) mermaid-cli;
  };
  vtsls = prev.callPackage ../pkgs/runtime-trims/vtsls.nix { inherit (prev) vtsls; };
  libreoffice = libreoffice prev.libreoffice;
  libreoffice-qt = libreoffice prev.libreoffice-qt;
}
