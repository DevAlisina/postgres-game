extends RefCounted

static func style(color: Color, border: Color, radius: int = 8) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = color
	box.border_color = border
	box.set_border_width_all(1)
	box.set_corner_radius_all(radius)
	box.set_content_margin_all(10)
	return box

static func build() -> Theme:
	var theme := Theme.new()
	theme.default_font_size = 18
	theme.set_stylebox("normal", "Button", style(Color("#18242e"), Color("#334b59")))
	theme.set_stylebox("hover", "Button", style(Color("#253a45"), Color("#82d4d3")))
	theme.set_stylebox("pressed", "Button", style(Color("#2e5359"), Color("#a5eeee")))
	theme.set_stylebox("disabled", "Button", style(Color("#111b24"), Color("#273440")))
	theme.set_stylebox("focus", "Button", style(Color(0,0,0,0), Color("#75d6cf")))
	theme.set_color("font_color", "Button", Color("#e7f0f1"))
	theme.set_color("font_disabled_color", "Button", Color("#71828a"))
	theme.set_stylebox("normal", "LineEdit", style(Color("#111a24"), Color("#344b58")))
	theme.set_stylebox("focus", "LineEdit", style(Color("#14222b"), Color("#75d6cf")))
	theme.set_color("font_color", "Label", Color("#e7f0f1"))
	return theme

static func button(title: String, callback: Callable, primary := false) -> Button:
	var control := Button.new()
	control.text = title
	control.custom_minimum_size.y = 48
	control.alignment = HORIZONTAL_ALIGNMENT_CENTER
	if primary:
		control.add_theme_stylebox_override("normal", style(Color("#24525a"), Color("#70c8c9")))
	control.pressed.connect(callback)
	return control
