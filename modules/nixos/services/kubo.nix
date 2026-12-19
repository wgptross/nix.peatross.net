# IPFS node (Kubo), using the native services.kubo module.
#
# The RPC API is an admin API (anyone who reaches it can add, pin, delete and
# change config), so it is bound to localhost only. The gateway is also local;
# put a reverse proxy in front of it if it should be public. Only the swarm
# port (4001 TCP/UDP) is opened, so the node can talk to the IPFS network.
#
# Options:
#   myModules.services.kubo.enable        Run the Kubo daemon.
#   myModules.services.kubo.storageMax    Datastore.StorageMax, e.g. "500GB".
#   myModules.services.kubo.openSwarmPort Open 4001/tcp+udp in the firewall.
#
# Everything else can be set directly through services.kubo.settings in the
# host (it is free-form Kubo config).
{ config, lib, ... }:

let
  cfg = config.myModules.services.kubo;
in
{
  options.myModules.services.kubo = {
    enable = lib.mkEnableOption "the Kubo IPFS daemon";

    storageMax = lib.mkOption {
      type = lib.types.str;
      default = "100GB";
      example = "2TB";
      description = "Soft limit for the repository size; garbage collection runs above it.";
    };

    openSwarmPort = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = "Open the libp2p swarm port (4001 TCP and UDP).";
    };
  };

  config = lib.mkIf cfg.enable {
    services.kubo = {
      enable = true;
      enableGC = true;
      autoMigrate = true;
      # Do not announce or dial private addresses (Kubo's "server" profile).
      localDiscovery = false;

      settings = {
        Addresses = {
          API = [ "/ip4/127.0.0.1/tcp/5001" ];
          Gateway = "/ip4/127.0.0.1/tcp/8080";
        };
        Datastore.StorageMax = cfg.storageMax;
      };
    };

    networking.firewall = lib.mkIf cfg.openSwarmPort {
      allowedTCPPorts = [ 4001 ];
      allowedUDPPorts = [ 4001 ];
    };

    # Kubo uses many connections and benefits from larger UDP buffers (QUIC).
    boot.kernel.sysctl = {
      "net.core.rmem_max" = lib.mkDefault 7500000;
      "net.core.wmem_max" = lib.mkDefault 7500000;
    };
  };
}
