# General-purpose graphical applications.
#
# Options:
#   myModules.applications.desktopApps.enable   Install the packages below.
{
  config,
  lib,
  pkgs,
  ...
}:

{
  options.myModules.applications.desktopApps.enable =
    lib.mkEnableOption "general desktop applications";

  config = lib.mkIf config.myModules.applications.desktopApps.enable {
    environment.systemPackages = with pkgs; [
      libreoffice-qt
      mpv
      thunderbird
      vlc
    ];
  };
}
