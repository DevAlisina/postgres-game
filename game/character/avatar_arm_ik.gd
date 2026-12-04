extends TwoBoneIK3D
## Generic avatar arm IK. Scene-authored Marker3D nodes define the desired
## endpoint and bend plane; no pose-specific coordinates are stored here.
## Add this modifier directly under Skeleton3D, after animation evaluation.

func configure(targets: Array[Marker3D], poles: Array[Marker3D]) -> bool:
	var rig := get_skeleton()
	setting_count = 0
	active = false
	if not is_instance_valid(rig) or targets.size() != 2 or poles.size() != 2:
		return false

	var chains: Array[PackedInt32Array] = []
	for i in range(2):
		if not is_instance_valid(targets[i]) or not is_instance_valid(poles[i]):
			return false
		if not targets[i].is_inside_tree() or not poles[i].is_inside_tree():
			return false
		var side := "R" if i == 0 else "L"
		var chain := PackedInt32Array([
			rig.find_bone("UpperArm." + side),
			rig.find_bone("Forearm." + side),
			rig.find_bone("Hand." + side),
		])
		if chain.has(-1) or rig.get_bone_parent(chain[1]) != chain[0] or rig.get_bone_parent(chain[2]) != chain[1]:
			return false
		chains.append(chain)

	setting_count = chains.size()
	for i in range(chains.size()):
		set_root_bone(i, chains[i][0])
		set_middle_bone(i, chains[i][1])
		set_end_bone(i, chains[i][2])
		set_extend_end_bone(i, false)
		# Recover the bend-facing transverse axis from the character's reference pose
		# geometry. This avoids an arbitrary roll about the limb's long axis.
		var axis := bend_facing_axis(rig, chains[i])
		if not axis.is_zero_approx():
			set_pole_direction(i, SkeletonModifier3D.SECONDARY_DIRECTION_CUSTOM)
			set_pole_direction_vector(i, axis)
		set_target_node(i, get_path_to(targets[i]))
		set_pole_node(i, get_path_to(poles[i]))
	active = true
	return true

## Infer the middle joint's bend-facing direction in its local space.
## For a straight or degenerate reference chain there is no unique bend
## plane: leave the native modifier's default rather than invent a roll.
static func bend_facing_axis(rig: Skeleton3D, chain: PackedInt32Array) -> Vector3:
	var root := rig.get_bone_global_pose(chain[0]).origin
	var middle := rig.get_bone_global_pose(chain[1])
	var tip := rig.get_bone_global_pose(chain[2]).origin
	var longitudinal := middle.origin.direction_to(tip)
	if longitudinal.is_zero_approx():
		return Vector3.ZERO
	var toward_bend := middle.origin - root
	var transverse := toward_bend - longitudinal * toward_bend.dot(longitudinal)
	if transverse.length_squared() < 0.000001:
		return Vector3.ZERO
	return (middle.basis.orthonormalized().inverse() * transverse).normalized()

## Call while modifiers are being evaluated (e.g. modification_processed).
## Returns the endpoint residual in world units, not a mesh-contact test.
func endpoint_error(index: int) -> float:
	var rig := get_skeleton()
	if not is_instance_valid(rig) or index < 0 or index >= setting_count:
		return INF
	var target := get_node_or_null(get_target_node(index)) as Node3D
	if not is_instance_valid(target):
		return INF
	return rig.to_global(rig.get_bone_global_pose(get_end_bone(index)).origin).distance_to(target.global_position)
