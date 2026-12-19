# OpenSSH server with key-only authentication.
#
# Options:
#   myModules.services.openssh.enable   Run sshd and open port 22.
#
# Authorised public keys are set per user (see users/<name>/default.nix).
{ config, lib, ... }:

{
  options.myModules.services.openssh.enable = lib.mkEnableOption "the OpenSSH server";

  config = lib.mkIf config.myModules.services.openssh.enable {
    services.openssh = {
      enable = true;
      openFirewall = true;
      settings = {
        PasswordAuthentication = false;
        KbdInteractiveAuthentication = false;
        PermitRootLogin = "no";
      };
    };
  };
}
