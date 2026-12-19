# Example local package: wraps config/scripts/sysinfo.sh as a command.
# Exposed as `packages.<system>.sysinfo` and, through overlays/default.nix,
# as `pkgs.sysinfo` inside every host.
{
  writeShellApplication,
  coreutils,
  procps,
}:

writeShellApplication {
  name = "sysinfo";
  runtimeInputs = [
    coreutils
    procps
  ];
  text = builtins.readFile ../../config/scripts/sysinfo.sh;
}
