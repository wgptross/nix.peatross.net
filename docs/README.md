# Docs

Start with [Mac setup](mac-setup.md), then [Proxmox](proxmox.md).

| Page | Read it when |
| --- | --- |
| [Mac setup](mac-setup.md) | Setting up a new Mac: Nix, the Rosetta Linux builder, GitHub access |
| [Proxmox](proxmox.md) | Deploying a VM, changing it later, `pve.env` settings |
| [The ipfs host](ipfs-host.md) | Working on ipfs.peatross.net (Kubo + ipfs-health) |
| [Repository layout and modules](repository.md) | Finding your way around, writing a module or profile |
| [Hosts](hosts.md) | Adding a host, testing, updating inputs, rolling back |
| [Accounts and roles](accounts.md) | Adding a person or changing who can do what |
| [Secrets](secrets.md) | Anything that looks like a password, key or token |
| [Troubleshooting](troubleshooting.md) | Something failed |

## Day-to-day workflow

```sh
cd ~/Projects/git/nix.peatross.net
git pull

# 1. Edit modules/, hosts/ or users/. `git add` any new file.
# 2. Format and check (fully evaluates every host; no builder needed):
nix fmt
nix flake check

# 3a. New VM:
nix run .#pve -- deploy <host>
# 3b. Existing VM:
nix run .#pve -- update <host>

# 4. Commit, including flake.lock if it changed, and push.
```

Rules of thumb:

- Each feature is its own module behind an `enable` option, off by default.
  Profiles and hosts turn things on.
- No secrets in Git or in Nix files, ever. See [Secrets](secrets.md).
- Never copy one machine's `hardware-configuration.nix` to another.
- Update inputs deliberately (`nix flake update`, then check and test) and
  commit `flake.lock` on its own so it's easy to revert.
- Keep it simple: the whole pipeline is "edit on the Mac, build on the Mac,
  upload to Proxmox".
