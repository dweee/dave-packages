{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.programs.openlogi;
in
{
  options.programs.openlogi = {
    enable = lib.mkEnableOption "OpenLogi device manager";
    package = lib.mkPackageOption pkgs "openlogi" { };
    launchAtLogin = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = "Start the OpenLogi agent with the graphical session.";
    };
  };
  config = lib.mkIf cfg.enable {
    environment.systemPackages = [ cfg.package ];
    launchd.user.agents.openlogi-agent = lib.mkIf cfg.launchAtLogin {
      serviceConfig = {
        ProgramArguments = [ "${cfg.package}/bin/openlogi-agent" ];
        RunAtLoad = true;
        LimitLoadToSessionType = "Aqua";
      };
    };
  };
}
