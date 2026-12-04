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
	var surface_count := 0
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
			assert(mesh.get_surface_override_material(index).shader == scene.OptimizedSurface)
			surface_count += 1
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
	menu.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	assert(menu.opened and paused and menu.panel.visible)
	for profile in menu.settings.PROFILES:
		menu.settings.select_profile(profile)
		menu.settings.apply(scene)
		assert(menu.settings.current_profile() == profile)
		assert(root.scaling_3d_scale == menu.settings.values.scale)
		assert(scene.get_node("DistrictLights").get_children().filter(func(n): return n.visible).size() == menu.settings.values.dynamic_lights)
	menu.settings.select_profile("medium")
	menu.settings.apply(scene)
	menu.change("scale", 0.75)
	assert(is_equal_approx(root.scaling_3d_scale, 0.75))
	menu.change("emissive_spill", 0.0)
	for mat in scene.baked_materials.values() + scene.wet_materials.values():
		assert(is_zero_approx(mat.get_shader_parameter("emissive_spill_strength")))
	menu.settings.values = menu.settings.DEFAULTS.duplicate()
	menu.settings.apply(scene)
	menu.change("overlay", true)
	menu.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	assert(not menu.opened and not paused and menu.overlay.visible)
	await create_timer(0.5).timeout
	assert(not menu.overlay.stats.text.is_empty())
	menu.overlay.set_active(false)
	# Exercise the entire benchmark at accelerated timings, including JSON and restore.
	menu.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	menu.change("scale", 0.8)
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
	assert(result.stages == 22 and not result.cancelled)
	assert(FileAccess.file_exists(result.location))
	var report: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(result.location))
	assert(report.results.size() == 22 and not report.cancelled)
	assert(report.results[0].legacy_lighting)
	assert(not report.results[1].legacy_lighting)
	assert(report.results[6].settings.scale == 0.5)
	assert(report.results[7].settings.scale == 0.75)
	assert(not scene.legacy_lighting)
	assert(not scene.get_node("StreetReflectionSouth").visible)
	for entry in report.results:
		assert(entry.complete and entry.frame_ms.count > 0)
	DirAccess.remove_absolute(result.location)
	# Cancellation must restore the same state and leave a partial report.
	menu.start_benchmark()
	menu.benchmark.cancel_requested = true
	result = await menu.benchmark.completed
	assert(result.cancelled and menu.settings.values == original_settings)
	assert(scene.player.camera.current and menu.panel.visible)
	DirAccess.remove_absolute(result.location)
	menu.toggle_menu()
	menu.overlay.set_active(false)
	print("Benchmark: 22 comparison stages, all five profiles, JSON report, cancellation and restoration OK.")
	# Avoid leaving test configuration in user storage.
	DirAccess.remove_absolute(menu.settings.config_path)
	print("Debug menu, live resolution, emission intensity, overlay and Back event OK.")
	scene.queue_free()
	await process_frame
	quit()
