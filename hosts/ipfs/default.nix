# ipfs.peatross.net: IPFS node (Kubo) plus the ipfs-health status API from
# the ipfs.peatross.net project.
#
# Ports:
#   4001 tcp/udp  IPFS swarm (public)
#   9091 tcp      ipfs-health API (bearer token required)
#   5001, 8080    Kubo RPC API and gateway, localhost only
#   22   tcp      SSH (server profile)
#
# One-time setup on the server after the first switch:
#   create /etc/ipfs-health/env with API_TOKEN=... (see
#   modules/nixos/services/ipfs-health.nix), then
#   sudo systemctl restart ipfs-health
{ config, lib, ... }:

{
  imports = [
    ./hardware-configuration.nix
    ../../profiles/server.nix
    ../../users
  ];

  networking = {
    hostName = "ipfs";
    domain = "peatross.net";
  };

  myModules = {
    core.locale.timeZone = "UTC";

    services = {
      kubo = {
        enable = true;
        # Size this to the data disk once the real hardware is known.
        storageMax = "100GB";
      };

      ipfsHealth = {
        enable = true;
        openFirewall = true;
        # Values from the project's config/prod.env.example.
        settings = {
          MIN_PEERS = 10;
          REPO_FULL_PERCENT = 90;
          MIN_FREE_SPACE_GB = 20;
          PRETTY_JSON = false;
          # CIDs or paths that must stay pinned, comma separated:
          # WATCH_CIDS = "/ipns/www.peatross.net";
        };
      };
    };

    # ipfs-health runs natively under systemd, so this host needs no Docker.
    applications.docker.enable = false;
  };

  # Admins can use the ipfs CLI against the local daemon.
  users.groups.ipfs.members = lib.attrNames (
    lib.filterAttrs (_: account: account.role == "admin") config.myModules.accounts
  );

  # Set to the NixOS release first installed on this machine; never bump it.
  system.stateVersion = "26.11";
}
