extends Control

const Flow = preload("res://game/ui/game_flow.gd")
const MenuTheme = preload("res://game/ui/menu_theme.gd")
var continue_button: Button
var leaving := false

func _ready() -> void:
	theme = MenuTheme.build()
	get_tree().quit_on_go_back = false
	var data := Flow.result_data
	Flow.result_data = {}
	var scores: Array = data.get("scores",[0,0])
	var rows: Array = data.get("rows",[])
	var local_id: int = data.get("local_id",1)
	var background := ColorRect.new()
	background.color = Color("#0c121a")
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(background)
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left","right","top","bottom"]:
		margin.add_theme_constant_override("margin_"+side,16)
	add_child(margin)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation",8)
	margin.add_child(column)
	var title := Label.new()
	title.text = "%s   %d–%d" % ["Draw" if scores[0] == scores[1] else ("Blue wins" if scores[0] > scores[1] else "Red wins"),scores[0],scores[1]]
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size",26)
	column.add_child(title)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	column.add_child(scroll)
	var table := GridContainer.new()
	table.columns = 5
	table.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	table.add_theme_constant_override("h_separation",4)
	table.add_theme_constant_override("v_separation",2)
	scroll.add_child(table)
	for i in range(5):
		add_cell(table,["#","Participant","Kills","Deaths","Damage"][i],i,Color("#c1d5de"),Color("#253747"))
	for i in range(rows.size()):
		var row: Array = rows[i]
		if row.size() < 7: continue
		var ink := Color("#68bcff") if row[5] == 0 else Color("#ff777c")
		var bg := Color("#30404c") if row[0] == local_id else (Color("#192a38") if i%2 == 0 else Color("#13202b"))
		var values := [str(i+1),"[%s] %s" % [row[6],row[4]],str(row[1]),str(row[2]),str(row[3])]
		for j in range(5):
			add_cell(table,values[j],j,ink if j == 1 else Color.WHITE,bg)
	continue_button = MenuTheme.button("Continue",continue_to_menu,true)
	column.add_child(continue_button)
	continue_button.grab_focus()

func add_cell(table: GridContainer, value: String, index: int, ink: Color, bg: Color) -> void:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel",MenuTheme.style(bg,bg,0))
	if index == 1:
		panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	table.add_child(panel)
	var label := Label.new()
	label.text = value
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT if index == 1 else HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_color_override("font_color",ink)
	label.add_theme_font_size_override("font_size",14)
	if index == 1: label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	panel.add_child(label)

func continue_to_menu() -> void:
	if leaving: return
	leaving = true
	Flow.return_to_menu(get_tree())

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST and is_node_ready(): continue_to_menu()

func _unhandled_key_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"): continue_to_menu()
