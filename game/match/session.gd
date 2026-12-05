extends Node3D
## Listen server: clients submit input; the server simulates actors, health and
## hit queries. Snapshots carry only primitive values, never client-owned nodes.
const Actor = preload("res://game/match/actor.gd")
const Navigation = preload("res://game/match/navigation.gd")
const PORT := 24567
const MAX_CLIENTS := 7
const MAX_BOTS := 12
const SNAPSHOT_INTERVAL := 1.0 / 15.0
const INPUT_INTERVAL := 1.0 / 30.0
const BLUE := 0
const RED := 1
enum Mode { OFFLINE, HOST, CONNECTING, CLIENT }
var mode := Mode.OFFLINE
var status := "Offline"
var district: Node
var player: CharacterBody3D
var navigation := Navigation.new()
var actors: Dictionary = {}
var counts := [5, 5]
var local_respawn := 0.0
var tick_left := 0.0
var input_left := 0.0
var sequence := 0
var connect_left := 0.0
var shots: Dictionary = {}
var local_id := 1
var local_team := BLUE
var session_started := false
var received_state := false

func setup(level: Node, layout: Resource) -> void:
	district = level
	player = level.player
	navigation.build(layout.solids)
	player.session = self
	player.team = BLUE
	add_to_group("match_session")
	multiplayer.peer_connected.connect(peer_joined)
	multiplayer.peer_disconnected.connect(peer_left)
	multiplayer.connected_to_server.connect(connected)
	multiplayer.connection_failed.connect(func(): leave("Connection failed"))
	multiplayer.server_disconnected.connect(func(): leave("Host disconnected"))
	session_started = true
	set_bot_count(BLUE, counts[BLUE])
	set_bot_count(RED, counts[RED])

func is_online() -> bool:
	return mode != Mode.OFFLINE

func can_control() -> bool:
	return mode != Mode.CONNECTING and (mode != Mode.CLIENT or received_state)

func is_authority_simulation() -> bool:
	return mode == Mode.OFFLINE or mode == Mode.HOST

func start_host(port: int = PORT) -> bool:
	if is_online():
		return false
	var peer := ENetMultiplayerPeer.new()
	var error := peer.create_server(port, MAX_CLIENTS, 2)
	if error != OK:
		status = "Host failed: %s" % error_string(error)
		return false
	mode = Mode.HOST
	multiplayer.server_relay = false
	multiplayer.multiplayer_peer = peer
	status = "Hosting UDP %d · %s" % [port, lan_addresses()]
	get_tree().paused = false
	return true

func lan_addresses() -> String:
	var addresses := PackedStringArray()
	for ip in IP.get_local_addresses():
		if ip.contains(".") and not ip.begins_with("127.") and not ip.begins_with("169.254."):
			addresses.append(ip)
	return ", ".join(addresses) if not addresses.is_empty() else "local IP unavailable"

func join_host(address: String, port: int = PORT) -> bool:
	if is_online() or address.strip_edges().is_empty():
		status = "Enter the host IP address" if not is_online() else status
		return false
	var peer := ENetMultiplayerPeer.new()
	var error := peer.create_client(address.strip_edges(), port, 2)
	if error != OK:
		status = "Join failed: %s" % error_string(error)
		return false
	mode = Mode.CONNECTING
	received_state = false
	player.reset_for_match(district.LAYOUT.spawn)
	connect_left = 10.0
	multiplayer.server_relay = false
	multiplayer.multiplayer_peer = peer
	clear_actors()
	local_id = 0
	player.jump_sequence = 0
	player.reload_sequence = 0
	player.shot_sequence = 0
	status = "Connecting to %s:%d…" % [address, port]
	get_tree().paused = false
	return true

func connected() -> void:
	if mode != Mode.CONNECTING:
		return
	local_id = multiplayer.get_unique_id()
	mode = Mode.CLIENT
	status = "Connected · waiting for server state"
	sequence = 0
	input_left = 0.0

func leave(reason: String = "Disconnected · offline match") -> void:
	if mode == Mode.OFFLINE:
		return
	mode = Mode.OFFLINE
	received_state = false
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	clear_actors()
	local_id = 1
	local_team = BLUE
	player.team = BLUE
	player.server_rounds = -1
	player.server_mags = -1
	player.server_reload_left = -1.0
	local_respawn = 0.0
	player.reset_for_match(district.LAYOUT.spawn)
	status = reason
	set_bot_count(BLUE, counts[BLUE])
	set_bot_count(RED, counts[RED])
	# The debug menu may still be open, but offline gameplay should pause.
	if district.has_node("DebugMenu") and district.get_node("DebugMenu").opened:
		get_tree().paused = true

func clear_actors() -> void:
	for id in actors.keys():
		remove_actor(id)
	shots.clear()

func remove_actor(id: int) -> void:
	if not actors.has(id):
		return
	var actor: Node3D = actors[id]
	actors.erase(id)
	shots.erase(id)
	actor.set_live(false)
	actor.queue_free()

func actor_spawn(team: int, slot: int) -> Vector3:
	var side := 1.0 if team == BLUE else -1.0
	return navigation.safe_point(Vector3(float(slot % 5 - 2) * 1.5, 0, side * (18.0 - floorf(float(slot) / 5.0) * 3.0)))

func add_actor(id: int, team: int, point: Vector3, is_replica: bool) -> CharacterBody3D:
	var actor := Actor.new()
	actor.name = "Actor_%d" % absi(id) if id > 0 else "Bot_%d" % absi(id)
	actor.actor_id = id
	actor.team = team
	actor.bot = id < 0
	actor.replica = is_replica
	actor.spawn_point = point
	actor.position = point
	actor.rotation.y = PI if team == RED else 0.0
	add_child(actor)
	actors[id] = actor
	shots[id] = 0
	return actor

func set_bot_count(team: int, count: int) -> void:
	if not is_authority_simulation() or team not in [BLUE, RED]:
		return
	count = clampi(count, 0, MAX_BOTS)
	counts[team] = count
	for slot in range(MAX_BOTS):
		var id := -(1 + team * MAX_BOTS + slot)
		if slot < count and not actors.has(id):
			add_actor(id, team, actor_spawn(team, slot), false)
		elif slot >= count and actors.has(id):
			remove_actor(id)

func peer_joined(id: int) -> void:
	if mode != Mode.HOST:
		return
	var blue_count := 1
	var red_count := 0
	for actor in actors.values():
		if not actor.bot:
			if actor.team == BLUE:
				blue_count += 1
			else:
				red_count += 1
	var team := RED if red_count < blue_count else BLUE
	var slot := red_count if team == RED else blue_count - 1
	var side := 1.0 if team == BLUE else -1.0
	var point := navigation.safe_point(Vector3(float(slot % 4) * 2.0 - 3.0, 0, side * 21.0))
	add_actor(id, team, point, false)
	status = "Hosting · %d connected · %s" % [multiplayer.get_peers().size(), lan_addresses()]

func peer_left(id: int) -> void:
	if mode == Mode.HOST:
		remove_actor(id)
		status = "Hosting · %d connected · %s" % [multiplayer.get_peers().size(), lan_addresses()]

func _physics_process(delta: float) -> void:
	if not session_started:
		return
	if mode == Mode.CONNECTING:
		connect_left -= delta
		if connect_left <= 0:
			leave("Connection timed out")
		return
	if mode == Mode.CLIENT:
		if not received_state:
			connect_left -= delta
			if connect_left <= 0.0: leave("Server state timed out")
			return
		input_left -= delta
		if input_left <= 0 and multiplayer.multiplayer_peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED:
			input_left += INPUT_INTERVAL
			input_left = maxf(input_left, 0)
			sequence += 1
			submit_input.rpc_id(1, sequence, player.network_move, player.sprinting, player.rotation.y,
				player.view_pitch, player.jump_sequence, player.reload_sequence, player.shot_sequence,
				player.avatar.fire_preview_held and not player.equipment.inspecting, not player.equipment.inspecting)
		return
	if local_respawn > 0:
		local_respawn -= delta
		if local_respawn <= 0:
			player.reset_for_match(district.LAYOUT.spawn)
	for actor in actors.values():
		if actor.health <= 0:
			actor.respawn_left -= delta
			if actor.respawn_left <= 0:
				actor.reset_at(actor.spawn_point)
			continue
		if actor.bot:
			step_bot(actor, delta)
		else:
			step_remote(actor, delta)
	if mode == Mode.HOST:
		tick_left -= delta
		if tick_left <= 0:
			tick_left = SNAPSHOT_INTERVAL
			if not multiplayer.get_peers().is_empty():
				send_snapshot()

func all_targets() -> Array:
	var list := actors.values()
	list.append(player)
	return list

func clear_line(from_actor: Node3D, to_actor: Node3D) -> bool:
	var from := from_actor.global_position + Vector3.UP * 1.25
	var to := to_actor.global_position + Vector3.UP * 1.10
	var ray := PhysicsRayQueryParameters3D.create(from, to, 3, [from_actor.get_rid()])
	var hit := get_world_3d().direct_space_state.intersect_ray(ray)
	return not hit.is_empty() and hit.collider == to_actor

func decide_bot(actor: CharacterBody3D) -> void:
	var best: Node3D
	var best_distance := 24.0 * 24.0
	for candidate in all_targets():
		if candidate == actor or candidate.team == actor.team or candidate.health <= 0:
			continue
		var distance: float = actor.global_position.distance_squared_to(candidate.global_position)
		if distance < best_distance and clear_line(actor, candidate):
			best = candidate
			best_distance = distance
	if best != actor.target:
		actor.reaction_left = randf_range(0.30, 0.65)
	actor.target = best
	if is_instance_valid(best):
		actor.goal = best.global_position
		actor.has_goal = true
	elif not actor.has_goal or actor.global_position.distance_to(actor.goal) < 1.5 or actor.path_index >= actor.path.size():
		# Wander through the city rather than knowing an unseen enemy's location.
		actor.goal = navigation.safe_point(Vector3(randf_range(-19, 19), 0, randf_range(-20, 20)))
		actor.has_goal = true
	actor.path = navigation.route(actor.global_position, actor.goal)
	actor.path_index = 0

func step_bot(actor: CharacterBody3D, delta: float) -> void:
	actor.decision_left -= delta
	actor.reaction_left = maxf(0.0, actor.reaction_left - delta)
	actor.cooldown = maxf(0.0, actor.cooldown - delta)
	if actor.decision_left <= 0:
		actor.decision_left = randf_range(0.35, 0.55)
		decide_bot(actor)
	var move := Vector3.ZERO
	var look := Vector3.ZERO
	var speed := 2.3
	var target = actor.target
	if is_instance_valid(target) and target.health > 0:
		var offset: Vector3 = target.global_position - actor.global_position
		offset.y = 0
		look = offset.normalized()
		# Deliberately forgiving arcade AI: short range, reaction delay and
		# occasional misses. Cover and teammates block the virtual hit.
		if offset.length() < 13.0 and clear_line(actor, target):
			if actor.cooldown <= 0.0 and actor.reaction_left <= 0.0:
				actor.cooldown = randf_range(0.65, 1.10)
				actor.shot_effect()
				shots[actor.actor_id] += 1
				if randf() < lerpf(0.60, 0.22, clampf(offset.length() / 13.0, 0, 1)):
					damage(target, 8)
			var sideways := Vector3(-look.z, 0, look.x) * float(actor.strafe_sign)
			if offset.length() > 3.5 and offset.length() < 10.0 and navigation.can_walk(actor.position + sideways * 1.25):
				actor.step_motion(delta, sideways, 0.7)
			else:
				actor.step_motion(delta, Vector3.ZERO, 0.0)
			actor.stuck_time = 0.0
			face_direction(actor, look, delta)
			return
	while actor.path_index < actor.path.size():
		var waypoint: Vector3 = actor.path[actor.path_index] - actor.global_position
		waypoint.y = 0
		if waypoint.length() < 0.37:
			actor.path_index += 1
		else:
			move = waypoint.normalized()
			break
	# Mild local separation reduces queues at street junctions, while the
	# physical capsule and grid clearance still keep actors out of walls.
	for other in actors.values():
		if other == actor or other.health <= 0:
			continue
		var away: Vector3 = actor.position - other.position
		away.y = 0
		var distance := away.length()
		if distance > 0.01 and distance < 0.95:
			move += away.normalized() * (0.95 - distance) * 0.85
	move = move.limit_length()
	if move.length_squared() > 0.02:
		face_direction(actor, move, delta)
	actor.step_motion(delta, move, speed)
	if move.length_squared() > 0.2 and actor.get_real_velocity().length() < 0.25:
		actor.stuck_time += delta
		if actor.stuck_time > 0.8:
			actor.has_goal = false
			actor.decision_left = 0.0
			actor.stuck_time = 0.0
	else:
		actor.stuck_time = 0.0

func face_direction(actor: Node3D, direction: Vector3, delta: float) -> void:
	if direction.length_squared() > 0.01:
		actor.rotation.y = lerp_angle(actor.rotation.y, atan2(-direction.x, -direction.z), 1.0 - exp(-9.0 * delta))

func damage(target: Node, amount: int) -> void:
	if not is_authority_simulation() or target.health <= 0:
		return
	if target == player:
		player.apply_match_health(maxi(0, player.health - amount))
		if player.health == 0:
			local_respawn = 2.0
	else:
		target.health = maxi(0, target.health - amount)
		if target.health == 0:
			target.set_live(false)
			target.respawn_left = 2.0

func local_shot(contact: Dictionary) -> void:
	if not is_authority_simulation() or player.health <= 0:
		return
	shots[1] = int(shots.get(1, 0)) + 1
	var target: Object = contact.get("collider")
	if is_instance_valid(target) and target in actors.values() and target.team != player.team:
		damage(target, 20)

@rpc("any_peer", "call_remote", "unreliable_ordered", 0)
func submit_input(seq: int, move: Vector2, run: bool, yaw: float, pitch: float, jump: int, reload: int, pulse: int, firing: bool, equipped: bool) -> void:
	if mode != Mode.HOST:
		return
	var sender := multiplayer.get_remote_sender_id()
	if not actors.has(sender):
		return
	var actor: CharacterBody3D = actors[sender]
	var now := Time.get_ticks_msec()
	if not move.is_finite() or not is_finite(yaw) or not is_finite(pitch) or seq <= actor.last_sequence or now - actor.last_input_ms < 12:
		return
	actor.last_input_ms = now
	actor.last_sequence = seq
	actor.input_move = move.limit_length()
	actor.input_run = run and actor.input_move.length() > 0.73 and actor.input_move.normalized().y <= -0.75
	actor.rotation.y = wrapf(yaw, -PI, PI)
	actor.aim_pitch = clampf(pitch, -1.45, 1.45)
	actor.input_jump = actor.input_jump or jump > actor.last_jump
	actor.input_reload = actor.input_reload or reload > actor.last_reload
	actor.pulse_pending = actor.pulse_pending or pulse > actor.last_pulse
	actor.last_jump = maxi(actor.last_jump, jump)
	actor.last_reload = maxi(actor.last_reload, reload)
	actor.last_pulse = maxi(actor.last_pulse, pulse)
	actor.input_fire = firing
	actor.input_enabled = equipped

func step_remote(actor: CharacterBody3D, delta: float) -> void:
	if Time.get_ticks_msec() - actor.last_input_ms > 400:
		actor.input_move = Vector2.ZERO
		actor.input_fire = false
		actor.input_jump = false
		actor.pulse_pending = false
	var movement: Vector2 = actor.input_move
	var direction := actor.transform.basis * Vector3(movement.x, 0, movement.y)
	actor.step_motion(delta, direction, 3.6 if actor.input_run else 1.65, actor.input_jump)
	actor.input_jump = false
	actor.cooldown = maxf(0.0, actor.cooldown - delta)
	if actor.reload_left > 0:
		actor.reload_left = maxf(0.0, actor.reload_left - delta)
		if actor.reload_left <= 0:
			actor.rounds = 30
			actor.mags -= 1
	if (actor.input_reload or actor.rounds <= 0) and actor.reload_left <= 0 and actor.rounds < 30 and actor.mags > 0:
		actor.reload_left = 3.0 if actor.rounds == 0 else 2.4
	actor.input_reload = false
	if actor.reload_left > 0 or not actor.input_enabled:
		actor.pulse_pending = false
	if not actor.input_enabled or actor.cooldown > 0 or actor.reload_left > 0 or actor.rounds <= 0:
		return
	if not actor.pulse_pending:
		return
	actor.pulse_pending = false
	actor.cooldown = 0.10
	actor.rounds -= 1
	actor.shot_effect()
	shots[actor.actor_id] += 1
	var start := actor.global_position + Vector3.UP * 1.624 - actor.global_basis.z * 0.145
	var forward := Basis(Vector3.UP, actor.rotation.y) * Basis(Vector3.RIGHT, actor.aim_pitch) * Vector3.FORWARD
	var ray := PhysicsRayQueryParameters3D.create(start, start + forward * 60.0, 3, [actor.get_rid()])
	var hit := get_world_3d().direct_space_state.intersect_ray(ray)
	if not hit.is_empty():
		var target: Object = hit.collider
		if (target == player or target in actors.values()) and target.team != actor.team:
			damage(target, 20)

func snapshot_actor(id: int, body: CharacterBody3D) -> Array:
	var speed := Vector2(body.velocity.x, body.velocity.z).length()
	return [id, body.team, body.global_position, body.rotation.y, body.health, speed,
		int(shots.get(id, 0)), body.rounds if id != 1 else player.avatar.rounds,
		body.mags if id != 1 else player.avatar.mags,
		body.reload_left if id != 1 else player.avatar.reload_left]

func send_snapshot() -> void:
	var state: Array = [snapshot_actor(1, player)]
	for id in actors:
		state.append(snapshot_actor(id, actors[id]))
	receive_snapshot.rpc(state, counts)

@rpc("authority", "call_remote", "unreliable_ordered", 1)
func receive_snapshot(state: Array, bot_counts: Array) -> void:
	if mode != Mode.CLIENT:
		return
	var seen := {}
	counts = bot_counts.duplicate()
	for entry in state:
		var id: int = entry[0]
		seen[id] = true
		if id == local_id:
			if not received_state:
				player.rotation.y = PI if entry[1] == RED else 0.0
				player.view_pitch = 0.0
				player.reconcile_match_position(entry[2], true)
				received_state = true
			status = "Connected · server authoritative"
			local_team = entry[1]
			player.team = local_team
			player.server_rounds = entry[7]
			player.server_mags = entry[8]
			player.server_reload_left = entry[9]
			# Keep a responsive local animation, but correct idle ammo drift after
			# packet loss. The server's ammo and cooldown always decide hits.
			if entry[9] <= 0.0 and player.avatar.reload_left <= 0.0 and not player.avatar.fire_preview_held:
				player.avatar.rounds = entry[7]
				player.avatar.mags = entry[8]
			var old_health: int = player.health
			player.apply_match_health(entry[4])
			player.reconcile_match_position(entry[2], old_health == 0 or entry[4] == 0)
			if entry[4] > 0 and old_health == 0:
				player.avatar.rounds = entry[7]
				player.avatar.mags = entry[8]
				player.avatar.reload_left = 0
			continue
		if not actors.has(id):
			add_actor(id, entry[1], entry[2], true)
		var actor: CharacterBody3D = actors[id]
		actor.replica_position = entry[2]
		actor.replica_yaw = entry[3]
		actor.replica_speed = entry[5]
		actor.health = entry[4]
		actor.set_live(actor.health > 0)
		if entry[6] != shots.get(id, 0):
			actor.shot_effect()
			shots[id] = entry[6]
	for id in actors.keys():
		if not seen.has(id):
			remove_actor(id)
