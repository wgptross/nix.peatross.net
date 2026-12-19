# Bluetooth.
#
# Options:
#   myModules.hardware.bluetooth.enable   Enable BlueZ and power the adapter at boot.
{ config, lib, ... }:

{
  options.myModules.hardware.bluetooth.enable = lib.mkEnableOption "Bluetooth support";

  config = lib.mkIf config.myModules.hardware.bluetooth.enable {
    hardware.bluetooth = {
      enable = true;
      powerOnBoot = lib.mkDefault true;
    };
  };
}
