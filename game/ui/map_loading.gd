extends CanvasLayer

var path: String
var label := Label.new()
var progress := ProgressBar.new()
var indicator := 0.0
var requested := false
var frames := 0

func _ready() -> void:
	layer = 100
	process_mode = Node.PROCESS_MODE_ALWAYS
	var cover := ColorRect.new()
	cover.color = Color("#0c121a")
	add_child(cover)
	cover.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center := CenterContainer.new()
	cover.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var column := VBoxContainer.new()
	column.custom_minimum_size.x = 250
	center.add_child(column)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(label)
	progress.max_value = 100
	column.add_child(progress)

func _process(delta: float) -> void:
	indicator += delta
	if not requested:
		label.text = "Loading map"
		requested = true
		if ResourceLoader.load_threaded_request(path, "PackedScene") != OK:
			failed()
		return
	var amount := []
	match ResourceLoader.load_threaded_get_status(path, amount):
		ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			label.text = "Loading map" + ".".repeat(int(indicator * 4) % 4)
			if not amount.is_empty(): progress.value = 100.0 * amount[0]
		ResourceLoader.THREAD_LOAD_LOADED:
			label.text = "Preparing match…"
			progress.value = 100
			frames += 1
			if frames < 3: return
			var tree := get_tree()
			if tree.change_scene_to_packed(ResourceLoader.load_threaded_get(path)) != OK:
				failed()
				return
			await tree.scene_changed
			queue_free()
		_:
			failed()

func failed() -> void:
	set_process(false)
	var tree := get_tree()
	var current := tree.current_scene
	if is_instance_valid(current) and current.has_method("map_load_failed"):
		current.map_load_failed()
	else:
		tree.change_scene_to_file("res://game/ui/main_menu.tscn")
	queue_free()
