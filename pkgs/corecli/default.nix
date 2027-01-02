{
  lib,
  stdenv,
  cmake,
  argparse,
  gdb,
  src,
}:
let
  date = builtins.substring 0 8 src.lastModifiedDate;
  shortRev = src.shortRev or "dirty";
in
stdenv.mkDerivation {
  pname = "corecli";
  version = "1.3-unstable-${date}-${shortRev}";

  inherit src;

  nativeBuildInputs = [ cmake ];
  buildInputs = [ argparse ];

  postPatch = ''
    substituteInPlace Source/GDBProcess.cpp \
      --replace-fail '"/usr/bin/gdb"' '"${lib.getExe gdb}"'

    substituteInPlace CLI/CMakeLists.txt \
      --replace-fail 'include("FetchContent")' 'find_package(argparse REQUIRED)' \
      --replace-fail $'FetchContent_Declare(argparse\n        GIT_REPOSITORY https://github.com/p-ranav/argparse.git\n        GIT_PROGRESS TRUE\n        GIT_TAG v3.0)\nFetchContent_MakeAvailable(argparse)' "" \
      --replace-fail 'target_link_libraries(CoreCLI CoreInject CoreInjectNeedsRoot argparse)' \
                     'target_link_libraries(CoreCLI CoreInject CoreInjectNeedsRoot argparse::argparse)'
  '';

  doInstallCheck = true;
  installCheckPhase = ''
    runHook preInstallCheck
    "$out/bin/CoreCLI" --version | grep -F '1.3'
    "$out/bin/CoreCLI" --help | grep -F -- '--workaroundSandboxes'
    runHook postInstallCheck
  '';

  meta = {
    description = "CLI for CoreInject, a shared library (.so) injector for Linux processes";
    homepage = "https://github.com/Sumandora/CoreInject";
    license = lib.licenses.mit;
    platforms = lib.platforms.linux;
    mainProgram = "CoreCLI";
  };
}
