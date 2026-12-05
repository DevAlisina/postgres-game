#!/usr/bin/env bash
set -euo pipefail
tmp="$(mktemp -d)"
pid=""
cleanup(){
  if [[ -n "$pid" ]]; then kill "$pid" 2>/dev/null || true; fi
  cat "$tmp/host.log" "$tmp/client.log" 2>/dev/null || true
  rm -rf "$tmp"
}
trap cleanup EXIT
mkdir -p "$tmp/host" "$tmp/client"
XDG_DATA_HOME="$tmp/host" timeout 65s godot --headless --path . --script tools/tank/listen_smoke.gd -- --host >"$tmp/host.log" 2>&1 &
pid=$!
for i in $(seq 1 200); do
  if grep -q HOST_READY "$tmp/host.log"; then break; fi
  if ! kill -0 "$pid" 2>/dev/null; then exit 1; fi
  sleep .1
done
grep -q HOST_READY "$tmp/host.log"
XDG_DATA_HOME="$tmp/client" timeout 65s godot --headless --path . --script tools/tank/listen_smoke.gd -- --client >"$tmp/client.log" 2>&1
wait "$pid"
pid=""
grep -q 'PASS: host-authoritative tank' "$tmp/host.log"
grep -q 'PASS: manual IP redirects' "$tmp/client.log"
if grep -Eq 'SCRIPT ERROR|Parse Error|Failed to load script|rpc node checksum failed|_process_rpc' "$tmp/host.log" "$tmp/client.log"; then exit 1; fi
