extends Control

var player: CharacterBody3D
var reload_mix := 0.0
var death_tint: ColorRect
const ICONS = preload("res://game/ui/equipment_icons.png")

func _process(delta: float) -> void:
	if is_instance_valid(player):
		if is_instance_valid(death_tint):
			death_tint.visible = player.health <= 0 and not player.editing_controls
			if death_tint.visible:
				death_tint.material.set_shader_parameter("strength", smoothstep(0.0, 0.65, player.death_time))
		var target := 1.0 if player.avatar.reload_left > 0.0 else 0.0
		reload_mix = move_toward(reload_mix, target, delta * 9.0)
	queue_redraw()

func _draw() -> void:
	var screen := get_viewport_rect().size
	if not is_instance_valid(player):
		return
	if is_instance_valid(player.arena) and player.arena.round_phase == "results" and not player.editing_controls:
		draw_round(screen)
		return
	if player.smoke_cover > 0 and not player.editing_controls:
		draw_rect(Rect2(Vector2.ZERO,screen),Color(.30,.35,.38,player.smoke_cover*.86))
	for i in range(1):
		var rect := begin_control("loadout", screen)
		var c := rect.get_center()
		draw_action_circle(c,rect.size.x*.5)
		draw_rect(Rect2(c+Vector2(-13,-12),Vector2(26,30)),Color.WHITE,false,2.5)
		draw_rect(Rect2(c+Vector2(-8,4),Vector2(16,10)),Color.WHITE,false,2)
		draw_polyline(PackedVector2Array([c+Vector2(-5,-12),c+Vector2(-5,-18),c+Vector2(5,-18),c+Vector2(5,-12)]),Color.WHITE,2,true)
		draw_line(c+Vector2(-13,-4),c+Vector2(13,-4),Color.WHITE,2,true)
		end_control()
	if player.catalog_open and not player.menu_open:
		draw_catalog(screen)
		return
	var center := screen * 0.5
	var active: bool = player.equipment.inspecting
	if is_instance_valid(player.arena):
		draw_team_roster(screen)
		var tally: Array = player.arena.scores
		draw_string(ThemeDB.fallback_font, Vector2(center.x - 100, 24), "BLUE %d" % tally[0], HORIZONTAL_ALIGNMENT_LEFT, -1, 19, Color("#68bcff"))
		draw_string(ThemeDB.fallback_font, Vector2(center.x + 24, 24), "%d RED" % tally[1], HORIZONTAL_ALIGNMENT_LEFT, -1, 19, Color("#ff777c"))
		if player.health <= 0 and not player.editing_controls:
			draw_string(ThemeDB.fallback_font, center + Vector2(-90,-45), "Rejoining arena…", HORIZONTAL_ALIGNMENT_CENTER, 180, 21, Color.WHITE)
	else:
		draw_health_row(Vector2(16,16),player.health,100)
	var slot := begin_control("weapon", screen)
	var a = player.avatar
	var slot_font := ThemeDB.fallback_font
	for i in range(2):
		var box := Rect2(slot.position+Vector2(i*slot.size.x*.5,0),Vector2(slot.size.x*.5,slot.size.y))
		var chosen: bool = i == player.active_slot
		draw_rect(box,Color("#315955ee") if chosen else Color("#13202bea"))
		draw_rect(box,Color("#a6eee5") if chosen else Color("#889ba7"),false,1.5)
		var id: int = player.loadout[i]
		var ammo: Vector2i = player.ammo_for_slot(i)
		draw_equipment_icon(id,Rect2(box.position+Vector2(16,3),Vector2(box.size.x-32,30)))
		draw_string(slot_font,box.position+Vector2(0,47),str(a.Gear.ITEMS[id][0]),HORIZONTAL_ALIGNMENT_CENTER,box.size.x,13)
		draw_string(slot_font,box.position+Vector2(0,64),"%d/%d · MAG %d/%d" % [ammo.x,a.Gear.ITEMS[id][1],ammo.y,a.MAX_MAGS],HORIZONTAL_ALIGNMENT_CENTER,box.size.x,12)
	end_control()
	if is_instance_valid(player.arena): draw_throw_slot()
	var jump_box := begin_control("jump", screen)
	var jump := jump_box.get_center()
	draw_action_circle(jump,jump_box.size.x*.5)
	draw_circle(jump+Vector2(1,-14),4,Color.WHITE)
	for limb in [[Vector2(1,-8),Vector2(-2,4),Vector2(-12,8),Vector2(-8,17)], [Vector2(-2,4),Vector2(11,8),Vector2(7,17)], [Vector2(1,-6),Vector2(-10,-8),Vector2(-15,-15)], [Vector2(1,-6),Vector2(12,-10),Vector2(15,-17)]]:
		var line := PackedVector2Array()
		for point in limb: line.append(jump+point)
		draw_polyline(line,Color.WHITE,3,true)
	end_control()
	var fire_box := begin_control("fire", screen)
	var fire_center := fire_box.get_center()
	var fire_color := Color("#a6eee5") if player.avatar.preview_time >= 0.0 else Color.WHITE
	if active or player.avatar.reaching: fire_color.a = .35
	draw_action_circle(fire_center,fire_box.size.x*.5)
	var guard := PackedVector2Array()
	for point in [Vector2(-23,-15),Vector2(23,-15),Vector2(18,-15),Vector2(18,0),Vector2(14,10),Vector2(5,16),Vector2(-17,16),Vector2(-23,10)]:
		guard.append(fire_center+point)
	draw_polyline(guard,fire_color,4,true)
	draw_polyline(PackedVector2Array([fire_center+Vector2(-4,-14),fire_center+Vector2(-9,-5),fire_center+Vector2(-8,3),fire_center+Vector2(-3,8)]),fire_color,5,true)
	end_control()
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
	if is_instance_valid(player.focused_door) or player.editing_controls:
		var rect := begin_control("door", screen)
		draw_rect(rect, Color(0.05, 0.08, 0.09, 0.9))
		draw_rect(rect, Color("#d5b573"), false, 1.3)
		var action := "Close door" if is_instance_valid(player.focused_door) and player.focused_door.opened else "Open door"
		if not OS.has_feature("mobile") and not player.touch_seen:
			action = "E  /  " + action
		draw_string(ThemeDB.fallback_font, rect.position + Vector2(0, 35),
			action, HORIZONTAL_ALIGNMENT_CENTER, rect.size.x, 16, Color.WHITE)
		end_control()
	if player.move_finger != -1 or player.editing_controls or player.control_layout.values.has("move"):
		var origin: Vector2 = player.stick_origin if player.move_finger != -1 and not player.editing_controls else player.control_rect("move").get_center()
		var radius: float = player.move_radius()
		draw_circle(origin, radius, Color(0.04, 0.08, 0.1, 0.62), true, -1.0, true)
		draw_arc(origin, radius, 0, TAU, 48, Color(1, 1, 1, 0.55), 2.0, true)
		var sprint_color := Color("#d5b573") if player.sprinting else Color(1, 1, 1, 0.64)
		# Forward sprint activation arc; the ring does not consume touches.
		var angle := acos(player.RUN_FORWARD_CONE)
		draw_arc(origin, radius * player.RUN_ENTER,
			-PI / 2.0 - angle, -PI / 2.0 + angle, 24, sprint_color, 2.0, true)
		draw_circle(origin + player.stick_offset, radius * 0.32, sprint_color, true, -1.0, true)
	if player.editing_controls: return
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

func draw_team_roster(screen: Vector2) -> void:
	var rows: Array = player.arena.human_team_roster()
	if rows.is_empty(): return
	var font := ThemeDB.fallback_font
	var width := minf(210.0,maxf(106.0,screen.x*.5-118.0))
	var row_height := minf(33.0,maxf(19.0,(screen.y*.47-20.0)/rows.size()))
	for i in range(rows.size()):
		var row: Dictionary = rows[i]
		var origin := Vector2(12,12+i*row_height)
		var box := Rect2(origin,Vector2(width,row_height-2))
		var accent := Color("#2879b9") if row.team == 0 else Color("#bd3546")
		draw_rect(box,Color("#192a38e8") if row.local else Color("#13202bd9"))
		var r := minf(12.0,(row_height-5)*.5)
		var center := origin+Vector2(r+4,(row_height-2)*.5)
		draw_circle(center,r,accent,true,-1,true)
		var size := maxi(9,mini(13,int(row_height*.48)))
		var badge := str(row.number) if row.number > 0 else "…"
		var baseline := (font.get_ascent(size)-font.get_descent(size))*.5
		draw_string(font,center+Vector2(-r,baseline),badge,HORIZONTAL_ALIGNMENT_CENTER,2*r,size,Color.WHITE)
		var left := r*2+10
		var hp := clampi(int(row.hp),0,100)
		var hp_label := "%d HP" % hp
		var hp_width := font.get_string_size(hp_label,HORIZONTAL_ALIGNMENT_LEFT,-1,size).x+4
		var name_width := maxf(8,width-left-hp_width-6)
		var nickname: String = row.name
		while nickname.length() > 1 and font.get_string_size(nickname,HORIZONTAL_ALIGNMENT_LEFT,-1,size).x > name_width:
			nickname = nickname.left(-1)
		if nickname != row.name and nickname.length() > 2: nickname = nickname.left(-1)+"…"
		var line_y := row_height*.49
		draw_string(font,origin+Vector2(left,line_y),nickname,HORIZONTAL_ALIGNMENT_LEFT,name_width,size,Color.WHITE)
		draw_string(font,origin+Vector2(width-hp_width-3,line_y),hp_label,HORIZONTAL_ALIGNMENT_RIGHT,hp_width,size,Color("#c1d5de"))
		var bar := Rect2(origin+Vector2(left,row_height-7),Vector2(width-left-6,3))
		draw_rect(bar,Color("#3b454b"))
		var hp_ink := Color("#75d6cf") if hp > 50 else (Color("#edc46e") if hp > 25 else Color("#ef626b"))
		draw_rect(Rect2(bar.position,Vector2(bar.size.x*hp/100.0,bar.size.y)),hp_ink)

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
	for i in range(2):
		var tab: Rect2 = player.catalog_box(3,i)
		draw_rect(tab,Color("#315955") if i == player.catalog_slot else Color("#223444"))
		draw_string(font,tab.position+Vector2(0,21),"Slot %d · %s" % [i+1, player.avatar.Gear.ITEMS[player.loadout[i]][0]],HORIZONTAL_ALIGNMENT_CENTER,tab.size.x,14)
	for i in range(3):
		var tab: Rect2 = player.catalog_box(1, i)
		draw_rect(tab, Color("#315955") if i == player.catalog_group else Color("#223444"))
		draw_string(font, tab.position + Vector2(0, 22), ["Rifles", "Shotguns", "Pistols"][i], HORIZONTAL_ALIGNMENT_CENTER, tab.size.x, 14)
	for i in range(5):
		var id: int = player.catalog_group * 5 + i
		var item: Array = player.avatar.Gear.ITEMS[id]
		var row: Rect2 = player.catalog_box(2, i)
		draw_rect(row, Color("#315955") if player.avatar.weapon == id else Color("#1d2d3b"))
		draw_equipment_icon(id,Rect2(row.position+Vector2(4,2),Vector2(70,row.size.y-4)))
		draw_string(font, row.position + Vector2(80, row.size.y * 0.5 + 5), item[0], HORIZONTAL_ALIGNMENT_LEFT, -1, 16)
		var stats := "%d rounds  ·  %.1f/s  ·  %.1fs reload" % [item[1], 1.0 / item[2], item[4]]
		draw_string(font, row.position + Vector2(184, row.size.y * 0.5 + 5), stats, HORIZONTAL_ALIGNMENT_RIGHT, row.size.x - 194, 13, Color("#c1d5de"))

func draw_action_circle(center: Vector2, radius: float) -> void:
	draw_circle(center,radius,Color(1,1,1,.12),true,-1,true)
	draw_arc(center,radius,0,TAU,48,Color(1,1,1,.65),1.8,true)

func draw_equipment_icon(id: int, rect: Rect2) -> void:
	var source := Rect2(Vector2((id%3)*160,floori(id/3.0)*72),Vector2(160,72))
	# Fit the atlas cell without stretching the model's proportions.
	var size := Vector2(160,72)*minf(rect.size.x/160,rect.size.y/72)
	draw_texture_rect_region(ICONS,Rect2(rect.get_center()-size*.5,size),source)

func draw_throw_slot() -> void:
	var base := begin_control("throw",get_viewport_rect().size)
	for row in range(3 if player.throw_menu and not player.editing_controls else 1):
		var id: int = (player.throwable + row)%3
		var box := Rect2(base.position + Vector2(0,row*72*float(player.throw_direction())),base.size)
		draw_action_circle(box.get_center(),box.size.x*.5)
		if row == 0 and player.throw_aim: draw_arc(box.get_center(),box.size.x*.5,0,TAU,48,Color("#a6eee5"),3,true)
		draw_equipment_icon(15+id,Rect2(box.position+Vector2(-5,3),Vector2(74,51)))
	var chevron := base.position + Vector2(base.size.x-6.5,-5.2)+Vector2(13,13)
	draw_circle(chevron,13,Color("#253747"))
	draw_polyline(PackedVector2Array([chevron+Vector2(-5,2),chevron+Vector2(0,-3),chevron+Vector2(5,2)]),Color.WHITE,2,true)
	end_control()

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
			var badge: String = str(row[6]) if row.size() >= 7 else a.participant_badge(row[0])
			var values := [str(i+1),"[%s] %s" % [badge,nickname],str(row[1]),str(row[2]),str(row[3])]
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

# The same transform used by the editor is applied to every visual and its hitbox.
func begin_control(key: String, screen: Vector2) -> Rect2:
	var base: Rect2 = player.control_layout.base_rect(key,screen)
	var actual: Rect2 = player.control_rect(key)
	var factor := actual.size.x / base.size.x
	draw_set_transform(actual.position - base.position*factor,0.0,Vector2.ONE*factor)
	return base

func end_control() -> void:
	draw_set_transform(Vector2.ZERO)
