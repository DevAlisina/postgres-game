extends Control

var player: CharacterBody3D
var reload_mix := 0.0

func _process(delta: float) -> void:
	if is_instance_valid(player):
		var target := 1.0 if player.avatar.reload_left > 0.0 else 0.0
		reload_mix = move_toward(reload_mix, target, delta * 9.0)
	queue_redraw()

func _draw() -> void:
	var screen := get_viewport_rect().size
	if not is_instance_valid(player):
		return
	if is_instance_valid(player.arena) and player.arena.round_phase == "results":
		draw_round(screen)
		return
	if player.smoke_cover > 0:
		draw_rect(Rect2(Vector2.ZERO,screen),Color(.30,.35,.38,player.smoke_cover*.86))
	for i in range(1):
		var rect: Rect2 = player.gear_button(i)
		draw_rect(rect,Color("#152631dd"))
		draw_string(ThemeDB.fallback_font,rect.position+Vector2(0,24),"Loadout",HORIZONTAL_ALIGNMENT_CENTER,rect.size.x,14)
	if player.catalog_open and not player.menu_open:
		draw_catalog(screen)
		return
	var center := screen * 0.5
	var equipment_center: Vector2 = player.equipment_button_center()
	var active: bool = player.equipment.inspecting
	draw_health_row(Vector2(16, 16), player.health, 100)
	if is_instance_valid(player.arena):
		var tally: Array = player.arena.scores
		var team: int = player.arena.local_team
		draw_string(ThemeDB.fallback_font, Vector2(center.x - 100, 24), "BLUE %d" % tally[0], HORIZONTAL_ALIGNMENT_LEFT, -1, 19, Color("#68bcff"))
		draw_string(ThemeDB.fallback_font, Vector2(center.x + 24, 24), "%d RED" % tally[1], HORIZONTAL_ALIGNMENT_LEFT, -1, 19, Color("#ff777c"))
		draw_string(ThemeDB.fallback_font, Vector2(16, 54), "TEAM: " + ("BLUE" if team == 0 else "RED"), HORIZONTAL_ALIGNMENT_LEFT, -1, 13)
		if player.health <= 0:
			draw_string(ThemeDB.fallback_font, center + Vector2(-90,-45), "Rejoining arena…", HORIZONTAL_ALIGNMENT_CENTER, 180, 21, Color.WHITE)
	var slot: Rect2 = player.weapon_slot()
	draw_rect(slot, Color("#13202bed"))
	draw_rect(Rect2(slot.position, Vector2(3, slot.size.y)), Color("#75d6cf"))
	if is_instance_valid(player.arena):
		draw_throw_slot()
	var a = player.avatar
	draw_string(ThemeDB.fallback_font, slot.position + Vector2(12,19), str(a.Gear.ITEMS[a.weapon][0]), HORIZONTAL_ALIGNMENT_LEFT, -1, 16)
	draw_string(ThemeDB.fallback_font, slot.position + Vector2(100,19), "%d / %d     MAG %d / %d" % [a.rounds,a.CAPACITY,a.mags,a.MAX_MAGS], HORIZONTAL_ALIGNMENT_LEFT,-1,15)
	var icon := slot.position + Vector2(12,28)
	var shape := PackedVector2Array()
	for vertex in [Vector2(0,0),Vector2(29,0),Vector2(31,-2),Vector2(67,-2),Vector2(67,0),Vector2(82,0),Vector2(82,2),Vector2(51,3),Vector2(48,11),Vector2(42,10),Vector2(42,4),Vector2(31,4),Vector2(27,10),Vector2(24,9),Vector2(25,4),Vector2(0,7)]:
		shape.append(icon+vertex)
	draw_colored_polygon(shape,Color("#a6c8cd"))
	var jump: Vector2 = player.jump_center()
	draw_circle(jump, player.ACTION_RADIUS, Color("#13202bd9"))
	draw_arc(jump,player.ACTION_RADIUS,0,TAU,48,Color("#b4c5ce"),2,true)
	draw_polyline(PackedVector2Array([jump+Vector2(-10,3),jump+Vector2(0,-8),jump+Vector2(10,3)]),Color.WHITE,2,true)
	var fire_center: Vector2 = player.fire_button_center()
	var fire_color := Color("#75d6cf") if player.avatar.preview_time >= 0.0 else Color("#b4c5ce")
	if active or player.avatar.reaching:
		fire_color.a = 0.35
	draw_circle(fire_center, player.ACTION_RADIUS, Color(0.04, 0.08, 0.1, 0.82), true, -1, true)
	draw_arc(fire_center, player.ACTION_RADIUS, 0, TAU, 48, fire_color, 2, true)
	draw_arc(fire_center, 9, 0, TAU, 32, fire_color, 2, true)
	for axis in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
		draw_line(fire_center + axis * 6, fire_center + axis * 14, fire_color, 2, true)

	draw_circle(equipment_center, 32.0, Color(0.04, 0.08, 0.1, 0.82), true, -1.0, true)
	draw_arc(equipment_center, 32.0, 0.0, TAU, 48,
		Color("#75d6cf") if active else Color("#b4c5ce"), 2.0, true)
	# Visual inspection icon: a cube outline, not a combat control.
	var outline := PackedVector2Array([Vector2(0,-13),Vector2(12,-6),Vector2(12,7),
		Vector2(0,14),Vector2(-12,7),Vector2(-12,-6),Vector2(0,-13)])
	for i in range(outline.size() - 1):
		draw_line(equipment_center + outline[i], equipment_center + outline[i+1], Color.WHITE, 1.6, true)
	draw_line(equipment_center + Vector2(-12,-6), equipment_center + Vector2(0,1), Color.WHITE, 1.6, true)
	draw_line(equipment_center + Vector2(12,-6), equipment_center + Vector2(0,1), Color.WHITE, 1.6, true)
	draw_line(equipment_center + Vector2(0,1), equipment_center + Vector2(0,14), Color.WHITE, 1.6, true)
	draw_string(ThemeDB.fallback_font, equipment_center + Vector2(-45,55),
		"Close" if active else "Inspect", HORIZONTAL_ALIGNMENT_CENTER, 90, 13, Color.WHITE)
	if reload_mix > 0.0:
		var progress := clampf(1.0 - a.reload_left / maxf(a.reload_duration, 0.001), 0.0, 1.0)
		draw_circle(center, 23.0, Color(0.04, 0.08, 0.10, reload_mix * 0.65), true, -1.0, true)
		draw_arc(center, 23.0, 0.0, TAU, 64, Color(1, 1, 1, reload_mix * 0.24), 3.0, true)
		if progress > 0.0:
			draw_arc(center, 23.0, -PI / 2.0, -PI / 2.0 + TAU * progress, 64, Color(0.459, 0.839, 0.812, reload_mix), 3.0, true)
		var font := ThemeDB.fallback_font
		var label := "%.1f" % a.reload_left
		var baseline := (font.get_ascent(15) - font.get_descent(15)) * 0.5
		draw_string(font, center + Vector2(-23, baseline), label, HORIZONTAL_ALIGNMENT_CENTER, 46, 15, Color(1, 1, 1, reload_mix))
	if reload_mix < 1.0:
		var kick: float = a.spread_pixels()
		if a.ready_weight > 0.01:
			var ink := Color(1, 1, 1, a.ready_weight * 0.72 * (1.0 - reload_mix))
			for axis in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
				draw_line(center + axis * (5 + kick), center + axis * (9 + kick), ink, 1.5, true)
		draw_circle(center, 2.0, Color(1.0, 1.0, 1.0, 0.8 * (1.0 - reload_mix)), true, -1.0, true)
	if is_instance_valid(player.focused_door):
		var rect: Rect2 = player.interaction_rect()
		draw_rect(rect, Color(0.05, 0.08, 0.09, 0.9))
		draw_rect(rect, Color("#d5b573"), false, 1.3)
		var action := "Close door" if player.focused_door.opened else "Open door"
		if not OS.has_feature("mobile") and not player.touch_seen:
			action = "E  /  " + action
		draw_string(ThemeDB.fallback_font, rect.position + Vector2(0, 35),
			action, HORIZONTAL_ALIGNMENT_CENTER, rect.size.x, 16, Color.WHITE)
	if player.move_finger != -1:
		draw_circle(player.stick_origin, player.STICK_RADIUS, Color(0.04, 0.08, 0.1, 0.62), true, -1.0, true)
		draw_arc(player.stick_origin, player.STICK_RADIUS, 0, TAU, 48, Color(1, 1, 1, 0.55), 2.0, true)
		var sprint_color := Color("#d5b573") if player.sprinting else Color(1, 1, 1, 0.64)
		# Forward sprint activation arc; the ring does not consume touches.
		var angle := acos(player.RUN_FORWARD_CONE)
		draw_arc(player.stick_origin, player.STICK_RADIUS * player.RUN_ENTER,
			-PI / 2.0 - angle, -PI / 2.0 + angle, 24, sprint_color, 2.0, true)
		draw_circle(player.stick_origin + player.stick_offset, player.STICK_RADIUS * 0.32, sprint_color, true, -1.0, true)
	if OS.has_feature("mobile") or player.touch_seen:
		if not player.touch_seen:
			hint(screen, "Left drag: walk / outer forward: run    /    Right drag: look")
	elif not player.mouse_captured:
		hint(screen, "Click to look    /    WASD walk / Shift + W run    /    Esc settings")

	if player.shot_glow > 0.0:
		var glow := Color(1.0, 0.63, 0.27, player.shot_glow * 0.09)
		draw_rect(Rect2(Vector2.ZERO, screen), glow)
	if player.damage_flash > 0:
		# One radial vignette mesh, scaled with the viewport; centre stays clear.
		var strength: float = player.damage_flash
		var inner := screen * 0.34
		var outer := screen * 0.5
		var vertices := PackedVector2Array()
		var colors := PackedColorArray()
		var indices := PackedInt32Array()
		for i in range(65):
			var direction := Vector2.RIGHT.rotated(TAU * float(i) / 64.0)
			var edge := direction / maxf(absf(direction.x), absf(direction.y))
			vertices.append(center + direction * inner)
			vertices.append(center + edge * outer)
			colors.append(Color(0.84, 0.025, 0.06, 0.0))
			colors.append(Color(0.84, 0.025, 0.06, strength * 0.82))
			if i < 64:
				var k := i * 2
				indices.append_array(PackedInt32Array([k, k+1, k+2, k+1, k+3, k+2]))
		RenderingServer.canvas_item_add_triangle_array(get_canvas_item(), indices, vertices, colors)

	if player.blind > 0:
		var strength: float = player.flash_strength()
		# A steady neutral veil rather than a white strobe. Reduced mode retains
		# the same visibility penalty without a bright screen.
		var veil := Color(.10,.13,.16) if player.reduced_flash else Color(.58,.62,.62)
		veil.a = strength
		draw_rect(Rect2(Vector2.ZERO,screen),veil)

	if is_instance_valid(player.arena): draw_round(screen)

func hint(screen: Vector2, message: String) -> void:
	var font := ThemeDB.fallback_font
	var width := font.get_string_size(message, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x
	var origin := Vector2((screen.x - width) * 0.5, screen.y - 84)
	draw_rect(Rect2(origin - Vector2(13, 20), Vector2(width + 26, 30)), Color(0.03, 0.06, 0.08, 0.83))
	draw_string(font, origin, message, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color.WHITE)

func draw_health_row(origin: Vector2, current: int, maximum: int) -> void:
	draw_rect(Rect2(origin,Vector2(148,22)),Color("#13202bed"))
	draw_rect(Rect2(origin+Vector2(6,15),Vector2(136,4)),Color("#3b454b"))
	draw_rect(Rect2(origin+Vector2(6,15),Vector2(136*clampf(float(current)/maximum,0,1),4)),Color("#75d6cf"))
	draw_string(ThemeDB.fallback_font,origin+Vector2(6,12),"HP  %d" % current,HORIZONTAL_ALIGNMENT_LEFT,-1,12)

func draw_catalog(screen: Vector2) -> void:
	draw_rect(Rect2(Vector2.ZERO, screen), Color("#050a12b8"))
	var panel: Rect2 = player.catalog_box(-1, 0)
	draw_rect(panel, Color("#13202b"))
	var font := ThemeDB.fallback_font
	draw_string(font, panel.position + Vector2(14, 29), "Loadout", HORIZONTAL_ALIGNMENT_LEFT, -1, 21)
	var close: Rect2 = player.catalog_box(0, 0)
	draw_rect(close, Color("#263747"))
	draw_string(font, close.position + Vector2(0, 21), "Close", HORIZONTAL_ALIGNMENT_CENTER, close.size.x, 14)
	for i in range(3):
		var tab: Rect2 = player.catalog_box(1, i)
		draw_rect(tab, Color("#315955") if i == player.catalog_group else Color("#223444"))
		draw_string(font, tab.position + Vector2(0, 22), ["Rifles", "Shotguns", "Pistols"][i], HORIZONTAL_ALIGNMENT_CENTER, tab.size.x, 14)
	for i in range(5):
		var id: int = player.catalog_group * 5 + i
		var item: Array = player.avatar.Gear.ITEMS[id]
		var row: Rect2 = player.catalog_box(2, i)
		draw_rect(row, Color("#315955") if player.avatar.weapon == id else Color("#1d2d3b"))
		draw_string(font, row.position + Vector2(12, row.size.y * 0.5 + 5), item[0], HORIZONTAL_ALIGNMENT_LEFT, -1, 16)
		var stats := "%d rounds  ·  %.1f/s  ·  %.1fs reload" % [item[1], 1.0 / item[2], item[4]]
		draw_string(font, row.position + Vector2(105, row.size.y * 0.5 + 5), stats, HORIZONTAL_ALIGNMENT_RIGHT, row.size.x - 116, 13, Color("#c1d5de"))

func draw_throw_slot() -> void:
	var font := ThemeDB.fallback_font
	for row in range(3 if player.throw_menu else 1):
		var id: int = (player.throwable + row)%3
		var box: Rect2 = player.throw_box(row)
		draw_rect(box, Color("#315955") if row == 0 and player.throw_aim else Color("#152631"))
		draw_string(font, box.position + Vector2(7,26), "%s ×%d" % [["Frag","Smoke","Flash"][id],player.throw_stock[id]],HORIZONTAL_ALIGNMENT_LEFT,-1,13)
	draw_string(font, player.throw_chevron().position + Vector2(7,26), "^",HORIZONTAL_ALIGNMENT_LEFT,-1,17)
	if not player.throw_aim: return
	var view: Camera3D = player.camera
	for at in player.throw_path:
		if not view.is_position_behind(at):
			draw_circle(view.unproject_position(at),2.7,Color("#a6eee5"))
	if not player.throw_path.is_empty():
		var landing: Vector3 = player.throw_path[-1]
		if not view.is_position_behind(landing):
			draw_arc(view.unproject_position(landing),9,0,TAU,24,Color("#a6eee5"),2,true)

func draw_round(screen: Vector2) -> void:
	var a = player.arena
	if a.round_phase == "practice": return
	var font := ThemeDB.fallback_font
	var seconds := ceili(a.round_left)
	if a.round_phase == "results":
		draw_rect(Rect2(Vector2.ZERO, screen), Color("#0c121aee"))
		var title := "Draw"
		if a.scores[0] != a.scores[1]: title = "Blue wins" if a.scores[0] > a.scores[1] else "Red wins"
		var width := minf(650, screen.x - 28)
		var left := (screen.x - width) * 0.5
		draw_string(font, Vector2(left, 42), "%s   %d–%d" % [title,a.scores[0],a.scores[1]], HORIZONTAL_ALIGNMENT_CENTER,width,26)
		var top := 58.0
		var header_height := 28.0
		var row_height := minf(28.0, (screen.y - top - header_height - 16.0) / maxi(1,a.standings.size()))
		var cell_widths := [width * .08, width * .43, width * .15, width * .16, width * .18]
		var headers := ["#", "Participant", "Kills", "Deaths", "Damage"]
		draw_rect(Rect2(left,top,width,header_height),Color("#253747"))
		var x := left
		for col in range(headers.size()):
			var cell: float = cell_widths[col]
			draw_string(font, Vector2(x+5,top+19), headers[col], HORIZONTAL_ALIGNMENT_LEFT if col == 1 else HORIZONTAL_ALIGNMENT_CENTER, cell-10, 13, Color("#c1d5de"))
			x += cell
		for i in range(a.standings.size()):
			var row: Array = a.standings[i]
			var nickname: String = str(row[4]) if row.size() >= 6 else a.participant_name(row[0])
			var team_id: int = int(row[5]) if row.size() >= 6 else a.participant_team(row[0])
			var ink := Color("#68bcff") if team_id == 0 else (Color("#ff777c") if team_id == 1 else Color.WHITE)
			var y := top + header_height + i * row_height
			var font_size := maxi(7,mini(16,int(row_height)-2))
			var baseline := y + (row_height + font.get_ascent(font_size) - font.get_descent(font_size)) * .5
			draw_rect(Rect2(left,y,width,row_height),Color("#192a38") if i%2 == 0 else Color("#13202b"))
			if row[0] == multiplayer.get_unique_id():
				draw_rect(Rect2(left,y,3,row_height),ink)
			var values := [str(i+1),nickname,str(row[1]),str(row[2]),str(row[3])]
			x = left
			for col in range(values.size()):
				var cell: float = cell_widths[col]
				draw_string(font, Vector2(x+5,baseline),values[col],HORIZONTAL_ALIGNMENT_LEFT if col == 1 else HORIZONTAL_ALIGNMENT_CENTER,cell-10,font_size,ink if col == 1 else Color.WHITE)
				x += cell
		var bottom: float = top + header_height + a.standings.size() * row_height
		x = left
		for cell in cell_widths:
			draw_line(Vector2(x,top),Vector2(x,bottom),Color("#354958"))
			x += cell
		draw_rect(Rect2(left,top,width,bottom-top),Color("#354958"),false,1.0)
		return
	var caption := "%02d:%02d" % [seconds / 60, seconds % 60]
	if a.round_phase == "warmup":
		caption = "Get ready  %d" % seconds
	elif a.round_duration - a.round_left < 1.2:
		caption = "Round started"
	var width := 240.0
	draw_string(font,Vector2((screen.x-width)*0.5,55),caption,HORIZONTAL_ALIGNMENT_CENTER,width,20,Color("#ffbc75") if seconds <= 10 else Color.WHITE)
