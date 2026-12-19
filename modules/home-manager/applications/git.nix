# Git for this user.
#
# Options:
#   myHome.applications.git.enable     Configure Git.
#   myHome.applications.git.userName   Commit author name.
#   myHome.applications.git.userEmail  Commit author email.
{ config, lib, ... }:

let
  cfg = config.myHome.applications.git;
in
{
  options.myHome.applications.git = {
    enable = lib.mkEnableOption "Git";

    userName = lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default = null;
      description = "Name recorded in commits. Left unset when null.";
    };

    userEmail = lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default = null;
      description = "Email recorded in commits. Left unset when null.";
    };
  };

  config = lib.mkIf cfg.enable {
    programs.git = {
      enable = true;
      ignores = [
        ".direnv/"
        "result"
        "result-*"
        ".DS_Store"
      ];
      settings = {
        user = lib.filterAttrs (_: v: v != null) {
          name = cfg.userName;
          email = cfg.userEmail;
        };
        init.defaultBranch = "main";
        pull.rebase = true;
        push.autoSetupRemote = true;
      };
    };
  };
}
