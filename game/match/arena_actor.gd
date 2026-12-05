extends CharacterBody3D
## Lightweight third-person arena participant using the shared Explorer pose controller.
const Explorer = preload("res://game/character/explorer.gd")
const EquipmentPreview = preload("res://game/equipment/equipment_preview.gd")
const Audio = preload("res://game/audio/arena_audio.gd")
var avatar := Explorer.new()
var equipment := EquipmentPreview.new()
var footstep_distance := 0.0
var reload_sound_phase := 0
var blind := 0.0
var snapshot_velocity := Vector3.ZERO
var snapshot_grounded := true
var visual_ready := false
var inspect_pose := false
var snapshot_reaching := false
var reach_event := 0
var seen_reach_event := -1
var pulse_event := 0
var seen_pulse_event := -1
var visual_hold := 0.0
var reload_duration := 0.0
# Local-space key poses on the V08 armature, captured relative to its final live pose.
const FALL := {"Hips":Vector3(9,4,11),"Spine":Vector3(18,-8,9),"Chest":Vector3(-10,12,7),"Neck":Vector3(13,3,-12),"UpperArm.L":Vector3(-22,8,32),"UpperArm.R":Vector3(17,-12,-27),"Forearm.L":Vector3(26,0,0),"Forearm.R":Vector3(39,0,0),"Thigh.L":Vector3(-35,0,9),"Thigh.R":Vector3(-16,0,-5),"Shin.L":Vector3(48,0,0),"Shin.R":Vector3(25,0,0)}
var fall_start := {}
var fall_time := 0.0
var was_alive := true
var team := 0
var loadout := [0,10]
var active_slot := 0
var health := 100
var participant_id := 0
var bot := true
var model: Node3D
var animator: AnimationPlayer
var marker := Label3D.new()
var marker_background := MeshInstance3D.new()
var marker_material := StandardMaterial3D.new()
var target_position := Vector3.ZERO
var target_yaw := 0.0
var replica := false
var path := PackedVector3Array()
var decision_left := 0.0
var action_left := 0.0
var respawn_left := 0.0
var input_age := 0.0
var movement := Vector2.ZERO
var pitch := 0.0
var run := false
var jump := false
var action := false
var reload := false
var rounds := 0
var mags := 4
var reload_left := 0.0
var last_jump := 0
var last_reload := 0
var visual_position := Vector3.ZERO
var flash := 0.0
var indicator: MeshInstance3D

func _ready() -> void:
	rounds = avatar.CAPACITY
	collision_layer = 4
	collision_mask = 1
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.32
	capsule.height = 1.75
	var collider := CollisionShape3D.new()
	collider.shape = capsule
	collider.position.y = 0.875
	add_child(collider)
	floor_snap_length = 0.35
	avatar.third_person = true
	avatar.quality = 0
	add_child(avatar)
	model = avatar.model
	animator = avatar.animator
	equipment.third_person = true
	avatar.equipment_anchor.add_child(equipment)
	Audio.ensure_buses()
	# Both layers face the camera and retain world depth testing.
	marker.text = "…"
	marker.modulate = Color.WHITE
	marker.outline_size = 0
	marker.position.y = 2.10
	marker.font_size = 32
	marker.pixel_size = .004
	marker.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	marker.render_priority = 1
	add_child(marker)
	var badge := QuadMesh.new()
	badge.size = Vector2(.30,.20)
	marker_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	marker_material.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	marker_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	marker_material.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	marker_material.albedo_color = Color("#2879b9") if team == 0 else Color("#bd3546")
	badge.material = marker_material
	marker_background.mesh = badge
	marker_background.position = marker.position
	marker_background.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(marker_background)
	if bot and participant_id < 0: set_badge("B%d" % -participant_id)
	indicator = MeshInstance3D.new()
	var orb := SphereMesh.new()
	orb.radius = 0.085
	orb.height = 0.17
	orb.radial_segments = 8
	orb.rings = 4
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = Color("#ffcc69")
	orb.material = material
	indicator.mesh = orb
	indicator.position = Vector3.ZERO
	indicator.hide()
	add_child(indicator)
	target_position = position
	visual_position = position
	if not replica: seen_pulse_event = 0

func set_badge(value: String) -> void:
	if marker.text == value: return
	marker.text = value
	# Permit longer identifiers after repeated joins without clipping.
	if marker_background.mesh != null:
		marker_background.mesh.size.x = maxf(.30,float(value.length())*.10+.08)

func note_pulse() -> void:
	pulse_event += 1
	visual_hold = 0.28
	flash = 0.12

func animate(delta: float) -> void:
	var alive := health > 0
	visible = alive or fall_time < 0.85
	marker.visible = alive
	marker_background.visible = alive
	collision_layer = 4 if alive else 0
	animator.active = alive
	if not alive:
		fall_time += delta
		var rig := avatar.skeleton
		if was_alive:
			fall_start.clear()
			for joint in FALL:
				var idx := rig.find_bone(joint)
				if idx >= 0: fall_start[idx] = rig.get_bone_pose_rotation(idx)
		for idx in fall_start:
			var joint := rig.get_bone_name(idx)
			var delay := 0.10 if str(joint).begins_with("Shin") else 0.0
			var angles: Vector3 = FALL[joint]
			var q := Quaternion.from_euler(angles*(PI/180.0))
			rig.set_bone_pose_rotation(idx,fall_start[idx]*Quaternion.IDENTITY.slerp(q,smoothstep(delay,0.53+delay,fall_time)))
		var f := smoothstep(0,0.62,fall_time)
		avatar.rotation.z = 1.48*f
		avatar.position.y = 0.16*f
		if was_alive:
			avatar.carry_pose.set_carry_active(false)
			avatar.reset_equipment_motion()
			indicator.hide()
		was_alive = false
		seen_pulse_event = pulse_event
		seen_reach_event = reach_event
		return
	if not was_alive:
		# Clips omit immutable Hips/Neck rotation tracks. Restore every edited bone
		# before resuming the mixer, otherwise each death compounds those rotations.
		for idx in fall_start:
			avatar.skeleton.set_bone_pose_rotation(idx,fall_start[idx])
		fall_start.clear()
		fall_time = 0
		avatar.rotation.z = 0
		avatar.position.y = 0
		avatar.reaching = false
		avatar.active_clip = "Idle"
		animator.play("Idle")
		animator.seek(0.0,true)
		avatar.reset_physics_interpolation()
		footstep_distance = 0.0
		reload_sound_phase = 0
		avatar.update_carry_pose()
		avatar.reset_equipment_motion()
		was_alive = true
	# Snapshots use explicit motion state rather than estimating velocity from
	# interpolation, which also avoids playing a walk cycle after a teleport.
	var world_velocity := snapshot_velocity if replica else get_real_velocity()
	var local_velocity := global_basis.inverse() * world_velocity
	var grounded := snapshot_grounded if replica else is_on_floor()
	update_movement_audio(delta,world_velocity,grounded)
	visual_hold = maxf(0.0, visual_hold - delta)
	if seen_reach_event < 0:
		seen_reach_event = reach_event
		if snapshot_reaching: avatar.reach_for(null)
	elif reach_event != seen_reach_event:
		seen_reach_event = reach_event
		avatar.reach_for(null)
	if seen_pulse_event < 0:
		seen_pulse_event = pulse_event
	elif pulse_event != seen_pulse_event:
		seen_pulse_event = pulse_event
		avatar.visual_pulse()
		visual_hold = 0.28
		flash = 0.12
	avatar.replica_ready = (visual_ready or visual_hold > 0.0) and not inspect_pose
	avatar.replica_inspecting = inspect_pose
	avatar.reload_left = reload_left
	avatar.reload_duration = reload_duration
	avatar.pose(delta, local_velocity, grounded, run)
	# The first-person camera preview becomes a held third-person pose.
	equipment.visible = not avatar.reaching
	equipment.pose_magazine(reload_left, reload_duration)
	var phase := Audio.reload_phase(reload_left,reload_duration,reload_sound_phase)
	if phase > reload_sound_phase:
		Audio.play_at(self,equipment.global_position,Audio.gear_phase(avatar.weapon,phase),-19,14)
	reload_sound_phase = phase
	flash = maxf(0.0, flash - delta)
	indicator.global_position = equipment.visual_effect_position()
	indicator.visible = flash > 0.0 and equipment.visible
	if replica:
		reload_left = maxf(0.0, reload_left - delta)

func update_movement_audio(delta: float, motion: Vector3, grounded: bool) -> void:
	var speed := Vector2(motion.x,motion.z).length()
	if not grounded or speed < .45:
		footstep_distance = 0
		return
	footstep_distance += speed*delta
	if footstep_distance >= (.92 if run else .61):
		footstep_distance = 0
		Audio.footstep(self,global_position+Vector3.UP*.07)
