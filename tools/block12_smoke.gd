extends SceneTree

func _initialize() -> void:
	call_deferred("verify")

func verify() -> void:
	var scene: Node3D = load("res://game/block12/block12.tscn").instantiate()
	root.add_child(scene)
	var arena: Node = scene.arena
	assert(scene.map_id=="block12" and arena.actors.size()==10)
	assert(scene.doors.size()==32)
	var bot: Node = arena.actors.values()[0]
	var start: Vector3 = bot.position
	for i in range(120): await physics_frame
	assert(bot.position.distance_to(start)>0.3,"NPC should move in the apartment")
	assert(bot.avatar.skeleton.get_bone_count()==52)
	arena.set_counts(0,0)
	var nav: RefCounted = scene.navigation
	var height: float = scene.config.height
	for level in scene.levels:
		for p in level.rooms:
			var goal := Vector3(p.x,level.floor*height,p.z)
			var path: PackedVector3Array = nav.route(scene.map_spawn,goal)
			assert(path.size()>0 and path[-1].distance_to(goal)<0.4,"Unreachable point "+str(p.name))
	print("PASS: 48 room/landings reachable; same avatar and NPC movement")
	# Traverse actual stair collision in both directions using the same actor controller.
	var unit: Node = arena.add_actor(-99,0,true,Vector3(9.925,0.08,2.72))
	arena.set_physics_process(false)
	await physics_frame
	await walk_path(arena,unit,Vector3(11.275,height,2.72))
	await walk_path(arena,unit,Vector3(9.925,0,2.72))
	arena.remove_actor(-99)
	# Also exercise autonomous replanning. The target stays upstairs and
	# the NPC uses its normal bot_step path rather than the test walker.
	scene.player.position = Vector3(11.275,height+0.08,2.72)
	var walker: Node = arena.add_actor(-100,1,true,Vector3(9.925,0.08,2.72))
	walker.action_left = 999.0
	arena.set_physics_process(true)
	for i in range(1100):
		await physics_frame
		if walker.position.y>height-0.12 and walker.position.z>2.1: break
	assert(walker.position.y>height-0.12 and walker.position.z>2.1,"NPC must autonomously cross floors: "+str(walker.position))
	arena.remove_actor(-100)
	arena.set_physics_process(false)
	var door: Node = scene.doors.values()[0]
	scene.player.position = door.position+Vector3(0,0,1.8)
	assert(arena.toggle_door(str(door.get_meta("door_id")),scene.player))
	for i in range(110): await physics_frame
	assert(not door.opened and absf(door.rotation.y-door.closed_angle)<0.02)
	assert(arena.toggle_door(str(door.get_meta("door_id")),scene.player))
	scene.player.avatar.reach_for(door.handle)
	for i in range(30): await physics_frame
	assert(door.opened and absf(door.rotation.y-door.target_angle)<0.2)
	# Auto-open is a one-way action per proximity entry.
	var id: String = str(door.get_meta("door_id"))
	door.apply_state(false,door.closed_angle,true)
	scene.player.position = door.position + Basis(Vector3.UP,door.closed_angle)*Vector3(door.width*.5,0,.8)
	scene.player.auto_open_doors = true
	scene.player.update_auto_doors()
	assert(door.opened)
	assert(not arena.open_door_for(id,scene.player),"Already open must never toggle shut")
	assert(arena.toggle_door(id,scene.player))
	scene.player.update_auto_doors()
	assert(not door.opened,"Manual close must stay closed until leaving range")
	scene.player.position += Vector3(0,8,0)
	scene.player.update_auto_doors()
	scene.player.position -= Vector3(0,8,0)
	scene.player.update_auto_doors()
	assert(door.opened)
	print("PASS: physical ramps up/down, hinged collision, existing reach animation and one-way auto door")
	quit()

func walk_path(arena: Node, unit: Node, goal: Vector3) -> void:
	var path: PackedVector3Array = arena.district.navigation.route(unit.position,goal)
	assert(path.size()>2)
	var index := 0
	for i in range(1100):
		await physics_frame
		while index<path.size() and Vector2(unit.position.x-path[index].x,unit.position.z-path[index].z).length()<0.12:
			index+=1
		if index==path.size(): break
		var wish: Vector3 = path[index]-unit.position
		wish.y=0
		arena.move_unit(unit,wish.normalized()*1.5,1.0/60.0,false)
	assert(index==path.size() and unit.position.distance_to(goal)<0.4,"Stair traversal failed: %s at %s, next %s"%[index,unit.position,path[mini(index,path.size()-1)]])
