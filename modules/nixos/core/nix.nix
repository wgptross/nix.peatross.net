# Nix daemon settings: flakes, store optimisation and garbage collection.
#
# Options:
#   myModules.core.nix.enable   Apply the settings below.
#   myModules.core.nix.gcAge    Delete generations older than this, e.g. "30d".
{
  config,
  lib,
  inputs,
  ...
}:

let
  cfg = config.myModules.core.nix;
in
{
  options.myModules.core.nix = {
    enable = lib.mkEnableOption "flake-oriented Nix daemon settings";

    gcAge = lib.mkOption {
      type = lib.types.str;
      default = "30d";
      description = "Age passed to `nix-collect-garbage --delete-older-than`.";
    };
  };

  config = lib.mkIf cfg.enable {
    nix = {
      settings = {
        experimental-features = [
          "nix-command"
          "flakes"
        ];
        auto-optimise-store = true;
        trusted-users = [
          "root"
          "@wheel"
        ];
      };

      gc = {
        automatic = true;
        dates = "weekly";
        options = "--delete-older-than ${cfg.gcAge}";
      };

      # Make `nix run nixpkgs#foo` and `<nixpkgs>` use the same nixpkgs as the system.
      registry.nixpkgs.flake = inputs.nixpkgs;
      nixPath = [ "nixpkgs=${inputs.nixpkgs}" ];
      channel.enable = false;
    };

    nixpkgs.config.allowUnfree = lib.mkDefault true;
  };
}
