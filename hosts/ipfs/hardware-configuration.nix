# PLACEHOLDER: this is not a real hardware configuration.
#
# Before installing this host, replace this whole file with the output
# generated on the IPFS server itself:
#
#   sudo nixos-generate-config --show-hardware-config > hosts/ipfs/hardware-configuration.nix
#
# Until then the host evaluates and builds, but refuses to be activated
# (see modules/nixos/hardware/placeholder.nix).
{ lib, ... }:

{
  myModules.hardware.placeholder.enable = true;
  nixpkgs.hostPlatform = lib.mkDefault "x86_64-linux";
}
