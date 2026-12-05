# Maps in Arena V3

`wip/arena-listen-server-v3` is based on V2, with two selectable maps:
Sector 07 (existing city) and Block 12 (two-story apartments).

## Add a map

1. Create a Node3D scene with root name **MatchWorld** and a script extending
   `game/match/match_world.gd`. Keep this root name and the common Arena child
   name for multiplayer RPC paths. Register the scene/id/title in
   `game/ui/game_flow.gd`.
2. Override `prepare_map()`: set `map_id`, `map_spawn`, `spawn_yaw`; build
   the map's static geometry and collision. Supply the scene nodes
   NightAtmosphere (WorldEnvironment), SoftMoonlight (DirectionalLight3D) and
   DistrictLights. Reuse the render settings, or override the map's rendering
   hooks. Player, HUD, pause, animation, equipment and arena are created by
   MatchWorld, not by the map.
3. Configure `navigation`: Sector 07 uses its existing AStarGrid2D and custom
   ground height. Indoor maps provide per-floor wall footprints, map bounds,
   per-floor excluded regions, explicit 3D walkable links and team spawn
   positions to `configure_layers`. Paths are Vector3 waypoints; they must
   match actual physics collision (especially openings and stair landings).
4. Register optional hinged `game/door.gd` instances using unique stable
   string IDs in `doors` and the door_id metadata. For indoor navigation plan
   with the chosen open leaf position; set preferred_open_angle accordingly.
   Door interactions use the shared authoritative arena, not a scene-specific
   network script.
5. Add any data files that are not Godot resources to export_presets.cfg.
   Verify offline, then host/join on the same V3 build. Never assign NPC
   authority to clients; the authority already broadcasts 3D actor positions,
   actions, animation events and door poses.

## Block 12 source

`node tools/block12/export_layout.mjs` regenerates the three compact JSON data
files under game/block12. The approved Pages layout and stair dimensions are
the source; door widths, furniture placement and navigation margins account
for the game's larger capsule. The original 19 furniture GLBs are reused.
The scene adapts the web preview to Godot materials, static mesh batches,
physics ramp/guard collision and light budgets. It is not an embedded webpage.
The optional Python generator is the provenance for the furniture GLBs;
regenerating needs its Python dependencies and is not part of game startup.

## Verification

After Godot imports the project (including the same baked city asset V2 uses):
- `godot --headless --path . --script tools/arena_smoke.gd`
- `godot --headless --path . --script tools/menu_smoke.gd`
- `godot --headless --path . --script tools/block12_smoke.gd`
- `bash tools/run_listen_smoke.sh` (original city and Block 12 loopback tests)
- `bash tools/run_block12_listen_smoke.sh` (Block 12 only)

Discovery advertises the host map. Manual IP also negotiates the host map
before the client receives an actor; the client may reload and reconnect.
V2 and V3 are different network protocol versions. Test rendering and
performance on Android separately from headless physics/network tests.
