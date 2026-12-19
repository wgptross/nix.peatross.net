# Laptop profile: the desktop profile plus battery and lid handling.
{ lib, ... }:

{
  imports = [ ./desktop.nix ];

  myModules.hardware.powerManagement.enable = lib.mkDefault true;

  # Laptops are usually on untrusted networks.
  myModules.services.firewall.allowPing = lib.mkDefault false;
}
