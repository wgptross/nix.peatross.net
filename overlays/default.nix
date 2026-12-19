# Local overlay: adds this repository's packages to `pkgs`.
# Applied to every host in flake.nix.
{ inputs }:
final: _prev: {
  sysinfo = final.callPackage ../packages/sysinfo { };
  ipfs-health = final.callPackage ../packages/ipfs-health { src = inputs.ipfs-health; };
}
