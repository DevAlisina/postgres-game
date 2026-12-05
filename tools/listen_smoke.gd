extends SceneTree
const TEST_PORT := 24671
const Flow = preload("res://game/ui/game_flow.gd")

func _initialize() -> void:
	call_deferred("verify")

func verify() -> void:
	var scene: Node3D
	var arena: Node
	var is_host := "--host" in OS.get_cmdline_user_args()
	if is_host:
		assert(Flow.save_player_name("Host Pilot") == OK)
		scene = load("res://game/sector07/district.tscn").instantiate()
		root.add_child(scene)
		arena = scene.arena
		arena.set_counts(0,0)
		assert(arena.host(TEST_PORT))
		print("HOST_READY")
		var remote: Node
		for i in range(600):
			await physics_frame
			if not arena.actors.is_empty():
				remote = arena.actors.values()[0]
				break
		assert(is_instance_valid(remote))
		assert(arena.participant_name(remote.participant_id) == "Join Pilot")
		assert(arena.human_team_roster().size()==1 and remote.marker.text=="2")
		var start: Vector3 = remote.position
		for i in range(160): await physics_frame
		assert(remote.position.distance_to(start) > 0.6, "Host must simulate remote input")
		assert(remote.loadout == [0,11] and remote.active_slot == 0 and remote.avatar.weapon == 0)
		arena.set_counts(1,2)
		remote.rounds = 0
		arena.start_unit_reload(remote)
		scene.player.avatar.reach_for(null)
		arena.damage(remote, 18, 0)
		var flash_at: Vector3 = remote.global_position + Vector3(.15,1.0,0)
		arena.burst(2,flash_at,0)
		arena.burst.rpc(2,flash_at,0)
		assert(remote.blind == arena.FLASH_DURATION)
		arena.burst(1,remote.global_position,0)
		arena.burst.rpc(1,remote.global_position,0)
		arena.emit_audio(0,1,scene.player.global_position,3)
		for i in range(90): await physics_frame
		print("PASS: host spawned and simulated client")
		arena.disconnect_session()
	else:
		assert(Flow.save_player_name("Join Pilot") == OK)
		# Use the real title screen and click the discovered device row. Loopback
		# query target makes the test stable in CI's isolated network namespace.
		assert(change_scene_to_file(Flow.MENU) == OK)
		await scene_changed
		var menu: Node = current_scene
		menu.show_join()
		assert(menu.discovery.start_scan("127.0.0.1"))
		var deadline := Time.get_ticks_msec() + 4000
		while menu.discovery.servers.is_empty() and Time.get_ticks_msec() < deadline:
			await process_frame
		assert(menu.discovery.servers.size() == 1)
		assert(menu.entries.get_child(0) is Button)
		assert(str(TEST_PORT) in menu.entries.get_child(0).text)
		menu.entries.get_child(0).pressed.emit()
		await scene_changed
		scene = current_scene
		arena = scene.arena
		var pause_menu: Node = scene.get_node("PauseMenu")
		for i in range(600):
			await physics_frame
			if arena.client_ready and arena.has_local_snapshot and not pause_menu.connecting: break
		assert(arena.client_ready and arena.has_local_snapshot and not pause_menu.connecting)
		assert(not scene.player.menu_open)
		arena.configure_slot(1,11)
		for i in range(60):
			if scene.player.loadout == [0,11]: break
			await physics_frame
		assert(scene.player.loadout == [0,11])
		arena.activate_slot(1)
		for i in range(60):
			if scene.player.active_slot == 1: break
			await physics_frame
		assert(scene.player.active_slot == 1 and scene.player.avatar.weapon == 11)
		for i in range(20): await physics_frame
		arena.activate_slot(0)
		for i in range(60):
			if scene.player.active_slot == 0: break
			await physics_frame
		assert(scene.player.avatar.weapon == 0)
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
		# Reliable effects may follow the snapshot on a different channel.
		for i in range(30):
			if scene.player.blind > 0 and arena.received_audio_events > 0 and arena.clouds.any(func(c): return c.kind == 1): break
			await physics_frame
		assert(scene.player.blind > 3.0 and scene.player.blind <= 5.0,"Targeted flash must reach the affected LAN player")
		assert(arena.clouds.any(func(c): return c.kind == 1),"Smoke must reach the client")
		assert(arena.received_audio_events > 0,"Reliable audio event must reach the client")
		assert(arena.actors.size() == 4)
		assert(arena.participant_name(1) == "Host Pilot" and arena.participant_team(1) == 0)
		assert(arena.human_team_roster().size()==1 and arena.local_number==2 and arena.actors[1].marker.text=="1")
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
