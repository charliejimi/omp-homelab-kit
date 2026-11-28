#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=scripts/lib/common.sh
source "$SCRIPT_DIR/lib/common.sh"

mac_address=""
cidr_address=""
apply_configuration=true
config_path="/etc/netplan/90-omp-homelab-hostonly.yaml"

usage() {
  cat <<'EOF'
Usage: sudo is requested only for the final Netplan write and apply:

  ./scripts/configure-hostonly.sh \
    --mac 00:15:5d:01:02:03 \
    --address 192.168.250.3/24

Options:
  --mac MAC             MAC address of the dedicated host-only adapter
  --address CIDR        Static guest address and prefix
  --no-apply            Validate and write Netplan without applying it
  -h, --help            Show this help

The script configures only the adapter matching --mac. It does not add a
gateway or replace the VM's internet-facing default route.
EOF
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --mac)
      [[ $# -ge 2 ]] || die "--mac requires a value"
      mac_address="${2,,}"
      shift 2
      ;;
    --address)
      [[ $# -ge 2 ]] || die "--address requires a value"
      cidr_address="$2"
      shift 2
      ;;
    --no-apply)
      apply_configuration=false
      shift
      ;;
    -h | --help)
      usage
      exit 0
      ;;
    *)
      die "Unknown option: $1"
      ;;
  esac
done

assert_supported_ubuntu
assert_regular_user
require_command python3
require_command sudo

[[ "$mac_address" =~ ^([0-9a-f]{2}:){5}[0-9a-f]{2}$ ]] ||
  die "Invalid MAC address: $mac_address"
python3 - "$cidr_address" <<'PY'
import ipaddress
import sys

try:
    value = ipaddress.ip_interface(sys.argv[1])
except ValueError as error:
    raise SystemExit(f"invalid CIDR address: {error}")
if value.version != 4:
    raise SystemExit("the host-only address must be IPv4")
PY

interface=""
for candidate in /sys/class/net/*; do
  [[ "$(basename "$candidate")" == "lo" ]] && continue
  [[ -r "$candidate/address" ]] || continue
  if [[ "$(<"$candidate/address")" == "$mac_address" ]]; then
    interface="$(basename "$candidate")"
    break
  fi
done
[[ -n "$interface" ]] ||
  die "No network interface has MAC address $mac_address"

temporary="$(mktemp)"
trap 'rm -f "$temporary"' EXIT
cat >"$temporary" <<EOF
network:
  version: 2
  ethernets:
    $interface:
      match:
        macaddress: "$mac_address"
      dhcp4: false
      dhcp6: false
      addresses:
        - $cidr_address
      optional: true
EOF

if sudo test -e "$config_path"; then
  if sudo cmp --silent "$temporary" "$config_path"; then
    info "Netplan configuration is already current"
  else
    die "$config_path already exists with different content; refusing to overwrite it"
  fi
else
  sudo install -o root -g root -m 0600 "$temporary" "$config_path"
  info "Wrote $config_path for interface $interface"
fi

sudo netplan generate
if [[ "$apply_configuration" == true ]]; then
  sudo netplan apply
  ip -4 -o address show dev "$interface" | awk '{print $4}' |
    grep -Fqx "$cidr_address" ||
    die "Netplan applied, but $interface does not have $cidr_address"
  info "Host-only address configured: $cidr_address"
else
  info "Netplan validated. Apply it later with: sudo netplan apply"
fi
