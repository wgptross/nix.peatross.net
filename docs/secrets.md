# Secrets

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
