extends RefCounted
## Local-only HUD coordinates; centers are normalized to the visible viewport.
const PATH := "user://control_layout.cfg"
const KEYS := ["move", "fire", "jump", "reload", "loadout", "weapon", "throw", "door"]
const LABELS := ["Move", "Fire", "Jump", "Reload", "Loadout", "Equipment slots", "Throwables", "Use door"]
var values := {}

func load_saved() -> void:
	values.clear()
	var cfg := ConfigFile.new()
	if cfg.load(PATH) != OK: return
	for key in KEYS:
		if not cfg.has_section_key(key,"center"): continue
		var center: Variant = cfg.get_value(key, "center", null)
		var scale: Variant = cfg.get_value(key, "scale", 1.0)
		if center is Vector2 and center.is_finite() and (scale is float or scale is int) and is_finite(float(scale)):
			values[key] = {"center": center.clamp(Vector2.ZERO, Vector2.ONE), "scale": clampf(float(scale), .65, 1.8)}

func save() -> Error:
	var cfg := ConfigFile.new()
	for key in values:
		cfg.set_value(key, "center", values[key].center)
		cfg.set_value(key, "scale", values[key].scale)
	return cfg.save(PATH)

func base_rect(key: String, screen: Vector2) -> Rect2:
	match key:
		"move": return Rect2(screen * Vector2(.18,.72) - Vector2(86,86), Vector2(172,172))
		"fire": return Rect2(screen*Vector2(.82,.72)-Vector2(40,40),Vector2(80,80))
		"jump": return Rect2(Vector2(screen.x*.79-30,screen.y-72),Vector2(60,60))
		"reload": return Rect2(Vector2(minf(screen.x*.79+40,screen.x-58),screen.y-68),Vector2(52,52))
		"loadout": return Rect2(Vector2(12,screen.y-76),Vector2(64,64))
		"weapon": return Rect2(Vector2(screen.x*.5-156,screen.y-88),Vector2(312,78))
		"throw": return Rect2(Vector2(screen.x*.5+166,screen.y-76),Vector2(64,64))
		"door": return Rect2(Vector2(screen.x*.70-72.5,screen.y*.5-28),Vector2(145,56))
	return Rect2()

func rect(key: String, screen: Vector2) -> Rect2:
	var base := base_rect(key, screen)
	if not values.has(key): return base
	var entry: Dictionary = values[key]
	var size := base.size * float(entry.scale)
	var half := size * .5
	var center: Vector2 = (entry.center * screen).clamp(half, (screen-half).max(half))
	return Rect2(center-half,size)

func place(key: String, center: Vector2, scale: float, screen: Vector2) -> void:
	if key not in KEYS or not center.is_finite() or not is_finite(scale): return
	scale = clampf(scale,.65,1.8)
	var half := base_rect(key,screen).size * scale * .5
	center = center.clamp(half,(screen-half).max(half))
	values[key] = {"center": center / screen.max(Vector2.ONE), "scale": scale}
