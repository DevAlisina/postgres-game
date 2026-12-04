extends Control

var player: CharacterBody3D

func _process(_delta: float) -> void:
	queue_redraw()

func _draw() -> void:
	var screen := get_viewport_rect().size
	var center := screen * 0.5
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

func hint(screen: Vector2, message: String) -> void:
	var font := ThemeDB.fallback_font
	var width := font.get_string_size(message, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x
	var origin := Vector2((screen.x - width) * 0.5, screen.y - 29)
	draw_rect(Rect2(origin - Vector2(13, 20), Vector2(width + 26, 30)), Color(0.03, 0.06, 0.08, 0.83))
	draw_string(font, origin, message, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color.WHITE)
