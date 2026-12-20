# Troubleshooting

Errors we have actually hit, and the fix for each.

## Proxmox connection

**`jq: parse error: Invalid numeric literal …` or "something that is not JSON"**
`PVE_URL` points at the wrong thing, usually `http://`. Proxmox serves its
API only over HTTPS on port 8006: `PVE_URL=https://10.10.0.30:8006`.

**`curl: (60) SSL: no alternative certificate subject name matches target …`**
(or curl error 51 / 90, "TLS certificate was not accepted")
Proxmox's certificate is self-signed and doesn't name the IP. Pin it:

```sh
nix run .#pve -- pin
```

Compare the fingerprint with *node → System → Certificates → pve-ssl.pem*
and paste the `PVE_PINNED_PUBKEY=…` line into `deploy/pve.env`. Run `pin`
again if the Proxmox certificate is ever renewed or replaced.

**"cannot connect to … (curl error 6/7/28)"**
Wrong address, or port 8006 is blocked between the Mac and Proxmox (VPN,
firewall). `curl -k https://10.10.0.30:8006` should return HTML.

**"Proxmox rejected …: permission check failed" / 401**
Check the token: `PVE_TOKEN_ID` is `user@realm!tokenid`, the secret file has
only the secret, the user has `PVEAdmin` on `/`, and the token has
**Privilege Separation unticked** (otherwise the token has no rights of its
own).

**"… content type 'import' is not allowed" / upload fails**
Add **Import** to the content types of `PVE_IMPORT_STORAGE`
(*Datacenter → Storage → local → Edit*). Needs Proxmox VE 9 or later.

## Building

**`does not provide attribute 'packages.aarch64-darwin.…'`**
Images are always `packages.x86_64-linux.<host>-image`, whatever machine you
build on. `pve deploy` asks for that; if you build by hand:
`nix build .#packages.x86_64-linux.ipfs-image`.

**"image build failed" / `required system or feature not available` /
`a 'x86_64-linux' with features {} is required`**
The Linux builder isn't running, or Nix doesn't know it can build x86_64:

- Start it: `cd ~/linux-builder && nix run ~/Projects/git/nix.peatross.net#linux-builder`.
- The `builders` line in `/etc/nix/nix.custom.conf` must say
  `aarch64-linux,x86_64-linux`, then restart the daemon.
- An old builder from `nixpkgs#darwin.linux-builder` is aarch64 only. Delete
  its `nixos.qcow2` and start the repo's builder instead.
- Test: `nix build --no-link nixpkgs#legacyPackages.x86_64-linux.hello`.

See [Mac setup](mac-setup.md#3-linux-builder-rosetta).

**`Permission denied (publickey)` fetching `ipfs-health`**
Your SSH key can't read the private `wgptross/ipfs.peatross.net` repo on
GitHub. `ssh -T git@github.com` should work first.

**New file "does not exist" / changes ignored**
A flake only sees files Git knows about. `git add` new files (no need to
commit) before `nix build` or `nix flake check`.

**`nix flake check` fails on `formatting`**
Run `nix fmt` and commit the result.

**`nix flake check` on the Mac doesn't build the packages**
On a Mac it runs `pve`, `formatting` and the `eval-<host>` checks (every host
fully evaluated). The `sysinfo` and `ipfs-health` builds and tests are Linux
checks: with the builder up, run `nix flake check --all-systems` to include
them.

## The VM

**"VM 'ipfs' already exists"**
`deploy` never replaces a VM. Use `nix run .#pve -- update ipfs` to change
it, or delete the VM in Proxmox to start over (this destroys its data).

**"did not report an IP within 10 minutes" / "no IP from the guest agent"**
Open the VM's console in Proxmox. Usually it got no DHCP lease (check
`PVE_BRIDGE`, `PVE_VLAN`, or set a static `VM_IPCONFIG`), or it's still
booting. The first boot grows the disk and generates keys, so give it a few
minutes.

**`sudo` asks for a password you never set**
cloud-init installs your SSH key but no password. Set one:
`nix run .#pve -- passwd ipfs`. `pve update` needs it too.

**`ssh: Permission denied (publickey)` to the VM**
Log in as `VM_USER` (the account that got the key), and check
`VM_SSH_KEY_FILE` was your **public** key when you deployed. Other people's
keys go in `users/default.nix` (`sshKeys`), then `pve update`.

**ipfs-health won't start**
It needs `/etc/ipfs-health/env` with `API_TOKEN=…`. On ipfs that file is
created on first boot (`generateToken = true`). Check with
`systemctl status ipfs-health-token ipfs-health` and
`journalctl -u ipfs-health`. Kubo must be up as well: `systemctl status ipfs`.

**"Refusing to activate …: hardware-configuration.nix is a placeholder"**
You applied a template host (desktop, laptop, server) to a real machine.
Replace its `hardware-configuration.nix` with that machine's
`nixos-generate-config --show-hardware-config` output. See
[Hosts](hosts.md#turning-a-template-host-into-a-real-one).

**Something broke after an update**
Pick the previous generation in the boot menu (Proxmox console), or
`sudo nixos-rebuild switch --rollback` on the VM. See
[Hosts](hosts.md#rolling-back).
