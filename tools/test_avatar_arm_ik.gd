extends SceneTree
## Validate neutral, moving IK targets on all three exported character rigs.
const AvatarIK = preload("res://game/character/avatar_arm_ik.gd")

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	for tier in ["low", "medium", "high"]:
		var scene := load("res://game/character/explorer_" + tier + ".glb") as PackedScene
		var model := scene.instantiate() as Node3D
		root.add_child(model)
		model.scale = Vector3.ONE * 0.23
		model.rotation.y = 0.4
		var rig := model.find_child("Skeleton3D", true, false) as Skeleton3D
		var anim := model.find_child("AnimationPlayer", true, false) as AnimationPlayer
		anim.play("Idle")
		anim.advance(0)
		anim.pause()
		var ik := AvatarIK.new()
		rig.add_child(ik)
		var targets: Array[Marker3D] = []
		var poles: Array[Marker3D] = []
		var starts: Array[Vector3] = []
		for side in ["R", "L"]:
			var a := rig.find_bone("UpperArm." + side)
			var b := rig.find_bone("Forearm." + side)
			var c := rig.find_bone("Hand." + side)
			var shoulder := rig.get_bone_global_pose(a).origin
			var elbow := rig.get_bone_global_pose(b).origin
			var wrist := rig.get_bone_global_pose(c).origin
			var target := Marker3D.new()
			rig.add_child(target)
			target.position = wrist.lerp(shoulder, 0.2)
			starts.append(target.position)
			var pole := Marker3D.new()
			rig.add_child(pole)
			var along := shoulder.direction_to(wrist)
			var bend := elbow - shoulder
			bend = (bend - along * bend.dot(along)).normalized()
			assert(not bend.is_zero_approx())
			pole.position = elbow + bend * 3.0
			targets.append(target)
			poles.append(pole)
		assert(ik.configure(targets, poles))
		for i in range(2):
			var axis := ik.get_pole_direction_vector(i)
			print(tier, " chain ", i, " calibrated axis ", axis)
			assert(is_equal_approx(axis.length(), 1.0))
			assert(absf(axis.dot(Vector3.UP)) < 0.001)
		var stats := {"samples": 0, "max_error": 0.0, "min_alignment": 1.0}
		for frame in range(12):
			for i in range(2):
				targets[i].position = starts[i] + Vector3(0, 0.06 * sin(frame * 0.3), 0.08 * cos(frame * 0.3))
			for settle in range(3):
				await ik.modification_processed
			for i in range(2):
				var error := ik.endpoint_error(i)
				stats.max_error = maxf(stats.max_error, error)
				var middle := rig.get_bone_global_pose(ik.get_middle_bone(i))
				var tip := rig.get_bone_global_pose(ik.get_end_bone(i)).origin
				var axis := (middle.basis * ik.get_pole_direction_vector(i)).normalized()
				var along := middle.origin.direction_to(tip)
				var toward := poles[i].position - middle.origin
				var projected := (toward - along * toward.dot(along)).normalized()
				assert(not projected.is_zero_approx())
				stats.min_alignment = minf(stats.min_alignment, axis.dot(projected))
				stats.samples += 1
		print(tier, " ", stats)
		assert(stats.samples == 24)
		assert(stats.max_error < 0.001)
		assert(stats.min_alignment > 0.99)
		model.queue_free()
		await process_frame
	print("PASS: native IK endpoint and roll across all avatar quality tiers")
	quit()
