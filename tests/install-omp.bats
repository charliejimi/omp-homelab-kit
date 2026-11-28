#!/usr/bin/env bats

setup() {
  export TEST_ROOT="$BATS_TEST_TMPDIR/kit"
  cp -R "$BATS_TEST_DIRNAME/.." "$TEST_ROOT"
  export HOME="$BATS_TEST_TMPDIR/home"
  export BIN="$BATS_TEST_TMPDIR/bin"
  export INSTALL_DIR="$HOME/.local/bin"
  mkdir -p "$HOME" "$BIN"

  export FAKE_OMP="$BATS_TEST_TMPDIR/omp"
  cat >"$FAKE_OMP" <<'EOF'
#!/usr/bin/env sh
printf 'omp/19.2.1\n'
EOF
  chmod +x "$FAKE_OMP"

  export CURL_CALLS="$BATS_TEST_TMPDIR/curl-calls"
  cat >"$BIN/curl" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
printf 'called\n' >>"$CURL_CALLS"
destination=""
while [[ $# -gt 0 ]]; do
  case "$1" in
    --output)
      destination="$2"
      shift 2
      ;;
    *)
      shift
      ;;
  esac
done
[[ -n "$destination" ]]
cp "$FAKE_OMP" "$destination"
EOF
  chmod +x "$BIN/curl"
  export PATH="$BIN:/usr/bin:/bin"

  sha="$(sha256sum "$FAKE_OMP" | awk '{print $1}')"
  size="$(wc -c <"$FAKE_OMP" | tr -d '[:space:]')"
  python3 - "$TEST_ROOT/config/versions.json" "$sha" "$size" <<'PY'
import json
import sys

path, checksum, size = sys.argv[1:]
with open(path, encoding="utf-8") as handle:
    config = json.load(handle)
release = config["omp"]["releases"]["19.2.1"]["linux-x86_64"]
release["url"] = "https://example.invalid/omp"
release["sha256"] = checksum
release["size"] = int(size)
with open(path, "w", encoding="utf-8") as handle:
    json.dump(config, handle)
PY
}

@test "installs and verifies the pinned binary without a credential" {
  run "$TEST_ROOT/scripts/install-omp.sh" \
    --skip-system-packages \
    --install-dir "$INSTALL_DIR"

  [ "$status" -eq 0 ]
  [ -x "$INSTALL_DIR/omp" ]
  [ "$("$INSTALL_DIR/omp" --version)" = "omp/19.2.1" ]
  [ -s "$HOME/.local/share/omp-homelab/install.json" ]
  [[ "$output" == *"Inside OMP, run /login"* ]]
}

@test "a second run is idempotent and does not download again" {
  "$TEST_ROOT/scripts/install-omp.sh" \
    --skip-system-packages \
    --install-dir "$INSTALL_DIR"
  before="$(wc -l <"$CURL_CALLS")"

  run "$TEST_ROOT/scripts/install-omp.sh" \
    --skip-system-packages \
    --install-dir "$INSTALL_DIR"

  [ "$status" -eq 0 ]
  [ "$(wc -l <"$CURL_CALLS")" -eq "$before" ]
  [[ "$output" == *"already installed"* ]]
}

@test "a checksum mismatch never replaces an existing binary" {
  mkdir -p "$INSTALL_DIR"
  cat >"$INSTALL_DIR/omp" <<'EOF'
#!/usr/bin/env sh
printf 'old\n'
EOF
  chmod +x "$INSTALL_DIR/omp"
  python3 - "$TEST_ROOT/config/versions.json" <<'PY'
import json
import sys

path = sys.argv[1]
with open(path, encoding="utf-8") as handle:
    config = json.load(handle)
config["omp"]["releases"]["19.2.1"]["linux-x86_64"]["sha256"] = "0" * 64
with open(path, "w", encoding="utf-8") as handle:
    json.dump(config, handle)
PY

  run "$TEST_ROOT/scripts/install-omp.sh" \
    --skip-system-packages \
    --install-dir "$INSTALL_DIR"

  [ "$status" -ne 0 ]
  [ "$("$INSTALL_DIR/omp")" = "old" ]
  [[ "$output" == *"Checksum mismatch"* ]]
}
