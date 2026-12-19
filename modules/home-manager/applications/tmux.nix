# tmux terminal multiplexer.
#
# Options:
#   myHome.applications.tmux.enable   Configure tmux.
{ config, lib, ... }:

{
  options.myHome.applications.tmux.enable = lib.mkEnableOption "tmux";

  config = lib.mkIf config.myHome.applications.tmux.enable {
    programs.tmux = {
      enable = true;
      clock24 = true;
      mouse = true;
      historyLimit = 50000;
      escapeTime = 10;
      keyMode = "vi";
    };
  };
}
