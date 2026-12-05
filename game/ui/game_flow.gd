extends RefCounted
## Scene catalogue and one-shot launch configuration. The arena stays responsible
## for game authority; the front end only selects a scene and connection mode.
const MENU := "res://game/ui/main_menu.tscn"
const DEFAULT_PORT := 24567
const MAPS := [{"id":"sector07", "name":"Sector 07", "type":"infantry", "scene":"res://game/sector07/district.tscn"}, {"id":"block12", "name":"Block 12 / Apartments", "type":"infantry", "scene":"res://game/block12/block12.tscn"}, {"id":"dust_basin","name":"Dust Basin","type":"tank","scene":"res://game/tank/tank_world.tscn"}]
static var pending: Dictionary = {}
static var message := ""
static var result_data: Dictionary = {}
const RESULTS := "res://game/ui/match_results.tscn"
const PROFILE_PATH := "user://player_profile.cfg"
const MAX_NAME_LENGTH := 24

static func clean_name(raw: String) -> String:
	var result := ""
	for ch in raw.strip_edges():
		var code: int = ch.unicode_at(0)
		if code < 32 or (code >= 127 and code <= 159) or (code >= 0x202a and code <= 0x202e) or (code >= 0x2066 and code <= 0x2069): continue
		result += ch
		if result.length() >= MAX_NAME_LENGTH: break
	return result.strip_edges()

static func player_name() -> String:
	var profile := ConfigFile.new()
	if profile.load(PROFILE_PATH) != OK: return ""
	return clean_name(str(profile.get_value("player", "nickname", "")))

static func save_player_name(raw: String) -> Error:
	var nickname := clean_name(raw)
	if nickname.is_empty(): return ERR_INVALID_PARAMETER
	var profile := ConfigFile.new()
	profile.set_value("player", "nickname", nickname)
	return profile.save(PROFILE_PATH)

static func start_menu_music(tree: SceneTree) -> AudioStreamPlayer:
	var music := tree.root.get_node_or_null("MenuMusic") as AudioStreamPlayer
	if music != null: return music
	music = AudioStreamPlayer.new()
	music.name = "MenuMusic"
	music.process_mode = Node.PROCESS_MODE_ALWAYS
	music.stream = preload("res://game/audio/menu_theme.mp3")
	music.volume_db = -60
	tree.root.add_child(music)
	if DisplayServer.get_name() != "headless":
		music.finished.connect(func(): music.play())
		music.play()
		music.create_tween().tween_property(music, "volume_db", -13.0, 1.5)
	return music

static func stop_menu_music(tree: SceneTree) -> void:
	var music := tree.root.get_node_or_null("MenuMusic") as AudioStreamPlayer
	if music != null:
		music.stop()
		tree.root.remove_child(music)
		music.queue_free()


static func consume() -> Dictionary:
	var result := pending.duplicate()
	pending.clear()
	return result

static func launch(tree: SceneTree, mode: String, map_id: String, address := "", port := DEFAULT_PORT, duration := 300, team := -1) -> Error:
	for map in MAPS:
		if map.id == map_id:
			pending = {"mode":mode, "map":map_id, "address":address, "port":port, "duration":duration, "team":team}
			tree.paused = false
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
			Input.emulate_mouse_from_touch = false
			var loader := preload("res://game/ui/map_loading.gd").new()
			loader.path = map.scene
			tree.root.add_child(loader)
			return OK
	return ERR_DOES_NOT_EXIST

static func show_results(tree: SceneTree, scores: Array, rows: Array, local_id: int) -> Error:
	result_data = {"scores":scores,"rows":rows,"local_id":local_id}
	tree.paused = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	Input.emulate_mouse_from_touch = true
	return tree.change_scene_to_file(RESULTS)

static func return_to_menu(tree: SceneTree, reason := "") -> Error:
	pending.clear()
	message = reason
	tree.paused = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	Input.emulate_mouse_from_touch = true
	return tree.change_scene_to_file(MENU)

## Accept IPv4, IPv4:port, bare IPv6, [IPv6] and [IPv6]:port.
static func parse_endpoint(raw: String) -> Dictionary:
	var host := raw.strip_edges()
	var port := DEFAULT_PORT
	if host.is_empty(): return {}
	if host.begins_with("["):
		var end := host.find("]")
		if end < 0: return {}
		var tail := host.substr(end + 1)
		host = host.substr(1, end - 1)
		if not tail.is_empty():
			if not tail.begins_with(":") or not tail.substr(1).is_valid_int(): return {}
			port = tail.substr(1).to_int()
	elif host.count(":") == 1:
		var parts := host.split(":")
		if not parts[1].is_valid_int(): return {}
		host = parts[0]
		port = parts[1].to_int()
	if not host.is_valid_ip_address() or port < 1 or port > 65535: return {}
	return {"address":host, "port":port}

static func display_endpoint(address: String, port: int) -> String:
	return ("[%s]:%d" if ":" in address else "%s:%d") % [address, port]
