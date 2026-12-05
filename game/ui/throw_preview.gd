extends Node3D
## Local cosmetic world markers: normal depth testing preserves spatial context.
var dots: Array[MeshInstance3D] = []
var endpoint := MeshInstance3D.new()

func _ready() -> void:
	var ink := StandardMaterial3D.new()
	ink.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ink.albedo_color = Color("#b8f5ef")
	var dot := SphereMesh.new()
	dot.radius = .028
	dot.height = .056
	dot.radial_segments = 8
	dot.rings = 4
	dot.material = ink
	for i in range(20):
		var node := MeshInstance3D.new()
		node.mesh = dot
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(node)
		dots.append(node)
	var ring := TorusMesh.new()
	ring.inner_radius = .16
	ring.outer_radius = .20
	ring.rings = 16
	ring.ring_segments = 6
	ring.material = ink
	endpoint.mesh = ring
	endpoint.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(endpoint)
	hide()

func update_points(points: PackedVector3Array) -> void:
	visible = not points.is_empty()
	for i in range(dots.size()):
		dots[i].visible = i < points.size()
		if i < points.size(): dots[i].position = points[i]
	endpoint.visible = not points.is_empty()
	if endpoint.visible: endpoint.position = points[-1] + Vector3.UP*.035
