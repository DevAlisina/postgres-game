extends Control
const Flow = preload("res://game/ui/game_flow.gd")
const Discovery = preload("res://game/match/lan_discovery.gd")
const MenuTheme = preload("res://game/ui/menu_theme.gd")
const RendererPreference = preload("res://game/debug/renderer_preference.gd")
const Model = preload("res://game/character/explorer_medium.glb")
var discovery := Discovery.new()
var content: VBoxContainer
var entries: VBoxContainer
var manual: LineEdit
var status: Label
var view := "main"
var selected_mode := "offline"
var selected_map := "sector07"
var music: AudioStreamPlayer
var name_dialog: AcceptDialog
var name_input: LineEdit
var name_error: Label
var round_duration := 300
var launching := false
var team_dialog: ConfirmationDialog
var preview_model: Node3D
var preview_animator: AnimationPlayer

func _ready() -> void:
	get_tree().quit_on_go_back = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	Input.emulate_mouse_from_touch = true
	theme = MenuTheme.build()
	add_child(discovery)
	discovery.servers_changed.connect(update_servers)
	discovery.query_failed.connect(func():
		if view == "join" and is_instance_valid(status):
			status.text = "Broadcast unavailable. Enter the host IP manually."
	)
	start_music.call_deferred()
	build_layout()
	show_main()
	if Flow.player_name().is_empty() and DisplayServer.get_name() != "headless":
		prompt_name.call_deferred()

func start_music() -> void:
	music = Flow.start_menu_music(get_tree())

func prompt_name() -> void:
	if is_instance_valid(name_dialog): return
	name_dialog = AcceptDialog.new()
	name_dialog.title = "Choose your player name"
	name_dialog.theme = theme
	name_dialog.ok_button_text = "Continue"
	name_dialog.dialog_hide_on_ok = false
	name_dialog.exclusive = true
	name_dialog.close_requested.connect(func(): name_dialog.popup_centered())
	name_dialog.canceled.connect(func(): name_dialog.popup_centered.call_deferred())
	var fields := VBoxContainer.new()
	fields.custom_minimum_size.x = 300
	var help := Label.new()
	help.text = "Enter a nickname for matches."
	fields.add_child(help)
	name_input = LineEdit.new()
	name_input.placeholder_text = "Nickname"
	name_input.max_length = Flow.MAX_NAME_LENGTH
	fields.add_child(name_input)
	name_error = Label.new()
	name_error.modulate = Color("#ffb6a5")
	fields.add_child(name_error)
	name_dialog.add_child(fields)
	add_child(name_dialog)
	name_dialog.confirmed.connect(confirm_name)
	name_input.text_submitted.connect(func(_value: String): confirm_name())
	name_dialog.popup_centered()
	name_input.grab_focus()

func confirm_name() -> void:
	if Flow.save_player_name(name_input.text) != OK:
		name_error.text = "Enter a non-empty nickname."
		return
	name_dialog.hide()
	name_dialog.queue_free()
	name_dialog = null


func build_layout() -> void:
	var background := ColorRect.new()
	background.color = Color("#0c121a")
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(background)
	var stage := SubViewportContainer.new()
	stage.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	stage.anchor_right = 0.53
	stage.stretch = true
	stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(stage)
	var viewport := SubViewport.new()
	viewport.size = Vector2i(520, 540)
	viewport.own_world_3d = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	viewport.physics_object_picking = false
	viewport.msaa_3d = Viewport.MSAA_2X
	stage.add_child(viewport)
	build_portrait(viewport)
	# A fine divider rather than a panel over the character.
	var divider := ColorRect.new()
	divider.color = Color("#253845")
	divider.anchor_left = 0.53
	divider.anchor_right = 0.53
	divider.anchor_bottom = 1
	divider.offset_right = 1
	divider.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(divider)
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.anchor_left = 0.56
	margin.offset_top = 24
	margin.offset_bottom = -24
	margin.offset_right = -32
	margin.offset_left = 8
	add_child(margin)
	content = VBoxContainer.new()
	content.add_theme_constant_override("separation", 9)
	margin.add_child(content)

func build_portrait(viewport: SubViewport) -> void:
	var world := Node3D.new()
	viewport.add_child(world)
	var env_node := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("#101824")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("#7896b1")
	env.ambient_light_energy = 0.38
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.adjustment_enabled = true
	env.adjustment_saturation = 0.88
	env_node.environment = env
	world.add_child(env_node)
	preview_model = Model.instantiate() as Node3D
	preview_model.scale = Vector3.ONE * (1.78 / 7.6796875)
	world.add_child(preview_model)
	preview_model.rotation.y = deg_to_rad(15)
	preview_animator = preview_model.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if preview_animator and preview_animator.has_animation("Idle"):
		preview_animator.get_animation("Idle").loop_mode = Animation.LOOP_LINEAR
		preview_animator.play("Idle")
	# Warm key and cool fill, with a saturated rim separating the dark coat.
	add_light(world, Vector3(-1.8, 2.8, 2.8), Color("#ffd8a5"), 2.0, 7.0)
	add_light(world, Vector3(2.0, 1.65, 2.1), Color("#5fbbf5"), 1.3, 6.0)
	add_light(world, Vector3(0.8, 2.1, -1.8), Color("#ff385c"), 3.8, 6.0)
	var floor_mesh := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(12, 12)
	floor_mesh.mesh = plane
	var material := StandardMaterial3D.new()
	material.albedo_color = Color("#171e29")
	material.roughness = 0.85
	floor_mesh.material_override = material
	world.add_child(floor_mesh)
	var camera := Camera3D.new()
	camera.fov = 36.0
	world.add_child(camera)
	camera.position = Vector3(-0.75, 1.38, 2.75)
	camera.look_at(Vector3(0, 1.03, 0))
	camera.current = true

func add_light(parent: Node3D, at: Vector3, color: Color, energy: float, reach: float) -> void:
	var light := OmniLight3D.new()
	light.light_color = color
	light.light_energy = energy
	light.omni_range = reach
	light.shadow_enabled = false
	parent.add_child(light)
	light.position = at

func reset_view(next: String) -> void:
	discovery.stop()
	view = next
	for child in content.get_children():
		content.remove_child(child)
		child.queue_free()
	status = null
	manual = null
	entries = null

func heading(title: String, subtitle := "") -> void:
	var label := Label.new()
	label.text = title
	label.add_theme_font_size_override("font_size", 30 if view == "main" else 25)
	content.add_child(label)
	if not subtitle.is_empty():
		var sub := Label.new()
		sub.text = subtitle
		sub.add_theme_font_size_override("font_size", 13)
		sub.modulate = Color("#8da8b8")
		content.add_child(sub)

func spacer() -> void:
	var space := Control.new()
	space.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content.add_child(space)

func show_main() -> void:
	reset_view("main")
	spacer()
	heading("POSTGRES GAME")
	content.add_child(MenuTheme.button("Single player", func(): show_maps("offline"), true))
	content.add_child(MenuTheme.button("Join multiplayer", show_join))
	content.add_child(MenuTheme.button("Create multiplayer", func(): show_maps("host")))
	content.add_child(MenuTheme.button("Settings", show_settings))
	if not Flow.message.is_empty():
		status = Label.new()
		status.text = Flow.message
		status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		status.modulate = Color("#ffb6a5")
		content.add_child(status)
		Flow.message = ""
	spacer()

func show_settings() -> void:
	if not OS.has_feature("android"):
		start("settings", Flow.MAPS[0].id)
		return
	reset_view("settings")
	spacer()
	heading("Settings", "RENDERER")
	RendererPreference.build_controls(content)
	content.add_child(MenuTheme.button("Graphics & controls", func(): start("settings", Flow.MAPS[0].id)))
	content.add_child(MenuTheme.button("Quit app (reopen to apply renderer)", func(): get_tree().quit()))
	content.add_child(MenuTheme.button("Back", show_main))
	spacer()

func show_maps(mode: String, game_type := "infantry") -> void:
	reset_view("maps")
	selected_mode = mode
	heading("Select map", "SINGLE PLAYER" if mode == "offline" else "CREATE MULTIPLAYER")
	var types := OptionButton.new()
	types.add_item("Infantry battle")
	types.add_item("Tank battle")
	types.select(0 if game_type == "infantry" else 1)
	types.item_selected.connect(func(i: int): show_maps(mode,"infantry" if i == 0 else "tank"))
	content.add_child(types)
	var group := ButtonGroup.new()
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	content.add_child(scroll)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(list)
	selected_map = ""
	for map in Flow.MAPS:
		if map.type != game_type: continue
		var id: String = map.id
		if selected_map.is_empty(): selected_map = id
		var button := MenuTheme.button(map.name, func(): selected_map = id)
		button.toggle_mode = true
		button.button_group = group
		button.button_pressed = id == selected_map
		list.add_child(button)
	var duration := OptionButton.new()
	for seconds in [120,180,300,480,600]:
		duration.add_item("%d min" % (seconds / 60), seconds)
	duration.select(2)
	round_duration = 300
	duration.item_selected.connect(func(index: int): round_duration = duration.get_item_id(index))
	content.add_child(duration)
	content.add_child(MenuTheme.button("Start", func(): start(selected_mode, selected_map), true))
	content.add_child(MenuTheme.button("Back", show_main))

func show_join() -> void:
	reset_view("join")
	heading("Join multiplayer", "DISCOVERED DEVICES")
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	content.add_child(scroll)
	entries = VBoxContainer.new()
	entries.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(entries)
	update_servers([])
	manual = LineEdit.new()
	manual.custom_minimum_size.y = 46
	manual.placeholder_text = "IP[:port]  e.g. 192.168.1.10:24567"
	manual.text_submitted.connect(func(_value: String): join_manual())
	content.add_child(manual)
	status = Label.new()
	status.add_theme_font_size_override("font_size", 12)
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status.text = "Default port: %d" % Flow.DEFAULT_PORT
	content.add_child(status)
	content.add_child(MenuTheme.button("Start", join_manual, true))
	content.add_child(MenuTheme.button("Back", show_main))
	if not discovery.start_scan():
		status.text = "Discovery unavailable. Enter the host IP manually."

func update_servers(servers: Array) -> void:
	if view != "join" or not is_instance_valid(entries): return
	for child in entries.get_children():
		entries.remove_child(child)
		child.queue_free()
	if servers.is_empty():
		var empty := Label.new()
		empty.text = "Searching local network…"
		empty.modulate = Color("#91a6b5")
		entries.add_child(empty)
		return
	if is_instance_valid(status): status.text = "Default port: %d" % Flow.DEFAULT_PORT
	for server in servers:
		var address: String = server.address
		var port: int = server.port
		var map_id: String = server.map
		var title := ""
		for map in Flow.MAPS:
			if map.id == map_id: title = map.name
		if title.is_empty(): continue
		var endpoint := Flow.display_endpoint(address, port)
		var button := MenuTheme.button("%s  /  %s\n%s" % [server.device, title, endpoint],
			func(): start("join", map_id, address, port))
		entries.add_child(button)

func join_manual() -> void:
	var endpoint := Flow.parse_endpoint(manual.text)
	if endpoint.is_empty():
		status.text = "Enter a valid IP address with an optional port."
		return
	start("join", Flow.MAPS[0].id, endpoint.address, endpoint.port)

func start(mode: String, map: String, address := "", port := Flow.DEFAULT_PORT, team := -1) -> void:
	if launching: return
	if Flow.player_name().is_empty() and DisplayServer.get_name() != "headless":
		prompt_name()
		return
	if mode != "settings" and team == -1 and DisplayServer.get_name() != "headless":
		prompt_team(mode, map, address, port)
		return
	launching = true
	discovery.stop()
	var err := Flow.launch(get_tree(), mode, map, address, port, round_duration, team)
	if err != OK:
		launching = false
		Input.emulate_mouse_from_touch = true
		Flow.message = "Could not open map: " + error_string(err)
		show_main()

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST and is_node_ready() and view != "main":
		if is_instance_valid(team_dialog): close_team_dialog()
		else: show_main()

func _input(event: InputEvent) -> void:
	if is_instance_valid(team_dialog): return
	if event is InputEventKey and event.physical_keycode == KEY_ESCAPE and event.pressed and not event.echo and view != "main":
		get_viewport().set_input_as_handled()
		show_main()

func map_load_failed() -> void:
	Flow.pending.clear()
	Flow.message = "Could not load map."
	launching = false
	Input.emulate_mouse_from_touch = true
	show_main()

func close_team_dialog() -> void:
	if is_instance_valid(team_dialog):
		team_dialog.hide()
		team_dialog.queue_free()
		team_dialog = null

func finish_team_choice(mode: String, map: String, address: String, port: int, team: int) -> void:
	close_team_dialog()
	start(mode, map, address, port, team)

func prompt_team(mode: String, map: String, address: String, port: int) -> void:
	if is_instance_valid(team_dialog): return
	team_dialog = ConfirmationDialog.new()
	team_dialog.title = "Choose your team"
	team_dialog.dialog_text = "Select a team for this match."
	team_dialog.theme = theme
	team_dialog.exclusive = true
	team_dialog.ok_button_text = "Blue"
	team_dialog.cancel_button_text = "Back"
	team_dialog.get_ok_button().modulate = Color("#68bcff")
	var red := team_dialog.add_button("Red", true, "red")
	red.modulate = Color("#ff777c")
	team_dialog.confirmed.connect(func(): finish_team_choice(mode, map, address, port, 0))
	team_dialog.custom_action.connect(func(_action): finish_team_choice(mode, map, address, port, 1))
	team_dialog.canceled.connect(close_team_dialog)
	add_child(team_dialog)
	team_dialog.popup_centered(Vector2i(320, 150))
