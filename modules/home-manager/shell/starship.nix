# Starship prompt. Hooks into whichever shells Home Manager manages.
#
# Options:
#   myHome.shell.starship.enable   Enable the prompt.
{ config, lib, ... }:

{
  options.myHome.shell.starship.enable = lib.mkEnableOption "the Starship prompt";

  config = lib.mkIf config.myHome.shell.starship.enable {
    programs.starship = {
      enable = true;
      settings = {
        add_newline = false;
        command_timeout = 1000;
        nix_shell.symbol = "nix ";
      };
    };
  };
}
