extends SceneTree
const Player = preload("res://game/player.gd")
const Actor = preload("res://game/match/arena_actor.gd")
const Audio = preload("res://game/audio/arena_audio.gd")
const Smoke = preload("res://game/effects/smoke_volume.gd")

func _initialize() -> void:
	call_deferred("verify")

func verify() -> void:
	var actor := Actor.new()
	actor.replica = true
	root.add_child(actor)
	for i in range(5):
		actor.animate(1.0/60.0)
		await physics_frame
	var rig := actor.avatar.skeleton
	var hip := rig.find_bone("Hips")
	var neck := rig.find_bone("Neck")
	var hip_initial := rig.get_bone_pose_rotation(hip)
	var neck_initial := rig.get_bone_pose_rotation(neck)
	for i in range(20):
		actor.health = 0
		actor.animate(.90)
		await physics_frame
		actor.health = 100
		for j in range(5):
			actor.animate(1.0/60.0)
			await physics_frame
		assert(rig.get_bone_pose_rotation(hip).is_equal_approx(hip_initial),"Hips accumulated a fall pose")
		assert(rig.get_bone_pose_rotation(neck).is_equal_approx(neck_initial),"Neck accumulated a fall pose")
		assert(is_zero_approx(actor.avatar.rotation.z))
	actor.queue_free()
	await process_frame
	var cloud := Smoke.new()
	root.add_child(cloud)
	cloud.update_age(1.0)
	assert(cloud.HEIGHT == 2.1 and cloud.RADIUS == 4.2)
	assert(cloud.blocks_view(Vector3(-6,1,0),Vector3(6,1,0)))
	assert(not cloud.blocks_view(Vector3(-6,3,0),Vector3(6,3,0)))
	assert(cloud.coverage_at(Vector3(0,1.05,0)) > .9)
	assert(cloud.coverage_at(Vector3(6,1.05,0)) == 0)
	cloud.update_age(5.0)
	assert(not cloud.blocks_view(Vector3(-6,1,0),Vector3(6,1,0)))
	assert(cloud.coverage_at(Vector3(0,1,0)) == 0)
	cloud.queue_free()
	for i in range(15):
		assert(Audio.shot(i) != null)
		assert(Audio.gear_phase(i,1) != null and Audio.gear_phase(i,2) != null)
		for v in range(2):
			assert(Audio.stream("shot_%02d_%d" % [i,v]) != null)
	for name in ["frag","smoke","flash","throw"]:
		assert(Audio.stream(name) != null)
	assert(Audio.reload_phase(2,2,0) == 1 and Audio.reload_phase(.2,2,1)==2 and Audio.reload_phase(0,2,2)==0)
	Audio.impairment(1)
	assert(AudioServer.get_bus_volume_db(AudioServer.get_bus_index(Audio.WORLD_BUS)) < -20)
	Audio.impairment(0)
	assert(is_zero_approx(AudioServer.get_bus_volume_db(AudioServer.get_bus_index(Audio.WORLD_BUS))))
	var player := Player.new()
	root.add_child(player)
	player.apply_flash(5.0)
	assert(player.blind == 5.0 and player.flash_strength() == 1.0)
	for i in range(150): await physics_frame
	assert(player.blind > 2.3 and player.blind < 2.7)
	assert(player.flash_strength() > 0 and player.flash_strength() < 1)
	for i in range(160): await physics_frame
	assert(player.blind == 0.0 and player.flash_strength() == 0.0)
	assert(is_zero_approx(AudioServer.get_bus_volume_db(AudioServer.get_bus_index(Audio.WORLD_BUS))))
	print("PASS: 20 death/respawn cycles, smoke volume, 5-second flash, all 64 sound assets, reload and impairment")
	quit()
