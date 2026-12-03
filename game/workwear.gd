extends Node3D

var thighs: Array[Node3D] = []
var shins: Array[Node3D] = []
var arms: Array[Node3D] = []
var reach_pivot := Node3D.new()
var reach_weight := 0.0
var reach_time := 0.0
var reach_target: Node3D
var grab_side := 1.0
var sole_adjustments := Vector2.ZERO
var jacket := finish("#4e5551", preload("res://game/art/fabric.jpg"))
var trousers := finish("#686d62", preload("res://game/art/fabric.jpg"))
var boot := finish("#6b5141", preload("res://game/art/leather.jpg"))
var rubber := finish("#19191a", null)
var glove := finish("#c7ae8c", preload("res://game/art/leather.jpg"))

func _ready() -> void:
	rounded(self, Vector3(0, 1.16, 0.12), Vector3(0.44, 0.50, 0.25), jacket)
	rounded(self, Vector3(0, 0.93, 0.11), Vector3(0.41, 0.26, 0.24), trousers)
	cube(self, Vector3(0, 0.98, -0.02), Vector3(0.40, 0.047, 0.02), boot)
	for side in [-1.0, 1.0]:
		var hip := pivot(self, Vector3(side * 0.118, 0.91, 0.08))
		thighs.append(hip)
		rounded(hip, Vector3(0, -0.20, 0), Vector3(0.185, 0.46, 0.205), trousers)
		var knee := pivot(hip, Vector3(0, -0.39, 0))
		shins.append(knee)
		rounded(knee, Vector3(0, -0.17, 0.015), Vector3(0.153, 0.38, 0.165), trousers)
		rounded(knee, Vector3(0, -0.075, -0.065), Vector3(0.138, 0.13, 0.045), jacket)
		rounded(knee, Vector3(0, -0.401, -0.065), Vector3(0.163, 0.20, 0.26), boot)
		cube(knee, Vector3(0, -0.49, -0.081), Vector3(0.163, 0.043, 0.25), rubber)
		for i in range(3):
			cube(knee, Vector3(0, -0.333, -0.105 - 0.022 * i),
				Vector3(0.095, 0.017, 0.013), glove)
		var arm := pivot(self, Vector3(side * 0.238, 1.31, 0.12))
		arms.append(arm)
		rounded(arm, Vector3(0, -0.22, 0), Vector3(0.145, 0.50, 0.14), jacket)
		rounded(arm, Vector3(0, -0.48, -0.035), Vector3(0.108, 0.17, 0.09), glove)
	add_child(reach_pivot)
	rounded(reach_pivot, Vector3(0, 0, -0.22), Vector3(0.14, 0.15, 0.48), jacket)
	rounded(reach_pivot, Vector3(0, 0, -0.49), Vector3(0.12, 0.09, 0.19), glove)
	rounded(reach_pivot, Vector3(-0.063, 0.012, -0.48), Vector3(0.044, 0.047, 0.115), glove)
	reach_pivot.hide()

func reach_for(target: Node3D) -> void:
	reach_target = target
	reach_time = 0.78
	grab_side = 1.0 if to_local(target.global_position).x >= 0.0 else -1.0

func pose(delta: float, phase: float, gait: float) -> void:
	for i in range(thighs.size()):
		var stride := sin(phase + PI * i) * gait
		thighs[i].position.y = lerpf(thighs[i].position.y, 0.91 + sole_adjustments[i],
			1.0 - exp(-13.0 * delta))
		thighs[i].rotation.x = stride * 0.53
		shins[i].rotation.x = -maxf(0.0, stride) * 0.59
		arms[i].rotation.x = -stride * 0.26
	reach_time = maxf(0.0, reach_time - delta)
	var reaching := reach_time > 0.0 and is_instance_valid(reach_target)
	reach_weight = move_toward(reach_weight, 1.0 if reaching else 0.0, delta * 7.0)
	reach_pivot.visible = reach_weight > 0.025
	if reach_pivot.visible and is_instance_valid(reach_target):
		var lifted := Vector3(0.23 * grab_side, 1.26, 0.01)
		reach_pivot.position = lifted.lerp(Vector3(0.22 * grab_side, 0.9, 0.09), 1.0 - reach_weight)
		var target := reach_target.global_position
		if reach_pivot.global_position.distance_squared_to(target) > 0.05:
			reach_pivot.look_at(target, Vector3.UP)
		reach_pivot.scale.z = clampf(reach_pivot.global_position.distance_to(target) / 0.58, 0.7, 1.38)
	arms[0].visible = not reach_pivot.visible or grab_side > 0
	arms[1].visible = not reach_pivot.visible or grab_side < 0

func pivot(parent: Node3D, center: Vector3) -> Node3D:
	var node := Node3D.new()
	node.position = center
	parent.add_child(node)
	return node

func rounded(parent: Node3D, center: Vector3, size: Vector3, material: Material) -> void:
	var mesh := SphereMesh.new()
	mesh.radial_segments = 16
	mesh.rings = 10
	visual(parent, center, size, mesh, material)

func cube(parent: Node3D, center: Vector3, size: Vector3, material: Material) -> void:
	visual(parent, center, size, BoxMesh.new(), material)

func visual(parent: Node3D, center: Vector3, size: Vector3, mesh: Mesh, material: Material) -> void:
	var piece := MeshInstance3D.new()
	piece.mesh = mesh
	piece.position = center
	piece.scale = size
	piece.material_override = material
	parent.add_child(piece)

func finish(color: String, texture: Texture2D) -> StandardMaterial3D:
	var result := StandardMaterial3D.new()
	result.albedo_color = Color(color)
	result.albedo_texture = texture
	result.roughness = 0.92
	return result
