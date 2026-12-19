# nix.peatross.net

A modular NixOS configuration built on Nix Flakes and Home Manager.

Every application, service and setting lives in its own small module behind an
`enable` option. Profiles switch groups of modules on, and each host picks a
profile, adds its hardware configuration and sets whatever is unique to it.

- nixpkgs: `nixos-26.11`
- Home Manager: `release-26.11` (follows the same nixpkgs)
- ipfs-health: the `ipfs.peatross.net` repository (source for the `ipfs` host)

> **`desktop`, `laptop` and `server` are templates.** They ship
> with placeholder hardware configurations. They evaluate and build, but they
> refuse to be activated until you generate a real
> `hardware-configuration.nix` on the target machine. See
> [Adding a host](#adding-a-host).

## Contents

- [Architecture](#architecture)
- [Directory layout](#directory-layout)
- [How modules work](#how-modules-work)
- [Enabling and disabling modules](#enabling-and-disabling-modules)
- [Creating a module](#creating-a-module)
- [Creating a profile](#creating-a-profile)
- [Adding a host](#adding-a-host)
- [Home Manager](#home-manager) and [accounts](#accounts-and-roles)
- [The ipfs.peatross.net host](#the-ipfspeatrossnet-host)
- [Deploying to Proxmox](#deploying-to-proxmox)
- [Building, testing and applying](#building-testing-and-applying)
- [Updating dependencies](#updating-dependencies)
- [Rolling back](#rolling-back)
- [Secrets](#secrets)
- [Module reference](#module-reference)

## Architecture

```
flake.nix ──► mkHost hosts/<name>
                 │
                 ├── modules/nixos            (all NixOS options, all off)
                 ├── home-manager module      (sharedModules = modules/home-manager)
                 ├── overlays/default.nix     (adds ./packages to pkgs)
                 │
                 └── hosts/<name>/default.nix
                        ├── ./hardware-configuration.nix   (machine facts)
                        ├── profiles/<type>.nix            (turns modules on)
                        ├── users                          (account roster + shared home)
                        └── host-specific settings
```

Layering, from general to specific:

1. **Modules** implement one thing each and do nothing until enabled.
2. **Profiles** enable a set of modules with `lib.mkDefault`.
3. **Hosts** import one profile, add hardware and users, and override defaults.

Because profile values use `mkDefault`, a plain assignment in a host always
wins, without `mkForce`.

## Directory layout

| Path | Responsibility |
| --- | --- |
| `flake.nix` | Inputs, the explicit host list, formatter, checks, overlay and package outputs. |
| `flake.lock` | Pinned revisions of every input. Commit it. |
| `hosts/<name>/default.nix` | Entry point for one machine: imports, hostname, machine-only settings, `system.stateVersion`. |
| `hosts/<name>/hardware-configuration.nix` | Output of `nixos-generate-config` for that machine. Never shared between hosts. |
| `modules/nixos/core/` | Boot, Nix settings, locale, networking, baseline security, essential tools. |
| `modules/nixos/applications/` | System-wide application groups (development tools, Docker, browsers…). |
| `modules/nixos/desktop/` | Desktop environments and fonts. |
| `modules/nixos/services/` | Daemons: OpenSSH, firewall, Prometheus node exporter. |
| `modules/nixos/hardware/` | Audio, Bluetooth, graphics, laptop power, the placeholder-hardware guard. |
| `modules/home-manager/shell/` | Zsh, Starship, everyday CLI tools. |
| `modules/home-manager/applications/` | Per-user Git, Neovim, tmux. |
| `modules/home-manager/desktop/` | Per-user graphical apps (kitty). |
| `profiles/` | `minimal`, `server`, `desktop`, `laptop`: compositions of modules. |
| `users/default.nix` | Account roster: every login, its role and SSH keys. |
| `users/home/default.nix` | Home Manager baseline shared by every human account. |
| `packages/` | Local packages, built with `callPackage` (`sysinfo`, `ipfs-health`). |
| `overlays/` | The overlay that exposes `packages/` as `pkgs.<name>`. |
| `config/files/` | Plain dotfiles referenced from modules (e.g. `nvim/init.lua`). |
| `config/scripts/` | Shell scripts that packages and apps wrap (`sysinfo.sh`, `pve.sh`). |
| `deploy/` | Proxmox deploy settings: `pve.env.example` (copy to the git-ignored `pve.env`). |
| `.github/workflows/` | CI that builds Proxmox images on x86_64 runners. |

## How modules work

Each module is an ordinary NixOS (or Home Manager) module that declares an
`enable` option under a project namespace and wraps its configuration in
`lib.mkIf`:

```nix
{ config, lib, pkgs, ... }:

{
  options.myModules.applications.development.enable =
    lib.mkEnableOption "development tools";

  config = lib.mkIf config.myModules.applications.development.enable {
    environment.systemPackages = with pkgs; [ gcc gnumake jq ];
  };
}
```

Conventions:

- **Namespaces.** NixOS modules use `myModules.<category>.<name>`, Home Manager
  modules use `myHome.<category>.<name>`. The category matches the directory.
- **Off by default.** `mkEnableOption` defaults to `false`. Importing a module
  changes nothing; enabling it applies its config; disabling it removes it.
- **Native options first.** Modules set upstream NixOS/Home Manager options.
  Custom options exist only for the on/off switch and for a few real choices
  (e.g. `myModules.core.locale.timeZone`, `myModules.accounts`).
- **Defaults inside modules.** Values a host may want to change are set with
  `lib.mkDefault`.
- **One import point.** `modules/nixos/default.nix` and
  `modules/home-manager/default.nix` list every module explicitly. `flake.nix`
  adds both trees to every host, so profiles and hosts only flip options.
  Each module file still works on its own if imported directly.
- **Documented options.** Each module's header comment lists its options.

## Enabling and disabling modules

In a host (or a profile):

```nix
# hosts/desktop/default.nix
{
  myModules.applications.docker.enable = true;    # turn on
  myModules.hardware.bluetooth.enable = false;    # turn off something the profile enabled
  myModules.core.locale.timeZone = "UTC";          # change a module setting
}
```

For every human account (Home Manager):

```nix
# users/home/default.nix
{
  myHome.applications.tmux.enable = true;
}
```

For one account only, add the setting to that account in `users/default.nix`
through `home-manager.users.<name>` (see [Accounts and roles](#accounts-and-roles)).

List every custom option a host currently has set:

```sh
nix eval .#nixosConfigurations.desktop.config.myModules --json | jq
```

## Creating a module

1. Pick the category directory, e.g. `modules/nixos/services/`.
2. Create `modules/nixos/services/tailscale.nix`:

   ```nix
   # Tailscale VPN.
   #
   # Options:
   #   myModules.services.tailscale.enable   Run tailscaled.
   { config, lib, ... }:

   {
     options.myModules.services.tailscale.enable = lib.mkEnableOption "Tailscale";

     config = lib.mkIf config.myModules.services.tailscale.enable {
       services.tailscale.enable = true;
       networking.firewall.trustedInterfaces = [ "tailscale0" ];
     };
   }
   ```

3. Add `./services/tailscale.nix` to `modules/nixos/default.nix`.
4. Enable it in a profile or host.
5. `git add` the new file (flakes only see tracked files), then run
   `nix flake check`.

Home Manager modules are the same, under `modules/home-manager/` and the
`myHome` namespace, listed in `modules/home-manager/default.nix`.

Keep each module to one responsibility. If a module grows a second concern,
split it.

## Creating a profile

A profile is a module that imports another profile (or `../modules/nixos`)
and enables modules with `lib.mkDefault`. It contains no implementation.

```nix
# profiles/media-server.nix
{ lib, ... }:

{
  imports = [ ./server.nix ];

  myModules.services.jellyfin.enable = lib.mkDefault true;
}
```

Profiles may also switch on Home Manager modules for every user on the host,
as `profiles/desktop.nix` does:

```nix
home-manager.sharedModules = [
  { myHome.desktop.kitty.enable = lib.mkDefault true; }
];
```

Existing profiles:

| Profile | Imports | Adds |
| --- | --- | --- |
| `minimal.nix` | `modules/nixos` | systemd-boot, locale, NetworkManager, Nix settings, security baseline, essential utilities, firewall |
| `server.nix` | `minimal.nix` | OpenSSH (keys only), Docker, server utilities, monitoring tools, node exporter |
| `desktop.nix` | `minimal.nix` | KDE Plasma 6, fonts, PipeWire audio, Bluetooth, graphics, browsers, desktop apps, development tools, kitty for every human account |
| `laptop.nix` | `desktop.nix` | power-profiles-daemon, UPower, lid handling, no ping replies |

## Adding a host

On the new machine, after a standard NixOS install (or from the installer):

1. Create the host directory and generate its hardware configuration **on
   that machine**:

   ```sh
   mkdir -p hosts/workstation
   sudo nixos-generate-config --show-hardware-config > hosts/workstation/hardware-configuration.nix
   ```

   Never copy another host's hardware configuration.

2. Create `hosts/workstation/default.nix`:

   ```nix
   { ... }:

   {
     imports = [
       ./hardware-configuration.nix
       ../../profiles/desktop.nix
       ../../users
     ];

     networking.hostName = "workstation";

     # Machine-only settings go here.

     # The NixOS release this machine was first installed with. Never bump it.
     system.stateVersion = "26.11";
   }
   ```

   If the machine was installed earlier, copy `system.stateVersion` from its
   existing `/etc/nixos/configuration.nix` rather than using 26.11.

3. Register it in `flake.nix`:

   ```nix
   nixosConfigurations = {
     # ...
     workstation = mkHost ./hosts/workstation;
   };
   ```

4. `git add hosts/workstation`, run `nix flake check`, then build and switch
   as below.

### Turning a template host into a real one

The existing `desktop`, `laptop` and `server` hosts are templates. Their
`hardware-configuration.nix` sets only
`myModules.hardware.placeholder.enable = true`, which (see
`modules/nixos/hardware/placeholder.nix`):

- gives the system an evaluation-only tmpfs root and no boot loader, so it can
  be built and checked, and
- installs a pre-switch check, so `nixos-rebuild switch`, `boot` and `test`
  fail with an explanation instead of activating it.

To use one of them on a real machine, overwrite its
`hardware-configuration.nix` with `nixos-generate-config --show-hardware-config`
output from that machine. That removes the placeholder entirely. Check
`system.stateVersion` and the boot loader (the minimal profile assumes UEFI with
systemd-boot; set `myModules.core.boot.enable = false` and configure GRUB in the
host for legacy BIOS).

## Home Manager

Home Manager runs as a NixOS module, so `nixos-rebuild` applies system and
user configuration together. `flake.nix` configures it with:

- `useGlobalPkgs = true`: users share the system's `pkgs` and overlays.
- `useUserPackages = true`: user packages install to `/etc/profiles/per-user`.
- `sharedModules = [ ./modules/home-manager ]`: every user can use `myHome.*`.
- `backupFileExtension = "hm-backup"`: existing dotfiles are moved aside, not
  overwritten.

Split of responsibilities:

- **NixOS modules**: anything system-wide: daemons, drivers, the firewall,
  packages every user needs.
- **Home Manager modules**: one user's shell, prompt, Git identity, editor,
  terminal, dotfiles and environment variables.

### Accounts and roles

This repository is for shared, enterprise-managed machines, so accounts are
role-based rather than personal. `users/default.nix` is the single roster;
every host that imports `../../users` gets all of its accounts.
`modules/nixos/core/accounts.nix` turns each entry into a NixOS user, its
groups, sudo rules and (for people) a Home Manager configuration.

| Role | Groups / privileges | Home Manager | Intended for |
| --- | --- | --- | --- |
| `admin` | `wheel` (sudo **with** password), `systemd-journal`, `docker`, `networkmanager` | yes | System administrators |
| `operator` | `systemd-journal`, `docker`; no sudo | yes | People who run and restart workloads |
| `auditor` | `systemd-journal`; no sudo, no Docker | yes | Security and compliance review |
| `deploy` | Passwordless sudo, Nix trusted user; SSH keys only; bash | no | CI/CD and `nixos-rebuild --target-host` |

`docker` is only added when Docker is enabled on the host. Docker group
membership and the `deploy` account are both root-equivalent: protect those
SSH keys like root credentials.

The roster ships with role examples (`sysadmin`, `sysadmin2`, `ops`,
`auditor`, `deploy`). Replace them with real logins, one per person, so every
action is attributable.

Adding a person:

```nix
# users/default.nix
myModules.accounts.jdoe = {
  role = "admin";
  description = "Jane Doe";
  sshKeys = [ "ssh-ed25519 AAAA... jdoe@laptop" ];   # public key only
  git = {
    name = "Jane Doe";
    email = "jdoe@example.com";
  };
};
```

Other per-account options: `extraGroups` (groups beyond the role) and
`homeManager` (turn the shared Home Manager setup on or off). After the first
deploy, set the password on the machine with `sudo passwd jdoe`, or manage it
with a secrets manager (see [Secrets](#secrets)). Removing an entry removes the
account from every host on the next switch (with the default
`users.mutableUsers = true`, its home directory is kept).

A host can give one account extra Home Manager settings:

```nix
home-manager.users.jdoe.myHome.desktop.kitty.enable = true;
```

To give a host a different set of accounts, split the roster (for example
`users/admins.nix`, `users/app-team.nix`) and import only the files that host
needs.

Dotfiles that are easier to keep as plain files go in `config/files/` and are
linked from a module, as `modules/home-manager/applications/neovim.nix` does
with `config/files/nvim/init.lua`.

## The ipfs.peatross.net host

`hosts/ipfs` (`nixosConfigurations.ipfs`, FQDN `ipfs.peatross.net`) is a
server-profile host that runs an IPFS node and the `ipfs-health` API from the
`ipfs.peatross.net` project.

How the pieces fit:

- **Source.** The `ipfs-health` flake input points at
  `git+ssh://git@github.com/wgptross/ipfs.peatross.net` (`flake = false`). Nothing
  from that project is copied here; `flake.lock` pins the commit. Fetching it
  needs a GitHub SSH key with access to that repository on the machine that
  builds. To deploy a new version of the app: `nix flake update ipfs-health`.
- **Build.** `packages/ipfs-health` builds it with `rustPlatform.buildRustPackage`
  from the project's `Cargo.lock`, and runs its tests. The overlay exposes it
  as `pkgs.ipfs-health`; `nix build .#ipfs-health` builds it alone.
- **IPFS node.** `myModules.services.kubo` wraps NixOS `services.kubo`: RPC API
  on `127.0.0.1:5001`, gateway on `127.0.0.1:8080`, swarm on 4001 TCP/UDP,
  private-address discovery off (Kubo's server profile), GC above
  `storageMax`, automatic repo migrations. Admin accounts are in the `ipfs`
  group so they can use the `ipfs` CLI.
- **Status API.** `myModules.services.ipfsHealth` runs the binary like the
  project's own `ipfs-health.service` (`APP_ENV=prod`, `DynamicUser`, read-only
  file system) and passes the non-secret values from
  `config/prod.env.example` as environment variables. Port 9091 is opened.
- **No Docker.** The app runs natively, so the host turns Docker off. The
  project's `compose.prod.yml` is not used on NixOS.

| Port | Service | Exposure |
| --- | --- | --- |
| 22/tcp | SSH | open (keys only) |
| 4001/tcp+udp | IPFS swarm | open |
| 9091/tcp | ipfs-health | open, bearer token required |
| 9100/tcp | node exporter | closed (enable `nodeExporter.openFirewall` to scrape remotely) |
| 5001/tcp | Kubo RPC API | localhost only |
| 8080/tcp | Kubo gateway | localhost only |

The API token is the one secret and stays out of Git and the Nix store. With
`generateToken = true` (set on this host) the VM creates
`/etc/ipfs-health/env` with a random `API_TOKEN` on first boot if the file
does not exist. Read it as described in
[Deploying to Proxmox](#deploying-to-proxmox). To set your own
token instead, overwrite the file and `systemctl restart ipfs-health`. If
Kubo's `API.Authorizations` is turned on later, add
`IPFS_API_AUTH=bearer:...` to the same file.

Tune it in `hosts/ipfs/default.nix`: `storageMax` to fit the data disk,
`settings.WATCH_CIDS` for content that must stay pinned, and
`listenAddress` to bind the API to a LAN/VPN address only.

## Deploying to Proxmox

Hosts that run as Proxmox VE virtual machines (today: `ipfs`) are deployed
from a disk image, so nobody needs a console or SSH to install them. The
pipeline from the Mac is one tool, `nix run .#pve -- <command>`
(`config/scripts/pve.sh`), which talks to the Proxmox API:

```
nix run .#pve -- deploy ipfs      build image → upload → create VM → resize → start → wait for IP
nix run .#pve -- update ipfs      later changes: nixos-rebuild switch over SSH (VM builds itself)
nix run .#pve -- status           VMs tagged "nixos", state and IP
nix run .#pve -- token ipfs       read ipfs-health's API token through the guest agent
nix run .#pve -- passwd ipfs      set the login's password through the guest agent
nix run .#pve -- exec ipfs -- systemctl status ipfs-health
nix run .#pve -- hosts            hosts that can be deployed this way
```

### What a Proxmox host is

A host becomes deployable by importing `modules/nixos/hardware/proxmox-vm.nix`
from its `hardware-configuration.nix` and sizing the VM:

```nix
# hosts/ipfs/hardware-configuration.nix
{
  imports = [ ../../modules/nixos/hardware/proxmox-vm.nix ];
  myModules.proxmoxVm = { name = "ipfs"; cores = 2; memory = 4096; diskSize = 120; };
}
```

That module (built on NixOS's own Proxmox image module) gives the VM:

- one ext4 root labelled `nixos` on VirtIO disk 0, GRUB on SeaBIOS; partition
  and file system grow to the virtual disk on boot,
- the QEMU guest agent, so Proxmox sees the IP and can run commands,
- cloud-init reading the VM's Cloud-Init drive (IP settings, one login's SSH
  key and password); DHCP on every interface if it supplies no network,
- systemd-networkd instead of NetworkManager,
- two flake outputs, `<host>-proxmox-qcow2` and `<host>-proxmox-vma`, picked
  up automatically for every host that imports the module.

Accounts, SSH (keys only) and services come from the usual profile and
modules. ipfs-health creates its own API token on first boot
(`generateToken`), so no secret is baked into the image.

### Adding a new service type

1. Write the service as a module (e.g. `modules/nixos/services/gitea.nix`) and
   add it to `modules/nixos/default.nix`.
2. Create `hosts/gitea/hardware-configuration.nix` as above, with its own
   `name`, size and optional fixed `vmid`.
3. Create `hosts/gitea/default.nix`: import `./hardware-configuration.nix`,
   `../../profiles/server.nix` and `../../users`, enable the service, set
   `system.stateVersion`.
4. Add `gitea = mkHost ./hosts/gitea;` to `nixosConfigurations` in
   `flake.nix`, `git add`, `nix flake check`.
5. `nix run .#pve -- deploy gitea`.

### One-time setup

**Proxmox (web UI).** Needs Proxmox VE 9 or later (qcow2 import).

1. *Datacenter → Storage →* your directory storage (usually `local`) *→
   Edit → Content:* add **Import**.
2. *Datacenter → Permissions → Users → Add:* `deploy`, realm `pve`.
3. *Permissions → Add → User Permission:* path `/`, user `deploy@pve`, role
   `PVEAdmin`. (A narrower custom role works too: it needs VM allocate,
   configure, power and guest-agent rights, `Datastore.AllocateSpace`,
   `Datastore.AllocateTemplate`, `Datastore.Audit` and `SDN.Use`.)
4. *Permissions → API Tokens → Add:* user `deploy@pve`, token ID `nix`,
   **untick Privilege Separation**. Copy the secret; it is shown once.

**Mac.**

```sh
mkdir -p ~/.config/pve && chmod 700 ~/.config/pve
pbpaste > ~/.config/pve/token && chmod 600 ~/.config/pve/token   # the token secret
cp deploy/pve.env.example deploy/pve.env                           # git-ignored
$EDITOR deploy/pve.env    # PVE_URL, PVE_NODE, storages, bridge, VM_USER, SSH key
```

TLS: Proxmox's default certificate is self-signed and usually doesn't name
the IP you connect to, so the tool pins the server's key instead:

```sh
nix run .#pve -- pin
# prints the certificate's SHA-256 fingerprint and a line like
# PVE_PINNED_PUBKEY=sha256//q0k...=
```

Check the fingerprint against the web UI (node → *System → Certificates*,
`pve-ssl.pem`) and add the printed line to `deploy/pve.env`. With a CA-signed
certificate or a URL that uses a name on the certificate, set `PVE_CA_FILE`
instead. `PVE_INSECURE=1` skips verification (testing only).
`VM_USER` must be an admin account from
`users/default.nix`; cloud-init installs `VM_SSH_KEY_FILE` for it.

**Image builds.** The image is `x86_64-linux` and NixOS builds it inside a
small VM, so it needs an x86_64 Linux builder with KVM. The ad-hoc
`nix run nixpkgs#darwin.linux-builder` only builds `aarch64-linux`, so it
cannot build these images (it also leaves `keys/` and `nixos.qcow2` in the
current directory; both are git-ignored). Choose one:

- **GitHub Actions (recommended).** `.github/workflows/proxmox-image.yml`
  builds on GitHub's x86_64 runners. One-time: a read-only deploy key for the
  private `ipfs.peatross.net` repo as the `IPFS_REPO_DEPLOY_KEY` secret (steps
  in the file). Then:

  ```sh
  gh workflow run proxmox-image.yml -f host=ipfs
  gh run watch
  gh run download -n ipfs-proxmox-images
  nix run .#pve -- deploy ipfs --image ipfs-proxmox.qcow2
  ```

- **nix-darwin builder with Rosetta** (Apple Silicon). Then
  `nix run .#pve -- deploy ipfs` builds locally. There is no real KVM under
  Rosetta, so the image step is emulated and slow (an hour or more):

  ```nix
  nix.linux-builder = {
    enable = true;
    systems = [ "x86_64-linux" "aarch64-linux" ];
    supportedFeatures = [ "kvm" "benchmark" "big-parallel" "nixos-test" ];
    config = {
      virtualisation.rosetta.enable = true;
      virtualisation.cores = 6;
      virtualisation.darwin-builder = { diskSize = 60 * 1024; memorySize = 8 * 1024; };
    };
  };
  ```

- **Any x86_64 Linux machine with Nix and KVM**: `nix build .#ipfs-proxmox-qcow2`
  there, copy the file to the Mac, `deploy --image`.

Only the first deployment needs an image. Updates (`pve update`) build on the
VM itself, so the Mac needs no Linux builder for them.

### Deploy, then update

```sh
nix run .#pve -- deploy ipfs
#  ==> uploading 870M to local as ipfs-1a2b3c4d5e6f.qcow2
#  ==> creating VM 105 (ipfs): 2 vCPU, 4096 MiB, 120 GiB
#  ==> VM 105 (ipfs) is up at 10.0.0.50
nix run .#pve -- passwd ipfs        # sysadmin's password, needed for sudo
nix run .#pve -- token ipfs         # API_TOKEN=...
curl -s -H "Authorization: Bearer <token>" http://10.0.0.50:9091/health
```

- `deploy` refuses if a VM with that name exists. `--replace` destroys it and
  its disks (it asks you to type the name), which also loses the IPFS repo
  and node identity; normally use `update` instead.
- `--vmid N` (or `myModules.proxmoxVm.vmid`) fixes the VM ID; otherwise the
  next free ID is used. `--no-start` stops after creating the VM.
- Uploads are named by content hash, so re-deploying the same build skips
  the upload. Old images stay in the Import storage until you delete them.

```sh
$EDITOR hosts/ipfs/default.nix
nix flake check
nix run .#pve -- update ipfs --action test    # activate until reboot
nix run .#pve -- update ipfs                  # switch (permanent)
```

`update` finds the VM's IP through the guest agent and runs
`nixos-rebuild <action> --flake .#ipfs --target-host sysadmin@<ip>
--build-host sysadmin@<ip> --sudo --ask-sudo-password`. Evaluation, and
fetching the private app repository, happen on the Mac. `--build-local` builds
on the Mac instead (needs the x86_64 builder); `--target user@host` skips the
Proxmox lookup. Rollback works as usual: `--action switch` after
`git revert`, or `sudo nixos-rebuild switch --rollback` on the VM.

### Without the tool

The same image can be imported by hand. Web UI: upload `ipfs-proxmox.qcow2` to
*local → Import*, create a VM with SeaBIOS and QEMU Agent on and no disk, add
a **VirtIO Block** disk *Import from* the upload, resize it, add a CloudInit
drive, set the Cloud-Init user/key/IP, put `virtio0` first in the boot order,
start. Shell on the Proxmox host: copy `vzdump-qemu-ipfs.vma.zst` to
`/var/lib/vz/dump/` and `qmrestore <file> <vmid> --unique`, then
`qm resize <vmid> virtio0 120G`, `qm set <vmid> --ciuser sysadmin --sshkeys key.pub --ipconfig0 ip=dhcp`,
`qm start <vmid>`. The guest agent equivalents of the tool's helpers are
`qm guest exec <vmid> -- cat /etc/ipfs-health/env` and
`qm guest passwd <vmid> sysadmin`.

## Building, testing and applying

```sh
# Inspect flake outputs
nix flake show

# Validate the flake (formatting, packages, full evaluation of every host)
nix flake check

# Format the repository
nix fmt

# Build a host
sudo nixos-rebuild build --flake .#desktop

# Apply a host configuration
sudo nixos-rebuild switch --flake .#desktop

# Update dependencies
nix flake update
```

`nix flake check` runs these checks:

- `formatting`: fails if any `.nix` file differs from `nix fmt` output.
- `pve`: builds the deploy tool, which runs shellcheck on `config/scripts/pve.sh`.
- `eval-<host>`: forces full evaluation of each host (option conflicts,
  assertions, missing packages) without downloading or building it.
- `sysinfo`, `ipfs-health`: build the local packages, including ipfs-health's
  `cargo test` (Linux only).

### Testing before applying

Work from safest to most invasive:

1. **Evaluate**: `nix flake check`.
2. **Build without activating**: `nixos-rebuild build --flake .#desktop` (no
   `sudo` needed). The result is in `./result`.
3. **See what will change**:
   `nix store diff-closures /run/current-system ./result`.
4. **Try it in a VM**: `nixos-rebuild build-vm --flake .#desktop`, then run
   `./result/bin/run-desktop-vm`. The VM uses its own disk image and does not
   touch the host. (Template hosts can be built as VMs too; only activation is
   blocked.)
5. **Activate until reboot**: `sudo nixos-rebuild test --flake .#desktop`
   switches now but does not add a boot entry, so a reboot returns to the
   previous generation.
6. **Make it permanent**: `sudo nixos-rebuild switch --flake .#desktop`, or
   `boot` to apply on the next reboot.

To build a host on another machine and push it over SSH:

```sh
nixos-rebuild switch --flake .#server --target-host deploy@server --sudo
```

On macOS, `nix fmt` and `nix flake check` work for the non-NixOS checks, but
building `x86_64-linux` hosts needs a Linux builder (for example
`nix.linux-builder` in nix-darwin) or a remote builder.

## Updating dependencies

```sh
nix flake update                    # update all inputs
nix flake update nixpkgs            # update one input
nix flake metadata                  # show the locked revisions
```

Then build, test as above, and commit `flake.lock` together with any fixes.
To move to a new NixOS release, change the branch in `flake.nix` (both
`nixos-YY.MM` and `release-YY.MM`), run `nix flake update`, and read the
release notes. Do not change `system.stateVersion` or `home.stateVersion`.

## Rolling back

Every switch creates a new system generation.

```sh
# Go back to the previous generation now
sudo nixos-rebuild switch --rollback

# List generations
sudo nix-env --list-generations --profile /nix/var/nix/profiles/system

# Switch to a specific generation
sudo nix-env --switch-generation 42 --profile /nix/var/nix/profiles/system
sudo /nix/var/nix/profiles/system/bin/switch-to-configuration switch
```

If the machine does not boot, pick an older generation in the systemd-boot
menu. `myModules.core.boot.configurationLimit` controls how many are kept
(10 by default), and weekly garbage collection removes generations older than
`myModules.core.nix.gcAge` (30 days).

Because the configuration is in Git, `git revert` or `git checkout <commit>`
followed by a rebuild also restores an earlier state.

## Secrets

Nothing in this repository is secret, and it must stay that way: anything in a
Nix expression ends up world-readable in `/nix/store`.

- **Never commit** passwords, password hashes, private SSH keys, API tokens or
  `.env` files. `.gitignore` blocks common key and env file names, but it is a
  safety net, not a policy.
- **Public SSH keys are fine** in `myModules.accounts.<name>.sshKeys`.
- **User passwords** are set on the machine with `passwd` after the first
  install (`users.mutableUsers = true` in the minimal profile).

When a machine needs real secrets (Wi-Fi PSKs, service tokens, a declarative
password), add one of these as a flake input:

- [sops-nix](https://github.com/Mic92/sops-nix): secrets in a YAML/JSON file
  encrypted with age or GPG, decrypted at activation into `/run/secrets`.
- [agenix](https://github.com/ryantm/agenix): one age-encrypted file per
  secret, using the hosts' SSH host keys.

Both keep only encrypted files in Git and expose secrets to services as file
paths (`config.sops.secrets.<name>.path` / `config.age.secrets.<name>.path`),
never as Nix strings. Put the integration in its own module, e.g.
`modules/nixos/core/secrets.nix`, and the encrypted files in `secrets/`.

## Module reference

### NixOS (`myModules.*`)

| Option | Module | What it does |
| --- | --- | --- |
| `accounts.<name>` (`role`, `description`, `sshKeys`, `extraGroups`, `homeManager`, `git`) | `core/accounts.nix` | Role-based user accounts (see [Accounts and roles](#accounts-and-roles)) |
| `core.boot.enable`, `.configurationLimit` | `core/boot.nix` | systemd-boot on UEFI, tmp cleaned on boot |
| `core.locale.enable`, `.timeZone`, `.locale` | `core/locale.nix` | Time zone (default America/Denver), locale, console keymap |
| `core.networking.enable` | `core/networking.nix` | NetworkManager, systemd-resolved |
| `core.nix.enable`, `.gcAge` | `core/nix.nix` | Flakes, store optimisation, weekly GC, registry pinned to the flake's nixpkgs |
| `core.security.enable` | `core/security.nix` | sudo for wheel only, polkit, kernel sysctl hardening |
| `core.utilities.enable` | `core/utilities.nix` | curl, git, htop, rsync, vim…; registers zsh as a login shell |
| `applications.browsers.enable`, `.chromium` | `applications/browsers.nix` | Firefox, optionally Chromium |
| `applications.desktopApps.enable` | `applications/desktop-apps.nix` | LibreOffice, Thunderbird, mpv, VLC |
| `applications.development.enable` | `applications/development.nix` | Compilers, make, jq, ripgrep, neovim, nil, nixfmt, direnv |
| `applications.docker.enable` | `applications/docker.nix` | Docker with weekly prune; admins and operators join `docker` |
| `applications.monitoringTools.enable` | `applications/monitoring-tools.nix` | btop, iotop, iftop, lm_sensors, smartmontools, sysstat |
| `applications.serverUtilities.enable` | `applications/server-utilities.nix` | dig, mtr, tcpdump, ncdu, tmux, `sysinfo` |
| `desktop.kde.enable` | `desktop/kde.nix` | Plasma 6 on Wayland, SDDM, printing |
| `desktop.fonts.enable` | `desktop/fonts.nix` | Noto, emoji, JetBrains Mono Nerd Font |
| `hardware.audio.enable` | `hardware/audio.nix` | PipeWire with ALSA and PulseAudio compatibility |
| `hardware.bluetooth.enable` | `hardware/bluetooth.nix` | BlueZ, adapter powered at boot |
| `hardware.graphics.enable` | `hardware/graphics.nix` | Mesa OpenGL/Vulkan incl. 32-bit |
| `hardware.powerManagement.enable` | `hardware/power-management.nix` | power-profiles-daemon, UPower, thermald, lid actions |
| `hardware.placeholder.enable` | `hardware/placeholder.nix` | Template-host guard (see [Adding a host](#adding-a-host)) |
| `proxmoxVm.*` (`name`, `cores`, `memory`, `diskSize`, `vmid`, `tags`) | `hardware/proxmox-vm.nix` | Proxmox VM layout and images; imported by a host, not by `default.nix` (see [Deploying to Proxmox](#deploying-to-proxmox)) |
| `services.firewall.enable`, `.allowPing` | `services/firewall.nix` | nftables firewall policy |
| `services.openssh.enable` | `services/openssh.nix` | sshd, keys only, no root login, port 22 open |
| `services.nodeExporter.enable`, `.openFirewall` | `services/node-exporter.nix` | Prometheus node exporter on 9100 |
| `services.kubo.enable`, `.storageMax`, `.openSwarmPort` | `services/kubo.nix` | Kubo IPFS node; RPC API and gateway on localhost only, swarm 4001 open |
| `services.ipfsHealth.enable`, `.listenAddress`, `.openFirewall`, `.environmentFile`, `.settings`, `.package` | `services/ipfs-health.nix` | ipfs-health status API as a hardened systemd service |

### Home Manager (`myHome.*`)

| Option | Module | What it does |
| --- | --- | --- |
| `shell.zsh.enable` | `shell/zsh.nix` | Zsh with completion, autosuggestions, syntax highlighting, shared history |
| `shell.starship.enable` | `shell/starship.nix` | Starship prompt |
| `shell.cliTools.enable` | `shell/cli-tools.nix` | bat, eza, fzf, zoxide, direnv + nix-direnv, fd, ripgrep, jq |
| `applications.git.enable`, `.userName`, `.userEmail` | `applications/git.nix` | Git identity and defaults |
| `applications.neovim.enable` | `applications/neovim.nix` | Neovim as `$EDITOR`, config from `config/files/nvim/init.lua` |
| `applications.tmux.enable` | `applications/tmux.nix` | tmux with mouse and vi keys |
| `desktop.kitty.enable` | `desktop/kitty.nix` | kitty terminal |
