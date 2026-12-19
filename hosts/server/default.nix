# Headless server (template).
{ ... }:

{
  imports = [
    ./hardware-configuration.nix
    ../../profiles/server.nix
    ../../users/nathan
  ];

  networking.hostName = "server";

  # Servers usually keep UTC.
  myModules.core.locale.timeZone = "UTC";

  # Example of opening a host-specific port:
  # networking.firewall.allowedTCPPorts = [ 443 ];

  # Set to the NixOS release first installed on this machine; never bump it.
  system.stateVersion = "26.11";
}
