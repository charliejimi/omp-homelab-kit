#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=scripts/lib/common.sh
source "$SCRIPT_DIR/lib/common.sh"

requested_version=""
expect_ssh=false
expect_address=""
install_dir="$HOME/.local/bin"

usage() {
  cat <<'EOF'
Usage: ./scripts/verify-omp.sh [options]

Options:
  --version VERSION       Verify a release pinned in config/versions.json
  --expect-ssh            Require the SSH service to be active
  --expect-address CIDR   Require an IPv4 address, for example 192.168.250.3/24
  --install-dir PATH      OMP installation directory (default: ~/.local/bin)
  -h, --help              Show this help
EOF
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --version)
      [[ $# -ge 2 ]] || die "--version requires a value"
      requested_version="$2"
      shift 2
      ;;
    --expect-ssh)
      expect_ssh=true
      shift
      ;;
    --expect-address)
      [[ $# -ge 2 ]] || die "--expect-address requires a value"
      expect_address="$2"
      shift 2
      ;;
    --install-dir)
      [[ $# -ge 2 ]] || die "--install-dir requires a value"
      install_dir="$2"
      shift 2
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
require_command python3

version="${requested_version:-$(json_get omp defaultVersion)}"
arch="$(normalized_arch)"
release_key="linux-$arch"
expected_sha256="$(json_get omp releases "$version" "$release_key" sha256)"
target="$install_dir/omp"

[[ -x "$target" ]] || die "OMP is not executable at $target"
actual_version="$("$target" --version 2>&1)" ||
  die "OMP could not start: $actual_version"
[[ "$actual_version" == "omp/$version" ]] ||
  die "Expected omp/$version, got $actual_version"

actual_sha256="$(sha256_file "$target")"
[[ "$actual_sha256" == "$expected_sha256" ]] ||
  die "Installed OMP checksum does not match the pinned release"

marker="$HOME/.local/share/omp-homelab/install.json"
[[ -s "$marker" ]] || die "Installation marker is missing: $marker"
marker_version="$(python3 - "$marker" <<'PY'
import json
import sys

with open(sys.argv[1], encoding="utf-8") as handle:
    print(json.load(handle).get("ompVersion", ""))
PY
)"
[[ "$marker_version" == "$version" ]] ||
  die "Installation marker records OMP $marker_version instead of $version"

if [[ "$expect_ssh" == true ]]; then
  require_command systemctl
  systemctl is-active --quiet ssh || die "SSH service is not active"
fi

if [[ -n "$expect_address" ]]; then
  require_command ip
  ip -4 -o address show | awk '{print $4}' |
    grep -Fqx "$expect_address" ||
    die "Expected address is not configured: $expect_address"
fi

info "Ubuntu compatibility: PASS"
info "OMP version: $actual_version"
info "OMP checksum: PASS"
info "Credential inspection: SKIPPED (credentials are never read)"
info "Verification completed successfully"
