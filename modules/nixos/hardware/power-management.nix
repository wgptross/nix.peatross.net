# Battery-friendly power management for laptops.
#
# Options:
#   myModules.hardware.powerManagement.enable   Enable power-profiles-daemon,
#                                               UPower and lid handling.
#
# power-profiles-daemon is used instead of TLP because Plasma and GNOME
# integrate with it directly; the two must not run together.
{ config, lib, ... }:

{
  options.myModules.hardware.powerManagement.enable = lib.mkEnableOption "laptop power management";

  config = lib.mkIf config.myModules.hardware.powerManagement.enable {
    services.power-profiles-daemon.enable = true;
    services.upower.enable = true;
    services.thermald.enable = lib.mkDefault true;
    powerManagement.enable = true;

    services.logind.settings.Login = {
      HandleLidSwitch = lib.mkDefault "suspend";
      HandleLidSwitchExternalPower = lib.mkDefault "lock";
    };
  };
}
