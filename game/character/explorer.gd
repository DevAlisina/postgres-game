extends Node3D
## Shared first/third-person avatar backed by the complete, skinned V08 game meshes.
## Only the selected quality tier is instantiated. All tiers share rig/clip names.
const MODEL_PATHS := [
	"res://game/character/explorer_low.glb",
	"res://game/character/explorer_medium.glb",
	"res://game/character/explorer_high.glb",
]
const FirstPersonShader = preload("res://game/character/first_person.gdshader")
const MODEL_SCALE := 1.78 / 7.6796875
const WALK_REFERENCE := 1.22 # m/s implied by the authored stance path at 1x
const RUN_REFERENCE := 2.80
var quality := 1
# Remote visuals consume the authoritative state. They never advance gameplay counters.
var third_person := false
var replica_ready := false
var replica_inspecting := false
var inspection_weight := 0.0
var visual_pulse_serial := 0
var reach_serial := 0
static var tuned_libraries: Dictionary = {}
var model: Node3D
var skeleton: Skeleton3D
const CARRY_POSITION := Vector3(0.025, 1.31, -0.255)
const CARRY_ROTATION := Vector3(0, 156, -18)
const SHOTS_PER_SECOND := 10.0
const FIRE_INTERVAL := 1.0 / SHOTS_PER_SECOND
const READY_RISE_TIME := 0.14
const READY_HOLD_TIME := 0.28
const RECOIL_POS_STIFFNESS := 260.0
const RECOIL_POS_DAMPING := 24.0
const RECOIL_ROT_STIFFNESS := 240.0
const RECOIL_ROT_DAMPING := 22.0
signal preview_pulse
var preview_time := -1.0
var fire_preview_held := false
const Gear = preload("res://game/equipment/gear.gd")
var weapon := 0
var CAPACITY: int:
	get: return Gear.ITEMS[weapon][1]
const MAX_MAGS := 4
var rounds: int = Gear.ITEMS[0][1]
var mags := MAX_MAGS
var reload_left := 0.0
var reload_duration := 0.0
var jump_weight := 0.0
var stride := 0.0
var stride_weight := 0.0

func spread_pixels() -> float:
	return float(Gear.ITEMS[weapon][5]) + minf(recoil_pos.length() * 260.0, 12.0) + 6.0 * jump_weight + 3.0 * stride_weight

func start_reload() -> void:
	if reload_left > 0 or mags <= 0 or rounds == CAPACITY or reaching or not carrying_equipment:
		return
	reload_duration = float(Gear.ITEMS[weapon][4]) + (0.6 if rounds == 0 else 0.0)
	reload_left = reload_duration
	preview_time = -1
	ready_hold = 0

var fire_cooldown := 0.0
var ready_hold := 0.0
var ready_weight := 0.0
var recoil_pos := Vector3.ZERO
var recoil_pos_vel := Vector3.ZERO
var recoil_rot := Vector3.ZERO
var recoil_rot_vel := Vector3.ZERO
var equipment_anchor := Node3D.new()
const EquipmentCarry = preload("res://game/character/equipment_carry.gd")
var carry_pose: EquipmentCarry
var carrying_equipment := true
var animator: AnimationPlayer
var body_mesh: MeshInstance3D
var head_mesh: MeshInstance3D
var active_clip := "Idle"
var playback_rate := 1.0
var reaching := false
var fast_lighting := true
var fast_material := ShaderMaterial.new()
var light_parameters: Dictionary = {}


func _ready() -> void:
	equipment_anchor.name = "EquipmentAnchor"
	add_child(equipment_anchor)
	equipment_anchor.position = CARRY_POSITION
	equipment_anchor.rotation_degrees = CARRY_ROTATION
	set_quality(quality)

func set_quality(value: int) -> void:
	value = clampi(value, 0, MODEL_PATHS.size() - 1)
	if not is_node_ready():
		quality = value
		return
	if quality == value and is_instance_valid(model):
		return
	var previous_phase := 0.0
	if is_instance_valid(animator) and animator.current_animation != "":
		previous_phase = animator.current_animation_position / maxf(animator.current_animation_length, 0.001)
	var scene := ResourceLoader.load(MODEL_PATHS[value], "PackedScene") as PackedScene
	if scene == null:
		push_error("Failed to load Explorer character quality %d" % value)
		return
	var new_model := scene.instantiate() as Node3D
	var new_animator := new_model.find_child("AnimationPlayer", true, false) as AnimationPlayer
	var new_skeleton := new_model.find_child("Skeleton3D", true, false) as Skeleton3D
	var new_body := new_model.find_child("Body", true, false) as MeshInstance3D
	var new_head := new_model.find_child("HeadAndHood", true, false) as MeshInstance3D
	if not is_instance_valid(new_animator) or not is_instance_valid(new_skeleton) or not is_instance_valid(new_body) or not is_instance_valid(new_head):
		push_error("Explorer import is missing its skin, meshes or animation player")
		new_model.free()
		return
	if is_instance_valid(model):
		model.free()
	model = new_model
	animator = new_animator
	skeleton = new_skeleton
	body_mesh = new_body
	head_mesh = new_head
	quality = value
	model.scale = Vector3.ONE * MODEL_SCALE
	model.rotation.y = PI # Source glTF faces +Z; player/camera forward is -Z.
	add_child(model)
	# Retain the real complete head geometry for shadows and other character use;
	# never draw it into the eyes of the local player.
	if third_person:
		for mesh in model.find_children("*", "MeshInstance3D", true, false):
			mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	else:
		head_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
		var original := body_mesh.mesh.surface_get_material(0) as StandardMaterial3D
		fast_material.shader = FirstPersonShader
		fast_material.set_shader_parameter("albedo_atlas", original.albedo_texture)
		for parameter in light_parameters:
			fast_material.set_shader_parameter(parameter, light_parameters[parameter])
		set_fast_lighting(fast_lighting)
	tune_sprint_arms()
	animator.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_PHYSICS
	skeleton.modifier_callback_mode_process = Skeleton3D.MODIFIER_CALLBACK_MODE_PROCESS_PHYSICS
	for clip in ["Idle", "Walk", "Run"]:
		animator.get_animation(clip).loop_mode = Animation.LOOP_LINEAR
	animator.get_animation("Reach").loop_mode = Animation.LOOP_NONE
	animator.play(active_clip)
	animator.speed_scale = playback_rate
	animator.seek(previous_phase * animator.current_animation_length, true)
	animator.advance(0.0)
	carry_pose = EquipmentCarry.new()
	carry_pose.bind(skeleton, equipment_anchor)
	skeleton.add_child(carry_pose)
	update_carry_pose()

func play_fire_preview() -> void:
	if rounds > 0 and reload_left <= 0 and carrying_equipment and not reaching and preview_time < 0.0:
		preview_time = 0.0
		fire_cooldown = 0.0
		ready_hold = READY_HOLD_TIME

func trigger_shot() -> void:
	if rounds == 0 or reload_left > 0:
		return
	rounds -= 1
	ready_hold = READY_HOLD_TIME
	visual_pulse_serial += 1
	visual_pulse()
	preview_pulse.emit()
	# Reload only on depletion by a shot, never just because an empty slot was selected.
	if rounds == 0: start_reload()

# Shared cosmetic response, with no gameplay or physics query.
func visual_pulse() -> void:
	# Sharp backward/upward impulse with slight per-shot horizontal and roll variance.
	recoil_pos += Vector3(0, 0.004, 0.012)
	recoil_rot.z += 1.2
	recoil_pos_vel += Vector3(
		randf_range(-0.14, 0.14),
		randf_range(0.32, 0.44),
		randf_range(0.68, 0.88)
	)
	recoil_rot_vel += Vector3(
		randf_range(-16.0, 16.0),
		randf_range(-28.0, 28.0),
		randf_range(115.0, 155.0)
	)


func advance_fire_preview(delta: float) -> void:
	if not carrying_equipment or reaching:
		preview_time = -1.0
		fire_cooldown = 0.0
		ready_hold = 0.0
		reset_equipment_motion()
		return

	if preview_time >= 0.0:
		preview_time += delta
		if fire_preview_held:
			ready_hold = READY_HOLD_TIME
		else:
			ready_hold = maxf(0.0, ready_hold - delta)

		if preview_time >= READY_RISE_TIME:
			fire_cooldown -= delta
			while fire_cooldown <= 0.0 and (fire_preview_held or preview_time - delta < READY_RISE_TIME):
				trigger_shot()
				fire_cooldown += float(Gear.ITEMS[weapon][2])
				if not fire_preview_held:
					break
			if not fire_preview_held:
				fire_cooldown = maxf(fire_cooldown, 0.0)

		if not fire_preview_held and ready_hold <= 0.0:
			preview_time = -1.0

	advance_equipment_motion(delta, preview_time >= 0.0)

func reset_equipment_motion() -> void:
	ready_weight = 0.0
	recoil_pos = Vector3.ZERO
	recoil_pos_vel = Vector3.ZERO
	recoil_rot = Vector3.ZERO
	recoil_rot_vel = Vector3.ZERO
	equipment_anchor.position = CARRY_POSITION
	equipment_anchor.rotation_degrees = CARRY_ROTATION
	if is_instance_valid(carry_pose):
		carry_pose.sync_wrist_targets()

func advance_equipment_motion(delta: float, ready: bool) -> void:
	var target_ready := 1.0 if ready else 0.0
	ready_weight = lerpf(ready_weight, target_ready, 1.0 - exp(-18.0 * delta))

	# Damped harmonic spring for weapon recoil recovery.
	var step := minf(delta, 0.033)
	var pos_acc := -RECOIL_POS_STIFFNESS * recoil_pos - RECOIL_POS_DAMPING * recoil_pos_vel
	recoil_pos_vel += pos_acc * step
	recoil_pos += recoil_pos_vel * step

	var rot_acc := -RECOIL_ROT_STIFFNESS * recoil_rot - RECOIL_ROT_DAMPING * recoil_rot_vel
	recoil_rot_vel += rot_acc * step
	recoil_rot += recoil_rot_vel * step

	if ready_weight < 0.001 and recoil_pos.length_squared() < 0.000001 and recoil_rot.length_squared() < 0.0001:
		ready_weight = 0.0
		recoil_pos = Vector3.ZERO
		recoil_pos_vel = Vector3.ZERO
		recoil_rot = Vector3.ZERO
		recoil_rot_vel = Vector3.ZERO

	equipment_anchor.position = CARRY_POSITION + Vector3(0.035, 0.145, -0.052) * ready_weight + recoil_pos
	equipment_anchor.rotation_degrees = CARRY_ROTATION + Vector3(0, -52, 18) * ready_weight + recoil_rot
	carry_pose.sync_wrist_targets()

func update_carry_pose() -> void:
	if is_instance_valid(carry_pose):
		carry_pose.set_carry_active(carrying_equipment and not reaching)

func reach_for(_target: Node3D) -> void:
	if not is_instance_valid(animator):
		return
	reaching = true
	reach_serial += 1
	update_carry_pose()
	active_clip = "Reach"
	playback_rate = 1.0
	animator.speed_scale = 1.0
	animator.play(active_clip, 0.12)
	animator.seek(0.0, true)

func pose(delta: float, local_velocity: Vector3, grounded: bool, sprinting: bool) -> void:
	if not is_instance_valid(animator):
		return
	stride_weight = lerpf(stride_weight, clampf(Vector2(local_velocity.x, local_velocity.z).length() / 3.6, 0, 1) if grounded else 0.0, 1.0-exp(-9*delta))
	stride += delta * lerpf(6, 12, stride_weight)
	jump_weight = lerpf(jump_weight, 0.0 if grounded else 1.0, 1-exp(-12*delta))
	carry_pose.airborne = jump_weight
	if third_person:
		if carrying_equipment and not reaching:
			advance_equipment_motion(delta, replica_ready and reload_left <= 0)
		else:
			reset_equipment_motion()
	else:
		if reload_left > 0:
			reload_left = maxf(0, reload_left-delta)
			if reload_left == 0:
				mags -= 1
				rounds = CAPACITY
				if fire_preview_held:
					play_fire_preview()
		advance_fire_preview(delta)
	if carrying_equipment and not reaching:
		var tilt := sin(PI * clampf(reload_left / maxf(reload_duration, 0.001), 0.0, 1.0)) if reload_left > 0 else 0.0
		equipment_anchor.position += Vector3(sin(stride)*0.009*stride_weight, -0.055*jump_weight - 0.065*tilt + cos(2*stride)*0.007*stride_weight, 0)
		equipment_anchor.rotation_degrees += Vector3(0, 12*tilt, -9*jump_weight - 23*tilt)
		if third_person:
			# The first-person inspection is a camera-only preview; show a held
			# inspection pose instead, preserving the shared hand constraints.
			inspection_weight = lerpf(inspection_weight, 1.0 if replica_inspecting else 0.0, 1.0 - exp(-10.0 * delta))
			equipment_anchor.position += Vector3(0, 0.06, 0.035) * inspection_weight
			equipment_anchor.rotation_degrees += Vector3(0, 12, -12) * inspection_weight
		carry_pose.sync_wrist_targets()
	var speed := Vector2(local_velocity.x, local_velocity.z).length()
	if reaching:
		if animator.is_playing():
			return
		reaching = false
		update_carry_pose()
	var clip := "Idle"
	var target_rate := 1.0
	if (grounded or jump_weight > 0.1) and speed > 0.12:
		clip = "Run" if sprinting and speed > 1.8 else "Walk"
		target_rate = clampf(speed / (RUN_REFERENCE if clip == "Run" else WALK_REFERENCE), 0.16, 1.8)
		# For backward motion play the walk cycle in reverse.
		if clip == "Walk" and local_velocity.z > 0.15:
			target_rate = -target_rate
	if clip != active_clip:
		var phase := 0.0
		if active_clip in ["Walk", "Run"] and clip in ["Walk", "Run"]:
			phase = animator.current_animation_position / maxf(animator.current_animation_length, 0.001)
		active_clip = clip
		playback_rate = target_rate
		animator.speed_scale = playback_rate
		animator.play(clip, 0.17, 1.0, target_rate < 0.0)
		if phase > 0.0:
			animator.seek(phase * animator.current_animation_length, true)
	else:
		playback_rate = lerpf(playback_rate, target_rate, 1.0 - exp(-12.0 * delta))
		animator.speed_scale = playback_rate

func set_fast_lighting(enabled: bool) -> void:
	fast_lighting = enabled
	if is_instance_valid(body_mesh):
		body_mesh.material_override = fast_material if enabled else null

func update_lighting(environment: Environment, moon: DirectionalLight3D, lights: Array) -> void:
	var ambient := environment.ambient_light_color
	var moon_color := moon.light_color
	# Approximate diffuse energy; no material-dependent BRDF is evaluated.
	light_parameters = {
		"ambient_rgb": Vector3(ambient.r, ambient.g, ambient.b) * environment.ambient_light_energy * 1.35,
		"moon_rgb": Vector3(moon_color.r, moon_color.g, moon_color.b) * moon.light_energy,
		"moon_direction": moon.global_basis.z.normalized(),
	}
	for i in range(2):
		var prefix := "lamp_a" if i == 0 else "lamp_b"
		if i < lights.size() and lights[i] is OmniLight3D:
			var light := lights[i] as OmniLight3D
			var pos := light.global_position
			var color := light.light_color
			light_parameters[prefix + "_position_range"] = Vector4(pos.x, pos.y, pos.z, light.omni_range)
			light_parameters[prefix + "_rgb"] = Vector3(color.r, color.g, color.b) * light.light_energy
		else:
			light_parameters[prefix + "_position_range"] = Vector4.ZERO
			light_parameters[prefix + "_rgb"] = Vector3.ZERO
	if is_instance_valid(body_mesh):
		for parameter in light_parameters:
			fast_material.set_shader_parameter(parameter, light_parameters[parameter])

# Preserve the source gait and finger articulation. Raise the advancing upper
# arm into the new horizontal-FOV eye camera, with no shift at the rear swing.
func tune_sprint_arms() -> void:
	if tuned_libraries.has(quality):
		animator.remove_animation_library("")
		animator.add_animation_library("", tuned_libraries[quality])
		return
	var library := animator.get_animation_library("").duplicate() as AnimationLibrary
	var run := animator.get_animation("Run").duplicate() as Animation
	for side in ["L", "R"]:
		for joint in ["UpperArm", "Forearm"]:
			var bone_name: String = joint + "." + side
			var bone := skeleton.find_bone(bone_name)
			var parent := skeleton.get_bone_parent(bone)
			var axis := (skeleton.get_bone_global_rest(parent).basis.inverse() * Vector3.RIGHT).normalized()
			for track in range(run.get_track_count()):
				if run.track_get_type(track) != Animation.TYPE_ROTATION_3D or str(run.track_get_path(track).get_subname(0)) != bone_name:
					continue
				for key in range(run.track_get_key_count(track)):
					var phase := run.track_get_key_time(track, key) / run.length + (0.5 if side == "R" else 0.0)
					var advance := 0.5 - 0.5 * cos(TAU * phase)
					var rotation: Quaternion = run.track_get_key_value(track, key)
					var angle := -42.0 if joint == "UpperArm" else 32.0
					run.track_set_key_value(track, key, Quaternion(axis, deg_to_rad(angle) * advance) * rotation)
	library.remove_animation("Run")
	library.add_animation("Run", run)
	tuned_libraries[quality] = library
	animator.remove_animation_library("")
	animator.add_animation_library("", library)