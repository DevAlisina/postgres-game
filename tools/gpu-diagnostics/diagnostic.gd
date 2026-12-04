extends Node3D

var label: Label
var spinner: MeshInstance3D
var profile: String
var phase := "2D only"

func _ready() -> void:
	profile = FileAccess.get_file_as_string("res://profile.txt").strip_edges()
	var viewport := get_viewport()
	print("GPU_DIAG profile=", profile, " renderer=", RenderingServer.get_current_rendering_method(),
		" driver=", RenderingServer.get_current_rendering_driver_name(),
		" GPU=", RenderingServer.get_video_adapter_name(),
		" API=", RenderingServer.get_video_adapter_api_version(),
		" surface=", DisplayServer.window_get_size(), " viewport=", viewport.get_visible_rect().size,
		" msaa2d=", viewport.msaa_2d, " msaa3d=", viewport.msaa_3d,
		" scale=", viewport.scaling_3d_scale,
		" swappy=", ProjectSettings.get_setting("display/window/frame_pacing/android/enable_frame_pacing"),
		" swapchain_requested=", ProjectSettings.get_setting("rendering/rendering_device/vsync/swapchain_image_count"))
	RenderingServer.set_default_clear_color(Color("#182a35"))
	var canvas := CanvasLayer.new()
	add_child(canvas)
	var root := Control.new()
	canvas.add_child(root)
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for i in range(4):
		var stripe := ColorRect.new()
		root.add_child(stripe)
		stripe.anchor_left = float(i) / 4.0
		stripe.anchor_right = float(i + 1) / 4.0
		stripe.anchor_top = 0.0
		stripe.anchor_bottom = 0.12
		stripe.color = [Color.RED, Color.GREEN, Color.BLUE, Color.WHITE][i]
	var overlay := ColorRect.new()
	root.add_child(overlay)
	overlay.anchor_right = 0.43
	overlay.anchor_bottom = 0.43
	overlay.anchor_left = 0.04
	overlay.anchor_top = 0.22
	overlay.color = Color(0.1, 0.9, 0.8, 0.55)
	label = Label.new()
	root.add_child(label)
	label.position = Vector2(16, 100)
	label.add_theme_font_size_override("font_size", 22)
	update_label()
	# Headless CI checks both scene paths, without trying GPU readback.
	if DisplayServer.get_name() == "headless":
		build_3d()
		print("GPU_DIAG headless scene OK")
		return
	await get_tree().create_timer(4.0).timeout
	await capture("2d")
	build_3d()
	phase = "2D + 3D"
	update_label()
	await get_tree().create_timer(4.0).timeout
	await capture("3d")
	phase = "2D + 3D (capture complete)"
	update_label()

func update_label() -> void:
	label.text = "%s\n%s\n%s / %s" % [profile, phase,
		RenderingServer.get_current_rendering_method(), RenderingServer.get_video_adapter_name()]

func build_3d() -> void:
	var camera := Camera3D.new()
	add_child(camera)
	camera.position = Vector3(3, 2, 5)
	camera.look_at(Vector3.ZERO)
	camera.current = true
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-45, -35, 0)
	add_child(light)
	spinner = MeshInstance3D.new()
	var cube := BoxMesh.new()
	cube.size = Vector3(1.6, 1.6, 1.6)
	var material := StandardMaterial3D.new()
	material.albedo_color = Color("#ff9a52")
	cube.material = material
	spinner.mesh = cube
	add_child(spinner)
	var floor_mesh := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(8, 8)
	floor_mesh.mesh = plane
	floor_mesh.position.y = -1.05
	add_child(floor_mesh)

func _process(delta: float) -> void:
	if is_instance_valid(spinner):
		spinner.rotate_y(delta * 0.5)

func capture(stage: String) -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	if img == null or img.is_empty():
		push_warning("GPU_DIAG empty capture: " + stage)
		return
	var path := "user://gpu-" + stage + ".png"
	var error := img.save_png(path)
	print("GPU_DIAG capture=", ProjectSettings.globalize_path(path), " result=", error, " size=", img.get_size())
