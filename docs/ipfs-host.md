# The ipfs.peatross.net host

`hosts/ipfs` (`nixosConfigurations.ipfs`, FQDN `ipfs.peatross.net`) is a
server-profile host that runs an IPFS node and the `ipfs-health` API from the
`ipfs.peatross.net` project.

How the pieces fit:

- **Source.** The `ipfs-health` flake input points at
  `git+ssh://git@github.com/wgptross/ipfs.peatross.net` (`flake = false`). Nothing
  from that project is copied here; `flake.lock` pins the commit. Fetching it
  needs a GitHub SSH key with access to that repository on the machine that
  builds. To deploy a new version of the app: `nix flake update ipfs-health`.
- **Build.** `packages/ipfs-health` builds it with `rustPlatform.buildRustPackage`
  from the project's `Cargo.lock`, and runs its tests. The overlay exposes it
  as `pkgs.ipfs-health`; `nix build .#ipfs-health` builds it alone.
- **IPFS node.** `myModules.services.kubo` wraps NixOS `services.kubo`: RPC API
  on `127.0.0.1:5001`, gateway on `127.0.0.1:8080`, swarm on 4001 TCP/UDP,
  private-address discovery off (Kubo's server profile), GC above
  `storageMax`, automatic repo migrations. Admin accounts are in the `ipfs`
  group so they can use the `ipfs` CLI.
- **Status API.** `myModules.services.ipfsHealth` runs the binary like the
  project's own `ipfs-health.service` (`APP_ENV=prod`, `DynamicUser`, read-only
  file system) and passes the non-secret values from
  the ipfs project's `config/prod.env.example` as environment variables. Port 9091 is opened.
- **No Docker.** The app runs natively, so the host turns Docker off. The
  project's `compose.prod.yml` is not used on NixOS.

| Port | Service | Exposure |
| --- | --- | --- |
| 22/tcp | SSH | open (keys only) |
| 4001/tcp+udp | IPFS swarm | open |
| 9091/tcp | ipfs-health | open, bearer token required |
| 9100/tcp | node exporter | closed (enable `nodeExporter.openFirewall` to scrape remotely) |
| 5001/tcp | Kubo RPC API | localhost only |
| 8080/tcp | Kubo gateway | localhost only |

The API token is the one secret and stays out of Git and the Nix store. With
`generateToken = true` (set on this host) the VM creates
`/etc/ipfs-health/env` with a random `API_TOKEN` on first boot if the file
does not exist. Read it as described in
[Deploying to Proxmox](proxmox.md). To set your own
token instead, overwrite the file and `systemctl restart ipfs-health`. If
Kubo's `API.Authorizations` is turned on later, add
`IPFS_API_AUTH=bearer:...` to the same file.

Tune it in `hosts/ipfs/default.nix`: `storageMax` to fit the data disk,
`settings.WATCH_CIDS` for content that must stay pinned, and
`listenAddress` to bind the API to a LAN/VPN address only.
