extends CanvasLayer
## The in-game menu owns input capture, offline pause and exit. The same
## DebugMenu remains the settings implementation; closing it returns here.
const Flow = preload("res://game/ui/game_flow.gd")
const MenuTheme = preload("res://game/ui/menu_theme.gd")
var district: Node
var tank_mode := false
var debug: Node
var opened := false
var settings_only := false
var connecting := false
var connection_deadline := 0
var previous_pause := false
var previous_mouse := false
var previous_emulation := false
var exiting := false
var backdrop: ColorRect
var center: CenterContainer
var column: VBoxContainer
var connection_label: Label

func _ready() -> void:
	tank_mode = district.has_method("apply_tank_graphics")
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 40
	backdrop = ColorRect.new()
	backdrop.color = Color(0.025,0.045,0.07,0.76)
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(backdrop)
	center = CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.theme = MenuTheme.build()
	add_child(center)
	var panel := PanelContainer.new()
	panel.custom_minimum_size.x = 320
	panel.add_theme_stylebox_override("panel", MenuTheme.style(Color("#111d28"), Color("#3b5667"), 12))
	center.add_child(panel)
	var margin := MarginContainer.new()
	for side in ["left","right","top","bottom"]: margin.add_theme_constant_override("margin_"+side, 18)
	panel.add_child(margin)
	column = VBoxContainer.new()
	column.add_theme_constant_override("separation", 12)
	margin.add_child(column)
	show_buttons()
	set_menu_visible(false)

func set_menu_visible(value: bool) -> void:
	backdrop.visible = value
	center.visible = value

func clear_column() -> void:
	for child in column.get_children():
		column.remove_child(child)
		child.queue_free()

func show_buttons() -> void:
	clear_column()
	var title := Label.new()
	title.text = "PAUSED" if (district.mode if tank_mode else district.arena.mode) == "offline" else "MATCH MENU"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 24)
	column.add_child(title)
	column.add_child(MenuTheme.button("Resume", resume, true))
	column.add_child(MenuTheme.button("Settings", open_settings))
	column.add_child(MenuTheme.button("Exit", exit_to_title))

func lock_player() -> void:
	if tank_mode:
		district.set_menu_input(true)
		return
	district.player.menu_open = true
	district.player.reset_controls()
	district.player.use_queued = false
	district.player.mouse_captured = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	Input.emulate_mouse_from_touch = true
	get_tree().paused = (district.mode if tank_mode else district.arena.mode) == "offline"

func open() -> void:
	if opened or exiting: return
	previous_pause = get_tree().paused
	previous_mouse = false if tank_mode else district.player.mouse_captured
	previous_emulation = Input.emulate_mouse_from_touch
	opened = true
	lock_player()
	show_buttons()
	set_menu_visible(true)
	debug.overlay.set_active(false)

func resume() -> void:
	if not opened or connecting or exiting: return
	opened = false
	set_menu_visible(false)
	if tank_mode: district.set_menu_input(false)
	else: district.player.menu_open = false
	Input.emulate_mouse_from_touch = previous_emulation
	get_tree().paused = previous_pause if (district.mode if tank_mode else district.arena.mode) == "offline" else false
	if previous_mouse and not OS.has_feature("mobile"):
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		district.player.mouse_captured = true
	debug.overlay.set_active(debug.settings.values.overlay)

func open_settings() -> void:
	if debug.benchmark.active or debug.opened: return
	set_menu_visible(false)
	debug.toggle_menu()

func show_front_settings() -> void:
	settings_only = true
	debug.toggle_menu()

func settings_closed() -> void:
	if settings_only:
		exit_to_title()
	elif opened:
		lock_player()
		show_buttons()
		set_menu_visible(true)
		debug.overlay.set_active(false)

func navigate_back() -> void:
	if exiting or debug.benchmark.active or (district.round_phase if tank_mode else district.arena.round_phase) == "results": return
	if connecting:
		exit_to_title()
	elif debug.opened:
		debug.toggle_menu()
	elif opened:
		resume()
	else:
		open()

func begin_connection() -> void:
	open()
	connecting = true
	get_tree().paused = false
	connection_deadline = Time.get_ticks_msec() + 12000
	clear_column()
	connection_label = Label.new()
	connection_label.text = "Connecting…"
	connection_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	connection_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(connection_label)
	column.add_child(MenuTheme.button("Cancel", exit_to_title))

func _process(_delta: float) -> void:
	if not connecting or exiting: return
	connection_label.text = district.arena.status
	if district.arena.client_ready and district.arena.has_local_snapshot:
		connecting = false
		resume()
	elif (district.mode if tank_mode else district.arena.mode) == "offline":
		exit_with_reason(district.arena.status)
	elif Time.get_ticks_msec() >= connection_deadline:
		exit_with_reason("Connection timed out. Check the host IP and local network.")

func exit_to_title() -> void:
	exit_with_reason("")

func exit_with_reason(reason: String) -> void:
	if exiting: return
	exiting = true
	debug.settings.save()
	if tank_mode: district.exit_menu(reason)
	else:
		district.arena.shutdown_network()
		Flow.return_to_menu(get_tree(), reason)
