# Dead files removed from finished builds (pkgs/runtime-trims): source maps, musl
# binaries, tests and help languages. Nothing is rebuilt from source.
final: prev: {
  mermaid-cli = prev.callPackage ../pkgs/runtime-trims/mermaid-cli.nix {
    inherit (prev) mermaid-cli;
  };
  vtsls = prev.callPackage ../pkgs/runtime-trims/vtsls.nix { inherit (prev) vtsls; };
}
