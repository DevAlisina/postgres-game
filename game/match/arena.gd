extends Node3D
## Shared offline/listen-server simulation. Only the authority decides scores,
## health, spawns, positions and bot behaviour. Clients send bounded inputs.
const Actor = preload("res://game/match/arena_actor.gd")
const SmokeVolume = preload("res://game/effects/smoke_volume.gd")
const Audio = preload("res://game/audio/arena_audio.gd")
const FLASH_DURATION := 5.0
const Discovery = preload("res://game/match/lan_discovery.gd")
var discovery := Discovery.new()
const PORT := 24567
const MAX_CLIENTS := 7
const MAX_BOTS := 12
const TICK := 0.05
const Flow = preload("res://game/ui/game_flow.gd")
var district: Node3D
var player: CharacterBody3D
var grid := AStarGrid2D.new()
var actors: Dictionary = {}
var counts := [5, 5]
var scores := [0, 0]
var status := "Offline"
var mode := "offline"
var elapsed := 0.0
var local_respawn := 0.0
var input_frame := 0
var jump_serial := 0
var reload_serial := 0
var local_team := 0
var requested_team := -1
var client_ready := false
var last_snapshot := -1
var snapshot_serial := 0
var received_audio_events := 0
var next_id := -1
var local_tag_cooldown := 0.0
var has_local_snapshot := false
var local_spawn := Vector3.ZERO
var join_address := ""
var join_port := PORT
var redirecting := false
var host_port := PORT
var host_addresses := ""
var round_phase := "practice"
var round_left := 0.0
var round_duration := 300
var result_local_id := 0
var personal_stats := {}
var standings: Array = []
# Retain identity of participants who leave before results are calculated.
var participant_profiles := {}
var local_name := "Player"
# UI identity is independent of ENet IDs and survives respawn/other departures.
var next_human_number := 2
var local_number := 1

func local_participant_id() -> int:
	return multiplayer.get_unique_id() if mode == "client" else 1

func participant_number(id: int) -> int:
	if id < 0: return -id
	if id == local_participant_id(): return local_number
	if id == 1: return 1
	return int(participant_profiles.get(id,{}).get("number",0))

func participant_badge(id: int) -> String:
	var number := participant_number(id)
	return ("B%d" % number if id < 0 else str(number)) if number > 0 else "…"

func human_team_roster() -> Array:
	var rows := []
	var self_id := local_participant_id()
	rows.append({"id":self_id,"number":local_number,"name":local_name,"team":local_team,"hp":player.health,"local":true})
	for id in actors:
		var unit: Node = actors[id]
		if unit.bot or unit.team != local_team or id == self_id: continue
		rows.append({"id":id,"number":participant_number(id),"name":participant_name(id),"team":unit.team,"hp":unit.health,"local":false})
	rows.sort_custom(func(a,b): return a.number < b.number)
	return rows

func participant_name(id: int) -> String:
	if id == (multiplayer.get_unique_id() if mode == "client" else 1): return local_name
	return str(participant_profiles.get(id, {}).get("name", "NPC %d" % -id if id < 0 else "Player %d" % id))

func participant_team(id: int) -> int:
	if id == (multiplayer.get_unique_id() if mode == "client" else 1): return local_team
	return int(participant_profiles.get(id, {}).get("team", -1))

func set_participant_profile(id: int, team: int, nickname: String, number: int = 0) -> void:
	var cleaned := Flow.clean_name(nickname)
	var previous: Dictionary = participant_profiles.get(id,{})
	if number <= 0: number = int(previous.get("number",0))
	if id < 0: number = -id
	elif id == 1: number = 1
	elif number == 0 and mode != "client":
		number = next_human_number
		next_human_number += 1
	participant_profiles[id] = {"team": team, "name": cleaned if not cleaned.is_empty() else ("NPC %d" % -id if id < 0 else "Player %d" % id), "number":number}
	if actors.has(id): actors[id].set_badge(participant_badge(id))


func select_local_team(team: int) -> void:
	if team not in [0, 1] or mode == "client": return
	local_team = team
	local_spawn = spawn_position(team, 5)
	player.position = local_spawn
	player.velocity = Vector3.ZERO
	player.reset_physics_interpolation()

func start_round(duration: int) -> void:
	round_duration = clampi(duration, 120, 600)
	round_phase = "warmup"
	round_left = 10.0
	scores = [0, 0]
	personal_stats.clear()

func advance_round(delta: float) -> void:
	if round_phase not in ["warmup", "live"]: return
	round_left = maxf(0, round_left - delta)
	if round_left > 0: return
	if round_phase == "warmup":
		round_phase = "live"
		round_left = round_duration
	else:
		round_phase = "results"
		result_local_id = local_participant_id()
		standings.clear()
		var ids := actors.keys()
		ids.append(1)
		for id in personal_stats:
			if not ids.has(id): ids.append(id)
		for id in ids:
			var stats: Vector3i = personal_stats.get(id, Vector3i.ZERO)
			standings.append([id, stats.x, stats.y, stats.z, participant_name(id), participant_team(id), participant_badge(id)])
		standings.sort_custom(func(a: Array,b: Array):
			if a[1] != b[1]: return a[1] > b[1]
			if a[2] != b[2]: return a[2] < b[2]
			if a[3] != b[3]: return a[3] > b[3]
			return a[0] < b[0])
		if mode == "host" and not multiplayer.get_peers().is_empty():
			for peer in multiplayer.get_peers():
				if actors.has(peer): finish_remote.rpc_id(peer,scores,standings)

@rpc("authority", "call_remote", "reliable")
func finish_remote(tally: Array, rows: Array) -> void:
	if mode != "client": return
	result_local_id = local_participant_id()
	scores = tally
	standings = rows
	round_left = 0
	round_phase = "results"

func combat_active() -> bool:
	return round_phase == "practice" or round_phase == "live"

func confine_spawn(unit: CharacterBody3D, center: Vector3) -> void:
	if round_phase != "warmup": return
	var offset := Vector2(unit.position.x - center.x, unit.position.z - center.z)
	if offset.length_squared() <= 9: return
	var inside := offset.limit_length(3)
	unit.position.x = center.x + inside.x
	unit.position.z = center.z + inside.y


func _ready() -> void:
	name = "Arena"
	var saved_name := Flow.player_name()
	if not saved_name.is_empty(): local_name = saved_name
	add_child(discovery)
	process_mode = Node.PROCESS_MODE_ALWAYS
	build_grid()
	multiplayer.peer_connected.connect(_peer_connected)
	multiplayer.peer_disconnected.connect(_peer_disconnected)
	multiplayer.connected_to_server.connect(_connected)
	multiplayer.connection_failed.connect(_failed)
	multiplayer.server_disconnected.connect(_failed)
	set_counts(5, 5)

func build_grid() -> void:
	grid = district.navigation.grid
	local_spawn = district.map_spawn

func nearest_cell(pos: Vector3) -> Vector2i:
	return district.navigation.nearest_cell(pos)

func spawn_position(team: int, index: int) -> Vector3:
	return district.navigation.spawn_position(team, index)

func add_actor(id: int, team: int, is_bot: bool, pos: Vector3) -> Node:
	var unit := Actor.new()
	unit.name = "Actor_%s" % str(id).replace("-", "bot")
	unit.participant_id = id
	unit.team = team
	unit.bot = is_bot
	unit.replica = mode == "client"
	unit.position = pos
	unit.decision_left = randf_range(0.05, 0.55)
	unit.action_left = randf_range(0.8, 1.6)
	add_child(unit)
	actors[id] = unit
	set_participant_profile(id, team, "")
	unit.set_meta("warmup_spawn", pos)
	return unit

func remove_actor(id: int) -> void:
	var unit: Node = actors[id]
	actors.erase(id)
	remove_child(unit)
	unit.queue_free()

func set_counts(blue: int, red: int) -> void:
	if mode == "client": return
	counts = [clampi(blue, 0, MAX_BOTS), clampi(red, 0, MAX_BOTS)]
	for team in range(2):
		var existing: Array = []
		for id in actors:
			if actors[id].bot and actors[id].team == team:
				existing.append(id)
		while existing.size() > counts[team]:
			remove_actor(existing.pop_back())
		while existing.size() < counts[team]:
			var id := next_id
			next_id -= 1
			add_actor(id, team, true, spawn_position(team, existing.size()))
			existing.append(id)

func host(port: int = PORT) -> bool:
	if mode != "offline": return false
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_server(port, MAX_CLIENTS)
	if err != OK:
		status = "Host failed: " + error_string(err)
		return false
	multiplayer.multiplayer_peer = peer
	mode = "host"
	var ips := PackedStringArray()
	for ip in IP.get_local_addresses():
		if ip.is_valid_ip_address() and ":" not in ip and not ip.begins_with("127."):
			ips.append(ip)
	host_port = port
	host_addresses = ", ".join(ips)
	discovery.start_host(port, district.map_id)
	update_host_status()
	return true

func join(address: String, port: int = PORT) -> bool:
	if mode != "offline" or address.strip_edges().is_empty(): return false
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_client(address.strip_edges(), port)
	if err != OK:
		status = "Join failed: " + error_string(err)
		return false
	for id in actors.keys():
		remove_actor(id)
	mode = "client"
	join_address = address.strip_edges()
	join_port = port
	client_ready = false
	last_snapshot = -1
	has_local_snapshot = false
	player.reset_controls()
	player.velocity = Vector3.ZERO
	multiplayer.multiplayer_peer = peer
	status = "Connecting..."
	return true

func shutdown_network() -> void:
	discovery.stop()
	if mode == "offline": return
	mode = "offline"
	multiplayer.multiplayer_peer.close()
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()

func _exit_tree() -> void:
	shutdown_network()

func disconnect_session() -> void:
	if mode == "offline": return
	shutdown_network()
	for id in actors.keys():
		remove_actor(id)
	mode = "offline"
	round_phase = "practice"
	result_local_id = 0
	round_left = 0
	standings.clear()
	participant_profiles.clear()
	next_human_number = 2
	local_number = 1
	status = "Offline"
	local_team = 0
	requested_team = -1
	local_spawn = district.map_spawn
	player.health = 100
	player.set_meta("ammo_stash",{})
	player.throw_stock = [2, 2, 2]
	player.blind = 0
	player.smoke_cover = 0
	for cloud in clouds: cloud.node.queue_free()
	clouds.clear()
	for projectile in projectiles: projectile.node.queue_free()
	projectiles.clear()
	Audio.impairment(0)
	player.reset_controls()
	player.avatar.rounds = player.avatar.CAPACITY
	player.avatar.mags = player.avatar.MAX_MAGS
	player.avatar.reload_left = 0
	player.collision_layer = 4
	player.position = local_spawn
	player.velocity = Vector3.ZERO
	player.reset_physics_interpolation()
	local_respawn = 0
	scores = [0, 0]
	set_counts(counts[0], counts[1])

func _failed() -> void:
	if round_phase == "results":
		shutdown_network()
		return
	disconnect_session()
	status = "Connection closed / failed"

func _connected() -> void:
	status = "Connected; waiting for arena"
	district.get_node("MapHandshake").request_map.rpc_id(1)

func negotiated_map(host_map: String) -> void:
	if host_map != district.map_id:
		require_map(host_map)
	else:
		arena_ready.rpc_id(1, district.map_id, local_name, requested_team)

func update_host_status() -> void:
	status = "Hosting UDP %d · %d connected\n%s" % [host_port, multiplayer.get_peers().size(), host_addresses]
	if discovery.mode != "host": status += "\nDiscovery unavailable; manual IP still works."

func _peer_connected(_id: int) -> void:
	if mode == "host":
		update_host_status()

func _peer_disconnected(id: int) -> void:
	if mode == "host" and actors.has(id):
		remove_actor(id)
	if mode == "host":
		update_host_status()

@rpc("any_peer", "call_remote", "reliable")
func arena_ready(client_map: String, nickname := "", team_choice := -1) -> void:
	if mode != "host": return
	var id := multiplayer.get_remote_sender_id()
	if id <= 1 or actors.has(id): return
	if client_map != district.map_id:
		require_map.rpc_id(id, district.map_id)
		return
	var team := 1
	var humans := [0, 0]
	humans[local_team] = 1
	for unit in actors.values():
		if not unit.bot: humans[unit.team] += 1
	if humans[0] < humans[1]: team = 0
	if team_choice in [0, 1]: team = team_choice
	add_actor(id, team, false, spawn_position(team, 6 + humans[team]))
	set_participant_profile(id, team, nickname)
	accept_player.rpc_id(id, team)
	if round_phase == "results": finish_remote.rpc_id(id,scores,standings)
	for door_id in district.doors:
		var door: Node = district.doors[door_id]
		door_state.rpc_id(id, door_id, door.opened, door.target_angle, true)
	for cloud in clouds:
		if cloud.kind == 1: sync_smoke.rpc_id(id, cloud.node.global_position, cloud.time)

@rpc("authority", "call_remote", "reliable")
func require_map(map_id: String) -> void:
	if mode != "client" or redirecting or client_ready: return
	if map_id == district.map_id: return
	redirecting = true
	status = "Loading host map..."
	redirect_to_map.call_deferred(map_id)

func redirect_to_map(map_id: String) -> void:
	if Flow.launch(get_tree(), "join", map_id, join_address, join_port, round_duration, requested_team) != OK:
		disconnect_session()
		status = "Host map is not installed"

# Door state is authoritative; the local reach animation still uses the
# original handle target. Late joiners get current state before snapshots.
func use_door(door: Node3D) -> void:
	var id := str(door.get_meta("door_id", ""))
	if id.is_empty():
		if mode != "client": door.toggle(player)
		return
	if player.health <= 0: return
	if mode == "client":
		if client_ready: request_door.rpc_id(1, id)
	else:
		toggle_door(id, player)

@rpc("any_peer", "call_remote", "reliable")
func request_door(id: String) -> void:
	if mode != "host": return
	var peer := multiplayer.get_remote_sender_id()
	if not actors.has(peer): return
	var unit: Node = actors[peer]
	if unit.health <= 0: return
	if toggle_door(id, unit):
		unit.reach_event += 1

func door_in_range(door: Node3D, user: Node3D, radius: float) -> bool:
	var offset := Basis(Vector3.UP,door.closed_angle).inverse()*(user.global_position-door.global_position)
	return absf(offset.y) < .65 and absf(offset.z) <= radius and offset.x >= -.3 and offset.x <= door.width+.3

func open_door(door: Node3D) -> void:
	if player.health <= 0 or door.opened: return
	var id := str(door.get_meta("door_id",""))
	if mode == "client":
		if client_ready: request_open_door.rpc_id(1,id)
	elif not id.is_empty():
		open_door_for(id,player)

@rpc("any_peer", "call_remote", "reliable")
func request_open_door(id: String) -> void:
	if mode != "host": return
	var unit = actors.get(multiplayer.get_remote_sender_id())
	if is_instance_valid(unit) and not unit.bot and unit.health > 0:
		if open_door_for(id,unit): unit.reach_event += 1

func open_door_for(id: String, unit: Node3D) -> bool:
	if not district.doors.has(id) or round_phase == "results": return false
	var door: Node = district.doors[id]
	if door.opened or not door_in_range(door,unit,1.5): return false
	return toggle_door(id,unit)

func toggle_door(id: String, user: Node3D) -> bool:
	if not district.doors.has(id): return false
	var door: Node = district.doors[id]
	if user.global_position.distance_to(door.global_position) > 2.8: return false
	door.toggle(user)
	if mode == "host":
		for peer in multiplayer.get_peers():
			if actors.has(peer): door_state.rpc_id(peer,id,door.opened,door.target_angle,false)
	return true

@rpc("authority", "call_remote", "reliable")
func door_state(id: String, opened: bool, angle: float, immediate: bool) -> void:
	if mode != "client" or not district.doors.has(id): return
	district.doors[id].apply_state(opened, angle, immediate)

@rpc("authority", "call_remote", "reliable")
func accept_player(team: int) -> void:
	if mode != "client": return
	local_team = team
	client_ready = true
	status = "Connected · " + ("Blue" if team == 0 else "Red")

@rpc("any_peer", "call_remote", "unreliable_ordered", 1)
func receive_input(move: Vector2, yaw: float, pitch: float, running: bool, pressed: bool, jump_id: int, reload_id: int, inspecting: bool) -> void:
	if mode != "host": return
	var id := multiplayer.get_remote_sender_id()
	if not actors.has(id) or actors[id].bot: return
	if not move.is_finite() or not is_finite(yaw) or not is_finite(pitch): return
	var unit: Node = actors[id]
	unit.input_age = 0.0
	unit.movement = move.limit_length()
	unit.rotation.y = wrapf(yaw, -PI, PI)
	unit.pitch = clampf(pitch, -1.45, 1.45)
	unit.run = running and unit.movement.y < -0.1
	unit.inspect_pose = inspecting
	unit.action = pressed and not inspecting
	if jump_id != unit.last_jump:
		unit.jump = true
		unit.last_jump = jump_id
	if reload_id != unit.last_reload:
		unit.reload = true
		unit.last_reload = reload_id

func client_input(move: Vector2, running: bool, pressed: bool, jumped: bool) -> void:
	if mode != "client" or not client_ready: return
	if jumped: jump_serial += 1
	input_frame += 1
	if input_frame % 3 == 0 or jumped:
		receive_input.rpc_id(1, move, player.rotation.y, player.view_pitch, running, pressed, jump_serial, reload_serial, player.equipment.inspecting)

func client_reload() -> void:
	if mode == "client" and client_ready: reload_remote.rpc_id(1)

@rpc("any_peer","reliable")
func reload_remote() -> void:
	var unit = actors.get(multiplayer.get_remote_sender_id())
	if mode == "host" and round_phase != "results" and is_instance_valid(unit) and not unit.bot and unit.health > 0:
		if unit.reload_left <= 0 and unit.mags > 0 and unit.rounds < unit.avatar.CAPACITY and not unit.inspect_pose:
			start_unit_reload(unit)

func _physics_process(delta: float) -> void:
	if mode == "offline" and get_tree().paused: return
	if mode != "client": advance_round(delta)
	if round_phase == "results":
		if mode == "host":
			elapsed += delta
			if elapsed >= TICK:
				elapsed = fmod(elapsed,TICK)
				broadcast()
		return
	step_effects(delta)
	player.smoke_cover = 0
	for cloud in clouds:
		if cloud.kind == 1:
			player.smoke_cover = maxf(player.smoke_cover,cloud.node.coverage_at(player.camera.global_position))
	for unit in actors.values():
		unit.blind = maxf(0,unit.blind-delta)
		if mode == "client":
			unit.position = unit.position.lerp(unit.target_position, 1.0 - exp(-16.0 * delta))
			unit.rotation.y = lerp_angle(unit.rotation.y, unit.target_yaw, 1.0 - exp(-16.0 * delta))
		elif unit.health <= 0:
			unit.respawn_left -= delta
			if unit.respawn_left <= 0:
				unit.position = spawn_position(unit.team, absi(unit.participant_id) % 10)
				unit.velocity = Vector3.ZERO
				unit.health = 100
				unit.set_meta("ammo_stash",{})
				unit.blind = 0
				unit.rounds = unit.avatar.CAPACITY
				unit.mags = 4
				unit.reload_left = 0
				unit.reload_duration = 0
				unit.visual_ready = false
				unit.visual_hold = 0.0
				unit.inspect_pose = false
				unit.flash = 0.0
				unit.path.clear()
				unit.movement = Vector2.ZERO
				unit.action = false
				unit.jump = false
				unit.reset_physics_interpolation()
		elif round_phase == "results":
			unit.velocity = Vector3.ZERO
			unit.visual_ready = false
		elif unit.bot:
			if round_phase != "warmup": bot_step(unit, delta)
		else:
			remote_step(unit, delta)
			confine_spawn(unit, unit.get_meta("warmup_spawn", unit.position))
		unit.animate(delta)
	if mode == "client": return
	local_tag_cooldown = maxf(0, local_tag_cooldown - delta)
	if player.health <= 0:
		local_respawn -= delta
		if local_respawn <= 0:
			player.health = 100
			player.set_meta("ammo_stash",{})
			player.blind = 0
			player.collision_layer = 4
			player.position = local_spawn
			player.velocity = Vector3.ZERO
			player.avatar.rounds = player.avatar.CAPACITY
			player.avatar.mags = player.avatar.MAX_MAGS
			player.avatar.reload_left = 0
			player.reset_physics_interpolation()
	if mode == "host":
		elapsed += delta
		if elapsed >= TICK:
			elapsed = fmod(elapsed, TICK)
			broadcast()

func bot_step(unit: Node, delta: float) -> void:
	if unit.blind > 0:
		unit.visual_ready = false
		move_unit(unit,Vector3.ZERO,delta,false)
		return
	advance_reload(unit, delta)
	unit.run = true
	unit.visual_ready = false
	# NPC timing remains the existing staggered arena decision cadence.
	if unit.rounds == 0 and unit.reload_left <= 0:
		unit.mags = maxi(unit.mags, 1)
		start_unit_reload(unit)
	unit.decision_left -= delta
	unit.action_left -= delta
	if unit.decision_left <= 0:
		unit.decision_left = randf_range(0.55, 0.85)
		var target := closest_opponent(unit)
		var goal: Vector3
		if is_instance_valid(target):
			# Vary destination slightly so a team doesn't converge to one cell.
			var angle := float(absi(unit.participant_id) % 10) * TAU / 10.0
			goal = target.global_position if district.navigation.layered else target.global_position + Vector3(cos(angle), 0, sin(angle)) * 2.2
		elif not unit.path.is_empty():
			goal = unit.path[-1]
		else:
			goal = Vector3(randf_range(-18,18), 0, randf_range(-18,18))
		unit.path = district.navigation.route(unit.position, goal)
		if unit.path.size() > 1 and not district.navigation.layered: unit.path.remove_at(0)
	var wish := Vector3.ZERO
	while not unit.path.is_empty():
		var waypoint := Vector3(unit.path[0].x, unit.position.y, unit.path[0].z)
		var threshold := 0.12 if district.navigation.layered else 0.35
		if unit.position.distance_to(waypoint) < threshold:
			unit.path.remove_at(0)
		else:
			wish = unit.position.direction_to(waypoint)
			break
	# Open an interactive door if the next part of the path crosses its
	# closed leaf. Only authority drives this; replicas receive door state.
	if district.navigation.layered and not unit.path.is_empty():
		for id in district.doors:
			var door: Node = district.doors[id]
			if door.opened: continue
			var offset: Vector3 = unit.position - door.position
			var local := Basis(Vector3.UP,door.closed_angle).inverse()*offset
			if absf(local.y)<0.5 and absf(local.z)<1.0 and local.x>-0.3 and local.x<door.width+0.3:
				var next: Vector3 = Basis(Vector3.UP,door.closed_angle).inverse()*(unit.path[mini(4,unit.path.size()-1)]-door.position)
				if local.z*next.z <= 0:
					toggle_door(id,unit)
					unit.reach_event += 1
					wish = Vector3.ZERO
					break
	if unit.action_left <= 0:
		unit.action_left = randf_range(0.7, 1.3)
		var target := closest_opponent(unit)
		if unit.reload_left <= 0 and unit.rounds > 0 and is_instance_valid(target) and unit.position.distance_to(target.position) < 14.0 and clear_view(unit, target):
			unit.rounds -= 1
			unit.note_pulse()
			emit_audio(0,unit.participant_id,unit.equipment.visual_effect_position(),unit.avatar.weapon)
			if randf() < 0.62:
				damage(target, 8, unit.team, unit.participant_id)
			wish = Vector3.ZERO
	if wish.length_squared() > 0.01:
		unit.rotation.y = lerp_angle(unit.rotation.y, atan2(-wish.x, -wish.z), minf(1, delta * 7))
	# Soft spatial separation prevents stacking without expensive avoidance agents.
	for other in actors.values():
		if other == unit or other.health <= 0: continue
		var away: Vector3 = unit.position - other.position
		if absf(away.y) > 1.0: continue
		away.y = 0
		if away.length_squared() > 0.001 and away.length_squared() < 0.85:
			wish += away.normalized() * 0.48
	move_unit(unit, wish.limit_length() * 2.15, delta, false)

func closest_opponent(unit: Node) -> Node3D:
	var best: Node3D = null
	var distance := INF
	if unit.team != local_team and player.health > 0:
		best = player
		distance = unit.position.distance_squared_to(player.position)
	for other in actors.values():
		if other.team == unit.team or other.health <= 0: continue
		var d: float = other.position.distance_squared_to(unit.position)
		if d < distance:
			best = other
			distance = d
	return best

func clear_view(from: Node3D, target: Node3D) -> bool:
	var a := from.global_position + Vector3.UP * 1.15
	var b := target.global_position + Vector3.UP * 1.15
	for cloud in clouds:
		if cloud.kind == 1 and cloud.node.blocks_view(a,b): return false
	var query := PhysicsRayQueryParameters3D.create(a, b, 1, [from.get_rid(), target.get_rid()])
	return get_world_3d().direct_space_state.intersect_ray(query).is_empty()

func move_unit(unit: CharacterBody3D, desired: Vector3, delta: float, jump: bool) -> void:
	unit.velocity.x = move_toward(unit.velocity.x, desired.x, 11.0 * delta)
	unit.velocity.z = move_toward(unit.velocity.z, desired.z, 11.0 * delta)
	if jump and unit.is_on_floor(): unit.velocity.y = 6.2
	if not unit.is_on_floor(): unit.velocity.y -= 19.0 * delta
	unit.move_and_slide()

func remote_step(unit: Node, delta: float) -> void:
	unit.input_age += delta
	if unit.input_age > 0.3:
		unit.movement = Vector2.ZERO
		unit.action = false
	var wish: Vector3 = unit.basis * Vector3(unit.movement.x, 0, unit.movement.y)
	move_unit(unit, wish * (3.6 if unit.run else 1.65), delta, unit.jump)
	unit.jump = false
	unit.action_left = maxf(0, unit.action_left - delta)
	advance_reload(unit, delta)
	if unit.reload_left <= 0 and unit.mags > 0 and not unit.inspect_pose and unit.reload and unit.rounds < unit.avatar.CAPACITY:
		start_unit_reload(unit)
	unit.reload = false
	unit.visual_ready = unit.action and unit.reload_left <= 0 and not unit.inspect_pose
	if combat_active() and unit.action and unit.action_left <= 0 and unit.rounds > 0 and unit.reload_left == 0:
		unit.action_left = Gear.ITEMS[unit.avatar.weapon][2]
		unit.rounds -= 1
		unit.note_pulse()
		emit_audio(0,unit.participant_id,unit.equipment.visual_effect_position(),unit.avatar.weapon)
		var direction := -Basis(Vector3.UP, unit.rotation.y).z
		direction = direction * cos(unit.pitch) + Vector3.UP * sin(unit.pitch)
		var origin: Vector3 = unit.global_position + Vector3.UP * 1.6
		var query := PhysicsRayQueryParameters3D.create(origin, origin + direction * 60, 5, [unit.get_rid()])
		var hit := get_world_3d().direct_space_state.intersect_ray(query)
		if not hit.is_empty():
			damage(hit.collider, Gear.ITEMS[unit.avatar.weapon][3], unit.team, unit.participant_id)
			if hit.collider is StaticBody3D:
				emit_audio(1 if hit.collider.get_meta("surface_sound","") == "metal" else 2,unit.participant_id,hit.position,0)
		extra_pellets(unit,origin,direction,unit.team)
		if unit.rounds == 0 and unit.mags > 0: start_unit_reload(unit)

func start_unit_reload(unit: Node) -> void:
	unit.reload_duration = float(Gear.ITEMS[unit.avatar.weapon][4]) + (0.6 if unit.rounds == 0 else 0.0)
	unit.reload_left = unit.reload_duration
	unit.visual_ready = false

func advance_reload(unit: Node, delta: float) -> void:
	if unit.reload_left > 0.0:
		unit.reload_left = maxf(0.0, unit.reload_left - delta)
		if unit.reload_left == 0.0:
			unit.rounds = unit.avatar.CAPACITY
			unit.mags = maxi(0, unit.mags - 1)

func local_pulse(contact: Dictionary) -> void:
	if not combat_active() or mode == "client" or player.health <= 0 or local_tag_cooldown > 0: return
	local_tag_cooldown = maxf(0.01,float(Gear.ITEMS[player.avatar.weapon][2])-0.02)
	emit_audio(0,1,player.equipment.visual_effect_position(),player.avatar.weapon)
	if not contact.is_empty():
		damage(contact.collider, Gear.ITEMS[player.avatar.weapon][3], local_team, 1)
		if contact.collider is StaticBody3D:
			emit_audio(1 if contact.collider.get_meta("surface_sound","") == "metal" else 2,1,contact.position,0)
	extra_pellets(player,player.camera.global_position,-player.camera.global_basis.z,local_team)

func damage(target: Node, amount: int, team: int, source := 0) -> void:
	if mode == "client" or not combat_active(): return
	if target != player and not target is Actor: return
	if target.health <= 0 or team == (local_team if target == player else target.team): return
	var victim: int = 1 if target == player else target.participant_id
	var killed: bool = amount >= target.health
	if killed:
		var deaths: Vector3i = personal_stats.get(victim, Vector3i.ZERO)
		deaths.y += 1
		personal_stats[victim] = deaths
	if source != 0:
		var stats: Vector3i = personal_stats.get(source, Vector3i.ZERO)
		stats.x += int(killed)
		stats.z += mini(amount, target.health)
		personal_stats[source] = stats
	if target == player:
		if local_team == team or player.health <= 0: return
		player.take_damage(amount)
		if player.health == 0:
			local_respawn = 2.5
			scores[team] += 1
	elif target is Actor and target.team != team and target.health > 0:
		target.health = maxi(0, target.health - amount)
		if target.health == 0:
			target.respawn_left = 2.5
			target.velocity = Vector3.ZERO
			scores[team] += 1

func broadcast() -> void:
	snapshot_serial += 1
	var states: Array = [[1, local_team, false, player.position, player.rotation.y, player.health,
		player.avatar.rounds, player.avatar.mags, player.avatar.reload_left, 0.0,
		player.avatar.reload_duration, player.get_real_velocity(), player.is_on_floor(),
		player.sprinting, player.avatar.preview_time >= 0.0, player.avatar.visual_pulse_serial,
		player.equipment.inspecting, player.avatar.reach_serial, player.avatar.reaching,player.avatar.weapon,local_name]]
	for id in actors:
		var unit: Node = actors[id]
		states.append([id, unit.team, unit.bot, unit.position, unit.rotation.y, unit.health,
			unit.rounds, unit.mags, unit.reload_left, unit.flash, unit.reload_duration,
			unit.get_real_velocity(), unit.is_on_floor(), unit.run,
			unit.visual_ready or unit.visual_hold > 0.0, unit.pulse_event, unit.inspect_pose,
			unit.reach_event, unit.avatar.reaching,unit.avatar.weapon,participant_name(id)])
		if not unit.bot: states[-1].append(loadout_state(unit))
	if not multiplayer.get_peers().is_empty():
		# Door pose follows the authority even if a closing leaf is held by
		# a character. Ordered actor snapshots also correct door interpolation.
		var angles := PackedFloat32Array()
		for door in district.doors.values(): angles.append(door.rotation.y)
		for peer in multiplayer.get_peers():
			if actors.has(peer): snapshot.rpc_id(peer,snapshot_serial, states, scores, counts, angles, [round_phase, round_left, standings])

@rpc("authority", "call_remote", "unreliable_ordered", 2)
func snapshot(serial: int, states: Array, tally: Array, bot_counts: Array, angles: PackedFloat32Array = PackedFloat32Array(), round_state: Array = []) -> void:
	if mode != "client" or not client_ready or serial <= last_snapshot: return
	last_snapshot = serial
	if round_phase == "results": return
	if round_state.size() == 3:
		if round_phase != round_state[0] and round_state[0] == "warmup": local_spawn = player.position
		round_phase = round_state[0]
		if round_phase == "results": result_local_id = local_participant_id()
		round_left = round_state[1]
		standings = round_state[2]
	scores = tally
	counts = bot_counts
	if angles.size()==district.doors.size():
		for i in range(angles.size()):
			district.doors.values()[i].target_angle = angles[i]
	var seen := {}
	for state in states:
		if state.size() < 19: continue # Shared V3 actor snapshot; all devices use the same build.
		var id: int = state[0]
		if id == multiplayer.get_unique_id():
			if state.size() >= 20:
				if player.avatar.weapon != state[19]:
					player.avatar.preview_time = -1
					player.avatar.ready_hold = 0
					player.reload_sound_phase = 0
					player.avatar.reset_equipment_motion()
				player.avatar.weapon = state[19]
				player.equipment.select(state[19])
			if player.health > state[5]: player.take_damage(player.health - state[5])
			var revived: bool = player.health == 0 and state[5] > 0
			player.health = state[5]
			if revived: player.blind = 0
			player.collision_layer = 4 if player.health > 0 else 0
			var server_pos: Vector3 = state[3]
			if not has_local_snapshot or revived or player.position.distance_to(server_pos) > 2.0:
				player.position = server_pos
				player.velocity = Vector3.ZERO
				player.reset_physics_interpolation()
			else:
				player.position = player.position.lerp(server_pos, 0.32)
			if not has_local_snapshot: local_spawn = server_pos
			has_local_snapshot = true
			player.avatar.rounds = state[6]
			player.avatar.mags = state[7]
			if state.size() >= 22:
				var inventory: PackedInt32Array = state[21]
				player.loadout = [inventory[0],inventory[1]]
				player.active_slot = inventory[2]
				player.slot_ammo[1-player.active_slot] = Vector2i(inventory[3],inventory[4])
				if inventory.size() >= 6: local_number = inventory[5]
			if state[8] > 0:
				player.avatar.reload_duration = maxf(float(state[10]), 0.001)
				player.avatar.reload_left = state[8]
			elif player.avatar.reload_left > 0:
				player.avatar.reload_left = 0
			continue
		seen[id] = true
		if not actors.has(id):
			add_actor(id, state[1], state[2], state[3])
		if state.size() >= 21:
			var number := 0
			if not state[2] and state.size() >= 22:
				var inventory: PackedInt32Array = state[21]
				if inventory.size() >= 6: number = inventory[5]
			set_participant_profile(id, state[1], str(state[20]),number)
		var unit: Node = actors[id]
		if unit.position.distance_to(state[3]) > 5.0:
			unit.position = state[3]
			unit.reset_physics_interpolation()
		unit.target_position = state[3]
		unit.target_yaw = state[4]
		if state.size() >= 20:
			unit.avatar.weapon = state[19]
			unit.equipment.select(state[19])
		unit.health = state[5]
		unit.rounds = state[6]
		unit.mags = state[7]
		unit.reload_left = state[8]
		unit.reload_duration = state[10]
		unit.snapshot_velocity = state[11]
		unit.snapshot_grounded = state[12]
		unit.run = state[13]
		unit.visual_ready = state[14]
		unit.pulse_event = state[15]
		unit.inspect_pose = state[16]
		unit.reach_event = state[17]
		unit.snapshot_reaching = state[18]
	for id in actors.keys():
		if not seen.has(id): remove_actor(id)

const Gear = preload("res://game/equipment/gear.gd")
var switch_after := {}
var throw_after := {}
const THROW_MODELS := [preload("res://game/equipment/studio/Frag.glb"), preload("res://game/equipment/studio/Smoke.glb"), preload("res://game/equipment/studio/Flash.glb")]
var projectiles: Array[Dictionary] = []
var clouds: Array[Dictionary] = []

func loadout_state(unit: Node) -> PackedInt32Array:
	var stash: Dictionary = unit.get_meta("ammo_stash",{})
	var id: int = unit.loadout[1-unit.active_slot]
	var amount: Vector2i = stash.get(id,Vector2i(Gear.ITEMS[id][1],4))
	return PackedInt32Array([unit.loadout[0],unit.loadout[1],unit.active_slot,amount.x,amount.y,participant_number(unit.participant_id)])

func choose_weapon(id: int) -> void:
	configure_slot(player.active_slot,id)

func configure_slot(slot: int, id: int) -> void:
	if mode == "client":
		if client_ready: select_remote.rpc_id(1,slot,id)
	else: assign_slot(player,slot,id)

@rpc("any_peer","reliable")
func select_remote(slot: int, id: int) -> void:
	var unit = actors.get(multiplayer.get_remote_sender_id())
	if mode == "host" and is_instance_valid(unit) and not unit.bot: assign_slot(unit,slot,id)

func assign_slot(unit: Node, slot: int, id: int) -> bool:
	if slot not in [0,1] or id < 0 or id >= Gear.ITEMS.size() or unit.health <= 0 or round_phase == "results": return false
	var chosen: Array = unit.loadout.duplicate()
	if chosen[1-slot] == id: chosen[1-slot] = chosen[slot]
	chosen[slot] = id
	if chosen[unit.active_slot] != unit.avatar.weapon and not equip(unit,chosen[unit.active_slot]): return false
	unit.loadout = chosen
	return true

func activate_slot(slot: int) -> void:
	if mode == "client":
		if client_ready: activate_remote.rpc_id(1,slot)
	else: switch_slot(player,slot)

@rpc("any_peer","reliable")
func activate_remote(slot: int) -> void:
	var unit = actors.get(multiplayer.get_remote_sender_id())
	if mode == "host" and is_instance_valid(unit) and not unit.bot: switch_slot(unit,slot)

func switch_slot(unit: Node, slot: int) -> bool:
	if slot not in [0,1] or unit.health <= 0 or round_phase == "results": return false
	if slot == unit.active_slot: return true
	if not equip(unit,unit.loadout[slot]): return false
	unit.active_slot = slot
	return true

func equip(unit: Node, id: int) -> bool:
	if id < 0 or id >= Gear.ITEMS.size() or unit.health <= 0: return false
	if unit.avatar.weapon == id: return true
	var now := Time.get_ticks_msec()
	if now < int(switch_after.get(unit,0)): return false
	var ammo = unit.avatar if unit == player else unit
	# Cancel without consuming reserve ammo or restoring the magazine.
	ammo.reload_left = 0
	ammo.reload_duration = 0
	unit.reload_sound_phase = 0
	switch_after[unit] = now+250
	var stash: Dictionary = unit.get_meta("ammo_stash",{})
	stash[unit.avatar.weapon] = Vector2i(ammo.rounds,ammo.mags)
	unit.set_meta("ammo_stash",stash)
	unit.avatar.weapon = id
	unit.equipment.select(id)
	var saved: Vector2i = stash.get(id,Vector2i(unit.avatar.CAPACITY,4))
	ammo.rounds = saved.x
	ammo.mags = saved.y
	if unit == player:
		player.reset_controls()
		player.avatar.preview_time = -1
		player.avatar.ready_hold = 0
		player.avatar.reset_equipment_motion()
	else:
		unit.action = false
		unit.reload = false
	return true

func throw_item(kind: int) -> void:
	if mode == "client":
		if client_ready: throw_remote.rpc_id(1,kind)
	else: launch(player,kind,local_team,-player.camera.global_basis.z)

@rpc("any_peer","reliable")
func throw_remote(kind: int) -> void:
	var unit = actors.get(multiplayer.get_remote_sender_id())
	if mode == "host" and unit:
		var forward: Vector3 = -unit.global_basis.z*cos(unit.pitch)+Vector3.UP*sin(unit.pitch)
		launch(unit,kind,unit.team,forward)

func launch(unit: Node,kind: int,team_id: int,forward: Vector3) -> void:
	if not combat_active() or kind < 0 or kind > 2 or unit.health <= 0: return
	var now := Time.get_ticks_msec()
	if now < int(throw_after.get(unit,0)): return
	var stock: Array = player.throw_stock if unit == player else unit.get_meta("throw_stock", [2, 2, 2])
	if stock[kind] <= 0: return
	stock[kind] -= 1
	if unit != player:
		unit.set_meta("throw_stock", stock)
		sync_throw_stock.rpc_id(unit.participant_id, stock)
	throw_after[unit] = now+2300
	var origin: Vector3 = unit.position+Vector3.UP*1.3
	var motion := forward*9+Vector3.UP*3
	var source_id: int = 1 if unit == player else unit.participant_id
	show_throw(kind,origin,motion,team_id,source_id)
	if mode == "host":
		for peer in multiplayer.get_peers():
			if actors.has(peer): show_throw.rpc_id(peer,kind,origin,motion,team_id,source_id)

func sphere(color: Color,radius: float,pos: Vector3) -> MeshInstance3D:
	var n := MeshInstance3D.new()
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius*2
	mesh.radial_segments = 10
	mesh.rings = 6
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	if color.a < 1: mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mesh.material = mat
	n.mesh = mesh
	add_child(n)
	n.position = pos
	return n

@rpc("authority","reliable")
func show_throw(kind: int,pos: Vector3,v: Vector3,team_id: int,source_id := 0) -> void:
	if mode == "client" and not client_ready: return
	var scene: PackedScene = THROW_MODELS[kind]
	var prop := scene.instantiate() as Node3D
	add_child(prop)
	prop.position = pos
	projectiles.append({"node":prop,"v":v,"time":1.3,"kind":kind,"team":team_id,"source":source_id})
	Audio.play_at(self,pos,Audio.stream("throw"),-20,14)

func step_effects(delta: float) -> void:
	for p in projectiles.duplicate():
		var n: Node3D = p.node
		n.rotate_x(delta*5.0)
		p.v += Vector3.DOWN*14*delta
		var next: Vector3 = n.position+p.v*delta
		var hit := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(n.position,next,1))
		if hit.is_empty(): n.position = next
		else:
			n.position = hit.position+hit.normal*0.04
			p.v = Vector3(p.v).bounce(hit.normal)*0.38
		p.time -= delta
		if p.time <= 0:
			if mode != "client":
				var at := n.global_position
				if p.kind == 1:
					var ground := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(at+Vector3.UP*.1,at-Vector3.UP*3,1))
					if not ground.is_empty(): at = ground.position
				burst(p.kind,at,p.team,p.source)
				if mode == "host":
					for peer in multiplayer.get_peers():
						if actors.has(peer): burst.rpc_id(peer,p.kind,at,p.team,p.source)
			n.queue_free()
			projectiles.erase(p)
	for cloud in clouds.duplicate():
		cloud.time -= delta
		if cloud.kind == 1:
			cloud.node.update_age(cloud.life-cloud.time)
		else:
			cloud.node.scale = Vector3.ONE * clampf((cloud.life-cloud.time)*6,0.1,1.0)
		if cloud.time <= 0:
			cloud.node.queue_free()
			clouds.erase(cloud)

const BLAST_RADIUS := 5.0
const ThrowBurst = preload("res://game/effects/throw_burst.gd")
const THROW_SOUNDS := [
	preload("res://game/audio/throwables/frag.wav"),
	preload("res://game/audio/throwables/smoke.wav"),
	preload("res://game/audio/throwables/flash.wav"),
]

@rpc("authority","reliable")
func burst(kind: int,pos: Vector3,team_id: int,source_id := 0) -> void:
	if mode == "client" and not client_ready: return
	Audio.play_at(self, pos, THROW_SOUNDS[kind], [-9, -16, -13][kind], 30 if kind != 1 else 16)
	if kind == 1:
		spawn_smoke(pos, SmokeVolume.LIFE)
		return
	var effect := ThrowBurst.new()
	add_child(effect)
	effect.global_position = pos
	effect.setup(BLAST_RADIUS, kind == 2, player.reduced_flash)
	if mode == "client" or not combat_active(): return
	var units := actors.values()
	units.append(player)
	for unit in units:
		if unit.health <= 0: continue
		var eye: Vector3 = unit.position+Vector3.UP
		var distance := eye.distance_to(pos)
		if distance > BLAST_RADIUS or not get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(pos,eye,1)).is_empty(): continue
		if kind == 2:
			if unit == player:
				player.apply_flash(FLASH_DURATION)
			else:
				unit.blind = FLASH_DURATION
				if mode == "host" and not unit.bot:
					flash_player.rpc_id(unit.participant_id,FLASH_DURATION)
		else: damage(unit,roundi(48*(1-distance/BLAST_RADIUS)),team_id,source_id)

func extra_pellets(unit: Node,origin: Vector3,direction: Vector3,team_id: int) -> void:
	for i in range(1,Gear.pellets(unit.avatar.weapon)):
		var ray := (direction+Vector3(randf_range(-0.06,0.06),randf_range(-0.06,0.06),randf_range(-0.06,0.06))).normalized()
		var hit := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(origin,origin+ray*40,5,[unit.get_rid()]))
		if not hit.is_empty(): damage(hit.collider,Gear.ITEMS[unit.avatar.weapon][3],team_id,1 if unit == player else unit.participant_id)

## Reliable sound events are separate from the 20 Hz transform snapshot.
## Own predicted sounds are never echoed to the same player.
func emit_audio(kind: int, source_id: int, at: Vector3, weapon: int) -> void:
	if source_id != 1: play_audio(kind,source_id,at,weapon)
	if mode == "host":
		for peer in multiplayer.get_peers():
			if actors.has(peer): play_audio.rpc_id(peer,kind,source_id,at,weapon)

@rpc("authority","call_remote","reliable")
func play_audio(kind: int,source_id: int,at: Vector3,weapon: int) -> void:
	if mode == "client" and (not client_ready or source_id == multiplayer.get_unique_id()): return
	received_audio_events += 1
	match kind:
		0: Audio.play_at(self,at,Audio.shot(weapon),-19,28)
		1: Audio.play_at(self,at,preload("res://game/audio/impact-metal.wav"),-17,22)
		2: Audio.play_at(self,at,preload("res://game/audio/impact-grit.wav"),-17,22)

@rpc("authority","call_remote","reliable")
func flash_player(duration: float) -> void:
	if mode == "client": player.apply_flash(duration)

func spawn_smoke(at: Vector3, remaining: float) -> void:
	var cloud := SmokeVolume.new()
	add_child(cloud)
	cloud.global_position = at
	cloud.update_age(SmokeVolume.LIFE-remaining)
	clouds.append({"node":cloud,"time":remaining,"life":SmokeVolume.LIFE,"kind":1})

@rpc("authority","call_remote","reliable")
func sync_smoke(at: Vector3,remaining: float) -> void:
	if mode == "client" and remaining > 0:
		spawn_smoke(at,remaining)

@rpc("authority", "reliable")
func sync_throw_stock(stock: Array) -> void:
	if mode == "client": player.throw_stock = stock

func preview_throw() -> PackedVector3Array:
	var points := PackedVector3Array()
	var at: Vector3 = player.position + Vector3.UP * 1.3
	var v: Vector3 = -player.camera.global_basis.z * 9 + Vector3.UP * 3
	for i in range(79):
		if i % 5 == 0 or i == 78: points.append(at)
		v += Vector3.DOWN * (14.0 / 60.0)
		var next := at + v / 60.0
		var hit := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(at, next, 1))
		if hit.is_empty():
			at = next
		else:
			at = hit.position + hit.normal * 0.04
			v = v.bounce(hit.normal) * 0.38
	return points
