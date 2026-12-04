extends Node3D

# Genuine Godot skeleton; rigid visual pieces follow it through bone attachments.
var skeleton := Skeleton3D.new()
var thighs: Array[int] = []
var shins: Array[int] = []
var upper_arms: Array[int] = []
var forearms: Array[int] = []
var arms: Array[BoneAttachment3D] = []
var arm_children: Array[Array] = []
var reach_pivot := Node3D.new()
# Optional neutral crate-carry pose for animation debugging.
var carry_pose_enabled := false
var carry_pose_weight := 0.0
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
	skeleton.name = "Skeleton3D"
	add_child(skeleton)
	var root := bone("root", -1, Vector3.ZERO)
	var pelvis := bone("pelvis", root, Vector3(0, 0.93, 0.11))
	var spine := bone("spine", pelvis, Vector3(0, 0.23, 0.01))
	var pelvis_visual := attachment(pelvis)
	var spine_visual := attachment(spine)
	rounded(spine_visual, Vector3.ZERO, Vector3(0.44, 0.50, 0.25), jacket)
	rounded(pelvis_visual, Vector3.ZERO, Vector3(0.41, 0.26, 0.24), trousers)
	cube(pelvis_visual, Vector3(0, 0.05, -0.13), Vector3(0.40, 0.047, 0.02), boot)
	for side in [-1.0, 1.0]:
		var suffix := "_L" if side < 0.0 else "_R"
		var hip := bone("thigh" + suffix, pelvis, Vector3(side * 0.118, -0.02, -0.03))
		thighs.append(hip)
		var hip_visual := attachment(hip)
		rounded(hip_visual, Vector3(0, -0.20, 0), Vector3(0.185, 0.46, 0.205), trousers)
		var knee := bone("shin" + suffix, hip, Vector3(0, -0.39, 0))
		shins.append(knee)
		var knee_visual := attachment(knee)
		rounded(knee_visual, Vector3(0, -0.17, 0.015), Vector3(0.153, 0.38, 0.165), trousers)
		rounded(knee_visual, Vector3(0, -0.075, -0.065), Vector3(0.138, 0.13, 0.045), jacket)
		var foot := bone("foot" + suffix, knee, Vector3(0, -0.401, -0.065))
		var foot_visual := attachment(foot)
		rounded(foot_visual, Vector3.ZERO, Vector3(0.163, 0.20, 0.26), boot)
		cube(foot_visual, Vector3(0, -0.089, -0.016), Vector3(0.163, 0.043, 0.25), rubber)
		for i in range(3):
			cube(foot_visual, Vector3(0, 0.068, -0.040 - 0.022 * i),
				Vector3(0.095, 0.017, 0.013), glove)
		var arm := bone("upper_arm" + suffix, spine, Vector3(side * 0.238, 0.15, 0))
		upper_arms.append(arm)
		var arm_visual := attachment(arm)
		arms.append(arm_visual)
		rounded(arm_visual, Vector3(0, -0.115, 0), Vector3(0.145, 0.29, 0.14), jacket)
		var elbow := bone("forearm" + suffix, arm, Vector3(0, -0.23, 0))
		forearms.append(elbow)
		var elbow_visual := attachment(elbow)
		rounded(elbow_visual, Vector3(0, -0.105, 0), Vector3(0.135, 0.27, 0.13), jacket)
		var hand := bone("hand" + suffix, elbow, Vector3(0, -0.25, -0.035))
		var hand_visual := attachment(hand)
		rounded(hand_visual, Vector3.ZERO, Vector3(0.108, 0.17, 0.09), glove)
		arm_children.append([elbow_visual, hand_visual])
	skeleton.reset_bone_poses()
	skeleton.force_update_all_bone_transforms()
	add_child(reach_pivot)
	rounded(reach_pivot, Vector3(0, 0, -0.22), Vector3(0.14, 0.15, 0.48), jacket)
	rounded(reach_pivot, Vector3(0, 0, -0.49), Vector3(0.12, 0.09, 0.19), glove)
	rounded(reach_pivot, Vector3(-0.063, 0.012, -0.48), Vector3(0.044, 0.047, 0.115), glove)
	reach_pivot.hide()

func reach_for(target: Node3D) -> void:
	reach_target = target
	reach_time = 0.78
	grab_side = 1.0 if to_local(target.global_position).x >= 0.0 else -1.0

func set_carry_pose(enabled: bool) -> void:
	carry_pose_enabled = enabled

func pose(delta: float, phase: float, gait: float) -> void:
	var door_reaching := reach_time > 0.0 and is_instance_valid(reach_target)
	carry_pose_weight = move_toward(carry_pose_weight,
		1.0 if carry_pose_enabled and not door_reaching else 0.0, delta * 5.0)
	for i in range(thighs.size()):
		var stride := sin(phase + PI * i) * gait
		var hip_position := skeleton.get_bone_pose_position(thighs[i])
		hip_position.y = lerpf(hip_position.y, -0.02 + sole_adjustments[i],
			1.0 - exp(-13.0 * delta))
		skeleton.set_bone_pose_position(thighs[i], hip_position)
		skeleton.set_bone_pose_rotation(thighs[i], Quaternion(Vector3.RIGHT, stride * 0.53))
		skeleton.set_bone_pose_rotation(shins[i], Quaternion(Vector3.RIGHT, -maxf(0.0, stride) * 0.59))
		var relaxed_shoulder := Quaternion(Vector3.RIGHT, -stride * 0.26)
		var relaxed_elbow := Quaternion(Vector3.RIGHT, -0.12 * absf(stride))
		skeleton.set_bone_pose_rotation(upper_arms[i],
			relaxed_shoulder.slerp(Quaternion(Vector3.RIGHT, -0.24), carry_pose_weight))
		skeleton.set_bone_pose_rotation(forearms[i],
			relaxed_elbow.slerp(Quaternion(Vector3.RIGHT, -1.05), carry_pose_weight))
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
	for i in range(arms.size()):
		for part: BoneAttachment3D in arm_children[i]:
			part.visible = arms[i].visible

func bone(bone_name: String, parent: int, offset: Vector3) -> int:
	var index := skeleton.get_bone_count()
	skeleton.add_bone(bone_name)
	skeleton.set_bone_parent(index, parent)
	skeleton.set_bone_rest(index, Transform3D(Basis.IDENTITY, offset))
	return index

func attachment(index: int) -> BoneAttachment3D:
	var node := BoneAttachment3D.new()
	node.name = skeleton.get_bone_name(index) + "_visual"
	skeleton.add_child(node)
	node.bone_name = skeleton.get_bone_name(index)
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


