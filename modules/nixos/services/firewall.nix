# Stateful firewall. Services open their own ports (for example
# services.openssh.openFirewall), so this module only sets the policy.
#
# Options:
#   myModules.services.firewall.enable   Enable the nftables-based firewall.
#   myModules.services.firewall.allowPing  Answer ICMP echo requests.
{ config, lib, ... }:

let
  cfg = config.myModules.services.firewall;
in
{
  options.myModules.services.firewall = {
    enable = lib.mkEnableOption "the firewall";

    allowPing = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = "Whether to reply to ICMP echo requests.";
    };
  };

  config = lib.mkIf cfg.enable {
    networking.nftables.enable = lib.mkDefault true;
    networking.firewall = {
      enable = true;
      inherit (cfg) allowPing;
      logRefusedConnections = lib.mkDefault false;
    };
  };
}
