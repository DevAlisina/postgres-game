extends SceneTree
const Flow = preload("res://game/ui/game_flow.gd")
const Discovery = preload("res://game/match/lan_discovery.gd")

func _initialize() -> void:
	call_deferred("verify")

func wait_frames(count: int) -> void:
	for i in range(count): await process_frame

func verify() -> void:
	assert(Flow.parse_endpoint("192.168.1.10") == {"address":"192.168.1.10","port":24567})
	assert(Flow.parse_endpoint("192.168.1.10:24671").port == 24671)
	assert(Flow.parse_endpoint("[::1]:24671").address == "::1")
	assert(Flow.parse_endpoint("::1").port == 24567)
	for bad in ["", "garbage", "127.0.0.1:0", "127.0.0.1:65536", "127.0.0.1:abc", "[::1]x"]:
		assert(Flow.parse_endpoint(bad).is_empty())
	assert(change_scene_to_file(Flow.MENU) == OK)
	await scene_changed
	var menu: Node = current_scene
	menu.prompt_name()
	menu.name_input.text = "   "
	menu.confirm_name()
	assert(is_instance_valid(menu.name_dialog))
	menu.name_input.text = "Test Pilot"
	menu.confirm_name()
	assert(Flow.player_name() == "Test Pilot")
	await process_frame
	var music := root.get_node("MenuMusic")
	assert(menu.view == "main" and menu.preview_animator.current_animation == "Idle")
	menu.show_join()
	assert(menu.view == "join" and menu.discovery.mode == "scan")
	assert(root.get_node("MenuMusic") == music)
	menu.manual.text = "not an ip"
	menu.join_manual()
	assert(not menu.launching and "valid IP" in menu.status.text)
	menu.show_main()
	assert(menu.discovery.mode == "")
	menu.show_maps("offline")
	assert(menu.view == "maps" and menu.selected_map == "sector07")
	assert(root.get_node("MenuMusic") == music)
	menu.prompt_team("offline", menu.selected_map, "", Flow.DEFAULT_PORT)
	assert(is_instance_valid(menu.team_dialog) and not menu.launching)
	menu.team_dialog.custom_action.emit("red")
	await scene_changed
	var district: Node = current_scene
	assert(district.arena.mode == "offline" and district.arena.local_team == 1)
	assert(district.arena.local_spawn == district.arena.spawn_position(1, 5))
	assert(district.arena.local_name == "Test Pilot" and not root.has_node("MenuMusic"))
	var pause_menu: Node = district.get_node("PauseMenu")
	var debug: Node = district.get_node("DebugMenu")
	debug.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	assert(pause_menu.opened and paused and district.player.menu_open and not debug.opened)
	pause_menu.open_settings()
	assert(debug.opened and not pause_menu.center.visible)
	debug.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	assert(pause_menu.opened and pause_menu.center.visible and district.player.menu_open and paused)
	pause_menu.resume()
	assert(not pause_menu.opened and not paused and not district.player.menu_open)
	pause_menu.open()
	pause_menu.exit_to_title()
	await scene_changed
	menu = current_scene
	assert(menu.view == "main")
	menu.start("settings", "sector07")
	await scene_changed
	district = current_scene
	debug = district.get_node("DebugMenu")
	pause_menu = district.get_node("PauseMenu")
	assert(debug.opened and pause_menu.settings_only and paused)
	assert(root.has_node("MenuMusic"))
	var player = district.player
	var original: Dictionary = player.control_layout.values.duplicate(true)
	debug.open_control_editor()
	var editor = debug.control_editor
	assert(player.editing_controls and player.menu_open and not debug.panel.visible)
	var screen: Vector2 = player.get_viewport().get_visible_rect().size
	var center: Vector2 = player.fire_button_center()
	assert(editor.pick(center))
	editor.fingers[0] = center - Vector2(15,0)
	editor.begin_gesture()
	editor.fingers[1] = center + Vector2(15,0)
	editor.begin_gesture()
	editor.fingers[0] -= Vector2(20,0)
	editor.fingers[1] += Vector2(10,0)
	editor.update_gesture()
	assert(player.fire_radius() > 40)
	editor.fingers.clear()
	editor.fingers[0] = player.fire_button_center()
	editor.begin_gesture()
	editor.fingers[0] = Vector2(screen.x*.65,screen.y*.42)
	editor.update_gesture()
	assert(player.fire_button_center().distance_to(editor.fingers[0]) < 1)
	var expected: Rect2 = player.control_rect("fire")
	editor.close_editor(true)
	assert(not player.editing_controls and debug.panel.visible)
	player.control_layout.values.clear()
	player.control_layout.load_saved()
	assert(player.control_rect("fire")==expected)
	# Same persisted geometry controls the touch target, not just the image.
	player.menu_open = false
	var touch := InputEventScreenTouch.new()
	touch.index = 3
	touch.pressed = true
	touch.position = expected.get_center() + Vector2(expected.size.x*.4,0)
	player._input(touch)
	assert(player.fire_finger == 3)
	player.reset_controls()
	player.menu_open = true
	debug.open_control_editor()
	editor = debug.control_editor
	player.control_layout.values.clear()
	editor.close_editor(false)
	assert(player.control_rect("fire")==expected)
	player.control_layout.values = original
	assert(player.control_layout.save()==OK)
	debug.toggle_menu()
	await scene_changed
	menu = current_scene
	assert(menu.view == "main" and not paused)
	menu.show_maps("host")
	menu.start("host", menu.selected_map)
	await scene_changed
	district = current_scene
	assert(district.arena.mode == "host" and district.arena.discovery.mode == "host")
	pause_menu = district.get_node("PauseMenu")
	pause_menu.open()
	assert(not paused and district.player.menu_open)
	pause_menu.resume()
	var scanner := Discovery.new()
	root.add_child(scanner)
	assert(scanner.start_scan("127.0.0.1"))
	var deadline := Time.get_ticks_msec() + 3000
	while scanner.servers.is_empty() and Time.get_ticks_msec() < deadline:
		await process_frame
	assert(scanner.servers.size() == 1)
	var server: Dictionary = scanner.servers.values()[0]
	assert(server.port == Flow.DEFAULT_PORT and server.map == "sector07")
	pause_menu.open()
	pause_menu.exit_to_title()
	await scene_changed
	assert(current_scene.view == "main" and not paused)
	# Host shutdown closes the discovery socket as well as the ENet server.
	var replacement := Discovery.new()
	root.add_child(replacement)
	assert(replacement.start_host(Flow.DEFAULT_PORT, "sector07"))
	replacement.stop()
	scanner.queue_free()
	replacement.queue_free()
	print("PASS: title idle model, map selection, manual endpoint validation, pause/settings/resume, host discovery and exit; red team selection, touch layout pinch, drag, persistence and cancel")
	quit()
