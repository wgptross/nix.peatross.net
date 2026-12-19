# Print a short summary of the running NixOS system.
# Packaged by packages/sysinfo; writeShellApplication adds the shebang and
# `set -euo pipefail`.

echo "Host:        $(uname -n)"
echo "NixOS:       $(nixos-version 2>/dev/null || echo unknown)"
echo "Kernel:      $(uname -r)"
echo "Uptime:      $(uptime -p 2>/dev/null || uptime)"
echo "Generation:  $(readlink /nix/var/nix/profiles/system 2>/dev/null || echo unknown)"
echo
df -h / /boot 2>/dev/null || df -h /
echo
free -h 2>/dev/null || true
