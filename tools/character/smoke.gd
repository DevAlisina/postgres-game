extends SceneTree
## Test actual imported skins (not separate animation mockups) and player control.
const Player = preload("res://game/player.gd")
const Settings = preload("res://game/debug/render_settings.gd")

func _initialize() -> void:
	call_deferred("verify")

func tick(count: int) -> void:
	for i in range(count):
		await physics_frame

# CPU skinning of the actual imported body: detect near-plane intersections
# rather than relying on draw calls or on the unposed mesh AABB.
func check_eye_clearance(player: CharacterBody3D) -> void:
	var avatar = player.avatar
	var mesh: MeshInstance3D = avatar.body_mesh
	var arrays := mesh.mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
	var transforms: Array[Transform3D] = []
	var skeleton: Skeleton3D = avatar.skeleton
	skeleton.force_update_all_bone_transforms()
	for i in range(mesh.skin.get_bind_count()):
		var bone := mesh.skin.get_bind_bone(i)
		if bone < 0:
			bone = skeleton.find_bone(mesh.skin.get_bind_name(i))
		transforms.append(player.global_transform.affine_inverse() * skeleton.global_transform * skeleton.get_bone_global_pose(bone) * mesh.skin.get_bind_pose(i))
	var stride := bones.size() / vertices.size()
	var posed := PackedVector3Array()
	posed.resize(vertices.size())
	for i in range(vertices.size()):
		var point := Vector3.ZERO
		for j in range(stride):
			var index := i * stride + j
			if weights[index] > 0.0:
				point += (transforms[bones[index]] * vertices[i]) * weights[index]
		posed[i] = point
	for pitch in [0.0, -45.0, -70.0, -83.0]:
		var basis := Basis(Vector3.RIGHT, deg_to_rad(pitch))
		var start: Vector3 = player.camera.position
		# Central sightline plus samples inside the handset frustum. The center
		# needs greater clearance; off-axis limbs may legitimately be closer.
		for x in [-0.65, 0.0, 0.65]:
			for y in [-0.28, 0.0, 0.28]:
				var distance := 0.14 if x == 0.0 and y == 0.0 else 0.08
				var end := start + basis * Vector3(x, y, -1).normalized() * distance
				for j in range(0, indices.size(), 3):
					var hit: Variant = Geometry3D.segment_intersects_triangle(start, end, posed[indices[j]], posed[indices[j+1]], posed[indices[j+2]])
					assert(hit == null, "Body clips eye ray at pitch " + str(pitch))

func verify() -> void:
	var floor_body := StaticBody3D.new()
	var floor_shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(200, 1, 200)
	floor_shape.shape = box
	floor_body.position.y = -0.5
	floor_body.add_child(floor_shape)
	root.add_child(floor_body)
	var player := Player.new()
	root.add_child(player)
	await tick(8)
	assert(player.is_on_floor())
	assert(player.camera.keep_aspect == Camera3D.KEEP_WIDTH)
	assert(is_equal_approx(player.camera.fov, Player.BASE_FOV))
	assert(is_equal_approx(player.camera.position.z, -Player.EYE_FORWARD))
	var avatar = player.avatar
	assert(avatar.skeleton.get_bone_count() == 52)
	var counts := [17522, 35247, 68434]
	for tier in range(3):
		var previous_model: Node3D = avatar.model
		var previous_quality: int = avatar.quality
		player.set_character_quality(tier)
		assert(avatar.quality == tier, "Incorrect character quality tier")
		# The avatar owns one active model and a persistent auxiliary node.
		assert(is_instance_valid(avatar.model) and avatar.model.get_parent() == avatar)
		assert(avatar.get_child_count() == 2, "Unexpected avatar children after changing quality")
		if previous_quality != tier:
			assert(not is_instance_valid(previous_model), "Previous character model was not freed")
		assert(avatar.skeleton.get_bone_count() == 52)
		var triangles := 0
		for mesh in [avatar.body_mesh, avatar.head_mesh]:
			assert(mesh.skin != null and mesh.mesh.get_surface_count() == 1)
			triangles += mesh.mesh.surface_get_array_index_len(0) / 3
		assert(triangles == counts[tier])
		assert(avatar.head_mesh.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY)
		assert(avatar.body_mesh.material_override == avatar.fast_material)
		avatar.set_fast_lighting(false)
		assert(avatar.body_mesh.material_override == null)
		avatar.set_fast_lighting(true)
		check_eye_clearance(player)
		for clip in ["Idle", "Walk", "Run", "Reach"]:
			assert(avatar.animator.has_animation(clip))
			assert(avatar.animator.get_animation(clip).get_track_count() > 20)
		var material := avatar.body_mesh.mesh.surface_get_material(0) as StandardMaterial3D
		assert(material.albedo_texture != null and material.roughness_texture != null)
		assert(material.albedo_texture.get_width() == [1024, 2048, 4096][tier])
		var image := material.albedo_texture.get_image()
		assert(image.has_mipmaps() and image.is_compressed())
	print("Three V08 quality tiers: counts, textures, 52 bones, 4 clips, material A/B and eye clearance verified.")
	player.set_character_quality(0)
	player.stick_offset = Vector2(0, -Player.STICK_RADIUS * 0.55)
	await tick(50)
	assert(not player.sprinting and avatar.active_clip == "Walk" and player.position.z < -0.1)
	player.stick_offset = Vector2(0, -Player.STICK_RADIUS * 0.99)
	await tick(50)
	assert(player.sprinting and avatar.active_clip == "Run")
	assert(player.get_real_velocity().z < -3.0)
	# A run cycle must show each actual animated wrist in the forward first-person
	# frustum at least once. Keep the player's natural horizontal look direction.
	var visible := [false, false]
	for i in range(60):
		await tick(1)
		for side in range(2):
			var index: int = avatar.skeleton.find_bone("Hand." + ["L", "R"][side])
			var wrist: Vector3 = avatar.skeleton.to_global(avatar.skeleton.get_bone_global_pose(index).origin)
			# Evaluate the actual handset aspect independently of the headless window.
			var point := player.camera.to_local(wrist)
			var tangent := tan(deg_to_rad(player.camera.fov * 0.5))
			if point.z < -player.camera.near and absf(point.x / point.z) <= tangent and absf(point.y / point.z) <= tangent / (2201.0 / 960.0):
				visible[side] = true
	check_eye_clearance(player)
	assert(visible == [true, true], "Both hands must enter the sprint view: " + str(visible))
	player.stick_offset = Vector2(0, -Player.STICK_RADIUS * 0.80)
	await tick(3)
	assert(player.sprinting, "Sprint hysteresis must retain mode")
	player.stick_offset = Vector2(0, -Player.STICK_RADIUS * 0.67)
	await tick(40)
	assert(not player.sprinting and avatar.active_clip == "Walk")
	player.stick_offset = Vector2(0, Player.STICK_RADIUS)
	await tick(55)
	assert(not player.sprinting and avatar.active_clip == "Walk" and avatar.playback_rate < 0)
	assert(player.get_real_velocity().z > 0.5)
	player.stick_offset = Vector2(Player.STICK_RADIUS, 0)
	await tick(40)
	assert(not player.sprinting)
	player.stick_offset = Vector2.ZERO
	await tick(40)
	assert(not player.sprinting and avatar.active_clip == "Idle")
	assert(player.wants_sprint(Vector2.ZERO, Vector2(0, -1), true))
	assert(not player.wants_sprint(Vector2.ZERO, Vector2(0, 1), true))
	assert(not player.wants_sprint(Vector2.ZERO, Vector2(1, 0), true))
	avatar.reach_for(floor_body)
	assert(avatar.active_clip == "Reach")
	await tick(90)
	assert(avatar.active_clip == "Idle")
	print("Analog walking, forward sprint, both visible wrists, hysteresis, reverse walking, side input, stop and door gesture verified.")
	player.queue_free()
	floor_body.queue_free()
	await process_frame
	quit()
