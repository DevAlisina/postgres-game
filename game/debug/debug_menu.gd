extends CanvasLayer

const ControlEditor = preload("res://game/ui/control_editor.gd")
var control_editor: Control
const Settings = preload("res://game/debug/render_settings.gd")
const Overlay = preload("res://game/debug/performance_overlay.gd")
const Benchmark = preload("res://game/debug/render_benchmark.gd")
const BenchmarkExport = preload("res://game/debug/benchmark_export.gd")

var district: Node
var navigation: Node
signal closed
var settings := Settings.new()
var overlay := Overlay.new()
var panel := PanelContainer.new()
var benchmark := Benchmark.new()
var benchmark_panel := PanelContainer.new()
var benchmark_status := Label.new()
var benchmark_cancel := Button.new()
var benchmark_result := Label.new()
var last_report: Dictionary = {}
var save_dialog_open := false
var export_status := Label.new()
var profile_control := OptionButton.new()
const PROFILE_NAMES := ["potato", "low", "medium", "high", "ultra", "custom"]
var controls: Dictionary = {}
var column: VBoxContainer
var opened := false
var network_status := Label.new()
var blue_count := SpinBox.new()
var red_count := SpinBox.new()
var address := LineEdit.new()
var port := SpinBox.new()
var host_button := Button.new()
var join_button := Button.new()
var leave_button := Button.new()

var tank_mode := false
var updating := false
var previous_pause := false
var previous_mouse := false
var previous_emulation := false

func _ready() -> void:
	layer = 50
	process_mode = Node.PROCESS_MODE_ALWAYS
	get_tree().quit_on_go_back = false
	add_child(overlay)
	tank_mode = district.has_method("apply_tank_graphics")
	settings.tank_mode = tank_mode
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
		if is_instance_valid(navigation): navigation.navigate_back()
		else: toggle_menu()

func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.physical_keycode == KEY_ESCAPE and event.pressed and not event.echo:
		get_viewport().set_input_as_handled()
		if is_instance_valid(navigation): navigation.navigate_back()
		else: toggle_menu()

func toggle_menu() -> void:
	if benchmark.active: return
	if is_instance_valid(control_editor):
		control_editor.close_editor(false)
		return
	opened = not opened
	if tank_mode:
		if opened:
			sync_tank_counts()
			previous_emulation = Input.emulate_mouse_from_touch
			district.set_menu_input(true)
			panel.show()
			overlay.set_active(false)
		else:
			panel.hide()
			settings.save()
			district.set_menu_input(false)
			Input.emulate_mouse_from_touch = previous_emulation
			overlay.set_active(settings.values.overlay)
			closed.emit()
		return
	if opened:
		previous_pause = get_tree().paused
		previous_mouse = district.player.mouse_captured
		previous_emulation = Input.emulate_mouse_from_touch
		district.player.menu_open = true
		district.player.reset_controls()
		district.player.move_finger = -1
		district.player.look_finger = -1
		district.player.stick_offset = Vector2.ZERO
		district.player.sprinting = false
		district.player.use_queued = false
		district.player.mouse_captured = false
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		Input.emulate_mouse_from_touch = true
		get_tree().paused = district.arena.mode == "offline"
		panel.show()
		overlay.set_active(false)
	else:
		panel.hide()
		district.player.menu_open = false
		settings.save()
		Input.emulate_mouse_from_touch = previous_emulation
		get_tree().paused = previous_pause
		if previous_mouse and not OS.has_feature("mobile"):
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
			district.player.mouse_captured = true
		overlay.set_active(settings.values.overlay)
		closed.emit()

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
	title.text = "DUST BASIN  /  DEBUG" if tank_mode else "ARENA  /  DEBUG"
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
	if not tank_mode: build_match_controls()
	else:
		# These controls are infantry-only; release unused nodes rather than orphaning them.
		build_tank_counts()
		for unused in [network_status,address,port,host_button,join_button,leave_button]:
			unused.free()
	section("USER INTERFACE")
	if not tank_mode: toggle("auto_open_doors","Auto-open nearby doors")
	var layout_button := Button.new()
	layout_button.text = "Customize touch controls"
	layout_button.pressed.connect(open_control_editor)
	column.add_child(layout_button)
	section("DIAGNOSTICS")
	toggle("overlay","Performance overlay")
	if not tank_mode:
		var start := Button.new()
		start.text = "Start geometry benchmark (24 tests)"
		start.pressed.connect(func(): start_benchmark(false, true))
		column.add_child(start)
		var lighting := Button.new()
		lighting.text = "Lighting comparison (22 tests)"
		lighting.pressed.connect(func(): start_benchmark(false, false))
		column.add_child(lighting)
		var legacy := Button.new()
		legacy.text = "Legacy light diagnostics (28 tests)"
		legacy.pressed.connect(func(): start_benchmark(true))
		column.add_child(legacy)
		var description := Label.new()
		description.text = "24 tests • ~5 min • culling, LOD, AA, shadows\nJSON: Downloads/PostgresGame or private files."
		description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		column.add_child(description)
		benchmark_result.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		column.add_child(benchmark_result)
	else:
		var start := Button.new()
		start.text = "Dust Basin performance comparison"
		start.pressed.connect(run_tank_benchmark)
		column.add_child(start)
		benchmark_result.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		column.add_child(benchmark_result)
	# Remains available after reopening the game, including for older private reports.
	var save_as := Button.new()
	save_as.text = "Save last benchmark as..."
	save_as.pressed.connect(save_last_benchmark)
	column.add_child(save_as)
	var copy := Button.new()
	copy.text = "Copy last benchmark JSON"
	copy.pressed.connect(copy_last_benchmark)
	column.add_child(copy)
	export_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(export_status)
	section("GRAPHICS PROFILE")
	if OS.has_feature("android"):
		preload("res://game/debug/renderer_preference.gd").build_controls(column)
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
	section("ACCESSIBILITY")
	toggle("reduced_flash","Darkened flash effect")
	section("DISPLAY & RENDERING")
	choice("scale","Render resolution",["50%","67%","75%","80%","90%","100% Native"],[0.5,0.67,0.75,0.8,0.9,1.0])
	choice("msaa","MSAA 3D",["Off","2x","4x","8x"],[0,1,2,3])
	choice("post_aa","Screen-space AA",["Off","FXAA","SMAA"],[0,1,2])
	choice("fps","Frame limit",["Unlimited","30 FPS","60 FPS","90 FPS"],[0,30,60,90])
	toggle("vsync","VSync")
	section("GEOMETRY")
	if not tank_mode: choice("character_quality","Character detail",["Low","Medium","High"],[0,1,2])
	if not tank_mode: toggle("character_fast_lighting","Fast character lighting (A/B)")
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
	if not tank_mode: slider("emissive_spill","Emissive light spill",0,2,.01)
	section("ATMOSPHERE")
	toggle("glow","Glow")
	slider("glow_intensity","Glow intensity",0,2,.01)
	toggle("fog","Fog")
	slider("fog_density","Fog density",0,.06,.001)
	slider("ambient","Ambient light energy",0,1.5,.01)
	if not tank_mode: slider("wetness","Surface wetness",0,1,.01)
	var reset := Button.new()
	reset.text = "Restore defaults"
	reset.pressed.connect(func():
		settings.reset_defaults()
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

func run_tank_benchmark() -> void:
	if benchmark.active or not opened or district.mode!="offline" or DisplayServer.get_name()=="headless": return
	benchmark.active=true
	benchmark.cancel_requested=false
	benchmark_cancel.disabled=false
	panel.hide()
	benchmark_panel.show()
	var vp := get_viewport()
	var rid := vp.get_viewport_rid()
	var original_scale := vp.scaling_3d_scale
	var original_msaa := vp.msaa_3d
	var original_glow: bool = district.atmosphere.env.glow_enabled
	var original_foliage: bool = district.landscape.foliage_lod_enabled
	var hidden: Array[Node3D] = []
	var results := []
	RenderingServer.viewport_set_measure_render_time(rid,true)
	var stages := ["baseline","without foliage","without vehicle models","standard environment lighting","without glow","MSAA off","75% resolution","baseline repeat"]
	var original_bake: bool = district.landscape.baked_field_enabled
	var optimized: bool = district.landscape.optimized
	if optimized and original_bake: stages.insert(1,"without baked light field")
	if original_foliage: stages.insert(1,"full foliage detail")
	for stage in stages:
		if benchmark.cancel_requested: break
		benchmark_status.text = "Dust Basin: "+stage
		if stage=="full foliage detail": district.landscape.set_foliage_lod_enabled(false)
		elif stage=="without baked light field": district.landscape.set_baked_field_enabled(false)
		elif stage=="without foliage":
			for n in district.landscape.foliage:
				if n.visible: n.hide(); hidden.append(n)
		elif stage=="without vehicle models":
			for unit in district.actors.values():
				if unit.model.visible: unit.model.hide(); hidden.append(unit.model)
		elif stage=="standard environment lighting": district.landscape.apply_quality(settings.values,true)
		elif stage=="without glow": district.atmosphere.env.glow_enabled=false
		elif stage=="MSAA off": vp.msaa_3d=Viewport.MSAA_DISABLED
		elif stage=="75% resolution": vp.scaling_3d_scale=minf(original_scale,.75)
		# Warm up and collect a fixed duration to avoid endless slow-device tests.
		var begin := Time.get_ticks_msec()
		while Time.get_ticks_msec()-begin<1000 and not benchmark.cancel_requested:
			await get_tree().process_frame
		begin=Time.get_ticks_msec()
		var frames := 0
		var gpu := 0.0
		var cpu := 0.0
		var draws := 0.0
		var primitives := 0.0
		while Time.get_ticks_msec()-begin<3000 and not benchmark.cancel_requested:
			await get_tree().process_frame
			frames+=1
			gpu+=RenderingServer.viewport_get_measured_render_time_gpu(rid)
			cpu+=RenderingServer.viewport_get_measured_render_time_cpu(rid)
			draws+=Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
			primitives+=Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)
		if frames>0:
			results.append({"stage":stage,"scale":vp.scaling_3d_scale,"msaa":vp.msaa_3d,"fps":frames*1000.0/maxf(1,Time.get_ticks_msec()-begin),"gpu_ms":gpu/frames,"cpu_render_ms":cpu/frames,"draw_calls":draws/frames,"primitives":primitives/frames})
		for n in hidden: n.show()
		hidden.clear()
		if stage=="standard environment lighting": district.landscape.apply_quality(settings.values)
		district.landscape.set_baked_field_enabled(original_bake)
		district.landscape.set_foliage_lod_enabled(original_foliage)
		vp.scaling_3d_scale=original_scale
		vp.msaa_3d=original_msaa
		district.atmosphere.env.glow_enabled=original_glow
	RenderingServer.viewport_set_measure_render_time(rid,false)
	benchmark.active=false
	benchmark_panel.hide()
	panel.show()
	var report := BenchmarkExport.save({"map":"dust_basin","profile":settings.current_profile(),
		"device":OS.get_model_name(),"renderer":RenderingServer.get_current_rendering_method(),"graphics_api":RenderingServer.get_video_adapter_api_version(),
		"gpu":RenderingServer.get_video_adapter_name(),"resolution":str(vp.get_visible_rect().size),
		"baked_field":original_bake and optimized,"foliage_lod":original_foliage,"render_scale":original_scale,"settings":settings.values.duplicate(),"results":results,
		"cancelled":benchmark.cancel_requested}, "dust-basin-benchmark")
	var lines := PackedStringArray()
	for result in results: lines.append("%s: %.1f FPS / %.1f GPU ms / %.0f draws" % [result.stage,result.fps,result.gpu_ms,result.draw_calls])
	benchmark_result.text = "\n".join(lines)
	remember_report(report)

func start_benchmark(legacy_suite: bool = false, geometry_suite: bool = true) -> void:
	if benchmark.active or not opened or district.arena.mode != "offline": return
	panel.hide()
	benchmark_result.text = ""
	benchmark_cancel.disabled = false
	benchmark_status.text = "Benchmark starting..."
	benchmark_panel.show()
	overlay.set_active(false)
	benchmark.run(legacy_suite, geometry_suite)

func finish_benchmark(result: Dictionary) -> void:
	benchmark_panel.hide()
	panel.show()
	sync_controls()
	var state := "Benchmark cancelled" if result.cancelled else "Benchmark complete"
	benchmark_result.text = "%s (%d stages)." % [state, result.stages]
	remember_report(result)

func remember_report(report: Dictionary) -> void:
	last_report = report
	if report.ok:
		export_status.text = "Saved: " + report.location
	else:
		var fallback := "Private copy retained." if report.private_ok else "Report retained in memory only."
		export_status.text = "%s\n%s: %s" % [fallback, "Downloads export failed", report.error]
		if OS.has_feature("android"):
			save_last_benchmark.call_deferred()

func get_last_report() -> Dictionary:
	if last_report.is_empty():
		last_report = BenchmarkExport.latest_saved()
	return last_report

func save_last_benchmark() -> void:
	if benchmark.active or save_dialog_open: return
	var report := get_last_report()
	if report.is_empty():
		export_status.text = "No saved benchmark found."
		return
	save_dialog_open = true
	var error := BenchmarkExport.open_save_dialog(report.filename, on_benchmark_save_selected.bind(report.payload))
	if error != OK:
		save_dialog_open = false
		export_status.text = "Save dialog unavailable (%s). Use Copy last benchmark JSON." % error_string(error)

func on_benchmark_save_selected(selected: bool, paths: PackedStringArray, _filter: int, payload: String) -> void:
	save_dialog_open = false
	if not selected or paths.is_empty():
		export_status.text = "Save cancelled. You can retry or copy the JSON."
		return
	var error := BenchmarkExport.write_payload(paths[0], payload)
	if error == OK:
		export_status.text = "Benchmark saved to your selected location."
	else:
		export_status.text = "Save failed: %s. Retry or copy the JSON." % error_string(error)

func copy_last_benchmark() -> void:
	if benchmark.active or save_dialog_open: return
	var report := get_last_report()
	if report.is_empty():
		export_status.text = "No saved benchmark found."
		return
	DisplayServer.clipboard_set(report.payload)
	export_status.text = "Benchmark JSON copied to clipboard."


func build_match_controls() -> void:
	section("ARENA / MULTIPLAYER")
	for control in [blue_count, red_count]:
		control.min_value = 0
		control.max_value = district.arena.MAX_BOTS
		control.step = 1
		control.value = 5
		control.value_changed.connect(func(_value: float): district.arena.set_counts(int(blue_count.value), int(red_count.value)))
	row("Blue NPCs").add_child(blue_count)
	row("Red NPCs").add_child(red_count)
	address.placeholder_text = "Host IP (e.g. 192.168.1.10)"
	column.add_child(address)
	port.min_value = 1024
	port.max_value = 65535
	port.value = district.arena.PORT
	row("UDP port").add_child(port)
	host_button.text = "Host listen server"
	host_button.pressed.connect(func():
		if district.arena.host(int(port.value)): get_tree().paused = false
	)
	column.add_child(host_button)
	join_button.text = "Join server"
	join_button.pressed.connect(func():
		if district.arena.join(address.text, int(port.value)): get_tree().paused = false
	)
	column.add_child(join_button)
	leave_button.text = "Disconnect"
	leave_button.pressed.connect(func():
		district.arena.disconnect_session()
		get_tree().paused = opened
	)
	column.add_child(leave_button)
	network_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(network_status)

func build_tank_counts() -> void:
	section("TANK / MATCH")
	for control in [blue_count,red_count]:
		control.min_value=0
		control.max_value=district.MAX_BOTS
		control.step=1
		control.value_changed.connect(func(_value: float): district.set_counts(int(blue_count.value),int(red_count.value)))
	row("Blue NPCs").add_child(blue_count)
	row("Red NPCs").add_child(red_count)
	sync_tank_counts()

func sync_tank_counts() -> void:
	var editable: bool = district.mode!="client" and district.round_phase!="results"
	blue_count.editable=editable
	red_count.editable=editable
	blue_count.set_value_no_signal(district.counts[0])
	red_count.set_value_no_signal(district.counts[1])

func _process(_delta: float) -> void:
	if not opened: return
	if tank_mode:
		sync_tank_counts()
		return
	var arena: Node = district.arena
	network_status.text = arena.status
	blue_count.editable = arena.mode != "client"
	red_count.editable = arena.mode != "client"
	blue_count.set_value_no_signal(arena.counts[0])
	red_count.set_value_no_signal(arena.counts[1])
	host_button.disabled = arena.mode != "offline"
	join_button.disabled = arena.mode != "offline"
	leave_button.disabled = arena.mode == "offline"

func open_control_editor() -> void:
	if not opened or is_instance_valid(control_editor) or benchmark.active: return
	panel.hide()
	control_editor = ControlEditor.new()
	control_editor.player = district.hud if tank_mode else district.player
	if tank_mode: control_editor.editable_keys = ["move","fire"]
	control_editor.finished.connect(func(_saved: bool):
		control_editor = null
		Input.emulate_mouse_from_touch = true
		panel.show()
	)
	add_child(control_editor)
