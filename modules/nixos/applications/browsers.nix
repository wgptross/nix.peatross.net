# Web browsers.
#
# Options:
#   myModules.applications.browsers.enable     Install Firefox (via programs.firefox).
#   myModules.applications.browsers.chromium   Also install Chromium.
{
  config,
  lib,
  pkgs,
  ...
}:

let
  cfg = config.myModules.applications.browsers;
in
{
  options.myModules.applications.browsers = {
    enable = lib.mkEnableOption "web browsers";
    chromium = lib.mkEnableOption "Chromium in addition to Firefox";
  };

  config = lib.mkIf cfg.enable {
    programs.firefox.enable = true;
    environment.systemPackages = lib.optionals cfg.chromium [ pkgs.chromium ];
  };
}
