# UEFI boot with systemd-boot.
#
# Options:
#   myModules.core.boot.enable                 Use systemd-boot on an EFI system.
#   myModules.core.boot.configurationLimit     Boot menu entries to keep.
{ config, lib, ... }:

let
  cfg = config.myModules.core.boot;
in
{
  options.myModules.core.boot = {
    enable = lib.mkEnableOption "systemd-boot on a UEFI system";

    configurationLimit = lib.mkOption {
      type = lib.types.ints.positive;
      default = 10;
      description = "Number of system generations to keep in the boot menu.";
    };
  };

  config = lib.mkIf cfg.enable {
    boot.loader.systemd-boot = {
      enable = true;
      configurationLimit = cfg.configurationLimit;
      editor = false;
    };
    boot.loader.efi.canTouchEfiVariables = lib.mkDefault true;
    boot.tmp.cleanOnBoot = lib.mkDefault true;
  };
}
