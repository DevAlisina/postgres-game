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
		set_target_node(i, get_path_to(targets[i]))
		set_pole_node(i, get_path_to(poles[i]))
	active = true
	return true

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
