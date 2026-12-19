# KDE Plasma 6 with the SDDM login manager.
#
# Options:
#   myModules.desktop.kde.enable   Enable Plasma 6 on Wayland.
{
  config,
  lib,
  pkgs,
  ...
}:

{
  options.myModules.desktop.kde.enable = lib.mkEnableOption "the KDE Plasma 6 desktop";

  config = lib.mkIf config.myModules.desktop.kde.enable {
    services.desktopManager.plasma6.enable = true;
    services.displayManager.sddm = {
      enable = true;
      wayland.enable = true;
    };

    environment.plasma6.excludePackages = with pkgs.kdePackages; [ elisa ];
    services.printing.enable = lib.mkDefault true;
  };
}
