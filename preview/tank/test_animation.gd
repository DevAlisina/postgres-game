extends SceneTree

func _initialize() -> void:
	call_deferred("check")

func clip_named(p: AnimationPlayer, fragment: String) -> String:
	for name in p.get_animation_list():
		if str(name).to_lower().replace("_"," ").contains(fragment):
			return str(name)
	return ""

func check() -> void:
	var doc:=GLTFDocument.new()
	var state:=GLTFState.new()
	assert(doc.append_from_file("res://preview/tank/models/154_sector07_tank.glb",state)==OK)
	var model:=doc.generate_scene(state)
	root.add_child(model)
	var body: Node3D = model.find_child("VehicleRoot",true,false)
	var chassis: Node3D = model.find_child("Chassis",true,false)
	var turret: Node3D = model.find_child("TurretYaw",true,false)
	var tube: Node3D = model.find_child("TubeElevation",true,false)
	var wheel: Node3D = model.find_child("Wheel_L_01",true,false)
	var tread: Node3D = model.find_child("Tread_L_000",true,false)
	var p: AnimationPlayer = model.find_child("AnimationPlayer",true,false)
	assert(is_instance_valid(p))
	assert(chassis.get_parent()==body and turret.get_parent()==body and tube.get_parent()==turret and wheel.get_parent()==chassis and tread.get_parent()==chassis)
	print("CLIPS ", p.get_animation_list())
	var drive=clip_named(p,"drive preview")
	var sweep=clip_named(p,"turret sweep")
	var tilt=clip_named(p,"tube tilt")
	var combo=clip_named(p,"drive + turret")
	assert(drive!="" and sweep!="" and tilt!="" and combo!="")
	var body_rest=body.position
	var turret_rest=turret.quaternion
	var tube_rest=tube.quaternion
	var wheel_rest=wheel.quaternion
	var tread_rest=tread.position
	p.play(drive)
	p.seek(1.0,true)
	assert(body.position.distance_to(body_rest)>0.5)
	assert(wheel.quaternion.angle_to(wheel_rest)>0.5)
	assert(tread.position.distance_to(tread_rest)>0.2)
	assert(turret.quaternion.angle_to(turret_rest)<.01 and tube.quaternion.angle_to(tube_rest)<.01)
	p.seek(4.0,true)
	assert(body.position.distance_to(body_rest)<.001 and tread.position.distance_to(tread_rest)<.001)
	p.play(sweep);p.seek(1.0,true)
	assert(turret.quaternion.angle_to(turret_rest)>0.5)
	assert(body.position.distance_to(body_rest)<.001 and tube.quaternion.angle_to(tube_rest)<.01)
	p.seek(4.0,true);p.play(tilt);p.seek(1.0,true)
	assert(tube.quaternion.angle_to(tube_rest)>.1)
	assert(turret.quaternion.angle_to(turret_rest)<.01)
	p.seek(4.0,true);p.play(combo);p.seek(1.0,true)
	assert(turret.quaternion.angle_to(turret_rest)>.5 and body.position.distance_to(body_rest)>.5)
	print("PASS: independent body, turret, tube, wheel and tread tracks; combined clip")
	model.queue_free()
	quit()
