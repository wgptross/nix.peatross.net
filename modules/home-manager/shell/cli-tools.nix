# Everyday terminal tools with shell integration.
#
# Options:
#   myHome.shell.cliTools.enable   Install and integrate the tools below.
{
  config,
  lib,
  pkgs,
  ...
}:

{
  options.myHome.shell.cliTools.enable = lib.mkEnableOption "everyday command-line tools";

  config = lib.mkIf config.myHome.shell.cliTools.enable {
    programs = {
      bat.enable = true;
      eza.enable = true;
      fzf.enable = true;
      zoxide.enable = true;
      direnv = {
        enable = true;
        nix-direnv.enable = true;
      };
    };

    home.packages = with pkgs; [
      fd
      ripgrep
      jq
    ];
  };
}
