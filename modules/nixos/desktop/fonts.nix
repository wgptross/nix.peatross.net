# Fonts for graphical sessions.
#
# Options:
#   myModules.desktop.fonts.enable   Install the font packages below.
{
  config,
  lib,
  pkgs,
  ...
}:

{
  options.myModules.desktop.fonts.enable = lib.mkEnableOption "desktop fonts";

  config = lib.mkIf config.myModules.desktop.fonts.enable {
    fonts = {
      enableDefaultPackages = true;
      packages = with pkgs; [
        noto-fonts
        noto-fonts-color-emoji
        nerd-fonts.jetbrains-mono
      ];
      fontconfig.defaultFonts.monospace = [ "JetBrainsMono Nerd Font" ];
    };
  };
}
