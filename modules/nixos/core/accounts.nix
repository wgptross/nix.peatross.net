# Role-based user accounts.
#
# Accounts are declared once (users/default.nix) and every host that imports
# that roster gets them. A role decides group membership and privileges, so
# adding a person is one attribute, not a hand-written users.users entry.
#
# Options:
#   myModules.accounts.<name>.role          "admin" | "operator" | "auditor" | "deploy"
#   myModules.accounts.<name>.description   Full name or purpose (GECOS).
#   myModules.accounts.<name>.sshKeys       Public SSH keys allowed to log in.
#   myModules.accounts.<name>.extraGroups   Groups on top of the role's groups.
#   myModules.accounts.<name>.homeManager   Give the account a Home Manager
#                                           configuration (whatever is in
#                                           home-manager.sharedModules).
#                                           Default: true for people, false
#                                           for deploy.
#   myModules.accounts.<name>.git.name / .git.email
#                                           Commit identity for that person.
#
# Roles:
#   admin     Full administrator: wheel (sudo with password), journal, Docker.
#   operator  Runs workloads: Docker and journal access, no sudo.
#   auditor   Read-only: system journal access, no sudo, no Docker.
#   deploy    Automation account for CI/remote `nixos-rebuild`. SSH keys only,
#             passwordless sudo and a Nix trusted user, so treat its keys as
#             root credentials.
#
# Note: Docker group membership is root-equivalent; operators are trusted.
{
  config,
  lib,
  pkgs,
  ...
}:

let
  cfg = config.myModules.accounts;

  roleGroups = {
    admin = [
      "wheel"
      "systemd-journal"
    ]
    ++ dockerGroup
    ++ lib.optional config.networking.networkmanager.enable "networkmanager";
    operator = [ "systemd-journal" ] ++ dockerGroup;
    auditor = [ "systemd-journal" ];
    # wheel is needed because core/security.nix sets execWheelOnly; the
    # NOPASSWD rule below is what actually grants the privileges.
    deploy = [ "wheel" ];
  };

  dockerGroup = lib.optional config.virtualisation.docker.enable "docker";

  accountsWithRole = role: lib.attrNames (lib.filterAttrs (_: a: a.role == role) cfg);

  accountType = lib.types.submodule (
    { config, ... }:
    {
      options = {
        role = lib.mkOption {
          type = lib.types.enum [
            "admin"
            "operator"
            "auditor"
            "deploy"
          ];
          description = "Privilege level of the account.";
        };

        description = lib.mkOption {
          type = lib.types.str;
          default = "";
          description = "Full name or purpose of the account.";
        };

        sshKeys = lib.mkOption {
          type = lib.types.listOf lib.types.str;
          default = [ ];
          description = "Public SSH keys authorised for this account.";
        };

        extraGroups = lib.mkOption {
          type = lib.types.listOf lib.types.str;
          default = [ ];
          description = "Additional groups beyond those granted by the role.";
        };

        homeManager = lib.mkOption {
          type = lib.types.bool;
          default = config.role != "deploy";
          defaultText = lib.literalExpression ''role != "deploy"'';
          description = "Whether to apply the shared Home Manager configuration.";
        };

        git = {
          name = lib.mkOption {
            type = lib.types.nullOr lib.types.str;
            default = null;
            description = "Git commit name for this person.";
          };
          email = lib.mkOption {
            type = lib.types.nullOr lib.types.str;
            default = null;
            description = "Git commit email for this person.";
          };
        };
      };
    }
  );
in
{
  options.myModules.accounts = lib.mkOption {
    type = lib.types.attrsOf accountType;
    default = { };
    description = "User accounts, keyed by login name. See the header of this file for roles.";
  };

  config = lib.mkIf (cfg != { }) {
    users.users = lib.mapAttrs (
      _: account:
      {
        isNormalUser = true;
        inherit (account) description;
        extraGroups = roleGroups.${account.role} ++ account.extraGroups;
        openssh.authorizedKeys.keys = account.sshKeys;
      }
      // lib.optionalAttrs (account.role != "deploy") { shell = pkgs.zsh; }
    ) cfg;

    security.sudo.extraRules = lib.optional (accountsWithRole "deploy" != [ ]) {
      users = accountsWithRole "deploy";
      commands = [
        {
          command = "ALL";
          options = [ "NOPASSWD" ];
        }
      ];
    };

    nix.settings.trusted-users = accountsWithRole "deploy";

    # Human accounts log in with zsh.
    programs.zsh.enable = lib.mkIf (lib.any (a: a.role != "deploy") (lib.attrValues cfg)) true;

    home-manager.users = lib.mapAttrs (
      _: account:
      { lib, ... }:
      {
        myHome.applications.git = {
          userName = lib.mkIf (account.git.name != null) account.git.name;
          userEmail = lib.mkIf (account.git.email != null) account.git.email;
        };
      }
    ) (lib.filterAttrs (_: a: a.homeManager) cfg);
  };
}
