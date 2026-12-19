# PLACEHOLDER: this is not a real hardware configuration.
#
# This host is a template. Before installing it on a machine, replace this
# whole file with the output generated on that machine:
#
#   sudo nixos-generate-config --show-hardware-config > hosts/desktop/hardware-configuration.nix
#
# Until then the host evaluates and builds, but refuses to be activated
# (see modules/nixos/hardware/placeholder.nix).
{ lib, ... }:

{
  myModules.hardware.placeholder.enable = true;
  nixpkgs.hostPlatform = lib.mkDefault "x86_64-linux";
}
