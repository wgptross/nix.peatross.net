# Neovim as the default editor, configured from a plain Lua dotfile in
# config/files/nvim so it can be edited without touching Nix.
#
# Options:
#   myHome.applications.neovim.enable   Install and configure Neovim.
{ config, lib, ... }:

{
  options.myHome.applications.neovim.enable = lib.mkEnableOption "Neovim";

  config = lib.mkIf config.myHome.applications.neovim.enable {
    programs.neovim = {
      enable = true;
      defaultEditor = true;
      viAlias = true;
      vimAlias = true;
    };

    xdg.configFile."nvim/init.lua".source = ../../../config/files/nvim/init.lua;
  };
}
