# Kitty terminal emulator, for graphical sessions.
#
# Options:
#   myHome.desktop.kitty.enable   Install and configure kitty.
{ config, lib, ... }:

{
  options.myHome.desktop.kitty.enable = lib.mkEnableOption "the kitty terminal";

  config = lib.mkIf config.myHome.desktop.kitty.enable {
    programs.kitty = {
      enable = true;
      font = {
        name = "JetBrainsMono Nerd Font";
        size = 11;
      };
      settings = {
        scrollback_lines = 10000;
        enable_audio_bell = false;
        confirm_os_window_close = 0;
      };
    };
  };
}
