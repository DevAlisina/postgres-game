# Explorer V08 — mobile integration
## Why
Before: procedural headless workwear mesh, fixed 5.5 m/s speed, and a procedural rigid-limb walk. The editable Character Studio master has 958,542 triangles, 281 primitive surfaces, 52 joints, and ten study animations. Directly loading it into the city on the Mali-G52 would spend an unnecessarily large part of the existing frame budget on one player. Retain the master separately.

## Implementation
| Tier | Full triangles | Visible body triangles | Head/hood triangles | Atlas dimensions |
| --- | ---: | ---: | ---: | ---: |
| Low | 17,522 | 11,374 | 6,148 | 1024 × 1024 |
| Medium | 35,247 | 21,747 | 13,500 | 2048 × 2048 |
| High | 68,434 | 41,374 | 27,060 | 4096 × 4096 |

Each has two skinned draw surfaces, one shared material with base-color and roughness/metalness atlases, 52 joints and normalized weights. The PBR values are packed into RGB ORM (R=white/unused AO, G=roughness, B=metalness); previously emissive-only photographic patches become albedo so skin and scarf respond to local lights. Padded atlas tiles preserve source UV repeats. GPU texture compression and mipmaps are enabled. Explicit tiers avoid redundant automatic LOD generation and baked shadow meshes. Low is used for both Potato/Low, Medium for Medium, High for High/Ultra. Detail is independently configurable live; the old instance is freed and the new tier preserves the normalized animation phase. All tiers ship in the APK, only the selected tier is instantiated. Imported textures require device memory for the active tier; the high tier will consume more than low.

The model has a world-space height of 1.78 m. The original glTF faces +Z; Godot player motion is -Z, so the avatar rotates 180 degrees. Head/scarf/hood/eyewear stay in the asset for future external cameras/NPCs and local shadows (shadow-only at runtime for first-person). The local player sees arms/body when looking down, and the advancing hand enters the lower forward camera frustum during sprint. Hands remain empty. No new lights or renderer changes. Walk/Run are in-place real skeletal motion, including leg contact, finger pose, forward chest flex and elbow pump. Animation rates are calculated from actual horizontal speed, with a crossfade and backward walk reversal. Sideways motion reuses walk for this experiment, not a dedicated strafe. On stairs/uneven surfaces, dedicated foot IK is future work; door Reach is a generic gesture, not handle-accurate IK.

Sprint enters beyond 88% of stick radius in a forward cone (forward component at least 0.75), exits below 73% or outside cone. Release/focus loss/debug menu reset input. The same movement input is analog before sprint. Desktop Shift + forward uses the same cone. The player accelerates toward 1.65 / 3.60 m/s; camera height/bob/FOV ease into the sprint. Footstep interval follows distance and gait.

## Rebuild assets
The private Character Studio V08 Blender download is the editable source, not checked into the game. Use Blender 4.3.2 and Python with NumPy/Pillow, then import the committed GLB and PNG asset set with Godot 4.7.2.
```sh
blender -b /path/to/V08-character-source.blend -t 4 --python-exit-code 1 \
  --python tools/character/prepare_v08.py -- /tmp/explorer-build
python3 tools/character/pack_v08.py /tmp/explorer-build game/character
godot --headless --editor --import --path .
godot --headless --path . --script tools/character/smoke.gd
```
`asset_stats.json` includes GLB hashes and actual geometry counts. The pipeline regenerates Walk/Run and Reach; only Idle/Walk/Run/Reach are shipped. The original 10 motion studies stay in the master. Topology simplification is preliminary: no guarantee of film-quality deformation; inspect palm silhouettes, gait and texture compression on the target handset before tuning. Headless smoke verifies the imported skin, topology, compression, all tiers, sprint thresholds, forward/back movement, actual wrist positions in the forward view, and interaction gesture. It does not measure phone frame rate or test touchscreen hardware.
