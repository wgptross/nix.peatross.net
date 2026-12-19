# Docker engine.
#
# Options:
#   myModules.applications.docker.enable   Run the Docker daemon.
#   myModules.applications.docker.users    Users added to the `docker` group.
#
# Note: membership of the docker group is equivalent to root access.
{ config, lib, ... }:

let
  cfg = config.myModules.applications.docker;
in
{
  options.myModules.applications.docker = {
    enable = lib.mkEnableOption "the Docker container engine";

    users = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [ ];
      example = [ "nathan" ];
      description = "Users allowed to talk to the Docker daemon.";
    };
  };

  config = lib.mkIf cfg.enable {
    virtualisation.docker = {
      enable = true;
      autoPrune = {
        enable = true;
        dates = "weekly";
      };
    };

    users.groups.docker.members = cfg.users;
  };
}
