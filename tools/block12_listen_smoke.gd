extends SceneTree
const Flow = preload("res://game/ui/game_flow.gd")
const Discovery = preload("res://game/match/lan_discovery.gd")
const PORT := 24672

func _initialize() -> void:
	call_deferred("verify")

func verify() -> void:
	if "--host" in OS.get_cmdline_user_args():
		assert(Flow.save_player_name("Block Host") == OK)
		assert(Flow.launch(self,"host","block12","",PORT,300,1)==OK)
		await scene_changed
		var scene: Node = current_scene
		var arena: Node = scene.arena
		arena.set_counts(0,0)
		assert(arena.mode=="host" and arena.discovery.mode=="host")
		var preclosed: Node = scene.doors["0_01"]
		preclosed.apply_state(false,preclosed.closed_angle,true)
		print("HOST_READY")
		var remote: Node
		for i in range(1000):
			await physics_frame
			if not arena.actors.is_empty():
				remote = arena.actors.values()[0]
				break
		assert(is_instance_valid(remote))
		assert(arena.participant_name(remote.participant_id) == "Block Guest" and remote.team == 1 and arena.local_team == 1)
		assert(remote.marker.text=="2" and arena.participant_number(remote.participant_id)==2)
		var roster: Array = arena.human_team_roster()
		assert(roster.size()==2 and roster[0].number==1 and roster[1].number==2)
		# The new round warmup confines participants to their spawn area.
		# Wait for the actual authoritative phase before relocating the test actor.
		for i in range(900):
			if arena.round_phase == "live": break
			await physics_frame
		assert(arena.round_phase == "live", "Host warmup did not finish")
		var door: Node = scene.doors["0_00"]
		remote.position = door.position+Vector3(0,0,1.85)
		remote.reset_physics_interpolation()
		for i in range(600):
			await physics_frame
			if not door.opened: break
		assert(not door.opened and remote.reach_event>0)
		arena.set_counts(1,1)
		scene.player.health = 73
		for i in range(120): await physics_frame
		assert(absf(door.rotation.y-door.closed_angle)<0.04)
		print("PASS: Block 12 authoritative door and two NPCs")
		arena.advance_round(arena.round_left)
		assert(arena.round_phase == "results")
		await scene_changed
		assert(current_scene.scene_file_path == Flow.RESULTS)
		assert(not is_instance_valid(scene))
		current_scene.continue_button.pressed.emit()
		await scene_changed
		assert(current_scene.scene_file_path == Flow.MENU)
	else:
		assert(Flow.save_player_name("Block Guest") == OK)
		assert(change_scene_to_file(Flow.MENU)==OK)
		await scene_changed
		var menu: Node = current_scene
		menu.show_join()
		assert(menu.discovery.start_scan("127.0.0.1"))
		var deadline := Time.get_ticks_msec()+5000
		while menu.discovery.servers.is_empty() and Time.get_ticks_msec()<deadline:
			await process_frame
		assert(menu.discovery.servers.size()==1)
		var server: Dictionary = menu.discovery.servers.values()[0]
		assert(server.map=="block12" and server.port==PORT)
		# Manual IP begins with default Sector 07 and must negotiate Block 12.
		menu.manual.text = "127.0.0.1:%s"%PORT
		menu.start("join","sector07","127.0.0.1",PORT,1)
		await scene_changed
		assert(current_scene.map_id=="sector07")
		await scene_changed
		assert(current_scene.map_id=="block12")
		var scene: Node = current_scene
		var arena: Node = scene.arena
		for i in range(700):
			await physics_frame
			if arena.client_ready and arena.has_local_snapshot and not scene.get_node("PauseMenu").connecting: break
		assert(arena.client_ready and arena.has_local_snapshot and not scene.player.menu_open)
		assert(arena.local_number==2 and arena.actors[1].marker.text=="1")
		var roster: Array = arena.human_team_roster()
		assert(roster.size()==2 and roster[0].number==1 and roster[1].number==2 and roster[1].local)
		assert(not scene.doors["0_01"].opened,"Late join must receive current door state")
		# The client must receive the same live phase before testing a distant door.
		for i in range(900):
			if arena.round_phase == "live": break
			await physics_frame
		assert(arena.round_phase == "live", "Client did not receive live round phase")
		var door: Node = scene.doors["0_00"]
		for i in range(180):
			await physics_frame
			if scene.player.position.distance_to(door.position)<2.5: break
		assert(scene.player.position.distance_to(door.position)<2.5)
		arena.use_door(door)
		for i in range(200):
			await physics_frame
			if not door.opened and absf(door.rotation.y-door.closed_angle)<0.05 and arena.counts==[1,1]: break
		assert(not door.opened and absf(door.rotation.y-door.closed_angle)<0.05)
		assert(arena.counts==[1,1] and arena.actors.size()==3)
		for i in range(60):
			if arena.human_team_roster()[0].hp <= 73: break
			await physics_frame
		roster = arena.human_team_roster()
		assert(roster.size()==2 and roster[0].hp<=73 and roster[0].name=="Block Host" and roster[1].name=="Block Guest")
		for unit in arena.actors.values():
			if unit.bot: assert(unit.marker.text=="B%d" % -unit.participant_id)
		for i in range(90):
			if arena.round_phase == "results": break
			await physics_frame
		assert(arena.round_phase == "results")
		var host_rows: Array = arena.standings.filter(func(row): return row[0] == 1)
		var guest_rows: Array = arena.standings.filter(func(row): return row[0] == arena.multiplayer.get_unique_id())
		assert(host_rows.size() == 1 and host_rows[0][4] == "Block Host" and host_rows[0][5] == 1 and host_rows[0][6]=="1")
		assert(guest_rows.size() == 1 and guest_rows[0][4] == "Block Guest" and guest_rows[0][5] == 1 and guest_rows[0][6]=="2")
		await scene_changed
		assert(current_scene.scene_file_path == Flow.RESULTS)
		assert(not is_instance_valid(scene))
		current_scene.continue_button.pressed.emit()
		await scene_changed
		assert(current_scene.scene_file_path == Flow.MENU)
		print("PASS: discovery, manual map redirect, door pose and NPC snapshots; synchronized HP, numbered results, world unload and Continue")
	quit()
