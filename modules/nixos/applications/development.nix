# Development tools available to every user on the machine.
# Per-user editor and Git configuration lives in Home Manager modules.
#
# Options:
#   myModules.applications.development.enable   Install the packages below.
{
  config,
  lib,
  pkgs,
  ...
}:

{
  options.myModules.applications.development.enable = lib.mkEnableOption "development tools";

  config = lib.mkIf config.myModules.applications.development.enable {
    environment.systemPackages = with pkgs; [
      gcc
      gnumake
      jq
      just
      neovim
      nil
      nixfmt
      ripgrep
      fd
    ];

    programs.direnv.enable = true;
  };
}
