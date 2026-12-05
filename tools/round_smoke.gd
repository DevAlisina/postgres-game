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
	assert(arena.round_phase == "results" and arena.standings[0] == [1,1,0,100])
	print("PASS: warmup boundary, combat lock, round expiry and ranking")
	quit()
