# Entry point for every NixOS module in this repository.
#
# Importing this file only *declares* options. Every `myModules.*` option is
# disabled by default, so importing the tree changes nothing until a profile
# or host enables something. Each file listed here can also be imported on its
# own.
{
  imports = [
    ./core/accounts.nix
    ./core/boot.nix
    ./core/locale.nix
    ./core/networking.nix
    ./core/nix.nix
    ./core/security.nix
    ./core/utilities.nix

    ./applications/browsers.nix
    ./applications/desktop-apps.nix
    ./applications/development.nix
    ./applications/docker.nix
    ./applications/monitoring-tools.nix
    ./applications/server-utilities.nix

    ./desktop/fonts.nix
    ./desktop/kde.nix

    ./hardware/audio.nix
    ./hardware/bluetooth.nix
    ./hardware/graphics.nix
    ./hardware/placeholder.nix
    ./hardware/power-management.nix

    ./services/firewall.nix
    ./services/ipfs-health.nix
    ./services/kubo.nix
    ./services/node-exporter.nix
    ./services/openssh.nix
  ];
}
