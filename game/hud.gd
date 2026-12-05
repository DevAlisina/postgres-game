extends Control

var player: CharacterBody3D

func _process(_delta: float) -> void:
	queue_redraw()

func _draw() -> void:
	var screen := get_viewport_rect().size
	if not is_instance_valid(player):
		return
	var center := screen * 0.5
	var equipment_center: Vector2 = player.equipment_button_center()
	var active: bool = player.equipment.inspecting
	draw_health_row(Vector2(16, 16), player.health, 100)
	var team_color := Color("#ed6569") if player.team == 1 else Color("#55baff")
	draw_string(ThemeDB.fallback_font, Vector2(17, 55), "RED TEAM" if player.team == 1 else "BLUE TEAM", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, team_color)
	if player.health == 0:
		draw_string(ThemeDB.fallback_font, Vector2(0, screen.y * 0.36), "Respawning…", HORIZONTAL_ALIGNMENT_CENTER, screen.x, 25, Color.WHITE)
	var slot: Rect2 = player.weapon_slot()
	draw_rect(slot, Color("#13202bed"))
	draw_rect(Rect2(slot.position, Vector2(3, slot.size.y)), Color("#75d6cf"))
	var a = player.avatar
	var shown_rounds: int = player.server_rounds if player.server_rounds >= 0 else a.rounds
	var shown_mags: int = player.server_mags if player.server_mags >= 0 else a.mags
	var shown_reload: float = player.server_reload_left if player.server_reload_left >= 0.0 else a.reload_left
	draw_string(ThemeDB.fallback_font, slot.position + Vector2(12,19), "R03", HORIZONTAL_ALIGNMENT_LEFT, -1, 16)
	draw_string(ThemeDB.fallback_font, slot.position + Vector2(62,19), "%d / %d     MAG %d / %d" % [shown_rounds,a.CAPACITY,shown_mags,a.MAX_MAGS], HORIZONTAL_ALIGNMENT_LEFT,-1,15)
	if shown_reload <= 0:
		var icon := slot.position + Vector2(12,28)
		var shape := PackedVector2Array()
		for vertex in [Vector2(0,0),Vector2(29,0),Vector2(31,-2),Vector2(67,-2),Vector2(67,0),Vector2(82,0),Vector2(82,2),Vector2(51,3),Vector2(48,11),Vector2(42,10),Vector2(42,4),Vector2(31,4),Vector2(27,10),Vector2(24,9),Vector2(25,4),Vector2(0,7)]:
			shape.append(icon+vertex)
		draw_colored_polygon(shape,Color("#a6c8cd"))
	if shown_reload > 0:
		draw_string(ThemeDB.fallback_font, slot.position + Vector2(12,39), "Reload  %.1f s" % shown_reload,HORIZONTAL_ALIGNMENT_LEFT,-1,13)
		draw_rect(Rect2(slot.position + Vector2(0,44),Vector2(slot.size.x*(1-clampf(shown_reload/(a.reload_duration if a.reload_duration > 0 else 3.0),0,1)),3)),Color("#75d6cf"))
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
	var kick: float = player.avatar.spread_pixels()
	if player.avatar.ready_weight > 0.01:
		var ink := Color(1, 1, 1, player.avatar.ready_weight * 0.72)
		for axis in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
			draw_line(center + axis * (5 + kick), center + axis * (9 + kick), ink, 1.5, true)
	draw_circle(center, 2.0, Color(1.0, 1.0, 1.0, 0.8), true, -1.0, true)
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
		draw_circle(player.stick_origin, 62.0, Color(0.04, 0.08, 0.1, 0.62), true, -1.0, true)
		draw_arc(player.stick_origin, 62.0, 0, TAU, 48, Color(1, 1, 1, 0.55), 2.0, true)
		var sprint_color := Color("#d5b573") if player.sprinting else Color(1, 1, 1, 0.64)
		# Forward sprint activation arc; the ring does not consume touches.
		var angle := acos(player.RUN_FORWARD_CONE)
		draw_arc(player.stick_origin, player.STICK_RADIUS * player.RUN_ENTER,
			-PI / 2.0 - angle, -PI / 2.0 + angle, 24, sprint_color, 2.0, true)
		draw_circle(player.stick_origin + player.stick_offset, 20.0, sprint_color, true, -1.0, true)
	if OS.has_feature("mobile") or player.touch_seen:
		if not player.touch_seen:
			hint(screen, "Left drag: walk / outer forward: run    /    Right drag: look")
	elif not player.mouse_captured:
		hint(screen, "Click to look    /    WASD walk / Shift + W run    /    Esc settings")

	# Soft, non-graphic animated edge flash when health is lost.
	if player.damage_flash > 0.0:
		var intensity: float = player.damage_flash
		for i in range(8):
			var inset := float(i) * 4.0
			var tint := Color(0.95, 0.12, 0.14, intensity * (1.0 - float(i) / 8.0) * 0.55)
			draw_rect(Rect2(Vector2(inset, inset), screen - Vector2.ONE * inset * 2.0), tint, false, 4.0)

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

