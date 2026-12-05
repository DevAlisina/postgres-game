extends CharacterBody3D
## Low-detail third-person actor for a bot or a remote human. All share one asset.
const MODEL := preload("res://game/character/explorer_low.glb")
const PROP := preload("res://game/equipment/r03.glb")
const CarryPose := preload("res://game/character/equipment_carry.gd")
const SHOT_SOUND := preload("res://game/audio/r03-shot.wav")
static var shared_prop: ArrayMesh
static var shared_muzzle := Vector3.ZERO
const SCALE := 1.78 / 7.6796875
var team := 0
var health := 100
var spawn_point := Vector3.ZERO
var input_move := Vector2.ZERO
var input_run := false
var input_jump := false
var input_fire := false
var input_reload := false
var input_enabled := true
var aim_pitch := 0.0
var last_input_ms := 0
var last_sequence := -1
var last_jump := 0
var last_reload := 0
var last_pulse := 0
var pulse_pending := false
var cooldown := 0.0
var rounds := 30
var mags := 4
var reload_left := 0.0
var respawn_left := 0.0
var actor_id := 0
var bot := false
var decision_left := 0.0
var target: Node3D
var path := PackedVector3Array()
var path_index := 0
var goal := Vector3.ZERO
var has_goal := false
var stuck_time := 0.0
var strafe_sign := 1.0
var reaction_left := 0.0
var replica := false
var replica_position := Vector3.ZERO
var replica_yaw := 0.0
var replica_speed := 0.0
var animator: AnimationPlayer
var active_clip := ""
var visual: Node3D
var team_marker: MeshInstance3D
var flash: MeshInstance3D
var flash_left := 0.0
var prop_anchor := Node3D.new()
var sound := AudioStreamPlayer3D.new()

func _ready() -> void:
	collision_layer = 2
	collision_mask = 3
	floor_snap_length = 0.35
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.32
	capsule.height = 1.75
	var shape := CollisionShape3D.new()
	shape.shape = capsule
	shape.position.y = 0.875
	add_child(shape)
	if MODEL != null:
		visual = MODEL.instantiate() as Node3D
		visual.scale = Vector3.ONE * SCALE
		visual.rotation.y = PI
		add_child(visual)
		animator = visual.find_child("AnimationPlayer", true, false) as AnimationPlayer
		for mesh in visual.find_children("*", "MeshInstance3D", true, false):
			mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if animator:
			animator.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_PHYSICS
			for clip in ["Idle", "Walk", "Run"]:
				if animator.has_animation(clip):
					animator.get_animation(clip).loop_mode = Animation.LOOP_LINEAR
	else:
		var mesh := MeshInstance3D.new()
		mesh.mesh = CapsuleMesh.new()
		mesh.position.y = 0.875
		add_child(mesh)
		visual = mesh
	# Use the same original model and carry rig, but merge the prop's many
	# tiny submeshes into ONE neutral-material draw call for third person.
	prepare_shared_prop()
	prop_anchor.position = Vector3(0.060, 1.455, -0.307)
	prop_anchor.rotation_degrees = Vector3(0, 104, 0)
	add_child(prop_anchor)
	var prop := MeshInstance3D.new()
	prop.mesh = shared_prop
	prop.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	prop_anchor.add_child(prop)
	var rig := visual.find_child("Skeleton3D", true, false) as Skeleton3D
	if rig:
		rig.modifier_callback_mode_process = Skeleton3D.MODIFIER_CALLBACK_MODE_PROCESS_PHYSICS
		var carry := CarryPose.new()
		carry.bind(rig, prop_anchor)
		rig.add_child(carry)
	team_marker = MeshInstance3D.new()
	var band := BoxMesh.new()
	band.size = Vector3(0.49, 0.075, 0.34)
	team_marker.mesh = band
	team_marker.position.y = 1.38
	team_marker.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var ink := StandardMaterial3D.new()
	ink.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ink.albedo_color = Color("#ed6569") if team == 1 else Color("#55baff")
	team_marker.material_override = ink
	add_child(team_marker)
	flash = MeshInstance3D.new()
	var spark := SphereMesh.new()
	spark.radius = 0.075
	spark.height = 0.15
	spark.radial_segments = 8
	spark.rings = 4
	flash.mesh = spark
	flash.position = shared_muzzle
	var light := StandardMaterial3D.new()
	light.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	light.albedo_color = Color("#ffcc69")
	flash.material_override = light
	flash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	prop_anchor.add_child(flash)
	flash.hide()
	sound.stream = SHOT_SOUND
	sound.max_distance = 28.0
	sound.volume_db = -19.0
	sound.max_polyphony = 2
	prop_anchor.add_child(sound)
	sound.position = shared_muzzle
	decision_left = randf_range(0.05, 0.45)
	strafe_sign = -1.0 if randf() < 0.5 else 1.0
	replica_position = position
	play_motion(0.0)

static func prepare_shared_prop() -> void:
	if shared_prop != null:
		return
	var art := PROP.instantiate() as Node3D
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for part in art.find_children("*", "MeshInstance3D", true, false):
		var transform := Transform3D.IDENTITY
		var node: Node3D = part
		while node != art:
			transform = node.transform * transform
			node = node.get_parent()
		transform = Transform3D(Basis.from_scale(Vector3.ONE * 0.105), Vector3.ZERO) * transform
		for index in range(part.mesh.get_surface_count()):
			surface.append_from(part.mesh, index, transform)
		if str(part.name).to_lower().replace(" ", "").replace("_", "") == "solidnosecap":
			var bounds: AABB = part.get_aabb()
			var tip := bounds.get_center()
			tip.x = bounds.end.x
			shared_muzzle = transform * tip
	var ink := StandardMaterial3D.new()
	ink.albedo_color = Color("#343a40")
	ink.roughness = 0.85
	surface.set_material(ink)
	shared_prop = surface.commit()
	art.free()

func play_motion(speed: float) -> void:
	if not animator:
		return
	var clip := "Idle" if speed < 0.15 else ("Run" if speed > 2.5 else "Walk")
	if clip != active_clip and animator.has_animation(clip):
		active_clip = clip
		animator.play(clip, 0.15)
	animator.speed_scale = 1.0 if clip == "Idle" else clampf(speed / (2.8 if clip == "Run" else 1.22), 0.65, 1.5)

func step_motion(delta: float, direction: Vector3, speed: float, jump: bool = false) -> void:
	velocity.x = move_toward(velocity.x, direction.x * speed, delta * 11.0)
	velocity.z = move_toward(velocity.z, direction.z * speed, delta * 11.0)
	if jump and is_on_floor():
		velocity.y = 6.2
	if not is_on_floor():
		velocity.y -= 19.0 * delta
	move_and_slide()
	play_motion(Vector2(get_real_velocity().x, get_real_velocity().z).length())

func shot_effect() -> void:
	if health > 0:
		flash.show()
		flash_left = 0.075
		if DisplayServer.get_name() != "headless":
			sound.pitch_scale = randf_range(0.94, 1.06)
			sound.play()

func set_live(value: bool) -> void:
	visible = value
	if is_instance_valid(animator):
		animator.active = value
	collision_layer = 2 if value else 0
	collision_mask = 3 if value else 0

func reset_at(point: Vector3) -> void:
	position = point
	velocity = Vector3.ZERO
	health = 100
	respawn_left = 0
	rounds = 30
	mags = 4
	reload_left = 0
	cooldown = 0
	target = null
	path.clear()
	path_index = 0
	stuck_time = 0.0
	has_goal = false
	input_jump = false
	input_fire = false
	pulse_pending = false
	set_live(true)
	reset_physics_interpolation()

func _process(delta: float) -> void:
	if flash_left > 0:
		flash_left -= delta
		if flash_left <= 0:
			flash.hide()
func _physics_process(delta: float) -> void:
	if replica:
		var weight := 1.0 - exp(-16.0 * delta)
		if global_position.distance_to(replica_position) > 3.0:
			global_position = replica_position
			reset_physics_interpolation()
		else:
			global_position = global_position.lerp(replica_position, weight)
		rotation.y = lerp_angle(rotation.y, replica_yaw, weight)
		play_motion(replica_speed)
