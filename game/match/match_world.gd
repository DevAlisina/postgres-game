extends Node3D
## Map contract: prepare geometry/collisions, navigation, spawn and optional doors.
## All maps share the same player, animation, menus and authority.
const Arena = preload("res://game/match/arena.gd")
const Audio = preload("res://game/audio/arena_audio.gd")
const Player = preload("res://game/player.gd")
const HUD = preload("res://game/hud.gd")
const DebugMenu = preload("res://game/debug/debug_menu.gd")
const PauseMenu = preload("res://game/ui/pause_menu.gd")
const Flow = preload("res://game/ui/game_flow.gd")
const Settings = preload("res://game/debug/render_settings.gd")
const Navigation = preload("res://game/match/map_navigation.gd")

var player := Player.new()
var arena := Arena.new()
var navigation := Navigation.new()
var map_id := "sector07"
var map_spawn := Vector3.ZERO
var spawn_yaw := 0.025
var doors: Dictionary = {}
var wet_materials: Dictionary = {}
var baked_materials: Dictionary = {}
var optimized_materials: Dictionary = {}
var culled_materials: Dictionary = {}
var city_surfaces: Array[Dictionary] = []
var city_occluders := Node3D.new()
var backface_enabled := true
var dynamic_light_budget := 4
var legacy_lighting := false
var light_refresh := 0.0
var ending := false
var ending_time := 0.0
var fade_panel: ColorRect

func prepare_map() -> void:
	pass

func _ready() -> void:
	# Normalize RPC paths without editing the baked city scene (its hash is validated).
	name = "MatchWorld"
	get_tree().quit_on_go_back = false
	var launch := Flow.consume()
	if launch.get("mode") != "settings":
		Flow.stop_menu_music(get_tree())
	prepare_map()
	player.position = map_spawn
	Settings.new().apply(self)
	player.rotation.y = spawn_yaw
	add_child(player)
	arena.district = self
	arena.player = player
	player.arena = arena
	add_child(arena)
	var handshake := preload("res://game/match/map_handshake.gd").new()
	handshake.name = "MapHandshake"
	handshake.map_id = map_id
	handshake.session = arena
	add_child(handshake)
	for door in doors.values(): door.participants = arena
	set_legacy_lighting(false)
	var canvas := CanvasLayer.new()
	add_child(canvas)
	var death_tint := ColorRect.new()
	death_tint.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	death_tint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var death_material := ShaderMaterial.new()
	death_material.shader = preload("res://game/ui/death_tint.gdshader")
	death_tint.material = death_material
	death_tint.hide()
	canvas.add_child(death_tint)
	var hud := HUD.new()
	hud.death_tint = death_tint
	hud.process_mode = Node.PROCESS_MODE_ALWAYS
	hud.player = player
	hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	canvas.add_child(hud)
	var debug_menu := DebugMenu.new()
	debug_menu.name = "DebugMenu"
	debug_menu.district = self
	add_child(debug_menu)
	var pause_menu := PauseMenu.new()
	pause_menu.name = "PauseMenu"
	pause_menu.district = self
	pause_menu.debug = debug_menu
	debug_menu.navigation = pause_menu
	debug_menu.closed.connect(pause_menu.settings_closed)
	add_child(pause_menu)
	arena.requested_team = int(launch.get("team", -1))
	if launch.get("mode") in ["offline", "host"]:
		arena.select_local_team(arena.requested_team)
		arena.start_round(int(launch.get("duration",300)))
	# Scene entry uses the same arena operations as the original debug controls.
	match launch.get("mode", "offline"):
		"host":
			if not arena.host(int(launch.get("port", Flow.DEFAULT_PORT))):
				pause_menu.exit_with_reason.call_deferred(arena.status)
		"join":
			if arena.join(str(launch.get("address", "")), int(launch.get("port", Flow.DEFAULT_PORT))):
				pause_menu.begin_connection()
			else:
				pause_menu.exit_with_reason.call_deferred(arena.status)
		"settings":
			pause_menu.show_front_settings()

	if DisplayServer.get_name() != "headless" and launch.get("mode") != "settings":
		var ambience := AudioStreamPlayer.new()
		ambience.stream = preload("res://game/audio/hum.wav")
		ambience.volume_db = -25
		ambience.bus = Audio.WORLD_BUS
		ambience.autoplay = true
		ambience.finished.connect(ambience.play)
		add_child(ambience)


func set_legacy_lighting(enabled: bool) -> void:
	legacy_lighting = enabled
	update_dynamic_lights(player.global_position)

func apply_geometry_settings(occlusion: bool, lod_threshold: float, backface: bool) -> void:
	get_viewport().use_occlusion_culling = occlusion
	get_viewport().mesh_lod_threshold = lod_threshold
	city_occluders.visible = occlusion
	backface_enabled = backface

func update_dynamic_lights(center: Vector3) -> void:
	var lights := get_node("DistrictLights").get_children()
	lights.sort_custom(func(a: Node3D, b: Node3D): return a.global_position.distance_squared_to(center) < b.global_position.distance_squared_to(center))
	for i in range(lights.size()):
		lights[i].visible = legacy_lighting or i < dynamic_light_budget
	player.avatar.update_lighting($NightAtmosphere.environment, $SoftMoonlight, lights.slice(0, mini(2, mini(lights.size(), dynamic_light_budget))))

func _process(delta: float) -> void:
	if arena.round_phase == "results" and get_tree().current_scene == self:
		if not ending:
			ending = true
			player.reset_controls()
			player.set_throw_aim(false)
			player.mouse_captured = false
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
			get_node("PauseMenu").hide()
			get_node("DebugMenu").hide()
			var fade_layer := CanvasLayer.new()
			fade_layer.layer = 100
			add_child(fade_layer)
			fade_panel = ColorRect.new()
			fade_panel.color = Color(0,0,0,0)
			fade_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			fade_layer.add_child(fade_panel)
		ending_time += delta
		fade_panel.color.a = clampf((ending_time-2.0)/0.8,0,1)
		if ending_time >= 2.8:
			set_process(false)
			Flow.show_results.call_deferred(get_tree(),arena.scores.duplicate(),arena.standings.duplicate(true),arena.result_local_id if arena.result_local_id > 0 else arena.local_participant_id())
		return
	light_refresh += delta
	if light_refresh >= 0.25:
		light_refresh = 0.0
		update_dynamic_lights(player.global_position)

func ground_height(_x: float, _z: float) -> float:
	return 0.0
