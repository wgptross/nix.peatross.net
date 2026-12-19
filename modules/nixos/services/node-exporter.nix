# Prometheus node exporter, so a monitoring server can scrape this machine.
#
# Options:
#   myModules.services.nodeExporter.enable        Run the exporter.
#   myModules.services.nodeExporter.openFirewall  Open its port (9100).
{ config, lib, ... }:

let
  cfg = config.myModules.services.nodeExporter;
in
{
  options.myModules.services.nodeExporter = {
    enable = lib.mkEnableOption "the Prometheus node exporter";
    openFirewall = lib.mkEnableOption "the node exporter port in the firewall";
  };

  config = lib.mkIf cfg.enable {
    services.prometheus.exporters.node = {
      enable = true;
      enabledCollectors = [ "systemd" ];
      inherit (cfg) openFirewall;
    };
  };
}
