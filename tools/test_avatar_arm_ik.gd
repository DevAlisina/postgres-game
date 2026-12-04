extends SceneTree
func _initialize():
	call_deferred("run")
func run():
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	assert(doc.append_from_file("res://game/character/explorer_medium.glb",state) == OK)
	var model := doc.generate_scene(state) as Node3D
	root.add_child(model)
	var rig := model.find_child("Skeleton3D",true,false) as Skeleton3D
	assert(rig != null)
	var anim := model.find_child("AnimationPlayer",true,false) as AnimationPlayer
	anim.play("Idle")
	anim.advance(0)
	anim.pause()
	var ik := preload("res://game/character/avatar_arm_ik.gd").new()
	rig.add_child(ik)
	var targets: Array[Marker3D] = []
	var poles: Array[Marker3D] = []
	for i in range(2):
		var side := "R" if i == 0 else "L"
		var a := rig.find_bone("UpperArm."+side)
		var b := rig.find_bone("Forearm."+side)
		var c := rig.find_bone("Hand."+side)
		var shoulder := rig.get_bone_global_pose(a).origin
		var elbow := rig.get_bone_global_pose(b).origin
		var wrist := rig.get_bone_global_pose(c).origin
		var target := Marker3D.new()
		rig.add_child(target)
		target.position = wrist.lerp(shoulder,0.15) + Vector3(0,0.08,0)
		var pole := Marker3D.new()
		rig.add_child(pole)
		pole.position = elbow + Vector3(0,0,0.5)
		targets.append(target)
		poles.append(pole)
	assert(ik.configure(targets,poles))
	ik.modification_processed.connect(func():
		for i in range(2):
			var error := ik.endpoint_error(i)
			print("residual ",i," ",error)
			assert(error < 0.001)
		quit())
	await create_timer(2).timeout
	quit(1)
