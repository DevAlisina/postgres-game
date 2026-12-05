extends SceneTree

func _initialize() -> void:
	call_deferred("verify")

func verify() -> void:
	var scene: Node3D = load("res://game/sector07/district.tscn").instantiate()
	root.add_child(scene)
	var catalog: Array = JSON.parse_string(FileAccess.get_file_as_string("res://game/sector07/catalog.json"))
	assert(catalog.size() == 131)
	for entry in catalog:
		assert(ResourceLoader.exists(entry.path, "PackedScene"), "Missing " + entry.path)
	assert(scene.get_node("Sector07Geometry").get_child_count() == 25)
	assert(scene.get_node("DistrictLights").get_child_count() == 16)
	assert(scene.wet_materials.size() >= 2, "Wet surfaces must be assigned")
	assert(not scene.get_node("NightAtmosphere").environment.volumetric_fog_enabled)
	assert(not scene.get_node("NightAtmosphere").environment.ssr_enabled)
	assert(scene.get_node("NightAtmosphere").environment.glow_enabled)
	assert(scene.baked_materials.size() > 0)
	assert(scene.optimized_materials.size() > 0)
	assert(scene.city_surfaces.size() == 514)
	assert(not scene.legacy_lighting)
	assert(not scene.get_node("StreetReflectionSouth").visible)
	assert(scene.get_node("SoftMoonlight").light_cull_mask == scene.DYNAMIC_LAYER)
	assert(scene.get_node("StreetReflectionSouth") is ReflectionProbe)
	assert(scene.get_node("StreetReflectionNorth") is ReflectionProbe)
	assert(scene.city_occluders.get_child_count() == 13)
	assert(root.use_occlusion_culling and scene.city_occluders.visible)
	assert(is_equal_approx(root.mesh_lod_threshold, 1.5))
	var surface_count := 0
	var culled_surface_count := 0
	var lod_surface_count := 0
	var texture_paths := {}
	var illuminated_vertices := 0
	var direct_vertices := 0
	for mesh in scene.get_node("Sector07Geometry").get_children():
		for index in range(mesh.mesh.get_surface_count()):
			assert(mesh.mesh.surface_get_format(index) & Mesh.ARRAY_FORMAT_COLOR)
			assert(mesh.mesh.surface_get_format(index) & Mesh.ARRAY_FORMAT_CUSTOM0)
			assert(mesh.mesh.surface_get_format(index) & Mesh.ARRAY_FORMAT_CUSTOM1)
			assert(mesh.mesh.surface_get_format(index) & Mesh.ARRAY_FORMAT_CUSTOM2)
			var data: PackedFloat32Array = mesh.mesh.surface_get_arrays(index)[Mesh.ARRAY_CUSTOM0]
			for i in range(0,data.size(),4):
				if data[i] + data[i+1] + data[i+2] > 0.0: illuminated_vertices += 1
			var direct: PackedFloat32Array = mesh.mesh.surface_get_arrays(index)[Mesh.ARRAY_CUSTOM1]
			for i in range(0,direct.size(),4):
				if direct[i] + direct[i+1] + direct[i+2] > 0.0: direct_vertices += 1
			var shader: Shader = mesh.get_surface_override_material(index).shader
			assert(shader == scene.OptimizedSurface or shader == scene.culled_shader)
			var original: StandardMaterial3D = mesh.mesh.surface_get_material(index)
			if shader == scene.culled_shader:
				assert(original.resource_name.to_lower().split("_emissive_")[0] in scene.SAFE_CULL_MATERIALS)
				culled_surface_count += 1
			if mesh.mesh.get("_surfaces")[index].has("lods"):
				lod_surface_count += 1
			for texture in [original.albedo_texture, original.normal_texture, original.roughness_texture]:
				if texture == null or texture_paths.has(texture.resource_path): continue
				texture_paths[texture.resource_path] = true
				var image: Image = texture.get_image()
				assert(image != null and image.has_mipmaps())
				assert(image.is_compressed() == (not texture.resource_path.ends_with("_albedo.png")))
				var config := ConfigFile.new()
				assert(config.load(texture.resource_path + ".import") == OK)
				assert(config.has_section_key("remap", "path.astc") == image.is_compressed())
			surface_count += 1
	assert(culled_surface_count > 0 and culled_surface_count < surface_count)
	assert(lod_surface_count > 0 and texture_paths.size() == 110)
	print("Geometry: %d LOD surfaces, %d safe-culled surfaces, %d textures and 13 interior occluders." % [lod_surface_count, culled_surface_count, texture_paths.size()])
	assert(surface_count > 0 and direct_vertices > 1000)
	assert(illuminated_vertices > 1000, "Emissive spill must be present in imported mesh data")
	assert(ProjectSettings.get_setting("rendering/renderer/rendering_method") == "mobile")
	for i in range(45):
		await physics_frame
	assert(scene.player.is_on_floor(), "Player must spawn on the walkable ground")
	assert(scene.player.position.y > -0.1 and scene.player.position.y < 0.25)
	print("Sector 07 OK: 131 assets, 25 world chunks, 16 lights, wet shader, spawn collision.")
	# Exercise the Android workaround on the desktop test runner, without
	# changing the default desktop scene or requiring a physical phone.
	scene.apply_android_render_profile()
	var environment: Environment = scene.get_node("NightAtmosphere").environment
	assert(environment.fog_enabled)
	assert(not environment.volumetric_fog_enabled)
	assert(not environment.ssr_enabled and not environment.ssao_enabled)
	assert(not environment.ssil_enabled and not environment.sdfgi_enabled)
	assert(environment.glow_enabled)
	assert(is_equal_approx(root.scaling_3d_scale, 1.0))
	for light in scene.get_node("DistrictLights").get_children():
		assert(light.shadow_enabled == (light.name in [&"StreetLight_01", &"StreetLight_02"]))
	print("Android Mobile rendering profile OK (headless configuration test).")
	var menu = scene.get_node("DebugMenu")
	assert(not menu.opened)
	var pause_menu: Node = scene.get_node("PauseMenu")
	menu.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	assert(pause_menu.opened and not menu.opened and paused)
	pause_menu.open_settings()
	assert(menu.opened and paused and menu.panel.visible)
	for profile in menu.settings.PROFILES:
		menu.settings.select_profile(profile)
		menu.settings.apply(scene)
		assert(menu.settings.current_profile() == profile)
		assert(root.scaling_3d_scale == menu.settings.values.scale)
		assert(root.use_occlusion_culling == menu.settings.values.occlusion)
		assert(is_equal_approx(root.mesh_lod_threshold, menu.settings.values.lod_threshold))
		assert(scene.backface_enabled == menu.settings.values.backface)
		assert(scene.get_node("DistrictLights").get_children().filter(func(n): return n.visible).size() == menu.settings.values.dynamic_lights)
	menu.settings.select_profile("medium")
	menu.settings.apply(scene)
	menu.change("character_fast_lighting", false)
	assert(not scene.player.avatar.fast_lighting and scene.player.avatar.body_mesh.material_override == null)
	menu.change("character_quality", 0)
	assert(scene.player.avatar.body_mesh.material_override == null)
	menu.change("character_fast_lighting", true)
	assert(scene.player.avatar.body_mesh.material_override == scene.player.avatar.fast_material)
	menu.change("dynamic_lights", 0)
	assert(scene.player.avatar.light_parameters.lamp_a_rgb == Vector3.ZERO)
	assert(scene.player.avatar.light_parameters.lamp_b_rgb == Vector3.ZERO)
	menu.change("scale", 0.75)
	assert(is_equal_approx(root.scaling_3d_scale, 0.75))
	menu.change("emissive_spill", 0.0)
	for mat in scene.baked_materials.values() + scene.wet_materials.values():
		assert(is_zero_approx(mat.get_shader_parameter("emissive_spill_strength")))
	menu.settings.values = menu.settings.DEFAULTS.duplicate()
	menu.settings.apply(scene)
	menu.change("overlay", true)
	menu.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	assert(not menu.opened and pause_menu.opened and paused)
	menu.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	assert(not menu.opened and not pause_menu.opened and not paused and menu.overlay.visible)
	await create_timer(0.5).timeout
	assert(not menu.overlay.stats.text.is_empty())
	menu.overlay.set_active(false)
	# Exercise the entire benchmark at accelerated timings, including JSON and restore.
	menu.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	pause_menu.open_settings()
	menu.change("scale", 0.8)
	menu.change("occlusion", false)
	menu.change("lod_threshold", 2.5)
	menu.change("backface", false)
	var original_settings: Dictionary = menu.settings.values.duplicate()
	var first_mesh = scene.get_node("Sector07Geometry").get_child(0)
	var original_material = first_mesh.get_surface_override_material(0)
	menu.benchmark.warmup_seconds = 0.01
	menu.benchmark.sample_seconds = 0.03
	menu.start_benchmark()
	assert(menu.benchmark.active and paused and menu.benchmark_panel.visible)
	var result: Dictionary = await menu.benchmark.completed
	assert(not menu.benchmark.active and menu.panel.visible and paused)
	assert(menu.settings.values == original_settings)
	assert(is_equal_approx(root.scaling_3d_scale, 0.8))
	assert(scene.player.camera.current)
	assert(first_mesh.get_surface_override_material(0) == original_material)
	assert(result.stages == 24 and not result.cancelled)
	assert(result.private_ok and not result.ok and result.location.is_empty())
	assert(FileAccess.file_exists(result.private_path))
	var report: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(result.private_path))
	assert(report.results.size() == 24 and not report.cancelled and report.suite == "geometry")
	assert(not report.results[0].legacy_lighting and not report.results[0].settings.occlusion)
	assert(report.results[0].settings.lod_threshold == 1.0 and not report.results[0].settings.backface)
	assert(report.results[1].settings.occlusion and report.results[1].settings.backface)
	assert(report.results[1].settings.lod_threshold == 1.5)
	assert(report.results[6].settings.msaa == 0)
	assert(report.results[8].settings.msaa == 3)
	assert(report.results[10].settings.shadows == 2)
	assert(not root.use_occlusion_culling and not scene.city_occluders.visible)
	assert(is_equal_approx(root.mesh_lod_threshold, 2.5) and not scene.backface_enabled)
	assert(not scene.legacy_lighting)
	assert(not scene.get_node("StreetReflectionSouth").visible)
	for entry in report.results:
		assert(entry.complete and entry.frame_ms.count > 0)
	assert(DirAccess.remove_absolute(result.private_path) == OK)
	# Keep both historical suites runnable with the previous geometry defaults.
	menu.start_benchmark(false, false)
	result = await menu.benchmark.completed
	assert(result.stages == 22 and not result.cancelled and menu.settings.values == original_settings)
	assert(result.private_ok and FileAccess.file_exists(result.private_path))
	report = JSON.parse_string(FileAccess.get_file_as_string(result.private_path))
	assert(report.suite == "optimized" and report.results[0].legacy_lighting)
	assert(not report.results[1].settings.occlusion and not report.results[1].settings.backface)
	assert(report.results[1].settings.lod_threshold == 1.0)
	assert(DirAccess.remove_absolute(result.private_path) == OK)
	menu.start_benchmark(true, false)
	result = await menu.benchmark.completed
	assert(result.stages == 28 and not result.cancelled and menu.settings.values == original_settings)
	assert(result.private_ok and FileAccess.file_exists(result.private_path))
	report = JSON.parse_string(FileAccess.get_file_as_string(result.private_path))
	assert(report.suite == "legacy" and report.results[9].settings.occlusion)
	assert(DirAccess.remove_absolute(result.private_path) == OK)
	# Cancellation must restore the same state and leave a partial report.
	menu.start_benchmark()
	menu.benchmark.cancel_requested = true
	result = await menu.benchmark.completed
	assert(result.cancelled and menu.settings.values == original_settings)
	assert(scene.player.camera.current and menu.panel.visible)
	assert(result.private_ok and FileAccess.file_exists(result.private_path))
	assert(DirAccess.remove_absolute(result.private_path) == OK)
	menu.toggle_menu()
	pause_menu.resume()
	menu.overlay.set_active(false)
	print("Benchmark: 24 geometry, 22 lighting and 28 legacy stages; five profiles, JSON, cancellation and restoration OK.")
	# Avoid leaving test configuration in user storage.
	DirAccess.remove_absolute(menu.settings.config_path)
	print("Debug menu, live resolution, emission intensity, overlay and Back event OK.")
	scene.queue_free()
	await process_frame
	quit()
