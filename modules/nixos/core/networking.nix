# Networking with NetworkManager (wired, Wi-Fi and VPN from one tool).
#
# Options:
#   myModules.core.networking.enable   Enable NetworkManager and systemd-resolved.
{ config, lib, ... }:

{
  options.myModules.core.networking.enable = lib.mkEnableOption "NetworkManager-based networking";

  config = lib.mkIf config.myModules.core.networking.enable {
    networking.networkmanager.enable = true;
    services.resolved.enable = lib.mkDefault true;
  };
}
