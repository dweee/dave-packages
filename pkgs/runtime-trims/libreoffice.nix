# LibreOffice with the offline help of only some languages. The unwrapped build is
# repackaged; only the wrapper around it is built again.
{
  callPackage,
  lib,
  libreoffice,
  helpLanguages ? [
    "en-US"
    "en-GB"
    "pt"
    "pt-BR"
  ],
  # The wrapper's own arguments, such as extraMakeWrapperArgs.
  ...
}@args:
libreoffice.override (
  removeAttrs args [
    "callPackage"
    "lib"
    "libreoffice"
    "helpLanguages"
  ]
  // {
    unwrapped = callPackage ./repackage.nix { } {
      package = libreoffice.unwrapped;
      remove = ''
        help="$out/lib/libreoffice/help"
        test -d "$help"
        for directory in "$help"/*/; do
          case " ${lib.concatStringsSep " " helpLanguages} " in
            *" $(basename "$directory") "*) ;;
            *) rm -r "$directory" ;;
          esac
        done
      '';
    };
  }
)
