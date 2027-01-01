{
  veracrypt,
  wxwidgets_3_2,
  zlib,
  pcre2,
  expat,
}:
let
  # wxBase only: no toolkit, and none of the libraries that only the GUI uses.
  wxBase =
    (wxwidgets_3_2.override {
      withMesa = false;
      withWebKit = false;
    }).overrideAttrs
      (old: {
        pname = "wxwidgets-base";
        buildInputs = [
          zlib
          pcre2
          expat
        ];
        configureFlags = [
          "--disable-gui"
          "--disable-precomp-headers"
          "--disable-rpath"
          "--enable-repro-build"
          "--disable-webrequest"
          "--enable-unicode"
          "--enable-compat30"
          "--disable-compat28"
          "--with-zlib=sys"
          "--with-expat=sys"
          "--with-regex=sys"
        ];
        env = removeAttrs (old.env or { }) [ "SEARCH_LIB" ];
      });
in
(veracrypt.override {
  wxwidgets_3_2 = wxBase;
  # Only wraps GTK programs; a null input is ignored.
  wrapGAppsHook3 = null;
}).overrideAttrs
  (old: {
    pname = "veracrypt-console";

    buildFlags = old.buildFlags ++ [ "NOGUI=1" ];

    installPhase = ''
      runHook preInstall
      install -Dm755 Main/veracrypt "$out/bin/veracrypt"
      install -Dm444 License.txt -t "$out/share/doc/veracrypt/"
      runHook postInstall
    '';

    # Runs as an unprivileged user without a display or FUSE.
    doInstallCheck = true;
    installCheckPhase = ''
      runHook preInstallCheck
      export HOME="$TMPDIR"
      "$out/bin/veracrypt" --text --version
      "$out/bin/veracrypt" --text --test
      "$out/bin/veracrypt" --text --non-interactive --create "$TMPDIR/volume.hc" \
        --size 5M --password install-check-password --pim 1 --keyfiles "" \
        --volume-type normal --encryption AES --hash sha-512 \
        --filesystem none --random-source /dev/urandom
      test "$(stat -c %s "$TMPDIR/volume.hc")" = $((5 * 1024 * 1024))
      runHook postInstallCheck
    '';

    meta = old.meta // {
      description = "${old.meta.description} (console only)";
      mainProgram = "veracrypt";
    };
  })
