# Docker engine.
#
# Options:
#   myModules.applications.docker.enable   Run the Docker daemon.
#
# Accounts join the docker group through their role (core/accounts.nix).
# Membership of the docker group is equivalent to root access.
{ config, lib, ... }:

{
  options.myModules.applications.docker.enable = lib.mkEnableOption "the Docker container engine";

  config = lib.mkIf config.myModules.applications.docker.enable {
    virtualisation.docker = {
      enable = true;
      autoPrune = {
        enable = true;
        dates = "weekly";
      };
    };
  };
}
