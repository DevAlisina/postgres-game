extends SceneTree
# Render a single front-facing portrait using the production Explorer scene.
const Explorer = preload("res://game/character/explorer.gd")
const EquipmentPreview = preload("res://game/equipment/equipment_preview.gd")

func _initialize() -> void:
	call_deferred("capture")

func fail(message: String) -> void:
	push_error(message)
	quit(1)

func capture() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 1:
		fail("Expected output PNG path")
		return
	if DisplayServer.get_name() == "headless":
		fail("A rendered display is required")
		return
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	var stage := Node3D.new()
	root.add_child(stage)
	var avatar := Explorer.new()
	stage.add_child(avatar)
	avatar.set_fast_lighting(false)
	avatar.head_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	var camera := Camera3D.new()
	stage.add_child(camera)
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 2.12
	camera.position = Vector3(0, 0.91, -4)
	camera.look_at(Vector3(0, 0.91, 0))
	camera.make_current()
	var equipment := EquipmentPreview.new()
	stage.add_child(equipment)
	equipment.setup(avatar.equipment_anchor, camera)

	var world := WorldEnvironment.new()
	world.environment = Environment.new()
	world.environment.background_mode = Environment.BG_COLOR
	world.environment.background_color = Color("#27313a")
	world.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	world.environment.ambient_light_color = Color("#c6d4e4")
	world.environment.ambient_light_energy = 0.8
	stage.add_child(world)
	var key := DirectionalLight3D.new()
	stage.add_child(key)
	key.rotation_degrees = Vector3(-35, 155, 0)
	key.light_energy = 1.5
	var fill := DirectionalLight3D.new()
	stage.add_child(fill)
	fill.rotation_degrees = Vector3(-15, -140, 0)
	fill.light_energy = 0.45

	avatar.animator.seek(0.0, true)
	avatar.animator.pause()
	# Wait for both physics-driven modifiers and the real rendering backend.
	for frame in range(8):
		await physics_frame
	for frame in range(12):
		await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	if image == null or image.is_empty() or image.is_invisible():
		fail("Empty render")
		return
	var sample := image.duplicate() as Image
	sample.resize(16, 16, Image.INTERPOLATE_BILINEAR)
	var first := sample.get_pixel(0, 0)
	var varied := false
	for y in range(16):
		for x in range(16):
			if not sample.get_pixel(x, y).is_equal_approx(first):
				varied = true
	if not varied:
		fail("Uniform render")
		return
	if image.save_png(args[0]) != OK:
		fail("Unable to save idle PNG")
		return
	print("Captured ", args[0], " ", image.get_size())
	quit()
