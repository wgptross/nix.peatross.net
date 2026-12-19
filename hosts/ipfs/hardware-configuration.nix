# ipfs runs as a Proxmox VE virtual machine. The disk layout comes from the
# image it is deployed from, defined in modules/nixos/hardware/proxmox-vm.nix,
# so this file only sizes the VM.
{
  imports = [ ../../modules/nixos/hardware/proxmox-vm.nix ];

  myModules.proxmoxVm = {
    name = "ipfs";
    cores = 2;
    memory = 4096;
    # Room for Kubo's storageMax (hosts/ipfs/default.nix) plus the system.
    diskSize = 120;
    tags = [
      "nixos"
      "ipfs"
    ];
  };
}
