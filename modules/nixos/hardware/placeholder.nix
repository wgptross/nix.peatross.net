# Stand-in for a host whose real hardware-configuration.nix has not been
# generated yet.
#
# The template hosts in ./hosts ship with a hardware-configuration.nix that
# only sets `myModules.hardware.placeholder.enable = true`. That lets the
# flake evaluate and build them (so `nix flake check` covers every host)
# while making it impossible to activate them by accident:
#
#   * the root file system is a tmpfs and no boot loader is installed, and
#   * a pre-switch check makes `nixos-rebuild switch/boot/test` fail.
#
# None of this describes real hardware. Replacing the host's
# hardware-configuration.nix with the output of
# `nixos-generate-config --show-hardware-config` removes all of it.
#
# Options:
#   myModules.hardware.placeholder.enable   Mark the host as not yet installed.
{ config, lib, ... }:

{
  options.myModules.hardware.placeholder.enable =
    lib.mkEnableOption "evaluation-only stand-ins for a host without real hardware configuration";

  config = lib.mkIf config.myModules.hardware.placeholder.enable {
    fileSystems."/" = {
      device = "none";
      fsType = "tmpfs";
    };
    boot.loader.grub.enable = false;
    boot.loader.systemd-boot.enable = lib.mkForce false;

    warnings = [
      ''
        Host "${config.networking.hostName}" is a template: its hardware-configuration.nix
        is a placeholder. Generate the real one on the target machine with
        `nixos-generate-config --show-hardware-config` before switching to it.
      ''
    ];

    system.preSwitchChecks.placeholderHardware = ''
      echo "Refusing to activate ${config.networking.hostName}: hardware-configuration.nix is a placeholder." >&2
      echo "Run 'nixos-generate-config --show-hardware-config' on this machine and commit the result." >&2
      exit 1
    '';
  };
}
