#!/usr/bin/env bats

setup() {
  export TEST_ROOT="$BATS_TEST_TMPDIR/kit"
  cp -R "$BATS_TEST_DIRNAME/.." "$TEST_ROOT"
  export HOME="$BATS_TEST_TMPDIR/home"
  export BIN="$BATS_TEST_TMPDIR/bin"
  export INSTALL_DIR="$HOME/.local/bin"
  mkdir -p "$INSTALL_DIR" "$HOME/.local/share/omp-homelab" "$BIN"

  cat >"$INSTALL_DIR/omp" <<'EOF'
#!/usr/bin/env sh
printf 'omp/19.2.1\n'
EOF
  chmod +x "$INSTALL_DIR/omp"
  printf '{"ompVersion":"19.2.1"}\n' \
    >"$HOME/.local/share/omp-homelab/install.json"

  sha="$(sha256sum "$INSTALL_DIR/omp" | awk '{print $1}')"
  python3 - "$TEST_ROOT/config/versions.json" "$sha" <<'PY'
import json
import sys

path, checksum = sys.argv[1:]
with open(path, encoding="utf-8") as handle:
    config = json.load(handle)
config["omp"]["releases"]["19.2.1"]["linux-x86_64"]["sha256"] = checksum
with open(path, "w", encoding="utf-8") as handle:
    json.dump(config, handle)
PY

  cat >"$BIN/systemctl" <<'EOF'
#!/usr/bin/env sh
test "$1" = is-active
EOF
  cat >"$BIN/ip" <<'EOF'
#!/usr/bin/env sh
printf '2: eth1    inet 192.168.250.3/24 brd 192.168.250.255 scope global eth1\n'
EOF
  chmod +x "$BIN/systemctl" "$BIN/ip"
  export PATH="$BIN:/usr/bin:/bin"
}

@test "verifies version, checksum, SSH, and expected address" {
  run "$TEST_ROOT/scripts/verify-omp.sh" \
    --install-dir "$INSTALL_DIR" \
    --expect-ssh \
    --expect-address 192.168.250.3/24

  [ "$status" -eq 0 ]
  [[ "$output" == *"Verification completed successfully"* ]]
  [[ "$output" == *"Credential inspection: SKIPPED"* ]]
}

@test "rejects a modified binary" {
  printf '\n# modified\n' >>"$INSTALL_DIR/omp"

  run "$TEST_ROOT/scripts/verify-omp.sh" --install-dir "$INSTALL_DIR"

  [ "$status" -ne 0 ]
  [[ "$output" == *"checksum does not match"* ]]
}

@test "rejects a missing installation marker" {
  rm "$HOME/.local/share/omp-homelab/install.json"

  run "$TEST_ROOT/scripts/verify-omp.sh" --install-dir "$INSTALL_DIR"

  [ "$status" -ne 0 ]
  [[ "$output" == *"Installation marker is missing"* ]]
}
