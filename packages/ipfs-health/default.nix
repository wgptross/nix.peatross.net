# ipfs-health: read-only HTTP status/health API for a Kubo node.
# Source: the ipfs.peatross.net repository, pinned as the `ipfs-health`
# flake input (flake.nix / flake.lock). This file only describes the build;
# the application code lives in that repository.
{
  lib,
  rustPlatform,
  src,
}:

let
  cargoToml = lib.importTOML "${src}/Cargo.toml";
in
rustPlatform.buildRustPackage {
  pname = cargoToml.package.name;
  inherit (cargoToml.package) version;
  inherit src;

  cargoLock.lockFile = "${src}/Cargo.lock";

  meta = {
    inherit (cargoToml.package) description;
    mainProgram = "ipfs-health";
    platforms = lib.platforms.linux;
  };
}
