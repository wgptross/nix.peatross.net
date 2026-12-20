# Repository layout and modules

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
| `deploy/` | Proxmox settings: `pve.env.example` (copy to the git-ignored `pve.env`). |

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
through `home-manager.users.<name>` (see [Accounts and roles](accounts.md#accounts-and-roles)).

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

## Module reference

### NixOS (`myModules.*`)

| Option | Module | What it does |
| --- | --- | --- |
| `accounts.<name>` (`role`, `description`, `sshKeys`, `extraGroups`, `homeManager`, `git`) | `core/accounts.nix` | Role-based user accounts (see [Accounts and roles](accounts.md#accounts-and-roles)) |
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
| `hardware.placeholder.enable` | `hardware/placeholder.nix` | Template-host guard (see [Adding a host](hosts.md#adding-a-host)) |
| `proxmoxVm.*` (`name`, `cores`, `memory`, `diskSize`, `vmid`, `tags`) | `hardware/proxmox-vm.nix` | Proxmox VM layout and images; imported by a host, not by `default.nix` (see [Deploying to Proxmox](proxmox.md)) |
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
