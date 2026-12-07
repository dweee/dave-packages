# Fails when omarchy-omamobile's listed patch series and the pinned Omamobile
# source's patches directory diverge. The series is listed by hand so that
# evaluation never has to fetch the source (no import from derivation).
{
  lib,
  runCommand,
  omarchy-omamobile,
  omamobileSource ? omarchy-omamobile.omamobileSource,
}:
runCommand "omamobile-series-check"
  {
    listed = lib.concatLines omarchy-omamobile.omamobileSeriesNames;
    passAsFile = [ "listed" ];
  }
  ''
    dir=${omamobileSource}/packages/omamobile-omarchy/patches
    (cd "$dir" && ls -1 | LC_ALL=C sort) > actual
    LC_ALL=C sort "$listedPath" > expected
    if ! diff -u expected actual; then
      echo "omamobile-omarchy patch list in pkgs/omamobile/omarchy.nix (-) differs from $dir (+)" >&2
      exit 1
    fi
    touch $out
  ''
