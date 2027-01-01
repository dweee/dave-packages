# Dead files removed from finished builds (pkgs/runtime-trims): source maps, musl
# binaries, tests and help languages. Nothing is rebuilt from source.
final: prev: {
  vtsls = prev.callPackage ../pkgs/runtime-trims/vtsls.nix { inherit (prev) vtsls; };
}
