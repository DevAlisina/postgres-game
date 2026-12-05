# Dust Basin conversion

Original TX-07 GLB and Three.js Dust Basin layout from this repository's Pages branch, commit `103eeca1bcf479b32ad790b0b874fbb90e3b0c6f`. The landscape geometry is generated from the original source in `pages/`; `pack_map.gd` embeds the mesh resources, CPU foliage placements and collision geometry and references the original lossless PNGs in `dust_textures/` in the committed Godot scene.

To regenerate from the repository root:

```sh
npm install --prefix tools/tank --no-save --no-package-lock three@0.170.0 @napi-rs/canvas
node tools/tank/export_map.mjs game/tank/assets/map
godot --headless --editor --path . --import
godot --headless --path . --script tools/tank/pack_map.gd
```

The intermediate assets are not needed in an Android build. The scene and eight PNGs are committed. Foliage GPU buffers are reconstructed from CPU metadata at runtime, because a dummy/headless renderer does not preserve instance buffers. The exporter writes the actual Pages canvases directly rather than allowing the GLTFExporter to misinterpret the Node canvas data() API. Tests verify usable pixels, vertex-color flags, instance counts and bounds.

Tests: `godot --headless --path . --script tools/tank/smoke.gd` and `bash tools/tank/run_listen_smoke.sh`.

## Static lighting bake

Dust Basin's optimized presets sample a fixed, world-space 4×2 light-field atlas (512×512 per layer). RGB stores direct sunshine visibility, four-direction sky visibility (approximate AO/bounce), and terrain height; alpha stores the warm/cool street-light spill. The eight layers cover ground through roof height. The actual opaque triangles preserve window openings. Foliage uses translucent canopy proxies rather than opaque leaf cards. Three solar directions and spatial filtering soften penumbrae. This is an approximate CPU bake, not a path-traced GI or specular reflection bake; tanks and water keep their dynamic lighting. High/Ultra retain the standard dynamic material path when real-time shadows are enabled.

Regenerate after changing the packed scene or the sun direction:

```sh
python3 -m pip install numpy pillow scipy
godot --headless --path . --script tools/tank/export_lighting_geometry.gd -- /tmp/dust-bake
python3 tools/tank/bake_lighting.py /tmp/dust-bake game/tank/assets/dust_lighting.png
godot --headless --editor --path . --import
```

The generated atlas is committed, so Android CI does not need Python rendering dependencies. Keep its import lossless, without mipmapping or alpha premultiplication. The benchmark includes a baked-field-off comparison for optimized profiles.
