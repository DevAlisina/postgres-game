extends Node3D

const TITLES = [
	"01 | Control: no local light",
	"02 | One OmniLight",
	"03 | One SpotLight",
	"04 | Omni: energy 0",
	"05 | Spot: energy 0",
	"06 | Omni: outside camera frustum",
	"07 | Spot: outside camera frustum",
	"08 | Omni: unshaded materials",
	"09 | Spot: unshaded materials",
	"10 | Omni: specular disabled",
	"11 | Spot: specular disabled",
	"12 | Omni: vertex lighting",
	"13 | Spot: vertex lighting",
	"14 | Omni: independent SubViewport",
	"15 | Spot: independent SubViewport"
]
const REPORT_PATH = "user://light-results.json"
var stage := 0
var scene_root: Node
var spinner: MeshInstance3D
var picker: OptionButton
var status: Label
var header: Label
var profile: String
var busy := false
var results: Dictionary = {}
var metadata: Dictionary = {}
var stage_config: Dictionary = {}
var stage_started := 0

func _ready() -> void:
	profile = FileAccess.get_file_as_string("res://profile.txt").strip_edges()
	var vp := get_viewport()
	metadata = {
		"profile": profile, "engine": Engine.get_version_info(),
		"os": OS.get_name(), "os_version": OS.get_version(), "model": OS.get_model_name(),
		"gpu": RenderingServer.get_video_adapter_name(),
		"vendor": RenderingServer.get_video_adapter_vendor(),
		"graphics_api_version": RenderingServer.get_video_adapter_api_version(),
		"renderer": RenderingServer.get_current_rendering_method(),
		"driver": RenderingServer.get_current_rendering_driver_name(),
		"cluster_capacity": ProjectSettings.get_setting("rendering/limits/cluster_builder/max_clustered_elements"),
		"window": str(DisplayServer.window_get_size()),
		"viewport": str(vp.get_visible_rect().size),
		"msaa_2d": vp.msaa_2d, "msaa_3d": vp.msaa_3d,
		"scale_3d": vp.scaling_3d_scale,
		"swapchain_requested": ProjectSettings.get_setting("rendering/rendering_device/vsync/swapchain_image_count"),
		"frame_queue_requested": ProjectSettings.get_setting("rendering/rendering_device/vsync/frame_queue_size")
	}
	if RenderingServer.has_method("get_video_adapter_driver_info"):
		metadata["adapter_driver_info"] = RenderingServer.call("get_video_adapter_driver_info")
	print("LIGHT_DIAG DEVICE ", JSON.stringify(metadata))
	if FileAccess.file_exists(REPORT_PATH):
		var saved = JSON.parse_string(FileAccess.get_file_as_string(REPORT_PATH))
		if saved is Dictionary:
			var previous_device: Dictionary = saved.get("device", {})
			# A window resize on startup must not discard the previous test results.
			if previous_device.get("profile") == profile and previous_device.get("engine") == metadata["engine"] and previous_device.get("renderer") == metadata["renderer"] and previous_device.get("gpu") == metadata["gpu"]:
				results = saved.get("results", {})
	RenderingServer.set_default_clear_color(Color("#182a35"))
	build_ui()
	select_stage(0)
	if DisplayServer.get_name() == "headless":
		for index in range(TITLES.size()):
			select_stage(index)
			await get_tree().process_frame
			assert(is_instance_valid(scene_root))
			assert(is_instance_valid(spinner))
			assert(stage_config.get("number") == index + 1)
		print("LIGHT_DIAG smoke OK (15 stages)")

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
	header = Label.new()
	root.add_child(header)
	header.position = Vector2(12, 42)
	header.add_theme_font_size_override("font_size", 16)
	header.add_theme_color_override("font_shadow_color", Color.BLACK)
	header.add_theme_constant_override("shadow_offset_x", 1)
	header.add_theme_constant_override("shadow_offset_y", 1)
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
	if is_instance_valid(scene_root):
		remove_child(scene_root)
		scene_root.queue_free()
	var world := Node3D.new()
	var sub := index >= 13
	if sub:
		var container := SubViewportContainer.new()
		container.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(container)
		container.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		container.stretch = true
		var viewport := SubViewport.new()
		viewport.own_world_3d = true
		viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		viewport.msaa_3d = get_viewport().msaa_3d
		viewport.scaling_3d_scale = get_viewport().scaling_3d_scale
		container.add_child(viewport)
		viewport.add_child(world)
		scene_root = container
	else:
		add_child(world)
		scene_root = world
	var camera := Camera3D.new()
	world.add_child(camera)
	camera.position = Vector3(3, 2, 5)
	camera.look_at(Vector3.ZERO)
	camera.current = true
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-45, -35, 0)
	sun.shadow_enabled = false
	world.add_child(sun)
	var material := StandardMaterial3D.new()
	material.albedo_color = Color("#ff9a52")
	var ground := StandardMaterial3D.new()
	ground.albedo_color = Color.WHITE
	for mat in [material, ground]:
		if index in [7, 8]:
			mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		elif index in [9, 10]:
			mat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
		elif index in [11, 12]:
			mat.shading_mode = BaseMaterial3D.SHADING_MODE_PER_VERTEX
	spinner = MeshInstance3D.new()
	var cube := BoxMesh.new()
	cube.size = Vector3(1.6, 1.6, 1.6)
	cube.material = material
	spinner.mesh = cube
	world.add_child(spinner)
	var floor_mesh := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(8, 8)
	plane.material = ground
	floor_mesh.mesh = plane
	floor_mesh.position.y = -1.05
	world.add_child(floor_mesh)
	var spot := index > 0 and index % 2 == 0
	var energy := 0.0 if index in [3, 4] else 2.8
	var outside := index in [5, 6]
	stage_config = {
		"number": index + 1, "title": TITLES[index],
		"local_light": "none" if index == 0 else ("spot" if spot else "omni"),
		"energy": energy if index > 0 else null, "range": 10.0, "shadow": false,
		"outside_frustum": outside, "shading_mode": material.shading_mode,
		"specular_mode": material.specular_mode, "subviewport": sub
	}
	if index > 0:
		var lamp: Light3D
		if spot:
			var cone := SpotLight3D.new()
			cone.spot_range = 10.0
			cone.spot_angle = 55.0
			lamp = cone
		else:
			var omni := OmniLight3D.new()
			omni.omni_range = 10.0
			lamp = omni
		lamp.light_color = Color(1.0, 0.55, 0.24)
		lamp.light_energy = energy
		lamp.shadow_enabled = false
		lamp.position = Vector3(3, 1.6, 0) if not outside else camera.position + camera.global_transform.basis.z * 50.0
		world.add_child(lamp)
		if spot:
			lamp.look_at(Vector3.ZERO if not outside else lamp.position + camera.global_transform.basis.z)
	header.text = "%s | %s / %s | %02d" % [profile, metadata["renderer"], metadata["gpu"], index + 1]
	var previous: Dictionary = results.get(str(index + 1), {})
	status.text = "Result: %s | Restart returns to 01" % previous.get("result", "not tested")
	stage_started = Time.get_ticks_msec()
	print("LIGHT_DIAG STAGE ", JSON.stringify(stage_config))

func _process(delta: float) -> void:
	if is_instance_valid(spinner):
		spinner.rotate_y(delta * 0.5)

func record_result(result: String) -> void:
	if busy:
		return
	results[str(stage + 1)] = {
		"result": result, "configuration": stage_config.duplicate(true),
		"fps": Engine.get_frames_per_second(),
		"frame_process_ms": Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0,
		"elapsed_ms": Time.get_ticks_msec() - stage_started
	}
	var file := FileAccess.open(REPORT_PATH, FileAccess.WRITE)
	if file != null:
		file.store_string(JSON.stringify({"device": metadata, "results": results}, "\t"))
		file.close()
	status.text = "Result: " + result
	print("LIGHT_DIAG RESULT ", JSON.stringify(results[str(stage + 1)]))
	capture()

func capture() -> void:
	if busy or DisplayServer.get_name() == "headless":
		return
	busy = true
	var index := stage + 1
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	if img != null and not img.is_empty():
		var path := "user://light-stage-%02d.png" % index
		print("LIGHT_DIAG PNG ", ProjectSettings.globalize_path(path), " result=", img.save_png(path))
	busy = false
