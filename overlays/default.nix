# Local overlay: adds this repository's packages to `pkgs`.
# Applied to every host in flake.nix.
final: _prev: {
  sysinfo = final.callPackage ../packages/sysinfo { };
}
