# Hosts: build, apply, update, roll back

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
