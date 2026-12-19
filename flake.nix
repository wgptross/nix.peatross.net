{
  description = "Modular NixOS configuration for nix.peatross.net";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-26.11";

    home-manager = {
      url = "github:nix-community/home-manager/release-26.11";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # Application source for hosts/ipfs (packages/ipfs-health builds it).
    # Private repository: fetched over SSH with your own GitHub key.
    ipfs-health = {
      url = "git+ssh://git@github.com/wgptross/ipfs.peatross.net?ref=main";
      flake = false;
    };
  };

  outputs =
    {
      self,
      nixpkgs,
      home-manager,
      ...
    }@inputs:
    let
      inherit (nixpkgs) lib;

      # Systems for which the formatter and checks are exported. NixOS hosts
      # declare their own platform in their hardware configuration.
      systems = [
        "x86_64-linux"
        "aarch64-linux"
        "aarch64-darwin"
      ];
      linuxSystems = [
        "x86_64-linux"
        "aarch64-linux"
      ];
      forAllSystems = f: lib.genAttrs systems (system: f nixpkgs.legacyPackages.${system});
      forLinuxSystems = f: lib.genAttrs linuxSystems (system: f nixpkgs.legacyPackages.${system});

      # Build one NixOS host. Every host gets the same base: the module tree,
      # Home Manager, and the local overlay. The host directory decides the rest.
      # The Proxmox deploy tool (config/scripts/pve.sh); shellcheck runs at build.
      pveTool =
        pkgs:
        pkgs.writeShellApplication {
          name = "pve";
          runtimeInputs = with pkgs; [
            coreutils
            curl
            jq
            nixos-rebuild-ng
            openssh
            openssl
          ];
          text = builtins.readFile ./config/scripts/pve.sh;
        };

      # <host>-image (a qcow2 disk) for every host that imports
      # modules/nixos/hardware/proxmox-vm.nix.
      proxmoxImages = lib.concatMapAttrs (
        name: host:
        lib.optionalAttrs (host.config.myModules ? proxmoxVm) {
          "${name}-image" = host.config.system.build.qcow2;
        }
      ) self.nixosConfigurations;

      mkHost =
        hostDir:
        lib.nixosSystem {
          specialArgs = { inherit inputs; };
          modules = [
            hostDir
            ./modules/nixos
            home-manager.nixosModules.home-manager
            {
              nixpkgs.overlays = [ self.overlays.default ];
              home-manager = {
                useGlobalPkgs = true;
                useUserPackages = true;
                backupFileExtension = "hm-backup";
                extraSpecialArgs = { inherit inputs; };
                sharedModules = [ ./modules/home-manager ];
              };
            }
          ];
        };
    in
    {
      # Explicit host list: one line per machine.
      nixosConfigurations = {
        desktop = mkHost ./hosts/desktop;
        laptop = mkHost ./hosts/laptop;
        server = mkHost ./hosts/server;
        ipfs = mkHost ./hosts/ipfs;
      };

      # Reusable module trees, for use from other flakes.
      nixosModules.default = ./modules/nixos;
      homeModules.default = ./modules/home-manager;

      overlays.default = import ./overlays { inherit inputs; };

      packages = forLinuxSystems (
        pkgs:
        {
          sysinfo = pkgs.callPackage ./packages/sysinfo { };
          ipfs-health = pkgs.callPackage ./packages/ipfs-health { src = inputs.ipfs-health; };
        }
        // lib.optionalAttrs (pkgs.stdenv.hostPlatform.system == "x86_64-linux") proxmoxImages
      );

      # `nix run .#pve -- <command>`: build, deploy and update Proxmox VMs.
      apps = forAllSystems (
        pkgs:
        {
          pve = {
            type = "app";
            program = lib.getExe (pveTool pkgs);
            meta.description = "Build, deploy and update NixOS hosts on Proxmox VE";
          };
        }
        # `nix run .#linux-builder`: a Linux build VM for Apple Silicon Macs that
        # builds x86_64-linux through Rosetta (needed for the Proxmox images).
        // lib.optionalAttrs (pkgs.stdenv.hostPlatform.system == "aarch64-darwin") {
          linux-builder = {
            type = "app";
            program = lib.getExe (
              pkgs.darwin.linux-builder-vz.override {
                modules = [
                  {
                    virtualisation.cores = 6;
                    virtualisation.darwin-builder = {
                      memorySize = 8 * 1024;
                      diskSize = 60 * 1024;
                    };
                  }
                ];
              }
            );
            meta.description = "Linux builder VM (aarch64 + x86_64 via Rosetta)";
          };
        }
      );

      formatter = forAllSystems (pkgs: pkgs.nixfmt-tree);

      checks = forAllSystems (
        pkgs:
        {
          pve = pveTool pkgs;
          # Fails if any .nix file is not formatted. Fix with `nix fmt`.
          formatting =
            pkgs.runCommand "check-formatting"
              {
                nativeBuildInputs = [ pkgs.nixfmt-tree ];
              }
              ''
                cp -r ${self} src && chmod -R u+w src && cd src
                treefmt --ci --no-cache
                touch $out
              '';
        }
        // lib.optionalAttrs pkgs.stdenv.hostPlatform.isLinux {
          inherit (self.packages.${pkgs.stdenv.hostPlatform.system}) sysinfo ipfs-health;
        }
        # `nix flake check` alone does not fully evaluate NixOS systems. These
        # checks force each host's complete evaluation (option conflicts,
        # assertions, missing packages) without building or downloading it.
        // lib.mapAttrs' (
          name: host:
          lib.nameValuePair "eval-${name}" (
            pkgs.writeText "eval-${name}" (
              builtins.unsafeDiscardStringContext host.config.system.build.toplevel.drvPath
            )
          )
        ) self.nixosConfigurations
      );
    };
}
