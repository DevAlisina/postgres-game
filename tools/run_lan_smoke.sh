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
# Separate data homes avoid both Godot instances writing the same debug config.
mkdir -p "$tmp/host" "$tmp/client"
XDG_DATA_HOME="$tmp/host" timeout 45s godot --headless --path . --script tools/match_smoke.gd -- host >"$tmp/host.log" 2>&1 &
host_pid=$!
for i in $(seq 1 150); do
  if grep -q LISTEN_READY "$tmp/host.log"; then break; fi
  if ! kill -0 "$host_pid" 2>/dev/null; then exit 1; fi
  sleep 0.1
done
grep -q LISTEN_READY "$tmp/host.log"
XDG_DATA_HOME="$tmp/client" timeout 45s godot --headless --path . --script tools/match_smoke.gd -- client >"$tmp/client.log" 2>&1
wait "$host_pid"
host_pid=""
if grep -Eq 'SCRIPT ERROR|Parse Error|Failed to load script|FAIL:' "$tmp/host.log" "$tmp/client.log"; then exit 1; fi
