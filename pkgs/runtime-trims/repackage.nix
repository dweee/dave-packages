# Copies a finished package without its dead files, so nothing is rebuilt from
# source. The copy keeps the original's name: both store paths then have the same
# length, and the copy's references to the original can be rewritten, also inside
# binaries. The original must not remain in the closure.
{ lib, stdenv }:
{
  package,
  # Shell commands that delete files below $out. removeSourceMaps and
  # removeMuslBinaries are available.
  remove,
}:
let
  outputs = package.outputs or [ "out" ];
  originals = map (output: package.${output}) outputs;
in
# Applying the overlay twice must not copy the copy.
if package ? untrimmed then
  package
else
  stdenv.mkDerivation {
    inherit (package) name;
    inherit outputs;
    dontUnpack = true;
    dontConfigure = true;
    dontBuild = true;
    dontFixup = true;
    installPhase = ''
      runHook preInstall

      # Source maps only map stack traces and debuggers back to the sources.
      removeSourceMaps() {
        find "$1" -type f \
          \( -name '*.js.map' -o -name '*.mjs.map' -o -name '*.cjs.map' -o -name '*.css.map' -o -name '*.ts.map' \
          -o -name '*.mts.map' -o -name '*.cts.map' -o -name 'next.map' \) \
          -delete
      }
      # Native Node modules for musl, which glibc systems never load.
      removeMuslBinaries() {
        ${lib.optionalString stdenv.hostPlatform.isGnu ''
          find "$1" -path '*/node_modules/*' -type d -name '*linux*musl*' -prune -exec rm -rf {} +
          find "$1" -type f -name '*.musl.node' -delete
        ''}
        :
      }

      old=(${toString originals})
      new=()
      rewrite=()
      search=()
      index=0
      for output in ${toString outputs}; do
        new+=("''${!output}")
        # On a Mac with a compressed store, a plain cp clones the compressed file,
        # which Nix then empties while registering the output.
        cp -a --no-preserve=ownership ${lib.optionalString stdenv.hostPlatform.isDarwin "--reflink=never"} \
          "''${old[index]}/." "''${!output}"
        chmod -R u+w "''${!output}"
        search+=(-e "''${old[index]}")
        rewrite+=(-e "s|''${old[index]}|''${!output}|g")
        index=$((index + 1))
      done

      ${remove}

      # Links that the removal left without a target.
      for index in "''${!new[@]}"; do
        while IFS= read -r -d "" link; do
          if [ -e "''${old[index]}''${link#"''${new[index]}"}" ]; then
            rm "$link"
          fi
        done < <(find "''${new[index]}" -xtype l -print0)
      done

      { grep -rlZF "''${search[@]}" -- "''${new[@]}" || true; } | xargs -0r sed -i "''${rewrite[@]}"
      while IFS= read -r -d "" link; do
        target=$(readlink "$link")
        moved=$(printf '%s' "$target" | sed "''${rewrite[@]}")
        [ "$moved" = "$target" ] || ln -sfn "$moved" "$link"
      done < <(find "''${new[@]}" -type l -print0)

      runHook postInstall
    '';
    disallowedReferences = originals;
    passthru = removeAttrs (package.passthru or { }) [ "updateScript" ] // {
      inherit (package) pname version;
      untrimmed = package;
    };
    inherit (package) meta;
  }
