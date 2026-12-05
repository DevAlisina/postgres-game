extends CanvasLayer

const Settings = preload("res://game/debug/render_settings.gd")
const Overlay = preload("res://game/debug/performance_overlay.gd")
const Benchmark = preload("res://game/debug/render_benchmark.gd")

var district: Node
var settings := Settings.new()
var overlay := Overlay.new()
var panel := PanelContainer.new()
var benchmark := Benchmark.new()
var benchmark_panel := PanelContainer.new()
var benchmark_status := Label.new()
var benchmark_cancel := Button.new()
var benchmark_result := Label.new()
var profile_control := OptionButton.new()
const PROFILE_NAMES := ["potato", "low", "medium", "high", "ultra", "custom"]
var controls: Dictionary = {}
var column: VBoxContainer
var opened := false
var updating := false
var previous_pause := false
var previous_mouse := false
var previous_emulation := false
var blue_count := SpinBox.new()
var red_count := SpinBox.new()
var host_address := LineEdit.new()
var network_port := SpinBox.new()
var host_button := Button.new()
var join_button := Button.new()
var leave_button := Button.new()
var network_status := Label.new()
var match_benchmarks: Array[Button] = []
var syncing_match := false

func _ready() -> void:
	layer = 50
	process_mode = Node.PROCESS_MODE_ALWAYS
	get_tree().quit_on_go_back = false
	add_child(overlay)
	build_menu()
	benchmark.district = district
	benchmark.settings = settings
	add_child(benchmark)
	benchmark.progress.connect(func(message: String): benchmark_status.text = message)
	benchmark.completed.connect(finish_benchmark)
	build_benchmark_panel()
	settings.load_saved()
	settings.apply(district)
	sync_controls()
	overlay.set_active(settings.values.overlay)

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST and is_node_ready():
		toggle_menu()

func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.physical_keycode == KEY_ESCAPE and event.pressed and not event.echo:
		get_viewport().set_input_as_handled()
		toggle_menu()

func toggle_menu() -> void:
	if benchmark.active: return
	opened = not opened
	if opened:
		previous_pause = get_tree().paused
		previous_mouse = district.player.mouse_captured
		previous_emulation = Input.emulate_mouse_from_touch
		district.player.set_controls_blocked(true)
		district.player.move_finger = -1
		district.player.look_finger = -1
		district.player.stick_offset = Vector2.ZERO
		district.player.sprinting = false
		district.player.use_queued = false
		district.player.mouse_captured = false
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		Input.emulate_mouse_from_touch = true
		get_tree().paused = not district.match_session.is_online()
		panel.show()
		refresh_match_controls()
		overlay.set_active(false)
	else:
		panel.hide()
		settings.save()
		Input.emulate_mouse_from_touch = previous_emulation
		get_tree().paused = previous_pause if not district.match_session.is_online() else false
		district.player.set_controls_blocked(false)
		if previous_mouse and not OS.has_feature("mobile"):
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
			district.player.mouse_captured = true
		overlay.set_active(settings.values.overlay)

func build_menu() -> void:
	add_child(panel)
	panel.set_anchors_and_offsets_preset(Control.PRESET_RIGHT_WIDE)
	panel.offset_left = -minf(440, get_viewport().get_visible_rect().size.x*0.85)
	panel.offset_right = -8
	panel.offset_top = 8
	panel.offset_bottom = -8
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.055,0.082,0.105,.96)
	style.set_corner_radius_all(10)
	style.set_content_margin_all(12)
	panel.add_theme_stylebox_override("panel",style)
	var outer := VBoxContainer.new()
	outer.add_theme_constant_override("separation",8)
	panel.add_child(outer)
	var header := HBoxContainer.new()
	outer.add_child(header)
	var title := Label.new()
	title.text = "SECTOR 07  /  DEBUG"
	title.add_theme_font_size_override("font_size",20)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)
	var close := Button.new()
	close.text = "Close"
	close.pressed.connect(toggle_menu)
	header.add_child(close)
	var info := Label.new()
	info.text = "%s / %s" % [RenderingServer.get_current_rendering_method(),RenderingServer.get_video_adapter_name()]
	info.modulate = Color("#a0b5c6")
	outer.add_child(info)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	outer.add_child(scroll)
	column = VBoxContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.add_theme_constant_override("separation",8)
	scroll.add_child(column)
	build_match_controls()
	section("DIAGNOSTICS")
	toggle("overlay","Performance overlay")
	var start := Button.new()
	start.text = "Start geometry benchmark (24 tests)"
	start.pressed.connect(func(): start_benchmark(false, true))
	column.add_child(start)
	match_benchmarks.append(start)
	var lighting := Button.new()
	lighting.text = "Lighting comparison (22 tests)"
	lighting.pressed.connect(func(): start_benchmark(false, false))
	column.add_child(lighting)
	match_benchmarks.append(lighting)
	var legacy := Button.new()
	legacy.text = "Legacy light diagnostics (28 tests)"
	legacy.pressed.connect(func(): start_benchmark(true))
	column.add_child(legacy)
	match_benchmarks.append(legacy)
	var description := Label.new()
	description.text = "24 tests • ~5 min • culling, LOD, AA, shadows\nJSON: Downloads/PostgresGame or private files."
	description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(description)
	benchmark_result.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(benchmark_result)
	section("GRAPHICS PROFILE")
	for name in PROFILE_NAMES:
		profile_control.add_item(name.capitalize())
	profile_control.set_item_disabled(5, true)
	row("Quality preset").add_child(profile_control)
	profile_control.item_selected.connect(func(index: int):
		if updating or index >= 5: return
		settings.select_profile(PROFILE_NAMES[index])
		settings.apply(district)
		sync_controls()
		settings.save()
	)
	section("DISPLAY & RENDERING")
	choice("scale","Render resolution",["50%","67%","75%","80%","90%","100% Native"],[0.5,0.67,0.75,0.8,0.9,1.0])
	choice("msaa","MSAA 3D",["Off","2x","4x","8x"],[0,1,2,3])
	choice("post_aa","Screen-space AA",["Off","FXAA","SMAA"],[0,1,2])
	choice("fps","Frame limit",["Unlimited","30 FPS","60 FPS","90 FPS"],[0,30,60,90])
	toggle("vsync","VSync")
	section("GEOMETRY")
	choice("character_quality","Character detail",["Low","Medium","High"],[0,1,2])
	toggle("character_fast_lighting","Fast character lighting (A/B)")
	toggle("occlusion","Occlusion culling")
	choice("lod_threshold","Mesh LOD (pixel error)",["Off","0.5 px","1 px","1.5 px","2.5 px","4 px"],[0.0,0.5,1.0,1.5,2.5,4.0])
	toggle("backface","Safe backface culling")
	section("LIGHTING & SHADOWS")
	choice("dynamic_lights","Dynamic object lights",["Off","2","4","8","16"],[0,2,4,8,16])
	choice("reflection_quality","Surface reflections",["Off","Highlights only","Baked map","Blended maps"],[0,1,2,3])
	toggle("normal_detail","Normal map detail")
	choice("shadows","Dynamic shadows",["Off","Selected lights","All lights"],[0,1,2])
	choice("atlas","Local shadow atlas",["512","1024","2048","4096"],[512,1024,2048,4096])
	slider("shadow_distance","Shadow distance (m)",10,65,1)
	slider("emissive_spill","Emissive light spill",0,2,.01)
	section("ATMOSPHERE")
	toggle("glow","Glow")
	slider("glow_intensity","Glow intensity",0,2,.01)
	toggle("fog","Fog")
	slider("fog_density","Fog density",0,.06,.001)
	slider("ambient","Ambient light energy",0,1.5,.01)
	slider("wetness","Surface wetness",0,1,.01)
	var reset := Button.new()
	reset.text = "Restore defaults"
	reset.pressed.connect(func():
		settings.values = Settings.DEFAULTS.duplicate()
		settings.apply(district)
		sync_controls()
		settings.save()
	)
	outer.add_child(reset)
	panel.hide()

func section(title: String) -> void:
	var label := Label.new()
	label.text = title
	label.modulate = Color("#83b4c4")
	label.add_theme_font_size_override("font_size",13)
	column.add_child(label)

func row(title: String) -> HBoxContainer:
	var box := HBoxContainer.new()
	var label := Label.new()
	label.text = title
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_child(label)
	column.add_child(box)
	return box

func toggle(key: String, title: String) -> void:
	var control := CheckButton.new()
	row(title).add_child(control)
	controls[key] = {"node":control}
	control.toggled.connect(func(value: bool): change(key,value))

func choice(key: String, title: String, labels: Array, values: Array) -> void:
	var control := OptionButton.new()
	for label in labels: control.add_item(label)
	row(title).add_child(control)
	controls[key] = {"node":control,"options":values}
	control.item_selected.connect(func(index: int): change(key,values[index]))

func slider(key: String, title: String, low: float, high: float, step: float) -> void:
	var header := row(title)
	var value_label := Label.new()
	header.add_child(value_label)
	var control := HSlider.new()
	control.min_value = low
	control.max_value = high
	control.step = step
	control.custom_minimum_size.y = 24
	column.add_child(control)
	controls[key] = {"node":control,"label":value_label}
	control.value_changed.connect(func(value: float):
		value_label.text = str(snappedf(value,step))
		change(key,value)
	)

func change(key: String, value: Variant) -> void:
	if updating: return
	settings.values[key] = value
	settings.apply(district,key)
	sync_controls()

func sync_controls() -> void:
	updating = true
	profile_control.select(PROFILE_NAMES.find(settings.current_profile()))
	for key in controls:
		var entry: Dictionary = controls[key]
		var control: Control = entry.node
		if control is CheckButton:
			control.set_pressed_no_signal(settings.values[key])
		elif control is OptionButton:
			var index: int = entry.options.find(settings.values[key])
			control.select(maxi(0,index))
		elif control is HSlider:
			control.set_value_no_signal(settings.values[key])
			entry.label.text = str(settings.values[key])
	updating = false

func build_benchmark_panel() -> void:
	add_child(benchmark_panel)
	benchmark_panel.position = Vector2(8, 8)
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.055, 0.082, 0.105, 0.94)
	style.set_corner_radius_all(8)
	style.set_content_margin_all(10)
	benchmark_panel.add_theme_stylebox_override("panel", style)
	var items := VBoxContainer.new()
	benchmark_panel.add_child(items)
	items.add_child(benchmark_status)
	benchmark_cancel.text = "Cancel and save partial report"
	benchmark_cancel.pressed.connect(func():
		benchmark.cancel_requested = true
		benchmark_cancel.disabled = true
		benchmark_status.text = "Stopping benchmark..."
	)
	items.add_child(benchmark_cancel)
	benchmark_panel.hide()

func start_benchmark(legacy_suite: bool = false, geometry_suite: bool = true) -> void:
	if benchmark.active or not opened or district.match_session.is_online(): return
	panel.hide()
	district.match_session.hide()
	benchmark_result.text = ""
	benchmark_cancel.disabled = false
	benchmark_status.text = "Benchmark starting..."
	benchmark_panel.show()
	overlay.set_active(false)
	benchmark.run(legacy_suite, geometry_suite)

func finish_benchmark(result: Dictionary) -> void:
	district.match_session.show()
	benchmark_panel.hide()
	panel.show()
	sync_controls()
	var state := "Benchmark cancelled" if result.cancelled else "Benchmark complete"
	if result.ok:
		benchmark_result.text = "%s (%d stages).\nSaved: %s" % [state, result.stages, result.location]
	else:
		benchmark_result.text = "%s. Downloads export failed.\nPrivate report: %s" % [state, result.location]


func build_match_controls() -> void:
	section("TEAM MATCH")
	for count in [blue_count, red_count]:
		count.min_value = 0
		count.max_value = district.match_session.MAX_BOTS
		count.step = 1
		count.value = 5
		count.custom_minimum_size.x = 95
	row("Blue NPCs").add_child(blue_count)
	row("Red NPCs").add_child(red_count)
	blue_count.value_changed.connect(func(value: float):
		if not syncing_match: district.match_session.set_bot_count(0, int(value)))
	red_count.value_changed.connect(func(value: float):
		if not syncing_match: district.match_session.set_bot_count(1, int(value)))
	section("LAN MULTIPLAYER")
	host_address.placeholder_text = "Host IP (e.g. 192.168.1.10)"
	host_address.text = ""
	column.add_child(host_address)
	network_port.min_value = 1024
	network_port.max_value = 65535
	network_port.step = 1
	network_port.value = district.match_session.PORT
	row("UDP port").add_child(network_port)
	host_button.text = "Create listen server"
	host_button.pressed.connect(func():
		district.match_session.start_host(int(network_port.value))
		refresh_match_controls())
	column.add_child(host_button)
	join_button.text = "Join server"
	join_button.pressed.connect(func():
		district.match_session.join_host(host_address.text, int(network_port.value))
		refresh_match_controls())
	column.add_child(join_button)
	leave_button.text = "Disconnect"
	leave_button.pressed.connect(func():
		district.match_session.leave()
		refresh_match_controls())
	column.add_child(leave_button)
	network_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	network_status.modulate = Color("#a0b5c6")
	column.add_child(network_status)

func refresh_match_controls() -> void:
	var session: Node = district.match_session
	var online: bool = session.is_online()
	syncing_match = true
	if int(blue_count.value) != session.counts[0]: blue_count.set_value_no_signal(session.counts[0])
	if int(red_count.value) != session.counts[1]: red_count.set_value_no_signal(session.counts[1])
	syncing_match = false
	blue_count.editable = session.is_authority_simulation()
	red_count.editable = session.is_authority_simulation()
	host_button.disabled = online
	join_button.disabled = online
	leave_button.disabled = not online
	host_address.editable = not online
	network_port.editable = not online
	network_status.text = session.status
	for control in match_benchmarks:
		control.disabled = online

func _process(_delta: float) -> void:
	if opened and not benchmark.active:
		refresh_match_controls()
