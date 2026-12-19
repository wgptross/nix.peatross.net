# Interactive tools for looking at what a machine is doing.
#
# Options:
#   myModules.applications.monitoringTools.enable   Install the packages below.
{
  config,
  lib,
  pkgs,
  ...
}:

{
  options.myModules.applications.monitoringTools.enable =
    lib.mkEnableOption "system monitoring tools";

  config = lib.mkIf config.myModules.applications.monitoringTools.enable {
    environment.systemPackages = with pkgs; [
      btop
      iftop
      iotop
      lm_sensors
      smartmontools
      sysstat
    ];
  };
}
