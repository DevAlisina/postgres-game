extends RefCounted
## Scene catalogue and one-shot launch configuration. The arena stays responsible
## for game authority; the front end only selects a scene and connection mode.
const MENU := "res://game/ui/main_menu.tscn"
const DEFAULT_PORT := 24567
const MAPS := [{"id":"sector07", "name":"Sector 07", "scene":"res://game/sector07/district.tscn"}, {"id":"block12", "name":"Block 12 / Apartments", "scene":"res://game/block12/block12.tscn"}]
static var pending: Dictionary = {}
static var message := ""

static func consume() -> Dictionary:
	var result := pending.duplicate()
	pending.clear()
	return result

static func launch(tree: SceneTree, mode: String, map_id: String, address := "", port := DEFAULT_PORT, duration := 300) -> Error:
	for map in MAPS:
		if map.id == map_id:
			pending = {"mode":mode, "map":map_id, "address":address, "port":port, "duration":duration}
			tree.paused = false
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
			Input.emulate_mouse_from_touch = false
			var loader := preload("res://game/ui/map_loading.gd").new()
			loader.path = map.scene
			tree.root.add_child(loader)
			return OK
	return ERR_DOES_NOT_EXIST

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
