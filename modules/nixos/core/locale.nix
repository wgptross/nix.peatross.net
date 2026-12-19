# Time zone, locale and console keymap.
#
# Options:
#   myModules.core.locale.enable     Apply the settings below.
#   myModules.core.locale.timeZone   IANA time zone, e.g. "America/Denver".
#   myModules.core.locale.locale     Default locale.
{ config, lib, ... }:

let
  cfg = config.myModules.core.locale;
in
{
  options.myModules.core.locale = {
    enable = lib.mkEnableOption "time zone and locale settings";

    timeZone = lib.mkOption {
      type = lib.types.str;
      default = "America/Denver";
      description = "IANA time zone name.";
    };

    locale = lib.mkOption {
      type = lib.types.str;
      default = "en_US.UTF-8";
      description = "Default system locale.";
    };
  };

  config = lib.mkIf cfg.enable {
    time.timeZone = lib.mkDefault cfg.timeZone;
    i18n.defaultLocale = lib.mkDefault cfg.locale;
    console.keyMap = lib.mkDefault "us";
  };
}
