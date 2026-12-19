# Minimal profile: what every machine needs to boot, get online, and be
# administered safely. Every other profile builds on this one.
#
# Values use lib.mkDefault so a host can override any of them.
{ lib, ... }:

{
  imports = [ ../modules/nixos ];

  myModules = {
    core = {
      boot.enable = lib.mkDefault true;
      locale.enable = lib.mkDefault true;
      networking.enable = lib.mkDefault true;
      nix.enable = lib.mkDefault true;
      security.enable = lib.mkDefault true;
      utilities.enable = lib.mkDefault true;
    };
    services.firewall.enable = lib.mkDefault true;
  };

  # Users are declared in Nix; passwords are set imperatively with `passwd`
  # (or with a secrets manager later) so no hash is ever committed.
  users.mutableUsers = lib.mkDefault true;
}
