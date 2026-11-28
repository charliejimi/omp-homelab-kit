#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=scripts/lib/common.sh
source "$SCRIPT_DIR/lib/common.sh"

requested_version=""
enable_ssh=false
skip_system_packages=false
install_dir="$HOME/.local/bin"

usage() {
  cat <<'EOF'
Usage: ./scripts/install-omp.sh [options]

Options:
  --version VERSION       Install a release pinned in config/versions.json
  --enable-ssh            Install and enable OpenSSH Server
  --skip-system-packages  Do not run apt-get (for prepared systems and tests)
  --install-dir PATH      Install omp into PATH (default: ~/.local/bin)
  -h, --help              Show this help

Run this script as a normal user, not as root. Provider credentials are
configured later inside omp with /login and are never handled by this script.
EOF
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --version)
      [[ $# -ge 2 ]] || die "--version requires a value"
      requested_version="$2"
      shift 2
      ;;
    --enable-ssh)
      enable_ssh=true
      shift
      ;;
    --skip-system-packages)
      skip_system_packages=true
      shift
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

assert_regular_user
assert_supported_ubuntu

if [[ "$skip_system_packages" == false ]]; then
  require_command sudo
  info "Installing operating-system prerequisites"
  sudo -v
  sudo apt-get update
  packages=(ca-certificates curl git python3)
  if [[ "$enable_ssh" == true ]]; then
    packages+=(openssh-server)
  fi
  sudo env DEBIAN_FRONTEND=noninteractive apt-get install -y "${packages[@]}"
elif [[ "$enable_ssh" == true ]]; then
  require_command sudo
  require_command systemctl
fi

require_command curl
require_command python3

version="${requested_version:-$(json_get omp defaultVersion)}"
arch="$(normalized_arch)"
release_key="linux-$arch"
url="$(json_get omp releases "$version" "$release_key" url)"
expected_sha256="$(json_get omp releases "$version" "$release_key" sha256)"
expected_size="$(json_get omp releases "$version" "$release_key" size)"
target="$install_dir/omp"

if [[ "$install_dir" == "$HOME/.local/bin" ]]; then
  ensure_user_bin_on_path
else
  mkdir -p "$install_dir"
fi

if [[ -x "$target" ]] &&
  [[ "$("$target" --version 2>/dev/null)" == "omp/$version" ]]; then
  info "OMP $version is already installed at $target"
else
  info "Downloading pinned OMP $version for $arch"
  download_verified "$url" "$target" "$expected_sha256" "$expected_size"
  chmod 0755 "$target"
fi

actual_version="$("$target" --version 2>&1)" ||
  die "The downloaded OMP binary could not start: $actual_version"
[[ "$actual_version" == "omp/$version" ]] ||
  die "OMP version check failed: expected omp/$version, got $actual_version"

if [[ "$enable_ssh" == true ]]; then
  info "Enabling OpenSSH Server"
  sudo systemctl enable --now ssh
  systemctl is-active --quiet ssh ||
    die "OpenSSH Server did not become active"
fi

state_dir="$HOME/.local/share/omp-homelab"
mkdir -p "$state_dir"
python3 - "$state_dir/install.json" "$version" "$arch" <<'PY'
import datetime
import json
import os
import sys
import tempfile

path, version, architecture = sys.argv[1:]
payload = {
    "schemaVersion": 1,
    "installedAt": datetime.datetime.now(datetime.timezone.utc).isoformat(),
    "ompVersion": version,
    "architecture": architecture,
}
fd, temporary = tempfile.mkstemp(prefix=".install.", dir=os.path.dirname(path))
try:
    with os.fdopen(fd, "w", encoding="utf-8") as handle:
        json.dump(payload, handle, indent=2)
        handle.write("\n")
    os.replace(temporary, path)
finally:
    if os.path.exists(temporary):
        os.unlink(temporary)
PY

info "Installation verified: $actual_version"
printf '\nNext steps:\n'
printf '  1. Start a new shell, or run: export PATH="%s:%s"\n' "$install_dir" "\$PATH"
printf '  2. Run: omp\n'
printf '  3. Inside OMP, run /login and choose your provider.\n'
