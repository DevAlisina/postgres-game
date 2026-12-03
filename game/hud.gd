extends Control

var player: CharacterBody3D

func _process(_delta: float) -> void:
	queue_redraw()

func _draw() -> void:
	var screen := get_viewport_rect().size
	var center := screen * 0.5
	draw_circle(center, 2.0, Color(1.0, 1.0, 1.0, 0.8), true, -1.0, true)
	if player.move_finger != -1:
		draw_circle(player.stick_origin, 62.0, Color(0.04, 0.08, 0.1, 0.62), true, -1.0, true)
		draw_arc(player.stick_origin, 62.0, 0, TAU, 48, Color(1, 1, 1, 0.55), 2.0, true)
		draw_circle(player.stick_origin + player.stick_offset, 20.0, Color(1, 1, 1, 0.64), true, -1.0, true)
	if OS.has_feature("mobile") or player.touch_seen:
		if not player.touch_seen:
			hint(screen, "Left drag: move    /    Right drag: look")
	elif not player.mouse_captured:
		hint(screen, "Click to look    /    WASD to move    /    Esc to release mouse")

func hint(screen: Vector2, message: String) -> void:
	var font := ThemeDB.fallback_font
	var width := font.get_string_size(message, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x
	var origin := Vector2((screen.x - width) * 0.5, screen.y - 29)
	draw_rect(Rect2(origin - Vector2(13, 20), Vector2(width + 26, 30)), Color(0.03, 0.06, 0.08, 0.83))
	draw_string(font, origin, message, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color.WHITE)
