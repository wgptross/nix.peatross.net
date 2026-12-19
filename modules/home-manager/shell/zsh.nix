# Zsh with completion, history and autosuggestions.
#
# Options:
#   myHome.shell.zsh.enable   Configure zsh for this user.
#
# To make zsh the login shell, also set `users.users.<name>.shell = pkgs.zsh`
# in the NixOS user definition.
{ config, lib, ... }:

{
  options.myHome.shell.zsh.enable = lib.mkEnableOption "zsh";

  config = lib.mkIf config.myHome.shell.zsh.enable {
    programs.zsh = {
      enable = true;
      enableCompletion = true;
      autosuggestion.enable = true;
      syntaxHighlighting.enable = true;

      history = {
        size = 50000;
        save = 50000;
        ignoreDups = true;
        share = true;
      };

      shellAliases = {
        ll = "ls -lh";
        la = "ls -lah";
        ".." = "cd ..";
      };
    };
  };
}
