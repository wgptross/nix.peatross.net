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
> [Hosts](docs/hosts.md).

## Quick start

On a Mac set up as in [docs/mac-setup.md](docs/mac-setup.md), with the Linux
builder running and `deploy/pve.env` filled in
([docs/proxmox.md](docs/proxmox.md)):

```sh
nix flake check                    # format, shellcheck, evaluate every host
nix run .#pve -- deploy ipfs       # build the image, create the VM on Proxmox
nix run .#pve -- update ipfs       # apply later config changes to the VM
```

## Layout

```
flake.nix          inputs, hosts, packages, the pve and linux-builder apps
hosts/<name>/      one directory per machine (default.nix + hardware-configuration.nix)
profiles/          groups of modules: minimal, server, desktop, laptop
modules/nixos/     NixOS modules (myModules.*), one feature per file
modules/home-manager/  Home Manager modules (myHome.*)
users/             account roster (roles) and the shared Home Manager baseline
packages/, overlays/   local packages (sysinfo, ipfs-health)
config/scripts/pve.sh  the Proxmox deploy tool
deploy/pve.env.example settings template for the tool
docs/              documentation for the team
```

## Documentation

See [docs/](docs/README.md):

- [Mac setup](docs/mac-setup.md): Nix, the Rosetta Linux builder, GitHub access
- [Proxmox](docs/proxmox.md): deploy, update, settings
- [The ipfs host](docs/ipfs-host.md)
- [Repository layout and modules](docs/repository.md)
- [Hosts](docs/hosts.md): add, test, update, roll back
- [Accounts and roles](docs/accounts.md)
- [Secrets](docs/secrets.md)
- [Troubleshooting](docs/troubleshooting.md)
