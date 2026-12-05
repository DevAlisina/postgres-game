# Sector 07 — Dust Basin

Pages-only, original 240 × 240 unit vehicle-exploration map. The old apartment preview remains at `map-preview/` and the asset viewer/animation catalog still uses the original GLB.

- Joystick or WASD / arrow keys: forward, reverse, and steering relative to the vehicle body; no lateral translation. Acceleration, braking, turn inertia and surface-dependent speed are game-preview parameters.
- Drag the world with a separate pointer to orbit the third-person camera, with bounded pitch. The asset's two visual pivots follow the view independently of chassis steering. View ↺ / C returns the camera behind the body; Reset / R returns to the starting position.
- The smooth height-field is shared by terrain, road meshes, vehicle support and collision checks. The lake is impassable except at the bridge. Static hull collision uses oriented footprint versus obstacle rectangles. Camera boom checks terrain and obstacle height.
- Static landscape is batched, identical scenery and 252 moving visual tread pieces use instancing. No combat, projectile, damage, AI, or networking logic is introduced.
- `world.mjs`: height, roads, driving and collision math; `landscape.mjs`: deterministic visual environment; `vehicle.mjs`: existing GLB and procedural visual animation; `main.mjs`: input, camera, HUD and loop.
- Run `node preview/desert/test.mjs` from the Pages branch root to test terrain slopes, movement, static blockage, bridge and reverse. The scene assembly and GLB pivots were also checked with Three.js r170 in Node using a stubbed canvas/image layer; this is not a browser GPU render test.
