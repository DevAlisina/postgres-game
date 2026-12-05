extends SkeletonModifier3D

# Wrist markers for the in-game prop. The pose leaves the authored gait and spine intact.
const AvatarArmIK = preload("res://game/character/avatar_arm_ik.gd")
var arm_ik: AvatarArmIK
var anchor: Node3D
var arms: Array[PackedInt32Array] = []
# Imported R/L chains lie on avatar -X/+X. The front and rear sockets follow that order.
var wrist_markers := [Vector3(0.151, -0.022, -0.071), Vector3(-0.199, -0.066, -0.056)]
var airborne := 0.0
var leg_bones := PackedInt32Array()
var finger_rotations: Dictionary[int, Quaternion] = {}
var target_markers: Array[Marker3D] = []
var pole_markers: Array[Marker3D] = []

func bind(rig: Skeleton3D, prop_anchor: Node3D) -> void:
	anchor = prop_anchor
	arms.clear()
	finger_rotations.clear()
	for joint in ["Thigh.L","Shin.L","Thigh.R","Shin.R"]:
		leg_bones.append(rig.find_bone(joint))
	for side in ["R", "L"]:
		arms.append(PackedInt32Array([
			rig.find_bone("UpperArm." + side),
			rig.find_bone("Forearm." + side),
			rig.find_bone("Hand." + side),
		]))

		# The rig's Blender curl axis maps to +Z on the left and -Z on the right.
		var curl_axis := Vector3.BACK if side == "L" else Vector3.FORWARD
		var curl_weight := {"Thumb": 1.0, "Index": 0.85, "Middle": 1.0, "Ring": 1.06, "Little": 1.1}
		for digit in curl_weight:
			var angles := [10.0, 15.0] if digit == "Thumb" else ([32.0, 49.0, 22.0] if side == "L" else [35.0, 60.0, 36.0])
			for joint in range(angles.size()):
				var bone := rig.find_bone("%s.%02d.%s" % [digit, joint + 1, side])
				if bone < 0:
					continue
				var rest := rig.get_bone_global_rest(bone).basis
				var local_axis := (rest.inverse() * curl_axis).normalized()
				finger_rotations[bone] = rig.get_bone_rest(bone).basis.get_rotation_quaternion() * Quaternion(
					local_axis, deg_to_rad(angles[joint] * curl_weight[digit]))

	# Markers represent the existing pose data. The engine solves arm positions.
	# Keep marker ownership with the rig so changing mesh quality frees them.
	arm_ik = AvatarArmIK.new()
	arm_ik.name = "AvatarArmIK"
	rig.add_child(arm_ik)
	for index in range(arms.size()):
		var arm := arms[index]
		if arm.has(-1):
			arm_ik.active = false
			return
		var target := Marker3D.new()
		target.name = "ArmTarget%d" % index
		arm_ik.add_child(target)
		target.global_position = anchor.to_global(wrist_markers[index])
		target_markers.append(target)
		# The neutral animation supplies the bend plane, not new per-prop angles.
		var pole := Marker3D.new()
		pole.name = "ArmPole%d" % index
		arm_ik.add_child(pole)
		pole.position = rig.get_bone_global_pose(arm[1]).origin
		pole_markers.append(pole)
	if not arm_ik.configure(target_markers, pole_markers):
		push_error("Could not configure avatar arm IK")
		arm_ik.active = false

func sync_wrist_targets() -> void:
	for i in range(target_markers.size()):
		target_markers[i].global_position = anchor.to_global(wrist_markers[i])

func set_carry_active(enabled: bool) -> void:
	active = enabled
	if is_instance_valid(arm_ik):
		arm_ik.active = enabled and arm_ik.setting_count == 2

func _process_modification() -> void:
	var rig := get_skeleton()
	if not is_instance_valid(rig) or not is_instance_valid(anchor):
		return
	var to_rig := rig.global_transform.affine_inverse()
	for index in range(arms.size()):
		var arm := arms[index]
		if arm.has(-1):
			continue
		var wrist_direction := Vector3(0.32, 0.13, 0.94) if index == 1 else Vector3(-0.05, 0.08, 1)
		var palm_normal := Vector3(0.95, -0.08, -0.30) if index == 1 else Vector3(0, 1, -0.06)
		orient_wrist(rig, arm[2], to_rig.basis * anchor.global_basis, wrist_direction, palm_normal, index)
	if airborne > 0.001:
		var angles := [-19.0, 31.0, -11.0, 24.0]
		for i in range(leg_bones.size()):
			var leg := leg_bones[i]
			if leg >= 0:
				var bend := Quaternion(Vector3.RIGHT, deg_to_rad(angles[i]) * airborne)
				rig.set_bone_pose_rotation(leg, rig.get_bone_pose_rotation(leg) * bend)
	for bone in finger_rotations:
		rig.set_bone_pose_rotation(bone, finger_rotations[bone])

func orient_wrist(rig: Skeleton3D, bone: int, prop_basis: Basis, direction: Vector3, normal: Vector3, side: int) -> void:
	var rest := rig.get_bone_global_rest(bone).basis.orthonormalized()
	var wrist := rig.get_bone_global_pose(bone)
	var forward := (prop_basis.orthonormalized() * direction).normalized()
	if forward.is_zero_approx():
		return
	var aligned := Basis(Quaternion(rest.y, forward)) * rest
	var rest_palm := Vector3.LEFT if side == 0 else Vector3.RIGHT
	var palm := aligned * (rest.inverse() * rest_palm)
	var target_palm := prop_basis.orthonormalized() * normal
	palm = (palm - forward * palm.dot(forward)).normalized()
	target_palm = (target_palm - forward * target_palm.dot(forward)).normalized()
	if palm.is_zero_approx() or target_palm.is_zero_approx():
		return
	wrist.basis = aligned.rotated(forward, palm.signed_angle_to(target_palm, forward)).scaled_local(wrist.basis.get_scale())
	rig.set_bone_global_pose(bone, wrist)
