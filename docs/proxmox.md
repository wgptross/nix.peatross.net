# Deploying to Proxmox

Write the config on the Mac, build a disk image on the Mac, upload it to
Proxmox. One tool does the upload and VM setup: `nix run .#pve`
(source: `config/scripts/pve.sh`). It talks to the Proxmox API with an API
token, so nobody needs a shell on the Proxmox host or a console on the VM.

| Command | What it does |
| --- | --- |
| `nix run .#pve -- deploy <host> [--image FILE] [--vmid N]` | Build the image, upload it, create the VM, grow the disk, start it, print its IP |
| `nix run .#pve -- update <host>` | `nixos-rebuild switch` on the VM over SSH (the VM builds its own system) |
| `nix run .#pve -- token <host>` | Print `/etc/ipfs-health/env` through the QEMU guest agent |
| `nix run .#pve -- passwd <host>` | Set `VM_USER`'s password through the guest agent (needed for `sudo`) |
| `nix run .#pve -- pin` | Show Proxmox's certificate and the `PVE_PINNED_PUBKEY` line to trust it |

## One-time setup

**1. Mac.** Nix, the Rosetta Linux builder and a GitHub SSH key, as in
[Mac setup](mac-setup.md).

**2. Proxmox (web UI, Proxmox VE 9+).**

- *Datacenter → Storage → local → Edit → Content:* add **Import**.
- *Datacenter → Permissions → Users → Add:* `deploy`, realm `pve`.
- *Datacenter → Permissions → Add → User Permission:* path `/`, user
  `deploy@pve`, role `PVEAdmin`.
- *Datacenter → Permissions → API Tokens → Add:* user `deploy@pve`, token ID
  `nix`, **Privilege Separation unticked**. The secret is shown once; save it:

  ```sh
  mkdir -p ~/.config/pve && chmod 700 ~/.config/pve
  pbpaste > ~/.config/pve/token && chmod 600 ~/.config/pve/token
  ```

**3. Settings.** `cp deploy/pve.env.example deploy/pve.env`, fill in the
address, node, token ID and your SSH public key, then trust the server's
self-signed certificate:

```sh
nix run .#pve -- pin     # compare the fingerprint with the web UI, paste the line into deploy/pve.env
```

## Deploy

```sh
nix run .#pve -- deploy ipfs
```

This builds the image (the first build takes a while; QEMU writes it in
emulation on the Mac), uploads it, creates the VM with your SSH key through
cloud-init, grows the disk, starts it and prints its IP. Then:

```sh
nix run .#pve -- passwd ipfs     # sysadmin's password, needed for sudo
nix run .#pve -- token ipfs      # ipfs-health's API token
ssh sysadmin@<ip>
```

## Change the config later

Edit the host, then:

```sh
nix run .#pve -- update ipfs
```

That runs `nixos-rebuild switch` against the VM over SSH. The VM builds its
own new system, so updates don't need the Linux builder.

## Adding another service VM

Copy `hosts/ipfs` to `hosts/<name>`, change `myModules.proxmoxVm` in its
`hardware-configuration.nix` (name, cores, memory, diskSize) and the services
in `default.nix`, add `<name> = mkHost ./hosts/<name>;` to `flake.nix`, then
`git add` and `nix run .#pve -- deploy <name>`.

## Without the tool

`nix build .#packages.x86_64-linux.ipfs-image` gives `result/ipfs-proxmox.qcow2`.
Upload it in the web UI under *local → Import*, create a VM (SeaBIOS, QEMU
Agent on, no disk), add a **VirtIO Block** disk *imported from* that file,
add a CloudInit drive with your user, SSH key and `DHCP`, boot from `virtio0`.

## What every Proxmox VM gets

From `modules/nixos/hardware/proxmox-vm.nix`, which a host imports from its
`hardware-configuration.nix`:

- One ext4 root labelled `nixos` on VirtIO disk 0, GRUB on SeaBIOS. The
  partition and file system grow to the virtual disk size on boot, so to add
  space, resize the disk in Proxmox and reboot.
- QEMU guest agent (Proxmox shows the IP; `pve token` / `pve passwd` use it).
- cloud-init reading the VM's Cloud-Init drive: one login's SSH key and
  password, IP settings. Without IP settings every interface uses DHCP.
- systemd-networkd instead of NetworkManager; the host name comes from
  `myModules.proxmoxVm.name`, not from the Proxmox VM name.
- The flake output `packages.x86_64-linux.<host>-image` (a compressed qcow2).

VM size lives in Nix (`myModules.proxmoxVm`: `name`, `cores`, `memory`,
`diskSize` in GiB, optional fixed `vmid`, `tags`). `deploy` reads it from
there. Changing it later in Nix does not resize an existing VM; change the VM
in Proxmox too.

## Settings: `deploy/pve.env`

Copied from `deploy/pve.env.example`; git-ignored, one per person.

| Variable | Meaning |
| --- | --- |
| `PVE_URL` | `https://<proxmox>:8006`. Must be https. |
| `PVE_NODE` | Node name shown under *Datacenter* |
| `PVE_TOKEN_ID` | e.g. `deploy@pve!nix` |
| `PVE_TOKEN_SECRET_FILE` | File holding the token secret (`~/.config/pve/token`) |
| `PVE_PINNED_PUBKEY` | Output of `pve pin`; trusts the self-signed certificate |
| `PVE_CA_FILE` / `PVE_INSECURE` | Alternatives to pinning (CA file, or skip checks for testing) |
| `PVE_IMPORT_STORAGE` | Directory storage with the *Import* content type (`local`) |
| `PVE_DISK_STORAGE` | Where VM disks go (`local-lvm`) |
| `PVE_CLOUDINIT_STORAGE` | Where the cloud-init drive goes (defaults to the disk storage) |
| `PVE_BRIDGE`, `PVE_VLAN` | Network bridge and optional VLAN tag |
| `VM_USER` | Login that gets your SSH key; must be an admin in `users/default.nix` |
| `VM_SSH_KEY_FILE` | Your **public** key, e.g. `~/.ssh/id_ed25519.pub` |
| `VM_IPCONFIG` | `ip=dhcp` or `ip=10.0.0.50/24,gw=10.0.0.1` |
| `VM_NAMESERVER` | Optional DNS server for static setups |

## Removing a VM

`deploy` never deletes anything. To start over, stop and remove the VM in the
Proxmox web UI (this destroys its disk, including the IPFS repo and node
identity), then deploy again. Old images stay under *local → Import*; delete
them there when no longer needed.
