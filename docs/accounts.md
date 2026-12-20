# Accounts, roles and Home Manager

## Accounts and roles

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
with a secrets manager (see [Secrets](secrets.md)). Removing an entry removes the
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
