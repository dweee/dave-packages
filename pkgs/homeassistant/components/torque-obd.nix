{
  lib,
  mkGithubComponent,
}:
mkGithubComponent {
  owner = "JOHLC";
  repo = "Home-Assistant-Torque-OBDII";
  domain = "torque_obd";
  # Pin: newer of refs/heads/main vs refs/heads/2025.12 (GitHub committer date). Bump via scripts/update-torque-obd.sh.
  rev = "27057e8c189cf745b4cd5c0ccc7e5e7ce7e4a30a";
  version = "0-unstable-2026-11-16";
  hash = "sha256-bf+CCr+qQ57WflPCB+fzKfwVh0z0Lsnz/znaj2jllbw=";

  meta = with lib; {
    homepage = "https://github.com/JOHLC/Home-Assistant-Torque-OBDII";
    description = "Home Assistant custom integration for Torque Pro OBD-II telemetry";
    license = licenses.asl20;
  };
}
