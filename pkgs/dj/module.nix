{
  packages,
  packageTarget,
  installUdevRules ? false,
}:
{
  config,
  lib,
  pkgs,
  ...
}:

let
  cfg = config.programs.dj;
  catalog = packages.${pkgs.stdenv.hostPlatform.system} or { };
in
{
  options.programs.dj = {
    enable = lib.mkEnableOption "the DJ performance and USB preparation tools";

    packages = lib.mkOption {
      type = lib.types.listOf lib.types.package;
      default = lib.attrVals (lib.filter (name: builtins.hasAttr name catalog) [
        "mixxx"
        "rbxport"
        "baken"
      ]) catalog;
      defaultText = lib.literalMD "Mixxx, rbxport and Bake’n Deck where available";
      description = "DJ applications and preparation tools to install.";
    };
  };

  config = lib.mkIf cfg.enable (
    lib.mkMerge [
      (lib.setAttrByPath packageTarget cfg.packages)
      (lib.optionalAttrs installUdevRules {
        services.udev.packages = cfg.packages;
      })
    ]
  );
}
