# Desktop profile: a full graphical workstation.
{ lib, ... }:

{
  imports = [ ./minimal.nix ];

  myModules = {
    desktop = {
      kde.enable = lib.mkDefault true;
      fonts.enable = lib.mkDefault true;
    };
    hardware = {
      audio.enable = lib.mkDefault true;
      bluetooth.enable = lib.mkDefault true;
      graphics.enable = lib.mkDefault true;
    };
    applications = {
      browsers.enable = lib.mkDefault true;
      desktopApps.enable = lib.mkDefault true;
      development.enable = lib.mkDefault true;
    };
  };

  # Turn on graphical Home Manager modules for every user on desktop machines.
  home-manager.sharedModules = [
    { myHome.desktop.kitty.enable = lib.mkDefault true; }
  ];
}
