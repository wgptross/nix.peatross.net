# Baseline hardening that is safe on every machine.
#
# Options:
#   myModules.core.security.enable   Apply the settings below.
{ config, lib, ... }:

{
  options.myModules.core.security.enable = lib.mkEnableOption "baseline security settings";

  config = lib.mkIf config.myModules.core.security.enable {
    security.sudo = {
      enable = true;
      wheelNeedsPassword = lib.mkDefault true;
      execWheelOnly = true;
    };

    security.polkit.enable = true;

    boot.kernel.sysctl = {
      # Plain value: NixOS already sets 1 with mkDefault.
      "kernel.kptr_restrict" = 2;
      "kernel.dmesg_restrict" = lib.mkDefault 1;
      "net.ipv4.conf.all.accept_redirects" = lib.mkDefault 0;
      "net.ipv6.conf.all.accept_redirects" = lib.mkDefault 0;
      "net.ipv4.conf.all.send_redirects" = lib.mkDefault 0;
    };
  };
}
