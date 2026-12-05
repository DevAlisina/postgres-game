extends Node3D

# Display of the exact Equipment Studio art asset; effects are managed separately.
const MODEL = preload("res://game/equipment/r03.glb")
var art: Node3D
var magazine: Node3D
var magazine_rest := Vector3.ZERO
var effect_marker: MeshInstance3D
var carry_anchor: Node3D
var camera: Camera3D
var inspecting := false
var inspection_angle := 0.0

func _ready() -> void:
	art = MODEL.instantiate() as Node3D
	add_child(art)
	magazine = art.find_child("VisualAccessory", true, false) as Node3D
	if magazine:
		magazine_rest = magazine.position
	art.scale = Vector3.ONE * 0.105
	for mesh in art.find_children("*", "MeshInstance3D", true, false):
		if str(mesh.name).to_lower().replace(" ", "").replace("_", "") == "solidnosecap":
			effect_marker = mesh as MeshInstance3D
			break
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

func visual_effect_position() -> Vector3:
	if is_instance_valid(effect_marker):
		var bounds := effect_marker.get_aabb()
		var tip := bounds.get_center()
		tip.x = bounds.end.x
		return effect_marker.to_global(tip)
	return global_position

func pose_magazine(remaining: float, duration: float) -> void:
	if magazine:
		var phase := 1.0 - remaining / duration if remaining > 0 else 1.0
		var travel := smoothstep(0.15,0.42,phase) * (1.0-smoothstep(0.55,0.82,phase))
		magazine.position = magazine_rest + Vector3.DOWN * travel * 0.82
