# PySide6 with only the modules StemLab imports. The full package pulls in Qt WebEngine,
# Qt 3D, Qt Designer and about twenty more Qt modules.
{
  lib,
  pkgs,
  stdenv,
  python,
  toPythonModule,
  pyside6,
  shiboken6,
}:
toPythonModule (stdenv.mkDerivation {
  # The same name gives store paths of the same length, which can be replaced in binaries.
  inherit (pyside6) name version;
  propagatedBuildInputs = [shiboken6];
  dontUnpack = true;
  dontConfigure = true;
  dontBuild = true;
  dontStrip = true;
  dontPatchELF = true;
  dontWrapQtApps = true;
  installPhase = ''
    runHook preInstall
    ${lib.optionalString stdenv.hostPlatform.isDarwin ''
      # A clone of a file in a compressed store ends up empty; see torch-runtime.nix.
      cp() { command cp --reflink=never "$@"; }
    ''}
    mkdir -p "$out/${python.sitePackages}/PySide6"
    cp -P ${pyside6}/lib/libpyside6.* "$out/lib"
    cd ${pyside6}/${python.sitePackages}
    cp -r PySide6.egg-info "$out/${python.sitePackages}"
    cp -r PySide6/{*.py,support} PySide6/Qt{Core,Gui,Multimedia,Network,Widgets}.abi3.so "$out/${python.sitePackages}/PySide6"
    chmod -R u+w "$out"
    cd "$out"
    { grep -rlZF ${pyside6} "$out" || true; } | xargs -0r sed -i "s|${pyside6}|$out|g"
    ${lib.optionalString stdenv.hostPlatform.isDarwin ''
      find "$out" -type f \( -name '*.dylib' -o -name '*.so' \) -print0 \
        | xargs -0r -n1 ${lib.getExe' pkgs.darwin.sigtool "codesign"} -f -s -
    ''}
    runHook postInstall
  '';
  disallowedReferences = [pyside6 pkgs.qt6.qt3d];
  meta = {inherit (pyside6.meta) description homepage license platforms;};
})
