# Proxmox VE virtual machine layout, shared by every host that runs as a VM
# on Proxmox and is deployed from an image (`nix run .#pve -- deploy <host>`).
#
# Unlike the other modules this one is not in modules/nixos/default.nix and
# has no enable switch: it imports NixOS's Proxmox image module, which fixes
# the disk layout, so a host opts in by importing it from its
# hardware-configuration.nix:
#
#   { imports = [ ../../modules/nixos/hardware/proxmox-vm.nix ];
#     myModules.proxmoxVm = { name = "ipfs"; cores = 2; memory = 4096; diskSize = 120; }; }
#
# What every such VM gets:
#   * one ext4 root labelled "nixos" on the first VirtIO disk, GRUB on
#     SeaBIOS; partition and file system grow to the virtual disk on boot
#   * QEMU guest agent (Proxmox can read the IP and run commands)
#   * cloud-init reading the VM's Cloud-Init drive (IP, SSH key, password);
#     DHCP on every interface when it supplies no network settings
#   * systemd-networkd instead of NetworkManager
#   * system.build.qcow2: the disk image (flake output <host>-image)
#
# Options:
#   myModules.proxmoxVm.name      Host and VM name.
#   myModules.proxmoxVm.cores     vCPUs.
#   myModules.proxmoxVm.memory    RAM in MiB.
#   myModules.proxmoxVm.diskSize  Disk size in GiB the deploy script resizes to.
#   myModules.proxmoxVm.vmid      Fixed Proxmox VM ID, or null for the next free one.
#   myModules.proxmoxVm.tags      Proxmox tags for the VM.
{
  config,
  lib,
  pkgs,
  modulesPath,
  ...
}:

let
  cfg = config.myModules.proxmoxVm;
in
{
  imports = [
    "${modulesPath}/virtualisation/proxmox-image.nix"
    "${modulesPath}/profiles/qemu-guest.nix"
  ];

  options.myModules.proxmoxVm = {
    name = lib.mkOption {
      type = lib.types.strMatching "[a-z0-9][a-z0-9-]*";
      description = "Host name, also used as the Proxmox VM name.";
    };
    cores = lib.mkOption {
      type = lib.types.ints.positive;
      default = 2;
      description = "Number of vCPUs.";
    };
    memory = lib.mkOption {
      type = lib.types.ints.positive;
      default = 2048;
      description = "Memory in MiB.";
    };
    diskSize = lib.mkOption {
      type = lib.types.ints.positive;
      default = 32;
      description = "Disk size in GiB. The deploy script grows the imported disk to this.";
    };
    vmid = lib.mkOption {
      type = lib.types.nullOr lib.types.ints.positive;
      default = null;
      description = "Fixed Proxmox VM ID. null lets the deploy script pick the next free ID.";
    };
    tags = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [ "nixos" ];
      description = "Proxmox tags.";
    };
  };

  config = {
    nixpkgs.hostPlatform = lib.mkDefault "x86_64-linux";

    proxmox = {
      qemuConf = {
        inherit (cfg) name cores memory;
        # Free space in the image on top of the system; the disk is grown on deploy.
        additionalSpace = "2G";
      };
      cloudInit.enable = true;
    };
    virtualisation.diskSize = "auto";

    # The image module clears the host name for cloud-init; keep ours.
    networking.hostName = lib.mkOverride 49 cfg.name;
    services.cloud-init.settings = {
      preserve_hostname = true;
      # Only look for Proxmox's Cloud-Init drive; skip cloud metadata servers.
      datasource_list = [
        "NoCloud"
        "ConfigDrive"
        "None"
      ];
    };

    # cloud-init writes systemd-networkd config; DHCP when it writes none.
    networking.useNetworkd = true;
    systemd.network.networks."99-dhcp-fallback" = {
      matchConfig.Name = "en* eth*";
      networkConfig.DHCP = "yes";
    };
    myModules.core = {
      networking.enable = false; # NetworkManager
      boot.enable = false; # GRUB on SeaBIOS comes from the image module
    };

    # Also boot if the disk ends up on SCSI or SATA instead of VirtIO Block.
    boot.initrd.availableKernelModules = [
      "virtio_scsi"
      "sd_mod"
      "ahci"
    ];

    # The image is written inside a small QEMU VM. Without KVM (a Mac's
    # Rosetta Linux builder has none for x86_64) QEMU emulates the CPU:
    # slower, same result. So the build does not insist on the kvm feature.
    system.build.qcow2 =
      lib.overrideDerivation
        (import "${modulesPath}/../lib/make-disk-image.nix" {
          inherit config lib pkgs;
          name = "${cfg.name}-proxmox";
          baseName = "${cfg.name}-proxmox";
          format = "qcow2-compressed";
          inherit (config.proxmox) partitionTableType;
          inherit (config.proxmox.qemuConf) additionalSpace;
          inherit (config.virtualisation) diskSize;
        })
        (_: {
          requiredSystemFeatures = [ ];
        });
  };
}
