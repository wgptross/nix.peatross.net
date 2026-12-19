# Home Manager configuration for nathan, shared by every host that imports
# users/nathan. Host-type extras (such as kitty on desktops) are switched on
# by the profiles, not here.
{ ... }:

{
  myHome = {
    shell = {
      zsh.enable = true;
      starship.enable = true;
      cliTools.enable = true;
    };
    applications = {
      git = {
        enable = true;
        userName = "Nathan";
        # userEmail = "you@example.com";
      };
      neovim.enable = true;
      tmux.enable = true;
    };
  };

  home.sessionVariables = {
    PAGER = "less -R";
  };

  # Set once when the user is first created; do not change it on upgrades.
  home.stateVersion = "26.11";
}
