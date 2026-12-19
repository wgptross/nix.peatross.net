# Desktop workstation (template).
{ ... }:

{
  imports = [
    ./hardware-configuration.nix
    ../../profiles/desktop.nix
    ../../users/nathan
  ];

  networking.hostName = "desktop";

  # Host-specific choices go here, e.g. a GPU driver:
  # services.xserver.videoDrivers = [ "amdgpu" ];

  # Extra browser only on this machine.
  myModules.applications.browsers.chromium = true;

  # Docker is not in the desktop profile; enable it per machine.
  myModules.applications.docker.enable = true;

  # Set to the NixOS release first installed on this machine; never bump it.
  system.stateVersion = "26.11";
}
