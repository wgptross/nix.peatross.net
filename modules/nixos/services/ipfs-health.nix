# ipfs-health: read-only JSON status/health API in front of the local Kubo
# node (application from the ipfs.peatross.net repository).
#
# Runs the binary directly under systemd, equivalent to the project's own
# ipfs-health.service, with APP_ENV=prod. Non-secret settings come from
# `settings`; the bearer token (API_TOKEN, required in prod) is read from
# `environmentFile`, which is created on the server and never committed:
#
#   sudo install -d -m 0700 /etc/ipfs-health
#   echo "API_TOKEN=$(openssl rand -hex 32)" | sudo tee /etc/ipfs-health/env
#   sudo chmod 0600 /etc/ipfs-health/env
#
# Options:
#   myModules.services.ipfsHealth.enable           Run the service.
#   myModules.services.ipfsHealth.package          Package to run.
#   myModules.services.ipfsHealth.listenAddress    LISTEN_ADDR (default 0.0.0.0:9091).
#   myModules.services.ipfsHealth.openFirewall     Open the listen port.
#   myModules.services.ipfsHealth.environmentFile  File with API_TOKEN (and
#                                                  IPFS_API_AUTH if used).
#   myModules.services.ipfsHealth.generateToken    On first start, create
#                                                  environmentFile with a random
#                                                  API_TOKEN if it is missing.
#   myModules.services.ipfsHealth.settings         Other variables (MIN_PEERS,
#                                                  WATCH_CIDS, ...); see the
#                                                  ipfs.peatross.net README.
{
  config,
  lib,
  pkgs,
  ...
}:

let
  cfg = config.myModules.services.ipfsHealth;
  kubo = config.services.kubo;
  port = lib.toInt (lib.last (lib.splitString ":" cfg.listenAddress));
in
{
  options.myModules.services.ipfsHealth = {
    enable = lib.mkEnableOption "the ipfs-health status API";

    package = lib.mkOption {
      type = lib.types.package;
      default = pkgs.ipfs-health;
      defaultText = lib.literalExpression "pkgs.ipfs-health";
      description = "The ipfs-health package.";
    };

    listenAddress = lib.mkOption {
      type = lib.types.str;
      default = "0.0.0.0:9091";
      example = "10.0.0.5:9091";
      description = "Address and port to listen on. Bind to a LAN/VPN address to limit exposure.";
    };

    openFirewall = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = "Open the listen port in the firewall.";
    };

    environmentFile = lib.mkOption {
      type = lib.types.str;
      default = "/etc/ipfs-health/env";
      description = "Root-only file holding API_TOKEN=... (and IPFS_API_AUTH if Kubo auth is on).";
    };

    generateToken = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = ''
        Create `environmentFile` with a random API_TOKEN on first start if it
        does not exist, so the service works on a machine nobody has logged in
        to. The token never enters the Nix store; read it on the machine (or
        through the QEMU guest agent) and replace it at any time.
      '';
    };

    settings = lib.mkOption {
      type = lib.types.attrsOf (
        lib.types.oneOf [
          lib.types.str
          lib.types.int
          lib.types.bool
        ]
      );
      default = { };
      example = {
        MIN_PEERS = 10;
        WATCH_CIDS = "/ipns/www.peatross.net";
      };
      description = "Extra environment variables. Never put secrets here: they end up in the Nix store.";
    };
  };

  config = lib.mkIf cfg.enable {
    myModules.services.ipfsHealth.settings = {
      IPFS_API_URL = lib.mkDefault "http://127.0.0.1:5001";
      IPFS_GATEWAY_URL = lib.mkDefault "http://127.0.0.1:8080";
      IPFS_REPO_PATH = lib.mkIf kubo.enable (lib.mkDefault kubo.dataDir);
      CACHE_SECONDS = lib.mkDefault 5;
      RUST_LOG = lib.mkDefault "ipfs_health=info";
    };

    systemd.services.ipfs-health-token = lib.mkIf cfg.generateToken {
      description = "Create the ipfs-health API token if missing";
      wantedBy = [ "ipfs-health.service" ];
      before = [ "ipfs-health.service" ];
      unitConfig.ConditionPathExists = "!${cfg.environmentFile}";
      serviceConfig = {
        Type = "oneshot";
        UMask = "0077";
      };
      path = [
        pkgs.coreutils
        pkgs.openssl
      ];
      script = ''
        install -d -m 0700 "$(dirname ${lib.escapeShellArg cfg.environmentFile})"
        echo "API_TOKEN=$(openssl rand -hex 32)" > ${lib.escapeShellArg cfg.environmentFile}.tmp
        mv ${lib.escapeShellArg cfg.environmentFile}.tmp ${lib.escapeShellArg cfg.environmentFile}
      '';
    };

    systemd.services.ipfs-health = {
      description = "IPFS (Kubo) health/status API";
      wantedBy = [ "multi-user.target" ];
      after = [
        "network-online.target"
        "ipfs.service"
      ]
      ++ lib.optional cfg.generateToken "ipfs-health-token.service";
      wants = [ "network-online.target" ];

      environment = {
        APP_ENV = "prod";
        LISTEN_ADDR = cfg.listenAddress;
      }
      // lib.mapAttrs (_: v: if lib.isBool v then lib.boolToString v else toString v) cfg.settings;

      serviceConfig = {
        ExecStart = lib.getExe cfg.package;
        EnvironmentFile = cfg.environmentFile;
        Restart = "on-failure";
        RestartSec = 5;

        DynamicUser = true;
        NoNewPrivileges = true;
        ProtectSystem = "strict";
        # read-only (not yes) so the free-disk check can stat the repo.
        ProtectHome = "read-only";
        PrivateTmp = true;
        PrivateDevices = true;
        ProtectKernelTunables = true;
        ProtectKernelModules = true;
        ProtectControlGroups = true;
        RestrictAddressFamilies = [
          "AF_INET"
          "AF_INET6"
          "AF_UNIX"
        ];
        RestrictNamespaces = true;
        LockPersonality = true;
        MemoryDenyWriteExecute = true;
        SystemCallArchitectures = "native";
        CapabilityBoundingSet = "";
      };
    };

    networking.firewall.allowedTCPPorts = lib.mkIf cfg.openFirewall [ port ];
  };
}
