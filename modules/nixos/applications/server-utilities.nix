# Tools for administering headless machines.
#
# Options:
#   myModules.applications.serverUtilities.enable   Install the packages below.
{
  config,
  lib,
  pkgs,
  ...
}:

{
  options.myModules.applications.serverUtilities.enable =
    lib.mkEnableOption "server administration utilities";

  config = lib.mkIf config.myModules.applications.serverUtilities.enable {
    environment.systemPackages = with pkgs; [
      bind.dnsutils
      ethtool
      mtr
      ncdu
      sysinfo # from ./packages via the local overlay
      tcpdump
      tmux
    ];
  };
}
