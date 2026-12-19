# ipfs.peatross.net: IPFS node (Kubo) plus the ipfs-health status API from
# the ipfs.peatross.net project.
#
# Ports:
#   4001 tcp/udp  IPFS swarm (public)
#   9091 tcp      ipfs-health API (bearer token required)
#   5001, 8080    Kubo RPC API and gateway, localhost only
#   22   tcp      SSH (server profile)
#
# Runs as a Proxmox VE VM, deployed with `nix run .#pve-deploy -- ipfs`
# (see README, "Deploying to Proxmox"). On first boot it creates its own
# ipfs-health API token in /etc/ipfs-health/env; the deploy script reads it
# back through the QEMU guest agent.
{ config, lib, ... }:

{
  imports = [
    ./hardware-configuration.nix
    ../../profiles/server.nix
    ../../users
  ];

  # Host name, VM layout, cloud-init and networking: hardware-configuration.nix.
  networking.domain = "peatross.net";

  myModules = {
    core.locale.timeZone = "UTC";

    services = {
      kubo = {
        enable = true;
        # Keep below myModules.proxmoxVm.diskSize (hardware-configuration.nix).
        storageMax = "100GB";
      };

      ipfsHealth = {
        enable = true;
        openFirewall = true;
        # Nobody logs in before first boot, so the VM makes its own token.
        generateToken = true;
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
