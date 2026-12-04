# Mali-G52 rendering investigation and Mobile workaround

Upstream issue: [godotengine/godot#126079](https://github.com/godotengine/godot/issues/126079).
Original migration commit: [8436271](https://github.com/DevAlisina/postgres-game/commit/8436271256ea920400f1fe82c34201918a606058).

## Physical test device

- Xiaomi Redmi 12C (22120RN86G), codename earth; MediaTek MT6769V/CZ.
- Android 14 (API 34), security patch 2026-02-01; ARM64 application ABI.
- ARM Mali-G52 MC2, vendor ID 0x13B5, device ID 0x74021000.
- Vulkan device API 1.1.177, instance API 1.3.0.
- Driver raw version 134221824 (0x08001000), r32p1.
- Driver info: `v1.r32p1-01eac0.52688e0652bc37eab85ce86c674ab12f`.
- OpenGL ES 3.2. Collected with ADB `cmd gpu vkjson`, `dumpsys SurfaceFlinger` and device properties.

## Investigation

Forward+ (Vulkan) produced repeated pixel blocks, distorted geometry and corrupted 2D UI when visible local lights were enabled. City geometry, imported materials and a control without local lights were intact. An asset-free standalone reproduction with a cube, plane, directional light and basic UI isolated the failure to a visible OmniLight3D or SpotLight3D, including with shadows disabled. Outside-frustum local lights did not reproduce the failure in the corresponding tests.

The focused diagnostic suite ran 15 stages across six independent Android builds (90 cases):

| Configuration | Passed | Failed |
|---|---|---|
| Forward+ 4.7.2 (default) | 01, 06–07 | 02–05, 08–15 |
| Forward+ 4.7.2 (cluster capacity 32) | 01, 06–07 | 02–05, 08–15 |
| Forward+ 4.7.2 (cluster capacity 128) | 01, 06–07 | 02–05, 08–15 |
| Forward+ 4.8.rc1 | 01, 06–07 | 02–05, 08–15 |
| Mobile 4.7.2 (Vulkan) | All 15 | None |
| Compatibility 4.7.2 (OpenGL ES) | All 15 | None |

Reducing clustered element capacity did not fix the observed failure. These results identify a renderer/device interaction, not a proven root cause in the engine or driver. Earlier versions were not tested in this reproduction. Diagnostic projects remain in `tools/light-diagnostics`; original GPU isolation tests remain in `tools/gpu-diagnostics`.

## Production workaround

Use Mobile Vulkan, retain all 16 existing colored street lights and the city geometry, emissive materials, atmospheric depth/height fog, glow and wet surfaces. Replace Forward+-exclusive SSR with two static reflection probes and use a compact offline vertex irradiance/contact AO bake instead of dynamic GI. Limit Android local shadow casters by default to the two near spawn; retain directional moon shadows.

The user confirmed clean Mobile rendering on the physical device in Android preview 24. This verifies the observed workaround, not a fix for Forward+.

## Follow-up: image clarity and emissive light spill

Remove compulsory dual resolution scaling: native display rendering with canvas_items presentation and 100% 3D scale by default, 2x MSAA retained. Debug builds expose runtime render controls and performance metrics through the Android Back event or desktop Escape. User preferences persist locally.

The original bake only accounted for street-light diffuse bounce. A second offline bake samples emissive surfaces from the existing city geometry and material textures, adds visibility-tested direct irradiance and an approximate diffuse bounce with local falloff. Its independent RGB channel is imported as CUSTOM0 via glTF TEXCOORD_2/3 and scaled in the city shaders. No new real-time lights are added. This is vertex-based approximate irradiance, not a physically exact global illumination solution; coarse mesh triangles can limit detail. The environment's original ambient, color palette, fog and glow are preserved by default. Physical-device visual and performance validation of this follow-up remains necessary.

## Follow-up: targeted Mobile GPU optimization

The Redmi 12C benchmark identified GPU rather than CPU render time as the main bottleneck: central-avenue legacy reference approximately 5.86 FPS, GPU render approximately 169 ms. Disabling local lights gave approximately 15.9 FPS; simplified unshaded materials approximately 32.59 FPS; combined diagnostic reductions approximately 47.69 FPS. Those latter tests remove visual features and are not estimates of the optimized game's frame rate.

To preserve the night lighting while avoiding the most expensive calculations, the city now stores fixed direct illumination, moon visibility, dominant local-light direction and intensity per vertex in a new compressed payload, imported as CUSTOM1 and CUSTOM2. The existing bounce, AO and emissive spill are retained. A single approximate specular lobe and offline environment reflection maps reproduce view-dependent wet street highlights without capturing reflection probes during gameplay. Dynamic actors retain separately budgeted nearby lamps. Static illumination is present in every profile. Native-resolution Medium is the default; Potato through Ultra are live debug presets.

The new 22-stage comparison suite measures old and optimized materials on the same Mobile renderer and compares the quality presets; the 28-stage legacy suite remains available. Headless scene/import tests passed, including benchmark completion, cancellation, settings restoration and profile controls. GPU shader rendering, visual equivalence, thermal behavior and performance on the Redmi 12C still require real-device validation. No FPS improvement is claimed before measurement.

## Physical-device result and geometry follow-up

A complete on-device 22-stage benchmark (Godot 4.7.2, Vulkan Mobile, Mali-G52 MC2, 2201 × 960, 3D MSAA 2x) confirmed the prior lighting optimization on two fixed cameras:

| Measurement | Player view old / optimized | Central avenue old / optimized |
|---|---:|---:|
| Mean FPS | 4.48 / 34.86 | 5.42 / 33.85 |
| Mean GPU ms | 212.21 / 21.86 | 183.31 / 22.64 |
| P95 frame ms | 846.74 / 32.28 | 186.54 / 32.91 |
| Draw calls | 72 / 24 | 52 / 24 |
| Primitives | 383,164 / 164,102 | 380,358 / 165,276 |

The compared configurations differ in direct lighting, reflection capture and dynamic shadow settings, so the speedup measures the whole optimization, not one individual feature. Medium repeat returned 34.34/31.40 FPS. Reflections and normal maps individually cost only a few FPS; preserving them is preferable. High/Ultra combined settings were markedly slower (Ultra 10.00 FPS on the avenue), so the next suite isolates MSAA and shadows rather than attributing the slowdown to one cause. Memory readings in the benchmark retain resources from earlier stages and should not be interpreted as cold-start memory.

The next production changes preserve all 440,532 baked vertices and the original city layout. Conservative interior occluders, profile-controlled screen-error LOD thresholds and selective culling of exterior-facing surfaces reduce hidden geometry work; source meshes and collision remain unchanged. Normal/roughness textures receive explicit high-quality VRAM compression at native resolution, while albedo/emission and precomputed reflection maps remain lossless. The 24-stage geometry suite measures these runtime controls against the previous geometry settings at native resolution; texture compression is a shared import-time change. Headless inspection verified LOD resources on 240 surfaces, 152 safe-culling overrides, 13 occluders and the compressed texture variants. Actual visual quality and performance of this follow-up require physical-device testing.
