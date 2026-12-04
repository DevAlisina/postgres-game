extends SkeletonModifier3D

# Wrist markers for the in-game prop. The pose leaves the authored gait and spine intact.
var anchor: Node3D
var arms: Array[PackedInt32Array] = []
var wrist_markers := [Vector3(-0.173, -0.095, -0.030), Vector3(0.224, -0.048, -0.021)]
var finger_rotations: Dictionary[int, Quaternion] = {}

func bind(rig: Skeleton3D, prop_anchor: Node3D) -> void:
	anchor = prop_anchor
	arms.clear()
	finger_rotations.clear()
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
			var angles := [10.0, 15.0] if digit == "Thumb" else ([24.0, 42.0, 27.0] if side == "R" else [24.0, 39.0, 25.0])
			for joint in range(angles.size()):
				var bone := rig.find_bone("%s.%02d.%s" % [digit, joint + 1, side])
				if bone < 0:
					continue
				var rest := rig.get_bone_global_rest(bone).basis
				var local_axis := (rest.inverse() * curl_axis).normalized()
				finger_rotations[bone] = rig.get_bone_rest(bone).basis.get_rotation_quaternion() * Quaternion(
					local_axis, deg_to_rad(angles[joint] * curl_weight[digit]))

func _process_modification() -> void:
	var rig := get_skeleton()
	if not is_instance_valid(rig) or not is_instance_valid(anchor) or not is_instance_valid(anchor.get_parent_node_3d()):
		return
	var to_rig := rig.global_transform.affine_inverse()
	for index in range(arms.size()):
		var arm := arms[index]
		if arm.has(-1):
			continue
		var shoulder := rig.get_bone_global_pose(arm[0]).origin
		var elbow := rig.get_bone_global_pose(arm[1]).origin
		var wrist := rig.get_bone_global_pose(arm[2]).origin
		var target := to_rig * anchor.to_global(wrist_markers[index])
		var upper_length := shoulder.distance_to(elbow)
		var lower_length := elbow.distance_to(wrist)
		if upper_length <= 0.002 or lower_length <= 0.002:
			continue
		var direction := shoulder.direction_to(target)
		if direction.is_zero_approx():
			direction = shoulder.direction_to(wrist)
		if direction.is_zero_approx():
			direction = shoulder.direction_to(elbow)
		var distance := clampf(shoulder.distance_to(target),
			absf(upper_length - lower_length) + 0.001, upper_length + lower_length - 0.001)
		var pole := to_rig.basis * anchor.get_parent_node_3d().global_basis * Vector3(
			1.6 if index == 0 else -1.25, -0.65, -0.26)
		var bend := pole - direction * pole.dot(direction)
		if bend.length_squared() < 0.000001:
			var current_bend := elbow - shoulder
			bend = current_bend - direction * current_bend.dot(direction)
		if bend.length_squared() < 0.000001:
			var fallback := Vector3.UP if absf(direction.dot(Vector3.UP)) < 0.9 else Vector3.RIGHT
			bend = fallback - direction * fallback.dot(direction)
		bend = bend.normalized()
		var along := (upper_length * upper_length - lower_length * lower_length + distance * distance) / (2.0 * distance)
		var height := sqrt(maxf(0.0, upper_length * upper_length - along * along))
		var posed_elbow := shoulder + direction * along + bend * height
		var posed_wrist := shoulder + direction * distance
		turn_joint(rig, arm[0], elbow - shoulder, posed_elbow - shoulder)
		# Read the actual updated joint position rather than assuming the
		# first rotation placed it at the analytic solution.
		elbow = rig.get_bone_global_pose(arm[1]).origin
		wrist = rig.get_bone_global_pose(arm[2]).origin
		turn_joint(rig, arm[1], wrist - elbow, posed_wrist - elbow)
		var wrist_direction := Vector3(0.68, 0.04, 0.73) if index == 0 else Vector3(-0.08, 0.18, 1)
		var palm_normal := Vector3(0.14, 0.72, -0.68) if index == 0 else Vector3(0, 0.86, -0.50)
		orient_wrist(rig, arm[2], to_rig.basis * anchor.global_basis, wrist_direction, palm_normal, index)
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

func turn_joint(rig: Skeleton3D, bone: int, from: Vector3, to: Vector3) -> void:
	if from.is_zero_approx() or to.is_zero_approx():
		return
	var joint := rig.get_bone_global_pose(bone)
	joint.basis = Basis(Quaternion(from.normalized(), to.normalized())) * joint.basis
	rig.set_bone_global_pose(bone, joint)
