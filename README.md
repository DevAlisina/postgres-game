# Postgres Game — Sector 07

First-person 3D Android prototype in Godot 4.7.2. The former loading yard, warehouse, service annex and bunker have been replaced by Sector 07: a 50 × 50 metre retro-industrial night district, with 25 geometry chunks, 16 coloured street lights, fog, glow, baked direct/indirect illumination, contact occlusion, emissive spill and precomputed environment reflections.

Open `project.godot` in Godot and run the project to enter the main menu. For direct scene editing, open `game/sector07/district.tscn`. The district geometry, world environment and lights are visible and editable in the editor. The player, HUD, ground and simplified collision bodies are attached at runtime. On desktop, click to capture the mouse, use WASD to walk, Shift + forward to sprint, and press Esc to open the pause menu (Resume / Settings / Exit). On Android, drag the left half of the screen to move and the right half to look around. Push the movement stick into the forward outer arc to sprint; retreat from the outer arc to resume walking. The system Back event opens the pause menu; Settings opens the original Debug drawer.

## Android builds

Every branch push runs the Android APK workflow (Godot 4.7.2, API 36 target). Desktop defaults to Mobile. The Android APK supports API 24+ (Android 7, OpenGL ES 3.0); Auto chooses Mobile only on API 29+ (Android 10) with Vulkan 1.1, otherwise Compatibility. The Android Settings screen offers Auto, Mobile, and Compatibility; preferences take effect after closing and reopening the app. Godot can fall back if Vulkan initialization fails. Compatibility may render some effects differently. Local Gradle exports must run `python3 tools/android/install_renderer.py android/build` after installing the official template. Preview APKs include only ARM64 (arm64-v8a) native libraries to reduce download size; 32-bit and x86 devices are not supported by these builds. CI uses one persistent private debug signing key, with monotonically increasing version codes. Uninstall an older differently signed APK once when migrating; later previews install as updates and preserve app data. Releases also include a byte-verified 7z archive (LZMA2 Ultra, 256 MiB dictionary, 273 fast bytes, 256 match finder cycles) and SHA256SUMS.txt.

### Configure persistent preview signing (repository owner)

Generate a dedicated debug-only key locally, or reuse your own compatible saved debug keystore. Do not share or commit the private keystore.

```sh
keytool -genkeypair -keystore postgres-debug.keystore -storetype JKS \
  -storepass android -keypass android -alias androiddebugkey \
  -keyalg RSA -keysize 2048 -validity 10000 -dname "CN=Postgres Game Debug"
base64 -w0 postgres-debug.keystore | gh secret set ANDROID_DEBUG_KEYSTORE_B64 -R DevAlisina/postgres-game
gh secret list -R DevAlisina/postgres-game
```

Keep a secure backup of this file. The main Android workflow refuses to generate a replacement key if the secret is missing or invalid. It verifies the resulting APK certificate SHA-256 against the configured key before publishing. The package remains `org.loadingyard.prototype`. These keys are for debug previews, not store releases. Diagnostic APK workflows retain their separate signing behavior.

The production renderer remains **Mobile (Vulkan)** only, following the isolated light diagnostics on Redmi 12C (Mali-G52 MC2): all 15 Mobile tests passed, while Forward+ local lights corrupted the frame ([Godot issue #126079](https://github.com/godotengine/godot/issues/126079)). See [the engineering report](docs/engineering/mali-rendering-investigation.md).

Static city surfaces now use an optimized unshaded spatial shader that reconstructs the existing 16 street lamps, directional moonlight, ambient occlusion, diffuse bounce and emissive spill from offline vertex data. It avoids evaluating the engine's per-pixel local light loop. A single approximate view-dependent specular lobe and two offline HDR-encoded environment maps replace expensive per-lamp highlights and runtime reflection probe captures on glossy/wet surfaces. Fog, glow, emission and the existing wetness pattern are retained. The old shaders and probes remain available exclusively for debug benchmark comparisons, not as an alternative renderer. The bake is approximate: large triangles, glossy highlights and reflection parallax may differ from the real-time version. Dynamic actors use a separate light layer with a budget of nearby live lamps.

### Graphics presets (debug APK)

Open Debug Settings with Android Back (button or gesture), or desktop Escape. Select a preset or adjust its settings individually; the selector shows Custom when preset-controlled values differ. Atmosphere, wetness, emissive spill, FPS cap and overlay preferences remain independent.

| Preset | 3D scale | 3D MSAA | Normal detail | Reflection | Nearby live lamps | Dynamic shadows |
| --- | --- | --- | --- | --- | --- | --- |
| Potato | 50% | Off | Off | Off | 0 | Off |
| Low | 75% | Off | Off | Highlights only | 2 | Off |
| Medium (default) | 100% native | 2x | On | One baked map | 4 | Off |
| High | 100% native | 4x | On | Blended baked maps | 8 | Selected |
| Ultra | 100% native | 8x | On | Blended baked maps | 16 | All |

All presets keep static diffuse lighting, including emissive spill. They also enable conservative occlusion and selective backface culling. LOD thresholds (screen-pixel error) are 4 / 2.5 / 1.5 / 1 / 0.5 for Potato through Ultra. Debug Settings exposes the three geometry controls independently; a threshold of 0 disables automatic LOD. Near meshes use full detail; baked vertex attributes are retained.  Only Potato disables glow. Render scale changes 3D resolution, not the UI. These are quality settings rather than measured FPS guarantees.

### Geometry and texture optimization

Thirteen conservative occlusion boxes sit strictly inside the solid building blocks already used by the procedural city source. Other structures are not treated as occluders. On the imported 25 spatial chunks, 240 of 514 surfaces have Godot-generated index-buffer LODs. Medium increases the existing default threshold from 1 to 1.5 pixels; no original mesh, lighting payload, or collision shape is modified. Backface culling is enabled only on 152 surfaces with exterior-facing ground, masonry, concrete or mounted glazing materials; open architecture, foliage, signs, fans and thin props remain two-sided.

The assembly script now extracts the original 110 embedded city textures at their original dimensions and explicitly generates import settings. Albedo remains lossless for the retro textures, readable signs, and emissive appearance; reflection radiance maps are also unchanged. Normal and roughness maps use high-quality hardware compression (ASTC 4x4 on Android, BPTC on desktop) with mipmaps and full RGB channel retention. Generated PNGs and import metadata stay out of version control. This texture policy is a rebuild-time change, not a fake runtime quality slider.

### Rebuilding lighting

The three compressed vertex payloads (vertex_lighting.b64, emissive_lighting.b64, direct_lighting.b64) hold approximate bounce/AO, emissive irradiance, and direct light/dominant lamp direction respectively. Two 384 × 192 offline reflection maps hold encoded HDR radiance. The original GLB is unchanged. The direct-light bake preserves the two selected local shadow casters and moon visibility. This is not a texture lightmap or Godot LightmapGI. Before opening the project locally, run the assembly command (CI does this automatically; no Blender/GPU needed for normal builds). Regenerate the baking data after geometry, fixed lighting or material edits:

```sh
blender -b -t 4 --python tools/sector07/bake_vertex_lighting.py
blender -b -t 4 --python tools/sector07/bake_emissive_lighting.py
blender -b -t 4 --python tools/sector07/bake_direct_lighting.py
blender -b -t 4 --python tools/sector07/bake_reflections.py
python3 tools/sector07/apply_vertex_lighting.py
```

The original diagnostic stages retain their pre-change city configuration; the focused local-light reproduction suite is unchanged. The Mobile workaround was visually confirmed in preview 24 on the physical phone; the native resolution and emissive spill follow-up requires further testing.

### On-device render benchmark (debug APK)

Open Debug Settings with Android Back or desktop Esc, then select **Start geometry benchmark (24 tests)**. At native resolution, the suite compares the previous geometry configuration to the new Medium, individually disables occlusion and selective backface culling, restores the old 1-pixel LOD threshold or tests 4-pixel LOD, isolates MSAA off/4x/8x and selected/all currently budgeted dynamic shadows, and repeats Medium. Each stage warms up for four seconds and samples for eight seconds in both the current camera and a fixed central avenue view; allow about five minutes. FPS is uncapped and VSync requested off. The new texture compression is shared across stages and cannot be isolated by a runtime toggle.

**Lighting comparison (22 tests)** retains the prior native-resolution real-time versus baked lighting, isolated highlight/reflection/normal/dynamic-light changes, quality profiles, and repeated Medium reference. It restores the prior geometry threshold and disables the new culling optimizations for comparability (textures still use the new import policy).

**Legacy light diagnostics (28 tests)** preserves the earlier 14-stage-per-view suite: local lights, shadows, probes, wet noise, normal maps, metallic/specular, baked shader work, backface culling, experimental interior-box occluders, simple lit/unshaded and combined reductions. These tests temporarily restore the old lighting on the same Mobile renderer. Box occluders are not production-validated.

Keep the app foregrounded; backgrounding cancels the run. Cancel saves the partial report. Original camera, optimized materials and user settings are restored on completion or cancel. Reports contain frame-time mean/p50/p95/p99, average FPS, CPU/GPU render timing (count zero if unavailable), draws, primitives, video memory, and device/camera metadata.

On Android 10+, reports are exported via MediaStore to **Download/PostgresGame/benchmark-*.json** without broad storage permission. A private copy is retained if public export fails; the menu displays the actual outcome. For a debug APK the private copy can also be retrieved via ADB, for example:

```sh
adb shell run-as org.loadingyard.prototype ls files
adb exec-out run-as org.loadingyard.prototype cat files/benchmark-REPLACE.json > benchmark.json
```

The headless CI smoke test exercises all stages, report creation, settings restoration and cancellation with accelerated timings; physical GPU measurements and the Android Downloads provider must be tested on a device.


## City render previews

The [City Render Preview workflow](https://github.com/DevAlisina/postgres-game/actions/workflows/city-preview.yml) renders the real district without building or installing an APK. It runs automatically when the game or preview configuration changes, or manually via **Run workflow**. Select Mobile (default) or Forward+ and optionally supply a JSON array of 1–12 cameras. For example:

```json
[{"name":"street","x":0.6,"y":1.75,"z":22.4,"yaw":0,"pitch":0,"fov":70}]
```

Coordinates are in Godot world metres (Y is up); angles are degrees, yaw 0 looks towards -Z, positive yaw turns towards -X, and positive pitch looks up. FOV is vertical. Leave the input blank for the six views in `tools/sector07/preview_views.json`. The artifact contains 1280 × 720 PNGs, a manifest with camera and rendering metadata, and the render log. No player/HUD is shown.

The GitHub Linux runner renders using Mesa software Vulkan (lavapipe) and Xvfb, not the phone's GPU. These are visual reference images, not a test of Mali driver correctness or Android frame rate.

## Asset library

- `game/sector07/district.glb`: the complete assembled district, divided into a 5 × 5 grid for culling.
- `game/sector07/modules/`: 115 independently importable GLBs in ten chapter folders. All are bottom-centred, in metres, with +Z facing the front. Drag individual GLBs into any Godot scene.
- `game/sector07/materials/`: 16 material-family sample GLBs; original procedural albedo, derived normal and roughness/metallic maps are embedded in the assets.
- `game/sector07/catalog.json`: searchable catalog with module dimensions and resource paths.
- `game/sector07/layout.json` and `layout.tres`: source coordinates for lights, building footprints and colliders.
- `game/sector07/wet_surface.gdshader`: wet road and paving material (installed on imported road/paving surfaces when running the district).
- `tools/sector07/`: original procedural source and asset conversion script. Run `npm install --no-save @napi-rs/canvas` outside the Godot resource tree, then `node tools/sector07/generate.cjs` to regenerate geometry and textures. Update scene light positions if the source layout changes.

The library meshes are visual assets; add collision shapes to new module instances as needed. The assembled district has simplified collision, not fully interactive building interiors. The new urban art is generated specifically for this project. Existing player clothing textures: Poly Haven (CC0) [denim](https://polyhaven.com/a/denim_fabric_03) and [leather](https://polyhaven.com/a/brown_leather).

## Android GPU diagnostics

The Android-only city profile now requests 2x MSAA for both canvas and 3D, disables Android Swappy frame pacing for diagnosis, and requests FIFO VSync, double buffering and a single queued frame. Actual swapchain image count is constrained by the Android driver. These are experimental workarounds, not a confirmed fix. The desktop profile remains unchanged. MSAA may raise GPU cost.

Use the [Android GPU Diagnostics workflow](https://github.com/DevAlisina/postgres-game/actions/workflows/android-gpu-diagnostics.yml) to build a separate ARM64 APK with only the assembled district and extracted material samples, not the full module library. The engine and district still contribute to its download size. The workflow builds the combined profile on the initial push and allows selecting one profile per manual run. The diagnostic package is separate from the game; uninstall an older **diagnostic** APK before installing a new CI variant if signatures differ.

| Profile | Test |
| --- | --- |
| forward-baseline | Native size, Forward+, normal synchronization, no MSAA |
| forward-msaa | Native size, Forward+, 2x canvas and 3D MSAA |
| forward-no-swappy | Native size, disable Android frame pacing |
| forward-double-buffer | Native size, request two swapchain images and one queued frame |
| forward-viewport | Lower resolution viewport stretch |
| forward-portrait | Portrait surface instead of landscape |
| forward-combined | Match the city's experimental Android render settings |
| mobile | Mobile/Vulkan comparison |
| compatibility | Compatibility/OpenGL comparison |

Each APK starts in stage 00 (the 2D color pattern). Use the stage dropdown, Prev/Next, or Reset to select any of the 34 stages. They cover a basic cube, raw and VRAM-compressed copies of the same asphalt image, normal mapping, metallic/roughness, emission, the actual wet shader, fog, shadows, 16 omni lights, the city sky/environment on a cube, the real district geometry with a plain override, imported materials, the city safe profile, wet shader, and a joystick drawing test. Sample stages 02–07 build on the texture test; 08–11 are separate tests on the cube; 12–16 build on the real district. The plain override does not prevent the GLB textures from being loaded, but avoids sampling them in its material. No player controller, collision or audio is used.

The Mali-G52 MC2 phone passed stages 08, 09 and 11–13 but showed the same full-frame corruption in 10 and 14–16. Stages 17–33 isolate local lights and viewport settings; earlier stage numbers and saved result keys are unchanged. Use the default **forward-combined** profile for direct comparisons:

| Stages | Comparison |
| --- | --- |
| 17–20, 10 | 1, 2, 4, 8, 16 evenly spaced omni lights (same per-light energy and range) |
| 21, 33 | 16 omnis with reduced range or reduced energy, respectively |
| 22–23 | 1 and 16 spotlights instead of omnis |
| 24–26 | 16 omnis, disable both MSAA modes, only 2D, or only 3D |
| 27 | 16 omnis at 100% 3D scale (stretch mode unchanged) |
| 28–29 | Safe city environment without local lights, then add wet shader |
| 30–31 | Same safe city environment with 1 or 4 closest street lights |
| 32 | Safe city with wet shader and HUD, but no local lights |

Viewport overrides are restored on every stage change. The original stage 10 is the reference for the new sample light tests; stage 14 is the reference for the new city tests. This is a diagnostic expansion only; no production city lighting has been changed.

Record **OK** or **BAD** for each stage. The app saves a viewport PNG and a JSON results report in private storage; **PNG** captures without changing a result. Restarting returns to stage 00 and preserves recorded results. If the interface becomes unreadable, force-close the app and restart; note the stage number before switching. With ADB connected:

```sh
adb logcat -d -s godot > gpu-log.txt
adb exec-out run-as org.loadingyard.gpudiagnostics cat files/gpu-results-v2.json > gpu-results.json
adb exec-out run-as org.loadingyard.gpudiagnostics cat files/gpu-stage-03.png > gpu-stage-03.png
adb exec-out screencap -p > android-screen.png
```

References: [Godot #115217](https://github.com/godotengine/godot/issues/115217), [#106182](https://github.com/godotengine/godot/issues/106182), [Mali MSAA fix #114785](https://github.com/godotengine/godot/pull/114785). The reported hardware differs; the workarounds must be verified on the Redmi 12C itself.

## Focused local-light diagnostics (bug reproduction)

[Android Local Light Diagnostics](https://github.com/DevAlisina/postgres-game/actions/workflows/android-light-diagnostics.yml) builds six independent ARM64 debug APKs without the district, imported textures, or other game assets. The original 34-stage diagnostic and game are unchanged. All variants use identical geometry, a constant directional light, identical local-light settings, and the previous combined viewport profile (renderer-specific settings may be ignored).

| Artifact | Renderer | Engine | Cluster capacity |
| --- | --- | --- | --- |
| light-forward | Forward+ / Vulkan | 4.7.2 stable | 512 |
| light-mobile | Mobile / Vulkan | 4.7.2 stable | N/A |
| light-compatibility | Compatibility / OpenGL | 4.7.2 stable | N/A |
| light-cluster32 | Forward+ / Vulkan | 4.7.2 stable | 32 |
| light-cluster128 | Forward+ / Vulkan | 4.7.2 stable | 128 |
| light-forward48 | Forward+ / Vulkan | 4.8 rc1 | 512 |

Each has a distinct Android package, so they can coexist. Start with stages 01–03 in each app and perform the remaining stages in profiles that reproduce the bug. Stage pairs use OmniLight/SpotLight respectively: 04–05 zero energy, 06–07 outside the camera frustum, 08–09 unshaded materials, 10–11 disabled material specular, 12–13 requested per-vertex shading (where supported), 14–15 independent SubViewport. A control with no local light is stage 01. Every stage retains the basic directional light; no local or directional shadows are enabled. Zero-energy and offscreen lights may be culled by the renderer, so a clean result is not proof that their lighting shaders executed.

OK/BAD records stage parameters, FPS, CPU process-frame time and device/renderer metadata, and captures a PNG from the root viewport. GPU driver/API details unavailable through the engine API must be collected from system logs. If marking a test is impractical due to corruption, screenshot with Android and restart the app to return to 01. The report and viewport PNGs are in private application storage:

```sh
adb logcat -d -s godot > light-log.txt
adb exec-out run-as org.loadingyard.lightdiag.forward cat files/light-results.json > light-results.json
adb exec-out run-as org.loadingyard.lightdiag.forward cat files/light-stage-02.png > light-stage-02.png
adb exec-out screencap -p > android-screen.png
```

Individual ZIP artifacts use DEFLATE level 9. The combined ZIP and optional solid LZMA2/7z archive preserve the signed APK bytes; the archive can exploit repeated engine binaries across variants. Extract before installing. The workflow reports actual APK sizes and native-library compression; no reduction amount is assumed in advance. SHA256SUMS accompanies both bundles. The minimal reproduction project can be generated without any Android tooling:

```sh
python3 tools/light-diagnostics/prepare.py /tmp/light-mrp forward
godot --path /tmp/light-mrp --editor
```

For a bug report, include the minimal project, engine version, actual renderer, GPU/driver information and both internal and Android screenshots.


### V08 Explorer character (experimental branch)

The first-person body is now the articulated POSTGRES Explorer from the V08 Character Studio, not the procedural workwear proxy. The original high-poly model remains in Character Studio. The game uses three offline decimated, atlas-batched versions with the same 52-bone rig. See [character integration and reproducibility](docs/engineering/character-v08.md).

* Potato/Low: 17,522 triangles (11,374 body), two 1024px atlas textures.
* Medium: 35,247 triangles (21,747 body), two 2048px atlas textures.
* High/Ultra: 68,434 triangles (41,374 body), two 4096px atlas textures.
* Debug Settings → Geometry → Character detail can override the preset independently.
* Empty-handed walking, sprinting, idle and door reach use actual skinned animation. The camera excludes local head/hood geometry; looking down reveals the body.
* Touch: sprint enters at 88% radial deflection within the forward cone and exits below 73%. Desktop: Shift + forward. Movement speeds 1.65 and 3.60 m/s.
* Android CI already runs on every pushed branch; the experimental branch receives its own commit-targeted prerelease, using the same persistent signing key. Character assets are checked by `tools/character/smoke.gd`.

### Arena and direct LAN multiplayer (experimental)

- Default match: five red and five blue NPCs, with the local player on blue.
  NPCs use a shared obstacle-aware A* grid, low-detail animated models, team
  markers and staggered decisions. Eliminated participants respawn after 2.5 s.
- Open the Debug drawer through Escape / Android Back → Settings. In **Arena / Multiplayer**,
  each team's NPC count can be adjusted from 0 to 12. Changes apply immediately
  on the host/offline; clients display the host's counts.
- On one device choose **Host listen server** (default UDP 24567). On another
  device running the same build on the same LAN, enter the host's IP and UDP
  port and choose **Join server**. The title screen also supports local discovery. There is no internet relay or matchmaking.
  Allow the UDP port through the host firewall if necessary.
- The host continues to play while serving. It simulates remote input and all
  NPCs, decides health, ammo, scores and respawns, and sends snapshots at 20 Hz.
  Clients predict local movement, reconcile to host state and interpolate other
  participants. This is basic client-side cheat resistance, not a hardened
  anti-cheat system; a modified host is trusted. The benchmark is offline-only.
- Remote characters use the existing low-detail character skin and colored
  visual markers/pulses; weapon animation is still local-only.
- Headless tests:
  `godot --headless --path . --script tools/arena_smoke.gd`.
  For a real local two-process network test, start
  `godot --headless --path . --script tools/listen_smoke.gd -- --host`,
  then run the same command with `--client` in another terminal.

### Arena V2 — shared character visuals and mobile HUD

- NPCs and remote players use the same Explorer animation controller as the
  local avatar, fixed to Low (full head visible, no per-actor dynamic shadows).
  Their equipment is derived from the original model and reduced from 10,734
  to 3,833 triangles. A cached static mesh and a separate cached accessory
  mesh preserve the moving accessory animation with two draw surfaces per
  participant. Regenerate the low prop with
  `blender -b -t 2 --python tools/equipment/build_low_prop.py`.
- Third-person playback shares carry IK, walk/run and reverse walk, airborne
  body motion, the ready/cosmetic response, reload tilt and accessory motion,
  and Reach. Camera-only inspection is represented as a held inspection pose
  in third person. NPCs reload after using their virtual magazines. Their
  route planning and team score system remain in the arena.
- LAN snapshots include velocity, ground state, sprint, readiness, inspection,
  action/reach event counters, and the actual reload duration. Playback is
  visual-only; no bone transforms are sent and it cannot change host-owned
  health/ammunition. This revision changes the LAN protocol: use the same V2
  build on both devices. Guest-controlled door interaction/synchronization
  remains outside this prototype (the host's Reach visual is replicated).
- Mobile joystick radius is 86 rather than 62 UI units. A touch starting on
  the fixed action button continues the held action while dragging to look;
  release anywhere ends it. Reload progress replaces the central reticle with
  a circular countdown, and injury feedback is a wider, stronger edge vignette.
- The supplied Postgres Game artwork is used as the application icon, Android
  launcher icon, and padded adaptive icon layers. Package identity and signing
  remain unchanged. Physical-device rendering/FPS and launcher mask appearance
  still require confirmation.
- The Android workflow runs the expanded offline arena smoke test and the
  independent two-process LAN test (`bash tools/run_listen_smoke.sh`).

### Main menu and local discovery

- The title screen renders the existing medium-detail Explorer in its live
  Idle animation, in an isolated viewport with warm key, cool fill, red rim
  and filmic color grading. The right column offers Single player, Join
  multiplayer, Create multiplayer, and Settings.
- Single/Create select a map from the shared catalogue and then Start.
  Sector 07 is currently the only map; Create starts the existing listen
  server on UDP 24567.
- Join broadcasts a versioned discovery query to UDP 24568 while the page is
  open. The host replies by unicast with its device model, selected map, and
  game port. Its address is taken from the UDP sender. Tap a discovered host
  to join, or enter an IP / IP:port and press Start (bare IPv6 or [IPv6]:port
  also works). The default game port is 24567. The connection page times out
  after 12 seconds and returns to the main menu on failure. Broadcast
  availability depends on the local Wi-Fi; manual IP is always available.
- Main-menu Settings loads Sector 07 as the existing settings preview,
  retaining the original Debug drawer and benchmark controls. Close returns
  to the title screen. In-game Escape / Android Back opens Resume, Settings,
  Exit. Only offline play pauses; a LAN host continues serving other players.
  Exit closes the match and discovery socket before returning to the menu.
- The CI menu test checks main/menu navigation, settings, input locking,
  address parsing, and discovery lifecycle. The two-process LAN test joins
  through the discovered-device row on the actual title screen. Loopback is
  used as the query destination in CI; Wi-Fi broadcasts and the cinematic
  portrait's physical GPU appearance still need on-device verification.
