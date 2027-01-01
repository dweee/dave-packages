# Dead files removed from finished builds (pkgs/runtime-trims): source maps, musl
# binaries, tests and help languages. Nothing is rebuilt from source.
final: prev: {
  seerr = prev.callPackage ../pkgs/runtime-trims/seerr.nix { inherit (prev) seerr; };
  mermaid-cli = prev.callPackage ../pkgs/runtime-trims/mermaid-cli.nix {
    inherit (prev) mermaid-cli;
  };
  vtsls = prev.callPackage ../pkgs/runtime-trims/vtsls.nix { inherit (prev) vtsls; };
}
