# Server profile: headless, reachable over SSH, ready to run containers.
{ lib, ... }:

{
  imports = [ ./minimal.nix ];

  myModules = {
    services = {
      openssh.enable = lib.mkDefault true;
      nodeExporter.enable = lib.mkDefault true;
    };
    applications = {
      docker.enable = lib.mkDefault true;
      serverUtilities.enable = lib.mkDefault true;
      monitoringTools.enable = lib.mkDefault true;
    };
  };

  # Headless machines do not need the NixOS manual installed.
  documentation.nixos.enable = lib.mkDefault false;
}
