extends SceneTree
func _initialize(): call_deferred("verify")
func verify():
	var world = load("res://game/sector07/district.tscn").instantiate()
	root.add_child(world)
	var arena = world.arena
	var player = world.player
	arena.start_round(120)
	var start: Vector3 = player.position
	player.position.x += 9
	arena.confine_spawn(player,start)
	assert(is_equal_approx(player.position.distance_to(start),3.0))
	var victim = arena.actors.values().filter(func(unit): return unit.team != arena.local_team)[0]
	arena.damage(victim,100,arena.local_team,1)
	assert(victim.health == 100)
	arena.advance_round(10)
	assert(arena.round_phase == "live" and arena.round_left == 120)
	arena.damage(victim,100,arena.local_team,1)
	assert(victim.health == 0)
	arena.advance_round(120)
	assert(arena.round_phase == "results" and arena.standings[0].slice(0,4) == [1,1,0,100])
	assert(arena.standings[0][4] == arena.local_name and arena.standings[0][5] == arena.local_team)
	assert(arena.standings.filter(func(row): return row[0] == victim.participant_id)[0][5] == victim.team)
	arena.local_respawn = 0
	player.health = 0
	victim.respawn_left = 0
	arena._physics_process(3)
	assert(player.health == 0 and victim.health == 0)
	arena.damage(victim,100,arena.local_team,1)
	assert(arena.standings[0].slice(0,4) == [1,1,0,100])
	current_scene = world
	world._process(3.0)
	await scene_changed
	assert(current_scene.scene_file_path == "res://game/ui/match_results.tscn")
	assert(not is_instance_valid(world))
	assert(is_instance_valid(current_scene.continue_button))
	current_scene.continue_button.pressed.emit()
	await scene_changed
	assert(current_scene.scene_file_path == "res://game/ui/main_menu.tscn")
	print("PASS: warmup, combat lock, no respawn after expiry, ranking, world unload and Continue")
	quit()
