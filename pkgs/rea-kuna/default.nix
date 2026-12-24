{
  lib,
  callPackage,
  ghidra-bin,
  writeShellApplication,
  rea,
  kuna,
  jdk25,
}:
let
  # REA 7.2 requires Ghidra 12.2 and JDK 25.
  ghidra-kuna = callPackage ../ghidra-kuna {
    ghidra = ghidra-bin;
    openjdk25 = jdk25;
  };
in
(writeShellApplication {
  name = "rea";
  runtimeInputs = [
    kuna
    jdk25
  ];
  text = ''
    export GHIDRA_INSTALL_DIR="''${GHIDRA_INSTALL_DIR:-${ghidra-kuna}/lib/ghidra}"
    export NIX_GHIDRAHOME="$GHIDRA_INSTALL_DIR/Ghidra"
    export JAVA_HOME="''${JAVA_HOME:-${jdk25.home}}"
    export REA_KUNA_COMMAND="''${REA_KUNA_COMMAND:-${kuna}/bin/kuna}"
    export REA_ANALYSIS_PROVIDER="''${REA_ANALYSIS_PROVIDER:-ghidra}"
    exec ${lib.getExe rea} "$@"
  '';
  meta = rea.meta;
}).overrideAttrs
  (_: {
    passthru = { inherit rea kuna ghidra-kuna; };
  })
