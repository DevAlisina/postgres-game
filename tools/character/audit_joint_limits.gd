extends SceneTree
## Run after import: godot --headless --path . --script tools/character/audit_joint_limits.gd
## Measures reference clip envelopes; never treats them as anatomical limits.
const Guard = preload("res://game/character/avatar_joint_limits.gd")

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var stage := (load("res://game/character/explorer_medium.glb") as PackedScene).instantiate()
	root.add_child(stage)
	var rig := stage.find_child("Skeleton3D", true, false) as Skeleton3D
	var anim := stage.find_child("AnimationPlayer", true, false) as AnimationPlayer
	var envelope: Dictionary = {}
	# Local Y is the exported longitudinal axis for the tested limb chains.
	# For other bones this is simply a consistent diagnostic coordinate axis.
	for clip in ["Idle", "Walk", "Run", "Reach"]:
		anim.play(clip)
		anim.pause()
		for frame in range(129):
			anim.seek(anim.get_animation(clip).length * frame / 128.0, true)
			anim.advance(0)
			for bone in range(rig.get_bone_count()):
				var name := rig.get_bone_name(bone)
				var rest := rig.get_bone_rest(bone).basis.get_rotation_quaternion().normalized()
				var pose := rig.get_bone_pose_rotation(bone).normalized()
				assert(pose.is_finite())
				var parts := Guard.split_rotation(rest.inverse() * pose, Vector3.UP)
				var row: Vector3 = envelope.get(name, Vector3(0.0, INF, -INF))
				envelope[name] = Vector3(maxf(row.x, parts.swing_angle), minf(row.y, parts.twist_angle), maxf(row.z, parts.twist_angle))
	print("Observed rest-relative swing/twist envelopes (degrees; not anatomical limits):")
	for name in envelope:
		var row: Vector3 = envelope[name]
		print(name, ": swing=", rad_to_deg(row.x), " twist=[", rad_to_deg(row.y), ", ", rad_to_deg(row.z), "]")
	# Exercise the controller with a deliberately out-of-range generic rotation.
	var guard := Guard.new()
	rig.add_child(guard)
	anim.stop()
	rig.reset_bone_poses()
	var bone := rig.find_bone("Spine")
	assert(guard.configure({"Spine": {"axis": Vector3.UP, "swing": 0.4, "twist": Vector2(-0.2, 0.2)}}))
	var rest := rig.get_bone_rest(bone).basis.get_rotation_quaternion().normalized()
	var over := Quaternion(Vector3.RIGHT, 0.8) * Quaternion(Vector3.UP, -0.6)
	rig.set_bone_pose_rotation(bone, rest * over)
	guard._process_modification()
	assert(guard.last_violations.size() == 1)
	assert(absf(rig.get_bone_pose_rotation(bone).normalized().dot((rest * over).normalized())) > 0.99999)
	guard.enforce = true
	guard._process_modification()
	var result := Guard.split_rotation(rest.inverse() * rig.get_bone_pose_rotation(bone), Vector3.UP)
	assert(absf(result.swing_angle - 0.4) < 0.0001)
	assert(absf(result.twist_angle + 0.2) < 0.0001)
	# Invalid profiles must not overwrite the last valid configuration.
	assert(not guard.configure({"missing": {"axis": Vector3.UP, "swing": 0.4, "twist": Vector2(-0.2, 0.2)}}))
	assert(guard.limits.has(bone))
	# Test the pure math independently from this character.
	for axis in [Vector3.UP, Vector3.RIGHT, Vector3.BACK]:
		var perpendicular: Vector3 = axis.cross(Vector3.ONE).normalized()
		var valid := Quaternion(perpendicular, 0.1) * Quaternion(axis, 0.15)
		var clamped := Guard.constrain(valid, axis, 0.4, Vector2(-0.2, 0.2))
		assert(absf(valid.normalized().dot(clamped)) > 0.99999)
	print("PASS: diagnostic and enforcement modes; invalid profile; axis-independent no-op")
	quit()
