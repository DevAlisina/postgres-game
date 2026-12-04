extends SceneTree
## Check the production carry pose: a reachable wrist may still be on the wrong arm.
const Explorer = preload("res://game/character/explorer.gd")

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var avatar := Explorer.new()
	root.add_child(avatar)
	for quality in range(3):
		await process_frame
		avatar.set_quality(quality)
		avatar.animator.play("Idle")
		avatar.animator.pause()
		for phase in [0.0, 0.25, 0.5, 0.75]:
			avatar.animator.seek(avatar.animator.current_animation_length * phase, true)
			avatar.animator.advance(0.0)
			await avatar.carry_pose.modification_processed
			for i in range(2):
				var arm := avatar.carry_pose.arms[i]
				var points: Array[Vector3] = []
				for bone in arm:
					var point := avatar.skeleton.get_bone_global_pose(bone).origin
					points.append(avatar.to_local(avatar.skeleton.to_global(point)))
				if points[0].x * points[1].x <= 0 or points[0].x * points[2].x <= 0 or avatar.carry_pose.arm_ik.endpoint_error(i) > 0.001:
					push_error("Crossed arm or missed wrist on tier %d, phase %s, chain %d" % [quality, phase, i])
					quit(1)
					return
	print("PASS: both carry chains at four idle phases on three quality tiers")
	quit()
