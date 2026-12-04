extends Node3D
## Local first-person avatar backed by the complete, skinned V08 game meshes.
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
var model: Node3D
var skeleton: Skeleton3D
const CARRY_POSITION := Vector3(0.025, 1.31, -0.255)
const CARRY_ROTATION := Vector3(0, 156, -18)
const PREVIEW_DURATION := 0.78
signal preview_pulse
var preview_time := -1.0
var fire_preview_held := false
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
	if carrying_equipment and not reaching and preview_time < 0.0:
		preview_time = 0.0

func advance_fire_preview(delta: float) -> void:
	if preview_time < 0.0:
		return
	var previous_time := preview_time
	preview_time += delta
	var pulse_due := previous_time < 0.26 and preview_time >= 0.26
	# Loop the settled pose and recoil, leaving the raise and lower outside the loop.
	if fire_preview_held and previous_time < 0.51 and preview_time >= 0.51:
		preview_time = 0.26 + fposmod(preview_time - 0.51, 0.25)
		pulse_due = true
	var raised := smoothstep(0.0, 0.22, preview_time) * (1.0 - smoothstep(0.51, PREVIEW_DURATION, preview_time))
	var kick := smoothstep(0.26, 0.31, preview_time) * (1.0 - smoothstep(0.31, 0.48, preview_time))
	if preview_time >= PREVIEW_DURATION or not carrying_equipment or reaching:
		preview_time = -1.0
		raised = 0.0
		kick = 0.0
	equipment_anchor.position = CARRY_POSITION + Vector3(0.035, 0.145, -0.052) * raised + Vector3(0, 0.025, 0.038) * kick
	equipment_anchor.rotation_degrees = CARRY_ROTATION + Vector3(0, -52, 18) * raised + Vector3(0, 0, 9) * kick
	carry_pose.sync_wrist_targets()
	if pulse_due and carrying_equipment and not reaching and preview_time >= 0.0:
		preview_pulse.emit()

func update_carry_pose() -> void:
	if is_instance_valid(carry_pose):
		carry_pose.set_carry_active(carrying_equipment and not reaching)

func reach_for(_target: Node3D) -> void:
	if not is_instance_valid(animator):
		return
	reaching = true
	update_carry_pose()
	active_clip = "Reach"
	playback_rate = 1.0
	animator.speed_scale = 1.0
	animator.play(active_clip, 0.12)
	animator.seek(0.0, true)

func pose(delta: float, local_velocity: Vector3, grounded: bool, sprinting: bool) -> void:
	if not is_instance_valid(animator):
		return
	advance_fire_preview(delta)
	var speed := Vector2(local_velocity.x, local_velocity.z).length()
	if reaching:
		if animator.is_playing():
			return
		reaching = false
		update_carry_pose()
	var clip := "Idle"
	var target_rate := 1.0
	if grounded and speed > 0.12:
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
	animator.remove_animation_library("")
	animator.add_animation_library("", library)
