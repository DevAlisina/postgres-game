extends AnimatableBody3D

const SWING := 1.66

var opened := false
var target_angle := 0.0
var closed_angle := 0.0
var width := 1.25
var handle := Node3D.new()
var close_guard: Node3D
var sound := AudioStreamPlayer3D.new()

func setup(hinge: Vector3, leaf_width: float, facing: float, finish: Material, trim: Material) -> void:
	position = hinge
	width = leaf_width
	closed_angle = facing
	rotation.y = facing
	target_angle = facing
	add_to_group("interactive_door")
	var shape := BoxShape3D.new()
	shape.size = Vector3(width, 2.16, 0.12)
	var collision := CollisionShape3D.new()
	collision.shape = shape
	collision.position = Vector3(width * 0.5, 1.09, 0)
	add_child(collision)
	part(Vector3(width * 0.5, 1.09, 0), shape.size, finish)
	for y in [0.22, 1.99]:
		part(Vector3(width * 0.5, y, 0), Vector3(width, 0.11, 0.153), trim)
	for x in [0.095, width - 0.095]:
		part(Vector3(x, 1.08, 0), Vector3(0.085, 1.95, 0.151), trim)
	handle.position = Vector3(width - 0.19, 1.02, 0)
	add_child(handle)
	for side in [-1, 1]:
		var grip := MeshInstance3D.new()
		var mesh := BoxMesh.new()
		mesh.size = Vector3(0.18, 0.043, 0.075)
		grip.mesh = mesh
		grip.position = Vector3(-0.07, 0, side * 0.108)
		grip.material_override = trim
		handle.add_child(grip)
	sound.stream = preload("res://game/audio/door.wav")
	sound.max_distance = 12
	sound.volume_db = -8
	sound.position = handle.position
	add_child(sound)

func toggle(player: Node3D) -> void:
	if opened:
		target_angle = closed_angle
		close_guard = player
	else:
		var forward := Vector3(sin(closed_angle), 0.0, cos(closed_angle))
		var side := signf((player.global_position - global_position).dot(forward))
		if is_zero_approx(side):
			side = 1.0
		target_angle = closed_angle + side * SWING
	opened = not opened
	if DisplayServer.get_name() != "headless":
		sound.play()

func is_sweep_clear(candidate: float) -> bool:
	if not is_instance_valid(close_guard):
		return true
	var offset := close_guard.global_position - global_position
	if absf(offset.y) > 1.8:
		return true
	var local := Basis(Vector3.UP, candidate).inverse() * offset
	return not (local.x > -0.35 and local.x < width + 0.35 and absf(local.z) < 0.39)

func _physics_process(delta: float) -> void:
	var angle := lerpf(rotation.y, target_angle, minf(delta * 4.8, 1.0))
	if absf(angle - target_angle) < 0.004:
		angle = target_angle
	if not opened and not is_sweep_clear(angle):
		return
	rotation.y = angle

func part(center: Vector3, dimensions: Vector3, finish: Material) -> void:
	var visual := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = dimensions
	visual.mesh = mesh
	visual.material_override = finish
	visual.position = center
	add_child(visual)
