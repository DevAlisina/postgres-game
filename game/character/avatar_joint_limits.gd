extends SkeletonModifier3D
## Rest-relative swing/twist guard. Limits must be authored per bone, in
## radians and bone-local coordinates. No inferred anatomical limits.
var limits: Dictionary = {}
var last_violations: Array[String] = []
var enforce := false

func configure(profile: Dictionary) -> bool:
	var rig := get_skeleton()
	if not is_instance_valid(rig):
		return false
	var validated: Dictionary = {}
	for name in profile:
		var bone := rig.find_bone(str(name))
		if bone < 0 or not profile[name] is Dictionary:
			return false
		var rule: Dictionary = profile[name]
		if not rule.has("axis") or not rule.has("swing") or not rule.has("twist"):
			return false
		if not rule.axis is Vector3 or not rule.twist is Vector2 or not (rule.swing is float or rule.swing is int):
			return false
		var axis: Vector3 = rule.axis
		var swing: float = rule.swing
		var twist: Vector2 = rule.twist
		if not axis.is_finite() or axis.is_zero_approx() or not is_finite(swing) or not twist.is_finite():
			return false
		if swing < 0.0 or swing > PI or twist.x < -PI or twist.y > PI or twist.x > twist.y:
			return false
		validated[bone] = {"axis": axis.normalized(), "swing": swing, "twist": twist}
	limits = validated
	return true

static func split_rotation(rotation: Quaternion, axis: Vector3) -> Dictionary:
	var q := rotation.normalized()
	if q.w < 0.0:
		q = -q
	var projection := axis * Vector3(q.x, q.y, q.z).dot(axis)
	var twist := Quaternion(projection.x, projection.y, projection.z, q.w)
	# A 180-degree pure swing has no unique twist; choose identity.
	if twist.length_squared() < 0.00000001:
		twist = Quaternion.IDENTITY
	else:
		twist = twist.normalized()
	var swing := (q * twist.inverse()).normalized()
	if swing.w < 0.0:
		swing = -swing
	var signed_twist := wrapf(2.0 * atan2(Vector3(twist.x, twist.y, twist.z).dot(axis), twist.w), -PI, PI)
	return {"swing": swing, "swing_angle": swing.get_angle(), "twist_angle": signed_twist}

static func constrain(rotation: Quaternion, axis: Vector3, swing_limit: float, twist_limits: Vector2) -> Quaternion:
	var parts := split_rotation(rotation, axis)
	var swing: Quaternion = parts.swing
	if parts.swing_angle > swing_limit and parts.swing_angle > 0.000001:
		swing = Quaternion.IDENTITY.slerp(swing, swing_limit / parts.swing_angle)
	var twist := Quaternion(axis, clampf(parts.twist_angle, twist_limits.x, twist_limits.y))
	return (swing * twist).normalized()

func _process_modification() -> void:
	var rig := get_skeleton()
	last_violations.clear()
	if not is_instance_valid(rig):
		return
	for bone in limits:
		var rule: Dictionary = limits[bone]
		var rest := rig.get_bone_rest(bone).basis.get_rotation_quaternion().normalized()
		var current := rig.get_bone_pose_rotation(bone)
		if not current.is_finite() or current.length_squared() < 0.00000001:
			last_violations.append(rig.get_bone_name(bone))
			if enforce:
				rig.set_bone_pose_rotation(bone, rest)
			continue
		var relative := (rest.inverse() * current.normalized()).normalized()
		var parts := split_rotation(relative, rule.axis)
		var twist: Vector2 = rule.twist
		if parts.swing_angle <= rule.swing + 0.00001 and parts.twist_angle >= twist.x - 0.00001 and parts.twist_angle <= twist.y + 0.00001:
			continue
		last_violations.append(rig.get_bone_name(bone))
		if enforce:
			rig.set_bone_pose_rotation(bone, (rest * constrain(relative, rule.axis, rule.swing, twist)).normalized())
