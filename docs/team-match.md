# Sector 07 – team match and LAN prototype

## Play
- The default offline match starts with five blue and five red NPCs. The local player is blue. Red and blue NPCs oppose one another; allies cannot damage allies.
- The fire and jump controls on the right share a 41-unit radius. Hold and drag the fire control to look while firing. The inspect control sits above them.
- Health loss fades a non-graphic red edge overlay; defeated actors respawn after two seconds.
- Open Debug with Esc (desktop) or Android Back. Use Blue NPCs / Red NPCs to change each team from 0 to 12 without restarting. NPC counts are match state, not a graphics preset.

## LAN play
1. Put devices on a trusted local network. Open Debug on the host, choose a UDP port (default 24567), then choose **Create listen server**.
2. On the other device, open Debug, enter the displayed host LAN IP and the same port, then choose **Join server**.
3. Close Debug and play. The host is both a player and the simulation server; no dedicated process or online discovery is required. First guests are assigned to the less-populated human team.
4. Disconnect returns to offline mode. Android export includes the Internet permission.

The host validates movement magnitude, aim fields, input sequence, input rate, shot interval, reload and ammunition, and resolves physics contacts and health. Clients send input and receive state at 30 and 15 Hz respectively; remote actors interpolate, and the local player is corrected toward authoritative position. AI runs only on the authority. Debug controls do not pause a network match; only the host may change bot counts.

This is an early LAN prototype, not production anti-cheat: a modified host is trusted, client visuals are predicted, and there is no account authentication, matchmaking, internet relay, lag compensation or host migration. Actual device performance and latency need testing on Android.

## NPC and rendering budget
One AStarGrid2D is generated from the same collision rectangles as the city, with clearance and no diagonal corner-cutting. NPCs choose routes, react to visible opposing actors with imperfect aim, move around obstacles, and respawn. Decisions are staggered to avoid all agents replanning on one tick. Bots use the existing Low skinned model, carry pose and a shared single-surface version of the existing equipment art; no per-shot dynamic lights or allocations. The graphics benchmark hides match actors to preserve comparability with earlier city-only runs.

## Tests
After asset import and restoration of baked city lighting:
- `godot --headless --path . --script tools/match_smoke.gd`
- `bash tools/run_lan_smoke.sh` (launches two independent ENet processes)
