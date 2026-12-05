extends Node
## Local-only UDP broadcast discovery. A host replies to a request by unicast;
## discovered addresses come from the packet sender, never from the payload.
signal servers_changed(servers: Array)
signal query_failed
const PORT := 24568
const MAGIC := "POSTGRES_ARENA_DISCOVERY_V2"
const QUERY := MAGIC + ":QUERY"
const EXPIRY_MS := 4500
const MAX_PACKET := 512
var socket: PacketPeerUDP
var mode := ""
var host_port := 24567
var map_id := "sector07"
var device_name := ""
var servers: Dictionary = {}
var next_query := 0
var query_address := "255.255.255.255"

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS

func start_host(game_port: int, map: String) -> bool:
	stop()
	socket = PacketPeerUDP.new()
	if socket.bind(PORT, "0.0.0.0") != OK:
		socket.close()
		socket = null
		return false
	host_port = game_port
	map_id = map
	device_name = OS.get_model_name().strip_edges()
	if device_name.is_empty() or device_name == "GenericDevice":
		device_name = OS.get_name() + " host"
	mode = "host"
	return true

func start_scan(destination := "255.255.255.255") -> bool:
	stop()
	query_address = destination
	socket = PacketPeerUDP.new()
	if socket.bind(0, "0.0.0.0") != OK:
		socket.close()
		socket = null
		return false
	socket.set_broadcast_enabled(true)
	mode = "scan"
	next_query = 0
	return true

func stop() -> void:
	mode = ""
	if socket != null:
		socket.close()
		socket = null
	servers.clear()

func _exit_tree() -> void:
	stop()

func _process(_delta: float) -> void:
	if socket == null: return
	var now := Time.get_ticks_msec()
	if mode == "scan" and now >= next_query:
		next_query = now + 1000
		if socket.set_dest_address(query_address, PORT) != OK or socket.put_packet(QUERY.to_utf8_buffer()) != OK:
			query_failed.emit()
	var changed := false
	# Bound the work performed in a frame, even on a busy LAN.
	for i in range(mini(socket.get_available_packet_count(), 32)):
		var bytes := socket.get_packet()
		if socket.get_packet_error() != OK or bytes.size() > MAX_PACKET: continue
		var address := socket.get_packet_ip()
		var source_port := socket.get_packet_port()
		var payload := bytes.get_string_from_utf8()
		if mode == "host":
			if payload == QUERY and socket.set_dest_address(address, source_port) == OK:
				var response := {"magic":MAGIC, "device":device_name.left(64), "map":map_id, "port":host_port}
				socket.put_packet(JSON.stringify(response).to_utf8_buffer())
		elif mode == "scan":
			var response: Variant = JSON.parse_string(payload)
			if not response is Dictionary or response.get("magic") != MAGIC: continue
			if not response.get("port") is float and not response.get("port") is int: continue
			var port := int(response.port)
			if not address.is_valid_ip_address() or port < 1 or port > 65535: continue
			if not response.get("device") is String or not response.get("map") is String: continue
			var key := address + ":" + str(port)
			var item := {"address":address, "port":port, "device":str(response.device).left(64),
				"map":str(response.map).left(32), "seen":now}
			if not servers.has(key) or servers[key].device != item.device or servers[key].map != item.map:
				changed = true
			servers[key] = item
	if mode != "scan": return
	for key in servers.keys():
		if now - int(servers[key].seen) > EXPIRY_MS:
			servers.erase(key)
			changed = true
	if changed:
		var list := servers.values()
		list.sort_custom(func(a: Dictionary, b: Dictionary): return a.device.naturalnocasecmp_to(b.device) < 0)
		servers_changed.emit(list)
