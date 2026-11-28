#!/usr/bin/env bash

set -euo pipefail

KIT_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
VERSIONS_FILE="$KIT_ROOT/config/versions.json"

info() {
  printf '[omp-homelab] %s\n' "$*"
}

die() {
  printf '[omp-homelab] ERROR: %s\n' "$*" >&2
  exit 1
}

require_command() {
  command -v "$1" >/dev/null 2>&1 ||
    die "Required command is missing: $1"
}

json_get() {
  require_command python3
  python3 - "$VERSIONS_FILE" "$@" <<'PY'
import json
import sys

with open(sys.argv[1], encoding="utf-8") as handle:
    value = json.load(handle)
for component in sys.argv[2:]:
    if not isinstance(value, dict) or component not in value:
        raise SystemExit(f"missing versions key: {'/'.join(sys.argv[2:])}")
    value = value[component]
if isinstance(value, (dict, list)):
    print(json.dumps(value, separators=(",", ":")))
else:
    print(value)
PY
}

sha256_file() {
  local path="$1"
  if command -v sha256sum >/dev/null 2>&1; then
    sha256sum "$path" | awk '{print $1}'
  elif command -v shasum >/dev/null 2>&1; then
    shasum -a 256 "$path" | awk '{print $1}'
  else
    die "sha256sum or shasum is required"
  fi
}

normalized_arch() {
  case "$(uname -m)" in
    x86_64 | amd64) printf 'x86_64\n' ;;
    aarch64 | arm64) printf 'aarch64\n' ;;
    *) die "Unsupported architecture: $(uname -m)" ;;
  esac
}

assert_supported_ubuntu() {
  [[ -r /etc/os-release ]] || die "/etc/os-release is unavailable"
  # shellcheck disable=SC1091
  source /etc/os-release
  [[ "${ID:-}" == "ubuntu" ]] || die "This installer supports Ubuntu only"
  case "${VERSION_ID:-}" in
    24.04 | 26.04) ;;
    *) die "Supported Ubuntu releases are 24.04 and 26.04; found ${VERSION_ID:-unknown}" ;;
  esac
}

assert_regular_user() {
  [[ "$EUID" -ne 0 ]] ||
    die "Run this script as your normal user. It requests sudo only when needed."
}

download_verified() {
  local url="$1"
  local destination="$2"
  local expected_sha256="$3"
  local expected_size="${4:-}"
  local destination_dir
  local temporary
  local actual_sha256
  local actual_size

  require_command curl
  destination_dir="$(dirname "$destination")"
  mkdir -p "$destination_dir"
  temporary="$(mktemp "$destination_dir/.download.XXXXXX")"

  if ! curl --fail --location --silent --show-error \
    --connect-timeout 15 --speed-limit 1024 --speed-time 30 \
    "$url" --output "$temporary"; then
    rm -f "$temporary"
    die "Download failed: $url"
  fi

  actual_sha256="$(sha256_file "$temporary")"
  if [[ "$actual_sha256" != "$expected_sha256" ]]; then
    rm -f "$temporary"
    die "Checksum mismatch for $url"
  fi

  if [[ -n "$expected_size" ]]; then
    actual_size="$(wc -c <"$temporary" | tr -d '[:space:]')"
    if [[ "$actual_size" != "$expected_size" ]]; then
      rm -f "$temporary"
      die "Size mismatch for $url: expected $expected_size, got $actual_size"
    fi
  fi

  mv -f "$temporary" "$destination"
}

ensure_user_bin_on_path() {
  local line="export PATH=\"\$HOME/.local/bin:\$PATH\""
  local startup_file="$HOME/.profile"

  mkdir -p "$HOME/.local/bin"
  if ! grep -Fqx "$line" "$startup_file" 2>/dev/null; then
    printf '\n%s\n' "$line" >>"$startup_file"
  fi
  export PATH="$HOME/.local/bin:$PATH"
}
