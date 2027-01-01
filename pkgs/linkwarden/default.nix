{ linkwarden }:
linkwarden.overrideAttrs (old: {
  postInstall = (old.postInstall or "") + ''
    # Next serves compiled assets without webpack's incremental build cache.
    rm -rf "$out/share/linkwarden/apps/web/.next/cache/webpack"
    # Source maps only map stack traces and browser debuggers back to the sources.
    find "$out" -type f \
      \( -name '*.js.map' -o -name '*.mjs.map' -o -name '*.cjs.map' -o -name '*.css.map' -o -name '*.ts.map' \
      -o -name '*.mts.map' -o -name '*.cts.map' -o -name 'next.map' \) \
      -delete
    test -f "$out/share/linkwarden/apps/web/.next/BUILD_ID"
    test -d "$out/share/linkwarden/apps/web/.next/static"
  '';
})
