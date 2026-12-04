extends Node3D

const TITLES = [
	"00 | 2D only", "01 | Basic 3D", "02 | Raw albedo (RGBA)",
	"03 | Compressed albedo", "04 | Normal map", "05 | PBR metallic / roughness",
	"06 | Emission", "07 | Real wet street shader", "08 | Distance / height fog",
	"09 | Directional shadows", "10 | 16 omni lights", "11 | City sky + environment",
	"12 | City geometry, plain material", "13 | City imported materials",
	"14 | City safe environment + lights", "15 | City safe + wet shader",
	"16 | City safe + joystick draw test",
	"17 | 1 omni light", "18 | 2 omni lights", "19 | 4 omni lights",
	"20 | 8 omni lights", "21 | 16 omni lights, short range",
	"22 | 1 spot light", "23 | 16 spot lights",
	"24 | 16 omni, MSAA off (2D + 3D)",
	"25 | 16 omni, MSAA 2D off", "26 | 16 omni, MSAA 3D off",
	"27 | 16 omni, 3D scale 100%", "28 | City safe, no local lights",
	"29 | City safe + wet, no local lights", "30 | City safe, 1 local light",
	"31 | City safe, 4 local lights", "32 | City safe + wet + HUD, no local lights",
	"33 | 16 omni lights, low energy"
]
var stage := 0
var world: Node3D
var spinner: MeshInstance3D
var label: Label
var picker: OptionButton
var status: Label
var profile: String
var results: Dictionary = {}
var busy := false
var baseline_msaa_2d: Viewport.MSAA
var baseline_msaa_3d: Viewport.MSAA
var baseline_scale: float
var report_path := "user://gpu-results-v2.json"

func _ready() -> void:
	profile = FileAccess.get_file_as_string("res://profile.txt").strip_edges()
	var vp := get_viewport()
	baseline_msaa_2d = vp.msaa_2d
	baseline_msaa_3d = vp.msaa_3d
	baseline_scale = vp.scaling_3d_scale
	print("GPU_DIAG profile=", profile, " renderer=", RenderingServer.get_current_rendering_method(),
		" driver=", RenderingServer.get_current_rendering_driver_name(), " GPU=", RenderingServer.get_video_adapter_name(),
		" API=", RenderingServer.get_video_adapter_api_version(), " surface=", DisplayServer.window_get_size(),
		" viewport=", vp.get_visible_rect().size, " msaa2d=", vp.msaa_2d, " msaa3d=", vp.msaa_3d,
		" scale=", vp.scaling_3d_scale, " swappy=", ProjectSettings.get_setting("display/window/frame_pacing/android/enable_frame_pacing"),
		" swapchain_requested=", ProjectSettings.get_setting("rendering/rendering_device/vsync/swapchain_image_count"))
	if FileAccess.file_exists(report_path):
		var saved = JSON.parse_string(FileAccess.get_file_as_string(report_path))
		if saved is Dictionary and saved.get("profile") == profile:
			results = saved.get("results", {})
	RenderingServer.set_default_clear_color(Color("#182a35"))
	build_ui()
	select_stage(0)
	if DisplayServer.get_name() == "headless":
		assert(ProjectSettings.get_setting("rendering/textures/vram_compression/import_etc2_astc"))
		for i in range(TITLES.size()):
			select_stage(i)
			await get_tree().process_frame
			assert(world != null)
		print("GPU_DIAG headless scene OK (all ", TITLES.size(), " stages)")

func build_ui() -> void:
	var canvas := CanvasLayer.new()
	add_child(canvas)
	var root := Control.new()
	canvas.add_child(root)
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for i in range(4):
		var stripe := ColorRect.new()
		root.add_child(stripe)
		stripe.anchor_left = float(i) / 4.0
		stripe.anchor_right = float(i + 1) / 4.0
		stripe.anchor_bottom = 0.07
		stripe.mouse_filter = Control.MOUSE_FILTER_IGNORE
		stripe.color = [Color.RED, Color.GREEN, Color.BLUE, Color.WHITE][i]
	var overlay := ColorRect.new()
	root.add_child(overlay)
	overlay.anchor_left = 0.02
	overlay.anchor_top = 0.09
	overlay.anchor_right = 0.55
	overlay.anchor_bottom = 0.18
	overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.color = Color(0.1, 0.9, 0.8, 0.55)
	label = Label.new()
	root.add_child(label)
	label.position = Vector2(20, 46)
	label.add_theme_font_size_override("font_size", 18)
	var panel := PanelContainer.new()
	root.add_child(panel)
	panel.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	panel.offset_top = -124
	var box := VBoxContainer.new()
	panel.add_child(box)
	picker = OptionButton.new()
	picker.custom_minimum_size.y = 38
	box.add_child(picker)
	for title in TITLES:
		picker.add_item(title)
	picker.item_selected.connect(select_stage)
	var row := HBoxContainer.new()
	box.add_child(row)
	add_button(row, "Reset", func(): select_stage(0))
	add_button(row, "Prev", func(): select_stage(maxi(0, stage - 1)))
	add_button(row, "Next", func(): select_stage(mini(TITLES.size() - 1, stage + 1)))
	add_button(row, "OK", func(): record_result("OK"))
	add_button(row, "BAD", func(): record_result("BAD"))
	add_button(row, "PNG", func(): capture())
	status = Label.new()
	box.add_child(status)

func add_button(row: HBoxContainer, title: String, action: Callable) -> void:
	var button := Button.new()
	button.text = title
	button.custom_minimum_size.y = 42
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.pressed.connect(action)
	row.add_child(button)

func select_stage(index: int) -> void:
	if busy:
		picker.select(stage)
		return
	stage = index
	picker.select(index)
	if is_instance_valid(world):
		remove_child(world)
		world.queue_free()
	spinner = null
	world = Node3D.new()
	add_child(world)
	print("GPU_DIAG stage START ", TITLES[index])
	var vp := get_viewport()
	# Restore the launch profile before every comparison, including Reset.
	vp.msaa_2d = Viewport.MSAA_DISABLED if index in [24, 25] else baseline_msaa_2d
	vp.msaa_3d = Viewport.MSAA_DISABLED if index in [24, 26] else baseline_msaa_3d
	vp.scaling_3d_scale = 1.0 if index == 27 else baseline_scale
	if (index >= 12 and index <= 16) or (index >= 28 and index <= 32):
		build_city(index)
	elif index > 0:
		build_sample(index)
	label.text = "%s | %s / %s | %02d" % [profile, RenderingServer.get_current_rendering_method(), RenderingServer.get_video_adapter_name(), index]
	print("GPU_DIAG viewport stage=", index, " msaa2d=", vp.msaa_2d, " msaa3d=", vp.msaa_3d, " scale=", vp.scaling_3d_scale)
	status.text = "Result: %s  |  Mark OK or BAD; restart returns to 00" % results.get(str(index), "not tested")
	print("GPU_DIAG stage READY ", index)

func build_sample(index: int) -> void:
	var camera := Camera3D.new()
	world.add_child(camera)
	camera.position = Vector3(3, 2, 5)
	camera.look_at(Vector3.ZERO)
	camera.current = true
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-45, -35, 0)
	sun.shadow_enabled = index == 9
	world.add_child(sun)
	var material := StandardMaterial3D.new()
	material.albedo_color = Color("#ff9a52")
	if index == 2:
		var image := Image.new()
		var error := image.load_png_from_buffer(FileAccess.get_file_as_bytes("res://albedo.bin"))
		assert(error == OK)
		if error != OK:
			push_error("GPU_DIAG could not load raw texture")
			return
		image.convert(Image.FORMAT_RGBA8)
		image.generate_mipmaps()
		material.albedo_texture = ImageTexture.create_from_image(image)
	elif index >= 3 and index <= 7:
		material.albedo_texture = load("res://albedo.png")
	if index >= 4 and index <= 7:
		material.normal_enabled = true
		material.normal_texture = load("res://normal.png")
	if index >= 5 and index <= 7:
		material.metallic = 0.8
		material.roughness = 0.8
		material.metallic_texture = load("res://orm.png")
		material.metallic_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_BLUE
		material.roughness_texture = material.metallic_texture
		material.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
	if index == 6:
		material.emission_enabled = true
		material.emission = Color(0.1, 0.9, 0.8)
		material.emission_energy_multiplier = 2.0
	spinner = MeshInstance3D.new()
	var cube := BoxMesh.new()
	cube.size = Vector3(1.6, 1.6, 1.6)
	cube.material = material
	spinner.mesh = cube
	world.add_child(spinner)
	var floor_mesh := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(8, 8)
	floor_mesh.mesh = plane
	floor_mesh.position.y = -1.05
	world.add_child(floor_mesh)
	if index == 7:
		floor_mesh.material_override = wet_material(material)
	if index == 8:
		var env := WorldEnvironment.new()
		env.environment = Environment.new()
		env.environment.fog_enabled = true
		env.environment.fog_density = 0.07
		env.environment.fog_height = 1.0
		env.environment.fog_height_density = 0.08
		world.add_child(env)
	# Stage 10 is the unchanged 16-light reproduction; new stages use
	# the same ring, colors, energy and range unless testing that variable.
	match index:
		10, 24, 25, 26, 27:
			add_sample_lights(16)
		17:
			add_sample_lights(1)
		18:
			add_sample_lights(2)
		19:
			add_sample_lights(4)
		20:
			add_sample_lights(8)
		21:
			add_sample_lights(16, false, 2.5)
		22:
			add_sample_lights(1, true)
		23:
			add_sample_lights(16, true)
		33:
			add_sample_lights(16, false, 10.0, 0.25)
	if index == 11:
		var env := (load("res://game/sector07/environment.tscn") as PackedScene).instantiate() as WorldEnvironment
		safe_environment(env.environment)
		world.add_child(env)

func add_sample_lights(count: int, spot: bool = false, radius: float = 10.0, energy: float = 2.8) -> void:
	for i in range(count):
		var angle := i * TAU / float(count)
		var lamp: Light3D
		if spot:
			var cone := SpotLight3D.new()
			cone.spot_range = radius
			cone.spot_angle = 55.0
			lamp = cone
		else:
			var omni := OmniLight3D.new()
			omni.omni_range = radius
			lamp = omni
		lamp.position = Vector3(cos(angle) * 3.0, 1.6, sin(angle) * 3.0)
		lamp.light_color = Color(0.15, 0.85, 1.0) if i % 2 else Color(1.0, 0.55, 0.24)
		lamp.light_energy = energy
		lamp.shadow_enabled = false
		world.add_child(lamp)
		if spot:
			lamp.look_at(Vector3.ZERO)
	print("GPU_DIAG sample lights count=", count, " spot=", spot, " range=", radius, " energy=", energy)

func safe_environment(env: Environment) -> void:
	env.volumetric_fog_enabled = false
	env.ssr_enabled = false
	env.ssao_enabled = false
	env.ssil_enabled = false
	env.sdfgi_enabled = false
	env.glow_enabled = false

func wet_material(original: StandardMaterial3D) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = load("res://game/sector07/wet_surface.gdshader")
	material.set_shader_parameter("albedo_texture", original.albedo_texture)
	material.set_shader_parameter("normal_texture", original.normal_texture)
	return material

func override_meshes(node: Node, plain: Material, wet: bool) -> void:
	if node is MeshInstance3D:
		var mesh := node as MeshInstance3D
		if plain != null:
			mesh.material_override = plain
		elif wet:
			for i in range(mesh.mesh.get_surface_count()):
				var mat := mesh.mesh.surface_get_material(i) as StandardMaterial3D
				if mat != null and ("asphalt_wet" in mat.resource_name.to_lower() or "paving_wet" in mat.resource_name.to_lower()):
					mesh.set_surface_override_material(i, wet_material(mat))
	for child in node.get_children():
		override_meshes(child, plain, wet)

func build_city(index: int) -> void:
	var city := (load("res://game/sector07/district.tscn") as PackedScene).instantiate()
	var env := city.get_node("NightAtmosphere") as WorldEnvironment
	var lights := city.get_node("DistrictLights")
	var moon := city.get_node("SoftMoonlight") as DirectionalLight3D
	if index <= 13:
		env.free()
		lights.free()
		moon.light_energy = 1.0
		moon.light_color = Color.WHITE
		moon.shadow_enabled = false
	else:
		safe_environment(env.environment)
		var local_limit := -1
		match index:
			28, 29, 32:
				local_limit = 0
			30:
				local_limit = 1
			31:
				local_limit = 4
		var local_lights: Array[Light3D] = []
		for light in lights.get_children():
			if light is Light3D:
				light.shadow_enabled = false
				local_lights.append(light)
		# Prefer lamps closest to the diagnostic camera for limited-light tests.
		local_lights.sort_custom(func(a: Light3D, b: Light3D) -> bool:
			return a.position.distance_squared_to(Vector3(0.6, 1.75, 22.4)) < b.position.distance_squared_to(Vector3(0.6, 1.75, 22.4)))
		if local_limit >= 0:
			for i in range(local_limit, local_lights.size()):
				local_lights[i].free()
		print("GPU_DIAG city local lights=", lights.get_child_count())
		moon.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
		moon.directional_shadow_max_distance = 32.0
		moon.light_angular_distance = 0.0
	var geometry := city.get_node("Sector07Geometry")
	if index == 12:
		var plain := StandardMaterial3D.new()
		plain.albedo_color = Color(0.7, 0.7, 0.7)
		override_meshes(geometry, plain, false)
	elif index in [15, 16, 29, 32]:
		override_meshes(geometry, null, true)
	world.add_child(city)
	var camera := Camera3D.new()
	world.add_child(camera)
	camera.position = Vector3(0.6, 1.75, 22.4)
	camera.rotation.y = 0.025
	camera.current = true
	if index in [16, 32]:
		var canvas := CanvasLayer.new()
		world.add_child(canvas)
		var hud := Control.new()
		canvas.add_child(hud)
		hud.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hud.draw.connect(func():
			var center := hud.size * 0.5
			var stick := Vector2(105, hud.size.y * 0.64)
			hud.draw_circle(center, 2.0, Color(1, 1, 1, 0.8), true, -1.0, true)
			hud.draw_circle(stick, 62.0, Color(0.04, 0.08, 0.1, 0.62), true, -1.0, true)
			hud.draw_arc(stick, 62.0, 0, TAU, 48, Color(1, 1, 1, 0.55), 2.0, true)
			hud.draw_circle(stick + Vector2(12, -20), 20.0, Color(1, 1, 1, 0.64), true, -1.0, true))
		hud.queue_redraw()

func _process(delta: float) -> void:
	if is_instance_valid(spinner):
		spinner.rotate_y(delta * 0.5)

func record_result(result: String) -> void:
	if busy:
		return
	results[str(stage)] = result
	var file := FileAccess.open(report_path, FileAccess.WRITE)
	if file != null:
		file.store_string(JSON.stringify({"profile": profile, "results": results}, "\t"))
	status.text = "Result: " + result
	print("GPU_DIAG RESULT ", stage, " ", result, " all=", JSON.stringify(results))
	capture()

func capture() -> void:
	if busy or DisplayServer.get_name() == "headless":
		return
	busy = true
	var index := stage
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	if img != null and not img.is_empty():
		var path := "user://gpu-stage-%02d.png" % index
		var error := img.save_png(path)
		print("GPU_DIAG capture=", ProjectSettings.globalize_path(path), " result=", error, " size=", img.get_size())
	busy = false
