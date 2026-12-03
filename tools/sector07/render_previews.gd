extends SceneTree

# Run with a real rendering backend (Xvfb + Vulkan on CI), not --headless.
func _initialize() -> void:
	call_deferred("capture")

func fail(message: String) -> void:
	push_error(message)
	quit(1)

func capture() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 3:
		fail("Expected arguments: views.json output_directory renderer")
		return
	var renderer := RenderingServer.get_current_rendering_method()
	var driver := RenderingServer.get_current_rendering_driver_name()
	if DisplayServer.get_name() == "headless" or renderer != args[2] or driver != "vulkan":
		fail("Unexpected rendering backend: %s / %s" % [renderer, driver])
		return

	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(args[0]))
	if not parsed is Array or parsed.is_empty() or parsed.size() > 12:
		fail("Views must be a JSON array with 1–12 camera definitions")
		return
	var names: Dictionary = {}
	for view in parsed:
		if not view is Dictionary:
			fail("Each view must be an object")
			return
		var label: String = str(view.get("name", ""))
		if label.is_empty() or label.length() > 64 or not label.is_valid_filename() or names.has(label):
			fail("Camera names must be unique, nonempty filenames")
			return
		names[label] = true
		for key in ["x", "y", "z", "yaw", "pitch", "fov"]:
			if not view.has(key) or not (view[key] is float or view[key] is int) or not is_finite(float(view[key])):
				fail("Missing or invalid camera field: " + key)
				return
		if absf(view.pitch) >= 90 or view.fov < 10 or view.fov > 120:
			fail("Pitch must be between -90 and 90; FOV between 10 and 120")
			return

	var output := args[1]
	if DirAccess.make_dir_recursive_absolute(output) != OK:
		fail("Cannot create output directory: " + output)
		return

	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	var district: Node3D = load("res://game/sector07/district.tscn").instantiate()
	root.add_child(district)
	# Keep the runtime wet materials and real environment, but hide gameplay actors and HUD.
	for child in district.get_children():
		if child is CanvasLayer:
			child.hide()
		elif child is AudioStreamPlayer:
			child.stop()
	district.player.process_mode = Node.PROCESS_MODE_DISABLED
	district.player.hide()
	var camera := Camera3D.new()
	camera.near = 0.055
	root.add_child(camera)
	camera.make_current()
	var manifest := {
		"godot": Engine.get_version_info().string,
		"renderer": renderer,
		"driver": driver,
		"adapter": RenderingServer.get_video_adapter_name(),
		"views": []
	}
	for view in parsed:
		camera.position = Vector3(view.x, view.y, view.z)
		camera.rotation_degrees = Vector3(view.pitch, view.yaw, 0)
		camera.fov = view.fov
		camera.reset_physics_interpolation()
		# Allow sky, shadows, temporal fog and post-processing to settle.
		for frame in range(16):
			await RenderingServer.frame_post_draw
		var image := root.get_texture().get_image()
		if image == null or image.is_empty() or image.get_size() != root.size or image.is_invisible():
			fail("Empty or incorrectly sized render: " + str(view.name))
			return
		# Detect blank/uniform buffers as well as missing images.
		var sample := image.duplicate() as Image
		sample.resize(16, 16, Image.INTERPOLATE_BILINEAR)
		var first := sample.get_pixel(0, 0)
		var varied := false
		for pixel_y in range(16):
			for pixel_x in range(16):
				if not sample.get_pixel(pixel_x, pixel_y).is_equal_approx(first):
					varied = true
		if not varied:
			fail("Uniform render: " + str(view.name))
			return
		var filename := str(view.name) + ".png"
		var result := image.save_png(output.path_join(filename))
		if result != OK:
			fail("Cannot save " + filename + ": " + error_string(result))
			return
		var entry: Dictionary = view.duplicate()
		entry["file"] = filename
		entry["width"] = image.get_width()
		entry["height"] = image.get_height()
		manifest.views.append(entry)
		print("Captured ", filename, " at ", camera.position, " / ", camera.rotation_degrees)
	var file := FileAccess.open(output.path_join("manifest.json"), FileAccess.WRITE)
	if file == null:
		fail("Cannot write manifest")
		return
	file.store_string(JSON.stringify(manifest, "  ") + "\n")
	file.close()
	quit()
