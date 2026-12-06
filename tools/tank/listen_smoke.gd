extends SceneTree
const Flow = preload("res://game/ui/game_flow.gd")
const PORT := 24673
func _initialize() -> void:
	call_deferred("verify")
func verify() -> void:
	var host := "--host" in OS.get_cmdline_user_args()
	assert(Flow.save_player_name("Tank Host" if host else "Tank Guest")==OK)
	assert(Flow.launch(self,"host" if host else "join","dust_basin" if host else "sector07","" if host else "127.0.0.1",PORT,120,0 if host else 1)==OK)
	await scene_changed
	if not host:
		assert(current_scene.map_id=="sector07")
		await scene_changed
	var w: Node=current_scene
	assert(w.MAP_ID=="dust_basin")
	if host:
		print("HOST_READY")
		var guest: Node
		for i in range(900):
			await physics_frame
			for u in w.actors.values():
				if u.id>1: guest=u; break
			if is_instance_valid(guest): break
		assert(is_instance_valid(guest) and guest.number=="2" and guest.team==1)
		w.set_counts(1,2)
		assert(w.counts==[1,2])
		w.round_phase="live"
		w.round_left=100
		var start: Vector3=guest.position
		for i in range(240): await physics_frame
		assert(guest.position.distance_to(start)>2)
		w.damage(guest,1,45)
		for i in range(100): await physics_frame
		w.finish()
		print("PASS: host-authoritative tank movement, health and results")
	else:
		for i in range(900):
			await physics_frame
			if is_instance_valid(w.local): break
		assert(is_instance_valid(w.local) and w.local.team==1 and w.local.number=="2")
		for i in range(120):
			if w.round_phase=="live": break
			await physics_frame
		assert(w.counts==[1,2])
		w.set_counts(0,0)
		assert(w.counts==[1,2])
		var start: Vector3=w.local.position
		w.hud.stick=Vector2(0,-1)
		w.hud.fire_id=5
		for i in range(180): await physics_frame
		w.hud.fire_id=-1
		w.hud.stick=Vector2.ZERO
		assert(w.local.position.distance_to(start)>2)
		for i in range(180):
			if w.local.hp<=55: break
			await physics_frame
		assert(w.local.hp<=55)
		for i in range(180):
			if w.round_phase=="results": break
			await physics_frame
		assert(w.round_phase=="results")
		print("PASS: manual IP redirects infantry to tank, snapshots and results")
	await scene_changed
	assert(current_scene.scene_file_path==Flow.RESULTS)
	current_scene.continue_button.pressed.emit()
	await scene_changed
	assert(current_scene.scene_file_path==Flow.MENU)
	quit()
