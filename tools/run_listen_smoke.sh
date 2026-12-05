#!/usr/bin/env bash
set -euo pipefail
tmp="$(mktemp -d)"
host_pid=""
cleanup() {
  if [[ -n "$host_pid" ]]; then kill "$host_pid" 2>/dev/null || true; fi
  cat "$tmp/host.log" "$tmp/client.log" 2>/dev/null || true
  rm -rf "$tmp"
}
trap cleanup EXIT
mkdir -p "$tmp/host" "$tmp/client"
XDG_DATA_HOME="$tmp/host" timeout 45s godot --headless --path . --script tools/listen_smoke.gd -- --host >"$tmp/host.log" 2>&1 &
host_pid=$!
for i in $(seq 1 200); do
  if grep -q HOST_READY "$tmp/host.log"; then break; fi
  if ! kill -0 "$host_pid" 2>/dev/null; then exit 1; fi
  sleep 0.1
done
grep -q HOST_READY "$tmp/host.log"
XDG_DATA_HOME="$tmp/client" timeout 45s godot --headless --path . --script tools/listen_smoke.gd -- --client >"$tmp/client.log" 2>&1
wait "$host_pid"
host_pid=""
grep -q 'PASS: host spawned' "$tmp/host.log"
grep -q 'PASS: client movement' "$tmp/client.log"
if grep -Eq 'SCRIPT ERROR|Parse Error|Failed to load script' "$tmp/host.log" "$tmp/client.log"; then exit 1; fi
# Run the layered map tests after the original host has closed discovery sockets.
timeout 60s godot --headless --path . --script tools/block12_smoke.gd
bash tools/run_block12_listen_smoke.sh
