extends Control
## Draws selection handles over the real first-person HUD, with gameplay input locked.
signal finished(saved: bool)
var player: Node
var editable_keys: Array = []
var original: Dictionary
var selected := ""
var fingers := {}
var mouse_drag := false
var gesture_center := Vector2.ZERO
var gesture_mid := Vector2.ZERO
var gesture_distance := 0.0
var gesture_scale := 1.0
var error := ""

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if editable_keys.is_empty(): editable_keys.assign(player.control_layout.KEYS)
	original = player.control_layout.values.duplicate(true)
	player.editing_controls = true
	player.reset_controls()
	Input.emulate_mouse_from_touch = false

func _exit_tree() -> void:
	if is_instance_valid(player): player.editing_controls = false

func close_editor(save: bool) -> void:
	if save:
		if player.control_layout.save() != OK:
			error = "Could not save layout."
			queue_redraw()
			return
	else:
		player.control_layout.values = original.duplicate(true)
	player.editing_controls = false
	finished.emit(save)
	queue_free()

func toolbar() -> Array[Rect2]:
	var width := 94.0
	var left := get_viewport_rect().size.x*.5 - width*1.5
	return [Rect2(left,8,width-4,36),Rect2(left+width,8,width-4,36),Rect2(left+width*2,8,width-4,36)]

func _draw() -> void:
	var font := ThemeDB.fallback_font
	var screen := get_viewport_rect().size
	for key in editable_keys:
		var rect: Rect2 = player.control_rect(key)
		var ink := Color("#75d6cf") if selected == key else Color(1,1,1,.35)
		draw_rect(rect.grow(3),ink,false,2 if selected == key else 1)
	var buttons := toolbar()
	for i in range(3):
		draw_rect(buttons[i],Color("#315955") if i == 0 else Color("#253747"))
		draw_string(font,buttons[i].position+Vector2(0,24),["Save","Reset","Cancel"][i],HORIZONTAL_ALIGNMENT_CENTER,buttons[i].size.x,16)
	var message := "Tap a control • Drag to move • Pinch to resize"
	if selected != "":
		message = player.control_layout.LABELS[player.control_layout.KEYS.find(selected)] + " • Drag / pinch"
	if not error.is_empty(): message = error
	draw_rect(Rect2(screen.x*.5-205,47,410,25),Color("#13202bea"))
	draw_string(font,Vector2(screen.x*.5-205,65),message,HORIZONTAL_ALIGNMENT_CENTER,410,14,Color.WHITE)

func pick(point: Vector2) -> bool:
	for i in range(3):
		if toolbar()[i].has_point(point):
			match i:
				0: close_editor(true)
				1:
					for key in editable_keys: player.control_layout.values.erase(key)
					selected = ""
					queue_redraw()
				2: close_editor(false)
			return false
	var nearest := INF
	var choice := ""
	for key in editable_keys:
		var rect: Rect2 = player.control_rect(key)
		if rect.grow(6).has_point(point):
			var distance := rect.get_center().distance_squared_to(point)
			if distance < nearest:
				nearest = distance
				choice = key
	selected = choice
	queue_redraw()
	return selected != ""

func begin_gesture() -> void:
	if selected == "" or fingers.is_empty(): return
	var points := fingers.values()
	gesture_center = player.control_rect(selected).get_center()
	gesture_scale = player.control_scale(selected)
	gesture_mid = points[0]
	gesture_distance = 0
	if points.size() >= 2:
		gesture_mid = (points[0]+points[1])*.5
		gesture_distance = maxf(1.0,points[0].distance_to(points[1]))

func update_gesture() -> void:
	if selected == "" or fingers.is_empty(): return
	var points := fingers.values()
	var midpoint: Vector2 = points[0]
	var factor := 1.0
	if points.size() >= 2 and gesture_distance > 0:
		midpoint = (points[0]+points[1])*.5
		factor = points[0].distance_to(points[1])/gesture_distance
	player.control_layout.place(selected,gesture_center+midpoint-gesture_mid,gesture_scale*factor,get_viewport_rect().size)
	queue_redraw()

func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		get_viewport().set_input_as_handled()
		if event.pressed:
			if fingers.is_empty() and not pick(event.position): return
			if fingers.size() >= 2: return
			fingers[event.index] = event.position
			begin_gesture()
		elif fingers.has(event.index):
			fingers.erase(event.index)
			begin_gesture()
	elif event is InputEventScreenDrag:
		get_viewport().set_input_as_handled()
		if fingers.has(event.index):
			fingers[event.index] = event.position
			update_gesture()
	elif event is InputEventMouseButton:
		get_viewport().set_input_as_handled()
		if event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed and pick(event.position):
				mouse_drag = true
				fingers[-1] = event.position
				begin_gesture()
			elif not event.pressed:
				mouse_drag = false
				fingers.erase(-1)
		elif event.pressed and selected != "" and event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
			var factor := 1.1 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0/1.1
			player.control_layout.place(selected,player.control_rect(selected).get_center(),player.control_scale(selected)*factor,get_viewport_rect().size)
			queue_redraw()
	elif event is InputEventMouseMotion and mouse_drag:
		get_viewport().set_input_as_handled()
		fingers[-1] = event.position
		update_gesture()
