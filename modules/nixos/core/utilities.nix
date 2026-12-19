# Small set of tools every machine should have, including rescue situations.
#
# Options:
#   myModules.core.utilities.enable   Install the packages below system-wide.
{
  config,
  lib,
  pkgs,
  ...
}:

{
  options.myModules.core.utilities.enable = lib.mkEnableOption "essential system utilities";

  config = lib.mkIf config.myModules.core.utilities.enable {
    environment.systemPackages = with pkgs; [
      curl
      file
      git
      htop
      lsof
      pciutils
      rsync
      tree
      unzip
      usbutils
      vim
      wget
      zip
    ];

    # Users may pick zsh as their login shell; NixOS must know about it.
    programs.zsh.enable = true;
  };
}
