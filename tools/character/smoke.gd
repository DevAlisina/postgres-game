extends SceneTree
## Test actual imported skins (not separate animation mockups) and player control.
const Player = preload("res://game/player.gd")
const Settings = preload("res://game/debug/render_settings.gd")

func _initialize() -> void:
	call_deferred("verify")

func tick(count: int) -> void:
	for i in range(count):
		await physics_frame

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
	var avatar = player.avatar
	assert(avatar.skeleton.get_bone_count() == 52)
	var counts := [17522, 35247, 68434]
	for tier in range(3):
		player.set_character_quality(tier)
		assert(avatar.quality == tier and avatar.get_child_count() == 1)
		assert(avatar.skeleton.get_bone_count() == 52)
		var triangles := 0
		for mesh in [avatar.body_mesh, avatar.head_mesh]:
			assert(mesh.skin != null and mesh.mesh.get_surface_count() == 1)
			triangles += mesh.mesh.surface_get_array_index_len(0) / 3
		assert(triangles == counts[tier])
		assert(avatar.head_mesh.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY)
		for clip in ["Idle", "Walk", "Run", "Reach"]:
			assert(avatar.animator.has_animation(clip))
			assert(avatar.animator.get_animation(clip).get_track_count() > 20)
		var material := avatar.body_mesh.mesh.surface_get_material(0) as StandardMaterial3D
		assert(material.albedo_texture != null and material.roughness_texture != null)
		assert(material.albedo_texture.get_width() == [1024, 2048, 4096][tier])
		var image := material.albedo_texture.get_image()
		assert(image.has_mipmaps() and image.is_compressed())
	print("Three V08 quality tiers: exact triangle counts, textures, 52 bones, 4 clips and two surfaces verified.")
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
			var screen := player.camera.unproject_position(wrist)
			if not player.camera.is_position_behind(wrist) and root.get_visible_rect().has_point(screen):
				visible[side] = true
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
