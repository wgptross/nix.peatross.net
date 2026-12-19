# NixOS side of the user "nathan": the account itself and the hook that
# attaches the Home Manager configuration in ./home.nix.
#
# Import this file from any host that should have this user.
{
  config,
  lib,
  pkgs,
  ...
}:

{
  users.users.nathan = {
    isNormalUser = true;
    description = "Nathan";
    extraGroups = [ "wheel" ] ++ lib.optional config.networking.networkmanager.enable "networkmanager";
    shell = pkgs.zsh;

    # No password is set here. After the first install, run `passwd nathan`
    # as root. Public SSH keys are safe to commit, e.g.:
    # openssh.authorizedKeys.keys = [ "ssh-ed25519 AAAA... nathan@laptop" ];
    openssh.authorizedKeys.keys = [ ];
  };

  myModules.applications.docker.users = [ "nathan" ];

  home-manager.users.nathan = ./home.nix;
}
