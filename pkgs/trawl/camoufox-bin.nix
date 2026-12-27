# Camoufox Firefox binary (not built from source). The version and hashes are
# TRAWL's packages/browser/browser-catalog.json, and the steps follow its
# apps/api/Dockerfile. uBlock Origin is bundled with the browser; the GeoIP
# database is pinned here so that nothing fetches it at runtime.
{
  lib,
  stdenv,
  fetchurl,
  unzip,
  autoPatchelfHook,
  patchelfUnstable,
  alsa-lib,
  at-spi2-atk,
  atk,
  cairo,
  cups,
  dbus,
  dbus-glib,
  fontconfig,
  freetype,
  gdk-pixbuf,
  glib,
  gtk3,
  libdrm,
  libgbm,
  libGL,
  libva,
  libxkbcommon,
  nspr,
  nss,
  pango,
  pciutils,
  pipewire,
  curl,
  python3,
  trawlSrc,
  libx11,
  libxcomposite,
  libxcursor,
  libxdamage,
  libxext,
  libxfixes,
  libxi,
  libxrandr,
  libxrender,
  libxscrnsaver,
  libxtst,
  libxcb,
}: let
  version = "159.0-beta.43";

  camoufoxAssets = {
    x86_64-linux = {
      zip = "camoufox-159.0-beta.43-lin.x86_64.zip";
      hash = "sha256-kxX/M3tzC2l6FymLN1dZRQNqJge4iHWekAvDH3+RDLI=";
    };
    aarch64-linux = {
      zip = "camoufox-159.0-beta.43-lin.arm64.zip";
      hash = "sha256-S1fLpa6IOIwkQCANryJXviQM8erCwrOt/x4uzaGQDBY=";
    };
  };

  asset =
    camoufoxAssets.${stdenv.hostPlatform.system}
    or (throw "camoufox-bin: unsupported system ${stdenv.hostPlatform.system}");

  # Upstream keeps only its two newest daily releases: scripts/update-geoip.py keeps this pin current.
  geoipPin = lib.importJSON ./geoip.json;
  geoip = fetchurl {
    name = "GeoLite2-City.mmdb";
    inherit (geoipPin) url hash;
  };

in
  stdenv.mkDerivation {
    pname = "camoufox-bin";
    inherit version;

    src = fetchurl {
      name = asset.zip;
      url = "https://github.com/daijro/camoufox/releases/download/v${version}/${asset.zip}";
      inherit (asset) hash;
    };

    nativeBuildInputs = [
      unzip
      autoPatchelfHook
      patchelfUnstable
      python3
    ];

    buildInputs = [
      alsa-lib
      at-spi2-atk
      atk
      cairo
      cups
      dbus
      dbus-glib
      fontconfig
      freetype
      gdk-pixbuf
      glib
      gtk3
      libdrm
      libgbm
      libGL
      libxkbcommon
      nspr
      nss
      pango
      stdenv.cc.cc.lib
      libx11
      libxcomposite
      libxcursor
      libxdamage
      libxext
      libxfixes
      libxi
      libxrandr
      libxrender
      libxscrnsaver
      libxtst
      libxcb
    ];

    runtimeDependencies = [
      curl
      libva.out
      pciutils
    ];

    appendRunpaths = [
      "${pipewire}/lib"
    ];

    # Firefox uses relrhack; clobbering PT_NOTE breaks the binary.
    patchelfFlags = ["--no-clobber-old-sections"];

    dontStrip = true;

    unpackPhase = ''
      runHook preUnpack
      mkdir -p source
      unzip -q "$src" -d source
      runHook postUnpack
    '';

    sourceRoot = "source";

    installPhase = ''
      runHook preInstall

      mkdir -p $out
      cp -a . $out/

      printf '{"version":"159.0","release":"beta.43"}\n' > $out/version.json

      cp ${geoip} $out/GeoLite2-City.mmdb

      # Linux-only profiles, as upstream's image: drop the macOS and Windows fonts.
      rm -rf $out/fonts/M $out/fonts/W $out/fonts/MW $out/fonts/macos $out/fonts/windows

      chmod -R u+w $out
      # Load the bundled certificate revocations before the first pooled window.
      python3 ${trawlSrc}/packages/browser/security/prepare-onecrl.py $out

      chmod -R u+w $out
      find $out -type f \( -name camoufox-bin -o -name firefox -o -name firefox-bin -o -name camoufox \) -exec chmod 755 {} +

      runHook postInstall
    '';

    # CAMOUFOX_EXECUTABLE_PATH is $out/camoufox (ELF, not a wrapper).
    passthru = {
      geoipRelease = geoipPin.release;
      inherit geoip;
    };

    meta = {
      description = "Camoufox Firefox binary for TRAWL";
      homepage = "https://github.com/daijro/camoufox";
      license = lib.licenses.mpl20;
      sourceProvenance = with lib.sourceTypes; [binaryNativeCode];
      platforms = lib.attrNames camoufoxAssets;
    };
  }
