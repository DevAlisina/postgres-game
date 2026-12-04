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
	assert(scene.get_node("StreetReflectionSouth") is ReflectionProbe)
	assert(scene.get_node("StreetReflectionNorth") is ReflectionProbe)
	var surface_count := 0
	for mesh in scene.get_node("Sector07Geometry").get_children():
		for index in range(mesh.mesh.get_surface_count()):
			assert(mesh.mesh.surface_get_format(index) & Mesh.ARRAY_FORMAT_COLOR)
			assert(mesh.get_surface_override_material(index) is ShaderMaterial)
			surface_count += 1
	assert(surface_count > 0)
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
	assert(is_equal_approx(root.scaling_3d_scale, 0.5))
	for light in scene.get_node("DistrictLights").get_children():
		assert(light.shadow_enabled == (light.name in [&"StreetLight_01", &"StreetLight_02"]))
	print("Android Mobile rendering profile OK (headless configuration test).")
	scene.queue_free()
	await process_frame
	quit()
