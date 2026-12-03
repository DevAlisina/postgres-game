# Postgres Game — Sector 07

First-person 3D Android prototype in Godot 4.4.1. The former loading yard, warehouse, service annex and bunker have been replaced by Sector 07: a 50 × 50 metre retro-industrial night district, with 25 geometry chunks, 16 coloured street lights, fog, volumetric fog, glow, screen-space reflections, ambient occlusion, indirect lighting and a custom wet-surface shader.

Open `project.godot` in Godot and run `game/sector07/district.tscn`. The district geometry, world environment and lights are visible and editable in the editor. The player, HUD, ground and simplified collision bodies are attached at runtime. On desktop, click to capture the mouse, use WASD to move, and press Esc to release the mouse. On Android, drag the left half of the screen to move and the right half to look around.

## Android builds

Every branch push runs the Android APK workflow (Godot 4.4.1, API 34 target). Forward+ is selected for desktop and mobile. Minimum Android is 9 (API 28), with Vulkan-capable hardware; the advanced effects are GPU intensive. Preview APKs include only ARM64 (arm64-v8a) native libraries to reduce download size; 32-bit and x86 devices are not supported by these builds. Each CI build uses a fresh debug signing key; uninstall a previous CI APK before updating.

## Asset library

- `game/sector07/district.glb`: the complete assembled district, divided into a 5 × 5 grid for culling.
- `game/sector07/modules/`: 115 independently importable GLBs in ten chapter folders. All are bottom-centred, in metres, with +Z facing the front. Drag individual GLBs into any Godot scene.
- `game/sector07/materials/`: 16 material-family sample GLBs; original procedural albedo, derived normal and roughness/metallic maps are embedded in the assets.
- `game/sector07/catalog.json`: searchable catalog with module dimensions and resource paths.
- `game/sector07/layout.json` and `layout.tres`: source coordinates for lights, building footprints and colliders.
- `game/sector07/wet_surface.gdshader`: wet road and paving material (installed on imported road/paving surfaces when running the district).
- `tools/sector07/`: original procedural source and asset conversion script. Run `npm install --no-save @napi-rs/canvas` outside the Godot resource tree, then `node tools/sector07/generate.cjs` to regenerate geometry and textures. Update scene light positions if the source layout changes.

The library meshes are visual assets; add collision shapes to new module instances as needed. The assembled district has simplified collision, not fully interactive building interiors. The new urban art is generated specifically for this project. Existing player clothing textures: Poly Haven (CC0) [denim](https://polyhaven.com/a/denim_fabric_03) and [leather](https://polyhaven.com/a/brown_leather).
