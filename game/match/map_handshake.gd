extends Node
## All game modes expose only this small common RPC surface during joining.
var map_id := ""
var session: Node

@rpc("any_peer","call_remote","reliable")
func request_map() -> void:
	if session.mode == "host":
		map_reply.rpc_id(multiplayer.get_remote_sender_id(),map_id)

@rpc("authority","call_remote","reliable")
func map_reply(host_map: String) -> void:
	if session.mode == "client":
		session.negotiated_map(host_map)
