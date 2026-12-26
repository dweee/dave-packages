final: prev: {
  # 1.4.44 calls the Wayland macro even when GTK uses the Quartz backend.
  remmina = prev.remmina.overrideAttrs (
    old:
    prev.lib.optionalAttrs (old.version == "1.4.44") {
      postPatch = (old.postPatch or "") + ''
        wayland_macro='#define IS_WAYLAND(widget) (GDK_IS_WAYLAND_DISPLAY(gtk_widget_get_display(GTK_WIDGET(widget))))'
        substituteInPlace src/rcw.c --replace-fail "$wayland_macro" \
          "#ifdef GDK_WINDOWING_WAYLAND
        $wayland_macro
        #else
        #define IS_WAYLAND(widget) FALSE
        #endif"
      '';
    }
  );

  # LLVM's Darwin strip mistakes the ICO header for COFF and expands this
  # 19 KiB resource to 771 MiB. Same exclusion as nixpkgs PR #299480.
  # Spicetify inherits this attribute when overriding the base package.
  spotify = prev.spotify.overrideAttrs (old: {
    stripExclude =
      (old.stripExclude or [ ]) ++ prev.lib.optionals prev.stdenv.hostPlatform.isDarwin [ "favicon.ico" ];
  });

  # gnustep-base 1.29.0 does not configure with Clang 23 (nixpkgs cdaea047), which
  # breaks unar, unblob and REA. These are the two patches of nixpkgs#607236; drop
  # this once the locked nixpkgs has them.
  gnustep-base =
    if
      prev.lib.versionAtLeast prev.clangStdenv.cc.version "23"
      && !builtins.any (p: prev.lib.hasPrefix "bace6f54" (p.name or "")) prev.gnustep-base.patches
    then
      prev.gnustep-base.overrideAttrs (old: {
        patches = old.patches ++ [
          (prev.fetchpatch {
            url = "https://github.com/gnustep/libs-base/commit/bace6f54fd5fb882cb3adc79c87cc82d5c6d9c70.patch";
            hash = "sha256-+dYOpMulyB2A4O2yILrE0EhrerEmhmN1jY4xwgdxcYo=";
          })
          (prev.fetchpatch {
            url = "https://github.com/gnustep/libs-base/commit/4a61eee44f537e5f83f68d447c29a6e5b6e40fdc.patch";
            hash = "sha256-f3v4JxHnUnIoyfecXx4B051OKyWXLLpHrUZbP9N4WYI=";
          })
        ];
      })
    else
      prev.gnustep-base;

  # Nachtalb/redlib fork with named MAIN FEEDS. Review steps for moving the pin
  # are in pkgs/redlib/README.md.
  redlib = prev.callPackage ../pkgs/redlib { };

  # dorion 6.13.2 builds webkitgtk_4_1 with enableExperimental (WebRTC/WebXR),
  # and experimental flips WebKit's USE_VULKAN on; its cmake then hard-requires
  # volk (zeux/volk, the Vulkan meta-loader), which the nixpkgs expression
  # never adds (2.54.x, still absent on master). Without it webkitgtk fails to
  # configure — and nothing caches the experimental variant anyway (hydra only
  # builds the default). Note: pkgs.volk is GNU Radio's unrelated "Vector
  # Optimized Library of Kernels"; the Vulkan one is vulkan-volk. Only the
  # experimental variant is touched, so the hydra-built default webkitgtk_4_1
  # drv — and its cache hits for every other consumer — stay byte-identical.
  # volk.h also includes Vulkan SDK headers; volk's output does not propagate
  # vulkan-headers, so WebKit's WebProcess compilation needs it explicitly.
  # Drop when nixpkgs adds both inputs under enableExperimental.
  dorion = prev.dorion.override {
    webkitgtk_4_1 =
      (prev.webkitgtk_4_1.override {
        enableExperimental = true;
        librice = import ../pkgs/librice-capi.nix { librice = prev.librice; };
      }).overrideAttrs
        (old: {
          buildInputs = (old.buildInputs or [ ]) ++ [
            final.vulkan-volk
            final.vulkan-headers
          ];
        });
  };

  # librustdesk.so embeds the store paths of rustc (panic locations under
  # lib/rustlib) and the unwrapped gcc (a build-flags string). Neither is
  # loaded at runtime, but together they pin ~1.9 GiB (rustc, llvm-lib, gcc)
  # on every host with RustDesk. gcc's -lib output stays: libstdc++ and
  # libgcc_s are real runtime dependencies.
  rustdesk-flutter = prev.rustdesk-flutter.overrideAttrs (old: {
    nativeBuildInputs = (old.nativeBuildInputs or [ ]) ++ [ final.removeReferencesTo ];
    postFixup = (old.postFixup or "") + ''
      find "$out" -name librustdesk.so -type f | while IFS= read -r so; do
        # grep exits 1 when the library contains no compiler references.
        { grep -aoE "$NIX_STORE/[a-z0-9]{32}-(rustc|gcc)-[0-9.]+(-lib)?" "$so" || test "$?" -eq 1; } \
          | sort -u | while IFS= read -r ref; do
            case "$ref" in *-lib) continue ;; esac
            remove-references-to -t "$ref" "$so"
          done
      done
    '';
  });

  # The fastfetch wrapper puts every runtime dependency's lib/ on
  # LD_LIBRARY_PATH. On Darwin that list includes apple-sdk_15, whose stubs dyld
  # never loads, so the wrapper pins the whole SDK (~0.43 GiB). Only the cheap
  # wrapper changes; fastfetch-unwrapped stays the cached build.
  fastfetch =
    if prev.stdenv.hostPlatform.isDarwin then
      prev.fastfetch.override {
        runtimeDependencies = builtins.filter (
          dep: !(prev.lib.hasPrefix "apple-sdk" (dep.pname or (prev.lib.getName dep)))
        ) prev.fastfetch.runtimeDependencies;
      }
    else
      prev.fastfetch;
}
