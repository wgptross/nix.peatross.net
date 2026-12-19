# Entry point for every Home Manager module in this repository.
#
# Like the NixOS tree, importing this only declares `myHome.*` options, all
# disabled by default. flake.nix adds it to every user through
# `home-manager.sharedModules`; users/<name>/home.nix enables what they want.
{
  imports = [
    ./shell/cli-tools.nix
    ./shell/starship.nix
    ./shell/zsh.nix

    ./applications/git.nix
    ./applications/neovim.nix
    ./applications/tmux.nix

    ./desktop/kitty.nix
  ];
}
