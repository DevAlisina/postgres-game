extends SceneTree
## External integration test: exercise the normal V3 join path and authoritative
## snapshots. Never start a server, modify the protocol, or send combat inputs.
const Flow = preload("res://game/ui/game_flow.gd")

func _initialize() -> void:
	call_deferred("verify")

func fail_test(reason: String) -> void:
	printerr("FAIL: ", reason)
	quit(1)

func verify() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 4:
		fail_test("Expected address, port, initial map and duration")
		return
	var address := args[0]
	var port := args[1].to_int()
	var map_id := args[2]
	var duration := args[3].to_int()
	if not address.is_valid_ip_address() or port < 1 or port > 65535 or duration < 1 or duration > 300:
		fail_test("Invalid endpoint or duration")
		return
	if Flow.launch(self, "join", map_id, address, port) != OK:
		fail_test("Could not load initial map")
		return
	var deadline := Time.get_ticks_msec() + 45000
	var joined := false
	var active_map := ""
	var peer_id := 0
	var snapshots := 0
	var last_serial := -1
	var last_snapshot_ms := 0
	var end_at := 0
	while true:
		await physics_frame
		var now := Time.get_ticks_msec()
		var scene := current_scene
		if not is_instance_valid(scene):
			if now >= deadline:
				fail_test("Scene failed to load")
				return
			continue
		if scene.scene_file_path == Flow.MENU:
			var reason := Flow.message
			if is_instance_valid(scene.status):
				reason = scene.status.text
			fail_test("Returned to menu: " + reason)
			return
		var arena: Node = scene.get_node_or_null("Arena")
		if not is_instance_valid(arena):
			if now >= deadline:
				fail_test("Arena not initialized")
				return
			continue
		if arena.mode != "client":
			fail_test(arena.status)
			return
		if not joined:
			if arena.client_ready and arena.has_local_snapshot and arena.actors.has(1):
				joined = true
				active_map = scene.map_id
				peer_id = arena.multiplayer.get_unique_id()
				end_at = now + duration * 1000
				last_snapshot_ms = now
				print("JOINED: map=", active_map, " peer=", peer_id, " team=", arena.local_team)
			elif now >= deadline:
				fail_test("Timed out before authoritative player snapshot: " + arena.status)
				return
		if joined:
			if arena.last_snapshot > last_serial:
				last_serial = arena.last_snapshot
				snapshots += 1
				last_snapshot_ms = now
			if now - last_snapshot_ms > 5000:
				fail_test("Authoritative snapshots stopped for 5 seconds")
				return
			if now >= end_at:
				if snapshots < 2:
					fail_test("Not enough authoritative snapshots")
					return
				print("PASS: map=", active_map, " peer=", peer_id, " snapshot_updates=", snapshots, " duration_s=", duration)
				arena.shutdown_network()
				quit(0)
				return
