extends SceneTree
## Run offline, or launch separate host/client processes using -- host / -- client.
const District = preload("res://game/sector07/district.tscn")
var scene: Node3D
var session: Node
var failures := 0

func _initialize() -> void:
	call_deferred("verify")

func check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		push_error("FAIL: " + message)

func frames(count: int) -> void:
	for i in range(count):
		await physics_frame

func verify() -> void:
	seed(20261205)
	scene = District.instantiate()
	root.add_child(scene)
	session = scene.match_session
	var args := OS.get_cmdline_user_args()
	if "host" in args:
		await verify_host()
	elif "client" in args:
		await verify_client()
	else:
		await verify_offline()
	if session.is_online():
		session.leave()
	scene.queue_free()
	await process_frame
	print("MATCH TEST: ", "PASS" if failures == 0 else "%d failures" % failures)
	quit(0 if failures == 0 else 1)

func verify_offline() -> void:
	check(session.actors.size() == 10 and session.counts == [5, 5], "five NPCs for each team")
	var first: CharacterBody3D = session.actors[-1]
	var origin := first.position
	var route: PackedVector3Array = session.navigation.route(Vector3(-14, 0, 17), Vector3(0, 0, 17))
	check(route.size() > 14, "A* takes a detour around a building")
	for point in route:
		check(not session.navigation.grid.is_point_solid(Vector2i(roundi(point.x), roundi(point.z))), "path never crosses blocked cells")
	await frames(90)
	check(first.position.distance_to(origin) > 0.3, "NPC moves on its route")
	check(first.is_on_floor(), "NPC uses the real walkable collision")
	check(first.shared_prop.get_surface_count() == 1, "Shared third-person equipment is batched into one surface")
	check(first.animator != null and first.visual != null, "Bots use the imported low-quality animated model")
	var view: Vector2 = scene.player.get_viewport().get_visible_rect().size
	check(scene.player.fire_button_center().x > view.x * 0.5, "Fire on right")
	check(scene.player.jump_center().y > scene.player.fire_button_center().y + 2 * scene.player.ACTION_RADIUS, "Jump below Fire without overlap")
	session.set_bot_count(0, 0)
	session.set_bot_count(1, 0)
	check(session.actors.is_empty(), "Both teams can be set to zero")
	await frames(2)
	session.set_bot_count(0, 2)
	session.set_bot_count(1, 3)
	check(session.actors.size() == 5, "Live NPC count changes")
	var ally: Node = session.actors[-1]
	var enemy: Node = session.actors[-13]
	session.local_shot({"collider": ally})
	check(ally.health == 100, "No friendly fire")
	session.local_shot({"collider": enemy})
	check(enemy.health == 80, "Enemy receives server damage")
	session.damage(scene.player, 15)
	check(scene.player.health == 85 and scene.player.damage_flash > 0.0, "Player damage animation")
	await frames(30)
	check(scene.player.damage_flash == 0.0, "Damage animation fades")
	session.damage(enemy, 100)
	check(enemy.health == 0 and not enemy.visible, "Defeated actor hidden")
	await frames(132)
	check(enemy.health == 100 and enemy.visible, "NPC respawn")
	var menu: Node = scene.get_node("DebugMenu")
	menu.toggle_menu()
	check(paused and scene.player.controls_blocked, "Offline debug menu pauses and disables input")
	menu.blue_count.value = 0
	check(session.counts[0] == 0, "Debug controls change team counts")
	menu.toggle_menu()
	check(not paused and not scene.player.controls_blocked, "Debug close restores input")

func verify_host() -> void:
	session.set_bot_count(0, 2)
	session.set_bot_count(1, 3)
	check(session.start_host(24567), "Listen server opens")
	print("LISTEN_READY")
	var remote: CharacterBody3D
	for i in range(600):
		await physics_frame
		for actor in session.actors.values():
			if not actor.bot:
				remote = actor
				break
		if is_instance_valid(remote):
			break
	check(is_instance_valid(remote), "Client joins ENet host")
	if not is_instance_valid(remote):
		return
	# Position both humans in the clear central street for a virtual hit test.
	remote.position = Vector3(0, 0.25, 2.5)
	remote.reset_physics_interpolation()
	scene.player.position = Vector3(0, 0.25, -2.5)
	scene.player.reset_physics_interpolation()
	var origin := remote.position
	var peer_id: int = remote.actor_id
	for i in range(240):
		await physics_frame
		if not is_instance_valid(remote):
			break
		if remote.position.distance_to(origin) > 0.35 and remote.rounds < 30 and scene.player.health < 100:
			break
	check(is_instance_valid(remote) and remote.position.distance_to(origin) > 0.35, "Server simulates remote movement")
	check(is_instance_valid(remote) and remote.input_move.length() <= 1.001, "Remote movement cannot exceed normalized input")
	check(is_instance_valid(remote) and remote.rounds < 30, "Virtual shots consume server-side ammo")
	check(scene.player.health < 100, "Server resolves guest hit against host")
	if is_instance_valid(remote):
		session.damage(remote, 11)
	session.set_bot_count(0, 0)
	print("HOST_STATE_CHANGED ", peer_id)
	for i in range(420):
		await physics_frame
		if not session.actors.has(peer_id):
			break
	check(not session.actors.has(peer_id), "Client disconnect removes remote actor")

func verify_client() -> void:
	check(session.join_host("127.0.0.1", 24567), "Join creates ENet client")
	for i in range(600):
		await physics_frame
		if session.mode == session.Mode.CLIENT and session.status.contains("authoritative"):
			break
	check(session.mode == session.Mode.CLIENT and session.status.contains("authoritative"), "Received authoritative snapshot")
	if session.mode != session.Mode.CLIENT:
		return
	check(scene.player.team == 1, "First guest joins red team")
	check(session.counts == [2, 3], "NPC count synced")
	for i in range(180):
		await physics_frame
		if absf(scene.player.position.z - 2.5) < 0.75:
			break
	var initial: Vector3 = scene.player.position
	scene.player.stick_offset = Vector2(0, -scene.player.STICK_RADIUS)
	scene.player.rotation.y = 0.0
	scene.player.fire_mouse_held = true
	scene.player.update_fire_preview_input()
	for i in range(240):
		await physics_frame
		if session.counts[0] == 0:
			break
	scene.player.stick_offset = Vector2.ZERO
	scene.player.fire_mouse_held = false
	scene.player.update_fire_preview_input()
	check(session.counts[0] == 0, "Server changes replicated to client")
	check(scene.player.health < 100, "Server damage replicated to client")
	check(scene.player.position.distance_to(initial) > 0.2, "Guest position updates")
	session.set_bot_count(0, 6)
	check(session.counts[0] == 0, "Client cannot change server bot counts")
	session.leave()
	await frames(3)
	check(session.mode == session.Mode.OFFLINE, "Disconnect recovers offline mode")
