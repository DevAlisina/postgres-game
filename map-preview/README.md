# Sector 07 / Block 12 — apartment map preview

A standalone, two-story, 24 × 15.8 m original apartment block; 8 apartments, 32 domestic rooms, central corridors, lobby, electrical service, laundry, common/maintenance, utility and refuge areas, stairwell. The layout is declarative in `layout.mjs` (meters, Y up). The Three.js viewer reuses the 19 GLBs from `preview/apartment/models`, creates tiled procedural materials and batches static architecture and furniture by material. No external model assets are required. Three.js is pinned to 0.170.0 from the same CDN as the existing model viewer.

Use Plan (rotate/pan/pinch) or Walk (WASD/joystick, drag to look), 1F/2F, Rooms to warp to any room, and the sun icon for brighter inspection lighting. The map includes simple navigation collision and stair traversal. No gameplay, enemies, weapon systems, or Godot integration are included; this is a layout and mood review only. Run `node map-preview/test.mjs` to test reachability from each floor’s lobby. This branch is for preview, not release.

## Stair revision 2

The single-source stair dimensions, steps, landing guards, floor cutout, and exact navigation are defined in `stairs.mjs`. Twenty 167.5 mm risers, 265 mm treads, 1.15 m flights, 1.4 m turn landing, and a 1.35 m adjacent aisle. The ground and upper stair entrances are independent of the room selector, with natural uninterrupted walking between levels. `node map-preview/test.mjs` checks all 48 room waypoints, geometry/slab clearance, bidirectional traversal at 20/60 FPS, and rail/fall prevention. The top story has a solid roof in walk mode.
