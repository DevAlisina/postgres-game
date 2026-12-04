extends Node3D
## Lightweight stylized pulse for the fictional equipment preview.
## One reusable mesh, no dynamic lights or per-event node allocation.

var remaining := 0.0
var lifetime := 0.1
var display_size := 0.1
var visual := MeshInstance3D.new()
var material := StandardMaterial3D.new()
var tint := Color(0.35, 0.9, 1.0)

func _ready() -> void:
	var mesh := SphereMesh.new()
	mesh.radius = 0.5
	mesh.height = 1.0
	mesh.radial_segments = 8
	mesh.rings = 4
	visual.mesh = mesh
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	visual.material_override = material
	visual.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(visual)
	visible = false

func show_pulse(point: Vector3, color: Color, size: float, duration: float) -> void:
	global_position = point
	tint = color
	display_size = size
	lifetime = maxf(duration, 0.001)
	remaining = lifetime
	visible = true
	advance(0.0)

func advance(delta: float) -> void:
	remaining = maxf(0.0, remaining - delta)
	visible = remaining > 0.0
	if not visible:
		return
	var phase := 1.0 - remaining / lifetime
	visual.scale = Vector3.ONE * display_size * (0.7 + phase * 0.7)
	material.albedo_color = Color(tint.r, tint.g, tint.b, 1.0 - phase)

func clear() -> void:
	remaining = 0.0
	visible = false
