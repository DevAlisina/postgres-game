extends SceneTree
const TEST_PORT := 24671

func _initialize() -> void:
	call_deferred("verify")

func verify() -> void:
	var scene: Node3D = load("res://game/sector07/district.tscn").instantiate()
	root.add_child(scene)
	var arena: Node = scene.arena
	arena.set_counts(0,0)
	var is_host := "--host" in OS.get_cmdline_user_args()
	if is_host:
		assert(arena.host(TEST_PORT))
		print("HOST_READY")
		var remote: Node
		for i in range(600):
			await physics_frame
			if not arena.actors.is_empty():
				remote = arena.actors.values()[0]
				break
		assert(is_instance_valid(remote))
		var start: Vector3 = remote.position
		for i in range(160): await physics_frame
		assert(remote.position.distance_to(start) > 0.6, "Host must simulate remote input")
		arena.set_counts(1,2)
		remote.rounds = 0
		arena.start_unit_reload(remote)
		scene.player.avatar.reach_for(null)
		arena.damage(remote, 18, 0)
		for i in range(90): await physics_frame
		print("PASS: host spawned and simulated client")
		arena.disconnect_session()
	else:
		assert(arena.join("127.0.0.1", TEST_PORT))
		for i in range(600):
			await physics_frame
			if arena.client_ready and arena.has_local_snapshot: break
		assert(arena.client_ready and arena.has_local_snapshot)
		var start: Vector3 = scene.player.position
		scene.player.stick_offset = Vector2(0,-40)
		for i in range(120): await physics_frame
		scene.player.stick_offset = Vector2.ZERO
		assert(scene.player.position.distance_to(start) > 0.6)
		for i in range(120):
			await physics_frame
			if arena.counts == [1,2] and scene.player.health < 100: break
		assert(arena.counts == [1,2])
		assert(scene.player.health < 100)
		assert(arena.actors.size() == 4)
		assert(scene.player.avatar.reload_duration == 3.0 and scene.player.avatar.reload_left > 0.0)
		var host_actor: Node = arena.actors[1]
		for i in range(30):
			if host_actor.avatar.reaching: break
			await physics_frame
		assert(host_actor.avatar.reaching and not host_actor.equipment.visible)
		assert(host_actor.avatar.quality == 0 and host_actor.avatar.carry_pose.arm_ik.setting_count == 2)
		print("PASS: client movement, host counts and authoritative health")
		arena.disconnect_session()
	quit()
