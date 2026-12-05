# Dust Basin conversion

Original TX-07 GLB and Three.js Dust Basin layout from this repository's Pages branch, commit `103eeca1bcf479b32ad790b0b874fbb90e3b0c6f`. The landscape geometry is generated from the original source in `pages/`; `pack_map.gd` embeds the mesh resources, textures, instanced foliage and collision geometry in the committed Godot scene.

To regenerate from the repository root:

```sh
npm install --prefix tools/tank --no-save --no-package-lock three@0.170.0 @napi-rs/canvas
node tools/tank/export_map.mjs game/tank/assets/map
godot --headless --editor --path . --import
godot --headless --path . --script tools/tank/pack_map.gd
```

The intermediate assets are not needed in an Android build. The committed scene is self-contained.

Tests: `godot --headless --path . --script tools/tank/smoke.gd` and `bash tools/tank/run_listen_smoke.sh`.
