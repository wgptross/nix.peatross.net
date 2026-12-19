# pve: build, deploy and update NixOS hosts as Proxmox VE virtual machines.
# Packaged by flake.nix as `nix run .#pve -- <command>`; writeShellApplication
# adds the shebang, `set -euo pipefail` and the tools it needs (curl, jq,
# ssh, nixos-rebuild).
#
#   pve hosts                              list hosts that can run on Proxmox
#   pve build  <host>                      build the host's qcow2 image
#   pve deploy <host> [--image FILE] [--vmid N] [--replace] [--no-start]
#                                          upload image, create VM, start it
#   pve update <host> [--action switch|boot|test|dry-activate] [--build-local]
#                                          push the current config over SSH
#   pve status [<host>]                    VMs, state and IP addresses
#   pve token  <host>                      print /etc/ipfs-health/env via the guest agent
#   pve exec   <host> -- CMD [ARGS...]     run a command in the VM via the guest agent
#   pve passwd <host> [user]               set a login password via the guest agent
#   pve pin                                show the Proxmox certificate and the
#                                          PVE_PINNED_PUBKEY line to trust it
#
# Settings come from deploy/pve.env (or $PVE_CONFIG); see deploy/pve.env.example.

FLAKE="${PVE_FLAKE:-.}"
CONFIG="${PVE_CONFIG:-$FLAKE/deploy/pve.env}"

die() {
  echo "pve: $*" >&2
  exit 1
}
log() { echo "==> $*" >&2; }

usage() {
  cat >&2 <<'EOF'
usage: pve <command> ...
  hosts                         hosts that can run as Proxmox VMs
  build  <host>                 build the host's qcow2 image
  deploy <host> [--image FILE] [--vmid N] [--replace] [--no-start]
                                upload image, create the VM, start it
  update <host> [--action switch|boot|test|dry-activate] [--build-local] [--target USER@HOST]
                                apply the current config over SSH
  status [<host>]               VMs tagged nixos (or one host): ID, state, IP
  token  <host>                 print /etc/ipfs-health/env (guest agent)
  exec   <host> -- CMD [ARGS]   run a command in the VM (guest agent)
  passwd <host> [user]          set a login password (guest agent)
  pin                           show Proxmox's TLS certificate and how to pin it
Settings: deploy/pve.env (see deploy/pve.env.example), or $PVE_CONFIG.
EOF
  exit 2
}

load_config() {
  [[ -f "$CONFIG" ]] || die "missing $CONFIG (copy deploy/pve.env.example and fill it in)"
  set -a
  # shellcheck disable=SC1090
  . "$CONFIG"
  set +a
  : "${PVE_URL:?set PVE_URL in $CONFIG}"
  : "${PVE_NODE:?set PVE_NODE in $CONFIG}"
  : "${PVE_TOKEN_ID:?set PVE_TOKEN_ID in $CONFIG}"
  if [[ -z "${PVE_TOKEN_SECRET:-}" ]]; then
    [[ -n "${PVE_TOKEN_SECRET_FILE:-}" ]] || die "set PVE_TOKEN_SECRET_FILE (or PVE_TOKEN_SECRET) in $CONFIG"
    PVE_TOKEN_SECRET="$(<"${PVE_TOKEN_SECRET_FILE/#\~/$HOME}")"
  fi
  PVE_IMPORT_STORAGE="${PVE_IMPORT_STORAGE:-local}"
  PVE_DISK_STORAGE="${PVE_DISK_STORAGE:-local-lvm}"
  PVE_CLOUDINIT_STORAGE="${PVE_CLOUDINIT_STORAGE:-$PVE_DISK_STORAGE}"
  PVE_BRIDGE="${PVE_BRIDGE:-vmbr0}"
  VM_USER="${VM_USER:-sysadmin}"
  VM_IPCONFIG="${VM_IPCONFIG:-ip=dhcp}"
  [[ "$PVE_URL" == https://* ]] || die "PVE_URL must start with https:// (Proxmox only serves its API over HTTPS), got $PVE_URL"
  CURL_TLS=()
  if [[ -n "${PVE_PINNED_PUBKEY:-}" ]]; then
    # Trust exactly this server key. The certificate's name is not checked,
    # which is what a self-signed Proxmox cert reached by IP needs.
    CURL_TLS=(--insecure --pinnedpubkey "${PVE_PINNED_PUBKEY}")
  elif [[ -n "${PVE_CA_FILE:-}" ]]; then
    CURL_TLS=(--cacert "${PVE_CA_FILE/#\~/$HOME}")
  elif [[ "${PVE_INSECURE:-0}" == 1 ]]; then
    CURL_TLS=(--insecure)
  fi
}

# api METHOD PATH [curl args...]  -> prints .data as JSON
api() {
  local method="$1" path="$2" out rc=0
  shift 2
  out="$(curl --silent --show-error --fail-with-body "${CURL_TLS[@]}" \
    -X "$method" \
    -H "Authorization: PVEAPIToken=${PVE_TOKEN_ID}=${PVE_TOKEN_SECRET}" \
    "$@" "${PVE_URL%/}/api2/json${path}")" || rc=$?
  case "$rc" in
    0) ;;
    60 | 51 | 90)
      die "Proxmox's TLS certificate was not accepted. Run 'pve pin' and add the PVE_PINNED_PUBKEY line it prints to $CONFIG (or set PVE_CA_FILE, or use a URL with the name on the certificate)." ;;
    6 | 7 | 28) die "cannot connect to $PVE_URL (curl error $rc). Check PVE_URL and that port 8006 is reachable from this Mac." ;;
    22)
      local msg
      msg="$(jq -r '(.message // empty), (.errors // {} | to_entries[] | "\(.key): \(.value)")' <<<"$out" 2>/dev/null || true)"
      die "Proxmox rejected $method $path: ${msg:-${out:0:300}}" ;;
    *) die "request to Proxmox failed (curl error $rc): ${out:0:300}" ;;
  esac
  jq -e . >/dev/null 2>&1 <<<"$out" ||
    die "Proxmox answered $method $path with something that is not JSON (is PVE_URL https://<host>:8006?): ${out:0:200}"
  jq '.data' <<<"$out"
}

urlencode() { jq -rn --arg v "$1" '$v|@uri'; }

wait_task() {
  local upid="$1" what="$2" status
  upid="$(jq -r . <<<"$upid")"
  log "waiting for $what"
  while :; do
    status="$(api GET "/nodes/$PVE_NODE/tasks/$(urlencode "$upid")/status")"
    if [[ "$(jq -r .status <<<"$status")" == stopped ]]; then
      [[ "$(jq -r .exitstatus <<<"$status")" == OK ]] ||
        die "$what failed: $(jq -r .exitstatus <<<"$status")"
      return 0
    fi
    sleep 2
  done
}

host_json() {
  local host="$1"
  nix eval --json "$FLAKE#nixosConfigurations.$host.config.myModules.proxmoxVm" 2>/dev/null ||
    die "host '$host' not found, or it does not import modules/nixos/hardware/proxmox-vm.nix (see: pve hosts)"
}

list_hosts() {
  nix eval --json "$FLAKE#nixosConfigurations" --apply builtins.attrNames | jq -r '.[]' |
    while read -r h; do
      if nix eval "$FLAKE#nixosConfigurations.$h.config.myModules" --apply 'm: m ? proxmoxVm' 2>/dev/null | grep -q true; then
        echo "$h"
      fi
    done
}

# vm_id NAME -> VM ID of the VM with that name, empty if none
vm_id() {
  api GET "/cluster/resources?type=vm" | jq -r --arg n "$1" '[.[] | select(.name == $n)] | if length > 1 then "MULTIPLE" else (.[0].vmid // "") end'
}

agent_ipv4() {
  local vmid="$1"
  api GET "/nodes/$PVE_NODE/qemu/$vmid/agent/network-get-interfaces" 2>/dev/null |
    jq -r '[.result[]? | select(.name != "lo") | ."ip-addresses"[]? | select(."ip-address-type" == "ipv4") | ."ip-address"] | first // empty'
}

wait_ip() {
  local vmid="$1" ip="" i
  log "waiting for the guest agent to report an IP (first boot can take a few minutes)"
  for ((i = 0; i < 120; i++)); do
    ip="$(agent_ipv4 "$vmid" || true)"
    [[ -n "$ip" ]] && {
      echo "$ip"
      return 0
    }
    sleep 5
  done
  die "VM $vmid did not report an IP within 10 minutes (check its console in Proxmox)"
}

# agent_exec VMID CMD [ARGS...] -> stdout of the command
agent_exec() {
  local vmid="$1" pid res i
  shift
  local args=() a cmd="$1"
  # The guest agent does not search PATH reliably; use the system profile.
  [[ "$cmd" == */* ]] || cmd="/run/current-system/sw/bin/$cmd"
  shift
  args+=(--data-urlencode "command=$cmd")
  for a in "$@"; do args+=(--data-urlencode "command=$a"); done
  pid="$(api POST "/nodes/$PVE_NODE/qemu/$vmid/agent/exec" "${args[@]}" | jq -r .pid)"
  for ((i = 0; i < 60; i++)); do
    res="$(api GET "/nodes/$PVE_NODE/qemu/$vmid/agent/exec-status?pid=$pid")"
    if [[ "$(jq -r .exited <<<"$res")" == 1 ]]; then
      jq -r '."out-data" // ""' <<<"$res"
      jq -r '."err-data" // empty' <<<"$res" >&2
      return "$(jq -r '.exitcode // 0' <<<"$res")"
    fi
    sleep 1
  done
  die "command did not finish in 60 s"
}

build_image() {
  local host="$1" out
  log "building $host image (needs an x86_64-linux builder with KVM; see README)"
  out="$(nix build --no-link --print-out-paths "$FLAKE#$host-proxmox-qcow2")" ||
    die "build failed; build it in CI instead and pass --image FILE (README, 'Deploying to Proxmox')"
  echo "$out"/*.qcow2
}

cmd_deploy() {
  local host="" image="" vmid="" replace=0 start=1
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --image) image="$2"; shift 2 ;;
      --vmid) vmid="$2"; shift 2 ;;
      --replace) replace=1; shift ;;
      --no-start) start=0; shift ;;
      -*) die "unknown option $1" ;;
      *) host="$1"; shift ;;
    esac
  done
  [[ -n "$host" ]] || usage
  load_config
  local spec name
  spec="$(host_json "$host")"
  name="$(jq -r .name <<<"$spec")"

  api GET /version >/dev/null

  local existing
  existing="$(vm_id "$name")"
  [[ "$existing" != MULTIPLE ]] || die "more than one VM is named '$name'; fix that in Proxmox first"
  if [[ -n "$existing" ]]; then
    if [[ "$replace" != 1 ]]; then
      die "VM '$name' already exists (ID $existing). Use 'pve update $host' to change its config, or --replace to destroy and recreate it."
    fi
    echo "This DESTROYS VM $existing ('$name') and its disks, including all data on them." >&2
    read -r -p "Type the VM name to confirm: " answer
    [[ "$answer" == "$name" ]] || die "not confirmed"
    if [[ "$(api GET "/nodes/$PVE_NODE/qemu/$existing/status/current" | jq -r .status)" == running ]]; then
      wait_task "$(api POST "/nodes/$PVE_NODE/qemu/$existing/status/stop")" "stopping VM $existing"
    fi
    wait_task "$(api DELETE "/nodes/$PVE_NODE/qemu/$existing?purge=1&destroy-unreferenced-disks=1")" "deleting VM $existing"
  fi

  [[ -n "$image" ]] || image="$(build_image "$host")"
  [[ -f "$image" ]] || die "image not found: $image"

  # Content-addressed file name, so re-uploading the same build is skipped.
  local sum volname
  sum="$(shasum -a 256 "$image" 2>/dev/null || sha256sum "$image")"
  volname="${name}-$(cut -c1-12 <<<"$sum").qcow2"
  if api GET "/nodes/$PVE_NODE/storage/$PVE_IMPORT_STORAGE/content?content=import" |
    jq -e --arg v "$PVE_IMPORT_STORAGE:import/$volname" 'any(.[]; .volid == $v)' >/dev/null; then
    log "image already uploaded as $volname"
  else
    log "uploading $(du -h "$image" | cut -f1) to $PVE_IMPORT_STORAGE as $volname"
    wait_task "$(api POST "/nodes/$PVE_NODE/storage/$PVE_IMPORT_STORAGE/upload" \
      --form-string content=import \
      -F "filename=@$image;filename=$volname")" "upload"
  fi

  [[ -n "$vmid" ]] || vmid="$(jq -r '.vmid // empty' <<<"$spec")"
  [[ -n "$vmid" ]] || vmid="$(api GET /cluster/nextid | jq -r .)"

  local keys=""
  if [[ -n "${VM_SSH_KEY_FILE:-}" ]]; then
    keys="$(<"${VM_SSH_KEY_FILE/#\~/$HOME}")"
  fi
  local net0="virtio,bridge=$PVE_BRIDGE"
  if [[ -n "${PVE_VLAN:-}" ]]; then net0+=",tag=$PVE_VLAN"; fi

  log "creating VM $vmid ($name): $(jq -r '"\(.cores) vCPU, \(.memory) MiB, \(.diskSize) GiB"' <<<"$spec")"
  local create=(
    --data-urlencode "vmid=$vmid"
    --data-urlencode "name=$name"
    --data-urlencode "cores=$(jq -r .cores <<<"$spec")"
    --data-urlencode "memory=$(jq -r .memory <<<"$spec")"
    --data-urlencode "ostype=l26"
    --data-urlencode "bios=seabios"
    --data-urlencode "agent=enabled=1"
    --data-urlencode "onboot=1"
    --data-urlencode "tags=$(jq -r '.tags | join(";")' <<<"$spec")"
    --data-urlencode "virtio0=$PVE_DISK_STORAGE:0,import-from=$PVE_IMPORT_STORAGE:import/$volname,discard=on"
    --data-urlencode "boot=order=virtio0"
    --data-urlencode "net0=$net0"
    --data-urlencode "serial0=socket"
    --data-urlencode "ide2=$PVE_CLOUDINIT_STORAGE:cloudinit"
    --data-urlencode "ciuser=$VM_USER"
    --data-urlencode "ipconfig0=$VM_IPCONFIG"
  )
  # Proxmox wants sshkeys URL-encoded inside the (also encoded) parameter.
  if [[ -n "$keys" ]]; then create+=(--data-urlencode "sshkeys=$(urlencode "$keys")"); fi
  if [[ -n "${VM_NAMESERVER:-}" ]]; then create+=(--data-urlencode "nameserver=$VM_NAMESERVER"); fi
  wait_task "$(api POST "/nodes/$PVE_NODE/qemu" "${create[@]}")" "VM creation (imports the disk)"

  log "resizing disk to $(jq -r .diskSize <<<"$spec") GiB"
  wait_task "$(api PUT "/nodes/$PVE_NODE/qemu/$vmid/resize" \
    --data-urlencode disk=virtio0 \
    --data-urlencode "size=$(jq -r .diskSize <<<"$spec")G")" "disk resize"

  if [[ "$start" != 1 ]]; then
    log "VM $vmid created, not started (--no-start)"
    return 0
  fi
  wait_task "$(api POST "/nodes/$PVE_NODE/qemu/$vmid/status/start")" "VM start"
  local ip
  ip="$(wait_ip "$vmid")"
  log "VM $vmid ($name) is up at $ip"
  echo "  ssh $VM_USER@$ip"
  if [[ "$(nix eval "$FLAKE#nixosConfigurations.$host.config.myModules.services.ipfsHealth.generateToken" 2>/dev/null)" == true ]]; then
    echo "  ipfs-health: http://$ip:9091  (token: pve token $host)"
  fi
  echo "  set $VM_USER's password (needed for sudo): pve passwd $host"
}

cmd_update() {
  local host="" action=switch build_local=0 target=""
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --action) action="$2"; shift 2 ;;
      --build-local) build_local=1; shift ;;
      --target) target="$2"; shift 2 ;;
      -*) die "unknown option $1" ;;
      *) host="$1"; shift ;;
    esac
  done
  [[ -n "$host" ]] || usage
  if [[ -z "$target" ]]; then
    load_config
    local name vmid ip
    name="$(jq -r .name <<<"$(host_json "$host")")"
    vmid="$(vm_id "$name")"
    [[ -n "$vmid" && "$vmid" != MULTIPLE ]] || die "no single VM named '$name' in Proxmox (deploy it first: pve deploy $host)"
    ip="$(agent_ipv4 "$vmid")"
    [[ -n "$ip" ]] || die "VM $vmid has no IP from the guest agent (is it running?)"
    target="$VM_USER@$ip"
  fi
  local args=(--flake "$FLAKE#$host" --target-host "$target" --sudo --ask-sudo-password)
  # By default the VM builds its own new system, so the Mac needs no
  # x86_64-linux builder. Evaluation (and fetching private inputs) stays local.
  [[ "$build_local" == 1 ]] || args+=(--build-host "$target")
  log "nixos-rebuild $action ${args[*]}"
  nixos-rebuild "$action" "${args[@]}"
}

cmd_passwd() {
  local host="$1" user="${2:-}" vmid pw pw2
  vmid="$(vmid_for "$host")"
  user="${user:-$VM_USER}"
  read -r -s -p "New password for $user on $host: " pw && echo >&2
  read -r -s -p "Repeat: " pw2 && echo >&2
  [[ "$pw" == "$pw2" && -n "$pw" ]] || die "passwords do not match"
  api POST "/nodes/$PVE_NODE/qemu/$vmid/agent/set-user-password" \
    --data-urlencode "username=$user" --data-urlencode "password=$pw" >/dev/null
  log "password set for $user"
}

cmd_pin() {
  load_config
  local hostport="${PVE_URL#https://}"
  hostport="${hostport%%/*}"
  [[ "$hostport" == *:* ]] || hostport="$hostport:8006"
  local cert
  cert="$(openssl s_client -connect "$hostport" -servername "${hostport%:*}" </dev/null 2>/dev/null |
    openssl x509)" || die "could not read a certificate from $hostport"
  echo "Certificate served by $hostport:" >&2
  openssl x509 -noout -subject -issuer -enddate <<<"$cert" >&2
  echo "SHA-256 fingerprint: $(openssl x509 -noout -fingerprint -sha256 <<<"$cert" | cut -d= -f2)" >&2
  echo >&2
  echo "Compare the fingerprint with Proxmox: node -> System -> Certificates -> pve-ssl.pem (Fingerprint)." >&2
  echo "If it matches, add this line to $CONFIG:" >&2
  echo "PVE_PINNED_PUBKEY=sha256//$(openssl x509 -noout -pubkey <<<"$cert" | openssl pkey -pubin -outform der | openssl dgst -sha256 -binary | openssl base64)"
}

cmd_status() {
  load_config
  api GET "/cluster/resources?type=vm" | jq -r --arg n "${1:-}" \
    '.[] | select(($n == "" and ((.tags // "") | split(";") | index("nixos"))) or .name == $n) | [.vmid, .name, .status, .node] | @tsv' |
    while IFS=$'\t' read -r vmid name status node; do
      ip=""
      [[ "$status" == running && "$node" == "$PVE_NODE" ]] && ip="$(agent_ipv4 "$vmid" || true)"
      printf '%-6s %-20s %-8s %s\n' "$vmid" "$name" "$status" "${ip:--}"
    done
}

vmid_for() {
  local name vmid
  name="$(jq -r .name <<<"$(host_json "$1")")"
  vmid="$(vm_id "$name")"
  [[ -n "$vmid" && "$vmid" != MULTIPLE ]] || die "no single VM named '$name'"
  echo "$vmid"
}

case "${1:-}" in
  hosts) list_hosts ;;
  build)
    [[ -n "${2:-}" ]] || usage
    host_json "$2" >/dev/null
    build_image "$2"
    ;;
  deploy) shift; cmd_deploy "$@" ;;
  update) shift; cmd_update "$@" ;;
  status) shift; cmd_status "${1:-}" ;;
  token)
    [[ -n "${2:-}" ]] || usage
    load_config
    vmid="$(vmid_for "$2")"
    agent_exec "$vmid" /run/current-system/sw/bin/cat /etc/ipfs-health/env
    ;;
  exec)
    [[ -n "${2:-}" ]] || usage
    host="$2"
    shift 2
    [[ "${1:-}" == -- ]] && shift
    [[ $# -gt 0 ]] || usage
    load_config
    vmid="$(vmid_for "$host")"
    agent_exec "$vmid" "$@"
    ;;
  passwd)
    [[ -n "${2:-}" ]] || usage
    load_config
    cmd_passwd "$2" "${3:-}"
    ;;
  pin) cmd_pin ;;
  *) usage ;;
esac
