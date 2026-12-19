# Home Manager baseline shared by every human account (see users/default.nix).
# Per-person values such as the Git identity come from the account definition.
{
  myHome = {
    shell = {
      zsh.enable = true;
      starship.enable = true;
      cliTools.enable = true;
    };
    applications = {
      git.enable = true;
      neovim.enable = true;
      tmux.enable = true;
    };
  };

  home.sessionVariables.PAGER = "less -R";

  # Release the accounts were first created with; do not change on upgrades.
  home.stateVersion = "26.11";
}
