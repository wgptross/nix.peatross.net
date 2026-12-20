# Mac setup

Everything is done from a Mac: edit the config, build the image, upload it to
Proxmox. This page is the one-time setup for a new team member's machine
(Apple Silicon, macOS 13 or later).

## 1. Install Nix

Use the Determinate Systems installer (flakes are on by default):

```sh
curl -fsSL https://install.determinate.systems/nix | sh -s -- install
```

Open a new terminal and check: `nix --version`.

Nix settings for your machine go in `/etc/nix/nix.custom.conf` (Determinate
Nix manages `/etc/nix/nix.conf` itself; don't edit that one). After changing
it, restart the daemon:

```sh
sudo launchctl kickstart -k system/systems.determinate.nix-daemon
```

Allow your user to use the builder and extra caches. Add to
`/etc/nix/nix.custom.conf` (use your macOS user name):

```
extra-trusted-users = <your-mac-user>
```

## 2. Clone the repo

The flake fetches the ipfs-health source from the private GitHub repo
`wgptross/ipfs.peatross.net` over SSH, so your SSH key must be on a GitHub
account that can read it:

```sh
ssh -T git@github.com          # should greet you by name
git clone git@github.com:wgptross/nix.peatross.net.git ~/Projects/git/nix.peatross.net
```

## 3. Linux builder (Rosetta)

Proxmox runs x86_64, so images are `x86_64-linux` builds. A Mac can't build
those directly; the repo ships a small Linux VM that builds them, running
x86_64 code through Rosetta.

```sh
softwareupdate --install-rosetta --agree-to-license
mkdir -p ~/linux-builder && cd ~/linux-builder   # its files stay out of the repo
nix run ~/Projects/git/nix.peatross.net#linux-builder
```

The first start asks for your sudo password to install the builder's SSH key
at `/etc/nix/builder_ed25519`. Leave it running in that terminal while you
build; stop it with `Ctrl-C` (or `shutdown now` at its prompt).

Always start it from `~/linux-builder`, never from inside the repo: it writes
`nixos.qcow2` and `keys/builder_ed25519` (a private key) into the current
directory.

Tell your Mac how to reach it. Create
`/etc/ssh/ssh_config.d/100-linux-builder.conf`:

```
Host linux-builder
  User builder
  Hostname localhost
  HostKeyAlias linux-builder
  Port 31022
  IdentityFile /etc/nix/builder_ed25519
```

and add to `/etc/nix/nix.custom.conf` (one line for `builders`):

```
builders = ssh-ng://builder@linux-builder aarch64-linux,x86_64-linux /etc/nix/builder_ed25519 4 - - - c3NoLWVkMjU1MTkgQUFBQUMzTnphQzFsWkRJMU5URTVBQUFBSUpCV2N4Yi9CbGFxdDFhdU90RStGOFFVV3JVb3RpQzVxQkorVXVFV2RWQ2Igcm9vdEBuaXhvcwo=
builders-use-substitutes = true
```

Restart the daemon (command in step 1). Then test, with the builder running:

```sh
nix build --no-link nixpkgs#legacyPackages.x86_64-linux.hello
nix build --no-link nixpkgs#legacyPackages.aarch64-linux.hello
```

Both should finish. If you used `nix run nixpkgs#darwin.linux-builder`
before, delete that builder's old `nixos.qcow2` first; it only does
aarch64-linux.

The builder is sized for image builds (6 cores, 8 GiB RAM, 60 GiB disk). To
change that, edit `apps.aarch64-darwin.linux-builder` in `flake.nix`, delete
`~/linux-builder/nixos.qcow2` and start it again.

## 4. Proxmox access

See [Proxmox: one-time setup](proxmox.md#one-time-setup). In short:
`cp deploy/pve.env.example deploy/pve.env`, put the API token secret in
`~/.config/pve/token`, and run `nix run .#pve -- pin`.

## What stays on your Mac

These are personal and git-ignored; never commit them:

| File | What it is |
| --- | --- |
| `deploy/pve.env` | Your Proxmox settings |
| `~/.config/pve/token` | Proxmox API token secret |
| `~/linux-builder/` | Builder VM disk and its private key |
| `/etc/nix/builder_ed25519` | Key Nix uses to reach the builder |
| `result`, `*.qcow2` | Build output |
