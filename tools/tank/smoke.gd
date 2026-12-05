extends SceneTree
const Flow = preload("res://game/ui/game_flow.gd")
const Terrain = preload("res://game/tank/terrain.gd")
func _initialize() -> void:
	call_deferred("verify")
func verify() -> void:
	assert(Flow.MAPS.size()==3 and Flow.MAPS.filter(func(x):return x.type=="tank").size()==1)
	assert(Flow.launch(self,"offline","dust_basin","",Flow.DEFAULT_PORT,120,0)==OK)
	await scene_changed
	var w: Node = current_scene
	assert(w.MAP_ID=="dust_basin" and w.actors.size()==7)
	var counts: Dictionary=w.landscape.get_meta("counts")
	assert(counts.trees==182 and counts.ruins==12 and counts.grass==4120)
	var mesh: MeshInstance3D=w.landscape.get_node("land_01")
	assert(mesh.mesh.surface_get_material(0).albedo_texture!=null)
	assert(w.local.turret.get_parent()==w.local.chassis.get_parent())
	assert(w.local.tube.get_parent()==w.local.turret and w.local.tracks.size()>0)
	assert(w.local.wheels.size()>0)
	assert(Terrain.wet(50,0) and not Terrain.wet(50,12))
	assert(w.standable(Vector2(50,12)) and not w.standable(Vector2(50,0)))
	assert(w.nav.get_point_path(w.nearest_cell(Vector3(-86,0,12)),w.nearest_cell(Vector3(106,0,12))).size()>10)
	for a in w.actors.values():
		for b in w.actors.values():
			if a!=b: assert(a.position.distance_to(b.position)>5)
	w.round_phase="live"
	w.round_left=100
	var tank: Node=w.local
	var start: Vector3=tank.position
	for i in range(120):
		w.hud.stick=Vector2(0,-1)
		await physics_frame
	w.hud.stick=Vector2.ZERO
	assert(tank.position.distance_to(start)>3)
	var heading: float=tank.rotation.y
	w.view_yaw+=.9
	for i in range(45): await physics_frame
	assert(absf(angle_difference(heading,tank.rotation.y))<.1 and absf(tank.turret.rotation.y)>.15)
	# Fire from the actual GLB pivot, then check cosmetic recoil, shell, sound assets.
	w.fire(tank)
	assert(tank.cooldown>0 and tank.recoil>0 and w.shells.size()>0)
	assert(w.FIRE_SOUND.get_length()>0 and w.IMPACT_SOUND.get_length()>0)
	var target: Node=w.actors[-4]
	# Actual projectile collision on the bridge, with all other actors out of the way.
	w.set_physics_process(false)
	for shell in w.shells: shell.node.queue_free()
	w.shells.clear()
	for a in w.actors.values():
		if a!=tank and a!=target: a.position=Vector3(-100,10,-100)
	tank.reset_at(Vector3(35,2.56,12),-PI/2)
	target.reset_at(Vector3(55,2.56,12),PI/2)
	tank.model.rotation=Vector3.ZERO
	tank.model.position=Vector3.ZERO
	tank.tube.position=tank.tube_rest
	tank.tube.rotation.x=-.03
	await physics_frame
	await physics_frame
	w.fire(tank)
	for i in range(45):
		w.advance_shells(1.0/60,true)
		await physics_frame
	assert(target.hp==55, "Shell must collide with the enemy tank")
	w.damage(target,1,100)
	w.set_physics_process(true)
	assert(target.hp==0 and w.scores[0]==1 and tank.stats.x==1)
	w.finish()
	assert(w.round_phase=="results" and w.standings.size()==7)
	for i in range(200):
		if current_scene!=w: break
		await physics_frame
	assert(current_scene.scene_file_path==Flow.RESULTS)
	current_scene.continue_button.pressed.emit()
	await scene_changed
	assert(current_scene.scene_file_path==Flow.MENU)
	print("PASS: exact map, bridge and navigation, independent pivots/tracks, movement, recoil, damage and results")
	quit()
