# Laptop (template).
{ ... }:

{
  imports = [
    ./hardware-configuration.nix
    ../../profiles/laptop.nix
    ../../users/nathan
  ];

  networking.hostName = "laptop";

  # Fewer boot entries on a small EFI partition.
  myModules.core.boot.configurationLimit = 5;

  # Set to the NixOS release first installed on this machine; never bump it.
  system.stateVersion = "26.11";
}
