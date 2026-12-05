extends SceneTree

func _initialize() -> void:
	call_deferred("verify")

func verify() -> void:
	var scene: Node3D = load("res://game/sector07/district.tscn").instantiate()
	root.add_child(scene)
	var arena: Node = scene.arena
	assert(arena.actors.size() == 10)
	assert(arena.counts == [5,5])
	var first: Node = arena.actors.values()[0]
	var origin: Vector3 = first.position
	for unit in arena.actors.values():
		assert(not arena.grid.is_point_solid(arena.nearest_cell(unit.position)))
	assert(arena.grid.get_point_path(Vector2i(0,20),Vector2i(0,-20)).size() > 20)
	for i in range(180):
		await physics_frame
	assert(first.position.distance_to(origin) > 0.8, "NPC must actually move")
	assert(scene.player.fire_button_center().x > root.get_visible_rect().size.x * 0.5)
	assert(scene.player.jump_center().y > scene.player.fire_button_center().y)
	arena.set_counts(0,0)
	assert(arena.actors.is_empty())
	arena.set_counts(2,3)
	assert(arena.actors.size() == 5)
	arena.damage(scene.player, 20, 1)
	assert(scene.player.health == 80 and scene.player.damage_flash == 1.0)
	arena.damage(scene.player, 20, 0)
	assert(scene.player.health == 80)
	for i in range(45):
		await physics_frame
	assert(scene.player.damage_flash == 0)
	arena.damage(scene.player, 100, 1)
	assert(scene.player.health == 0 and arena.scores[1] == 1)
	for i in range(165):
		await physics_frame
	assert(scene.player.health > 0)
	print("PASS: team counts, pathfinding, movement, controls, damage pulse, respawn")
	quit()
