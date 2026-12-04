extends Node3D

# Passive display of the exact Equipment Studio art asset. No combat logic.
const MODEL = preload("res://game/equipment/r03.glb")
var art: Node3D
var carry_anchor: Node3D
var camera: Camera3D
var inspecting := false
var inspection_angle := 0.0

func _ready() -> void:
	art = MODEL.instantiate() as Node3D
	add_child(art)
	art.scale = Vector3.ONE * 0.105
	# Imported motion clips are not activated by the passive preview.
	for child in art.find_children("*", "AnimationPlayer", true, false):
		child.stop()
		child.active = false

func setup(carry_node: Node3D, view: Camera3D) -> void:
	carry_anchor = carry_node
	camera = view
	apply_mode()

func set_inspecting(value: bool) -> void:
	inspecting = value
	inspection_angle = 0.0
	apply_mode()

func apply_mode() -> void:
	if not is_instance_valid(carry_anchor) or not is_instance_valid(camera):
		return
	var anchor: Node3D = camera if inspecting else carry_anchor
	if get_parent() != anchor:
		reparent(anchor, false)
	if inspecting:
		position = Vector3(0, -0.15, -1.24)
		rotation = Vector3(0, 0.2, 0)
	else:
		position = Vector3.ZERO
		rotation = Vector3.ZERO

func _process(delta: float) -> void:
	if inspecting:
		inspection_angle = fmod(inspection_angle + delta * 0.55, TAU)
		rotation.y = 0.2 + inspection_angle
