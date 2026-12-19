# nix.peatross.net

A modular NixOS configuration built on Nix Flakes and Home Manager.

Every application, service and setting lives in its own small module behind an
`enable` option. Profiles switch groups of modules on, and each host picks a
profile, adds its hardware configuration and sets whatever is unique to it.

- nixpkgs: `nixos-26.11`
- Home Manager: `release-26.11` (follows the same nixpkgs)

> **The three hosts are templates.** `desktop`, `laptop` and `server` ship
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
- [Home Manager](#home-manager)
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
                        ├── users/<user>                   (account + home.nix)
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
| `users/<name>/default.nix` | NixOS user account and the hook to that user's Home Manager config. |
| `users/<name>/home.nix` | The user's Home Manager configuration. |
| `packages/` | Local packages, built with `callPackage`. |
| `overlays/` | The overlay that exposes `packages/` as `pkgs.<name>`. |
| `config/files/` | Plain dotfiles referenced from modules (e.g. `nvim/init.lua`). |
| `config/scripts/` | Shell scripts that packages wrap (e.g. `sysinfo.sh`). |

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
  (e.g. `myModules.core.locale.timeZone`, `myModules.applications.docker.users`).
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

For a single user (Home Manager):

```nix
# users/nathan/home.nix
{
  myHome.applications.tmux.enable = true;
}
```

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
| `desktop.nix` | `minimal.nix` | KDE Plasma 6, fonts, PipeWire audio, Bluetooth, graphics, browsers, desktop apps, development tools, kitty for users |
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
       ../../users/nathan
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

### Adding a user

1. Create `users/alice/default.nix` (the NixOS account):

   ```nix
   { config, lib, pkgs, ... }:

   {
     users.users.alice = {
       isNormalUser = true;
       extraGroups = [ "wheel" ];
       shell = pkgs.zsh;
     };

     home-manager.users.alice = ./home.nix;
   }
   ```

2. Create `users/alice/home.nix`, enable the `myHome.*` modules wanted and set
   `home.stateVersion`.
3. Import `../../users/alice` from each host that should have the account.

Dotfiles that are easier to keep as plain files go in `config/files/` and are
linked from a module, as `modules/home-manager/applications/neovim.nix` does
with `config/files/nvim/init.lua`.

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
- `eval-<host>`: forces full evaluation of each host (option conflicts,
  assertions, missing packages) without downloading or building it.
- `sysinfo`: builds the example local package (Linux only).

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
nixos-rebuild switch --flake .#server --target-host nathan@server --sudo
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
- **Public SSH keys are fine** in `users.users.<name>.openssh.authorizedKeys.keys`.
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
| `core.boot.enable`, `.configurationLimit` | `core/boot.nix` | systemd-boot on UEFI, tmp cleaned on boot |
| `core.locale.enable`, `.timeZone`, `.locale` | `core/locale.nix` | Time zone (default America/Denver), locale, console keymap |
| `core.networking.enable` | `core/networking.nix` | NetworkManager, systemd-resolved |
| `core.nix.enable`, `.gcAge` | `core/nix.nix` | Flakes, store optimisation, weekly GC, registry pinned to the flake's nixpkgs |
| `core.security.enable` | `core/security.nix` | sudo for wheel only, polkit, kernel sysctl hardening |
| `core.utilities.enable` | `core/utilities.nix` | curl, git, htop, rsync, vim…; registers zsh as a login shell |
| `applications.browsers.enable`, `.chromium` | `applications/browsers.nix` | Firefox, optionally Chromium |
| `applications.desktopApps.enable` | `applications/desktop-apps.nix` | LibreOffice, Thunderbird, mpv, VLC |
| `applications.development.enable` | `applications/development.nix` | Compilers, make, jq, ripgrep, neovim, nil, nixfmt, direnv |
| `applications.docker.enable`, `.users` | `applications/docker.nix` | Docker with weekly prune; listed users join `docker` |
| `applications.monitoringTools.enable` | `applications/monitoring-tools.nix` | btop, iotop, iftop, lm_sensors, smartmontools, sysstat |
| `applications.serverUtilities.enable` | `applications/server-utilities.nix` | dig, mtr, tcpdump, ncdu, tmux, `sysinfo` |
| `desktop.kde.enable` | `desktop/kde.nix` | Plasma 6 on Wayland, SDDM, printing |
| `desktop.fonts.enable` | `desktop/fonts.nix` | Noto, emoji, JetBrains Mono Nerd Font |
| `hardware.audio.enable` | `hardware/audio.nix` | PipeWire with ALSA and PulseAudio compatibility |
| `hardware.bluetooth.enable` | `hardware/bluetooth.nix` | BlueZ, adapter powered at boot |
| `hardware.graphics.enable` | `hardware/graphics.nix` | Mesa OpenGL/Vulkan incl. 32-bit |
| `hardware.powerManagement.enable` | `hardware/power-management.nix` | power-profiles-daemon, UPower, thermald, lid actions |
| `hardware.placeholder.enable` | `hardware/placeholder.nix` | Template-host guard (see [Adding a host](#adding-a-host)) |
| `services.firewall.enable`, `.allowPing` | `services/firewall.nix` | nftables firewall policy |
| `services.openssh.enable` | `services/openssh.nix` | sshd, keys only, no root login, port 22 open |
| `services.nodeExporter.enable`, `.openFirewall` | `services/node-exporter.nix` | Prometheus node exporter on 9100 |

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
