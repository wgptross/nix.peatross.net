# Account roster: every login that should exist on hosts importing this file.
#
# Roles are defined in modules/nixos/core/accounts.nix:
#   admin     sudo (with password), journal, Docker
#   operator  Docker and journal, no sudo
#   auditor   journal only, no sudo
#   deploy    automation; SSH keys only, passwordless sudo (root-equivalent)
#
# The names below are role examples. Replace them with real per-person logins
# (one account per person, so actions are attributable) and add each person's
# PUBLIC SSH key. Never put passwords or private keys here; set passwords with
# `passwd <name>` on the machine or through a secrets manager (see README).
{
  myModules.accounts = {
    sysadmin = {
      role = "admin";
      description = "Primary system administrator";
      # sshKeys = [ "ssh-ed25519 AAAA... sysadmin@workstation" ];
    };

    sysadmin2 = {
      role = "admin";
      description = "Secondary system administrator";
    };

    ops = {
      role = "operator";
      description = "Application operations";
    };

    auditor = {
      role = "auditor";
      description = "Security and compliance review (read-only)";
    };

    deploy = {
      role = "deploy";
      description = "CI/CD deployment account";
      # Only the CI system's public key belongs here.
    };
  };

  # Shared Home Manager setup for every account with homeManager = true.
  home-manager.sharedModules = [ ./home ];
}
