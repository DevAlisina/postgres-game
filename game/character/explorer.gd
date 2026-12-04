extends Node3D
## Local first-person avatar backed by the complete, skinned V08 game meshes.
## Only the selected quality tier is instantiated. All tiers share rig/clip names.
const MODEL_PATHS := [
	"res://game/character/explorer_low.glb",
	"res://game/character/explorer_medium.glb",
	"res://game/character/explorer_high.glb",
]
const MODEL_SCALE := 1.78 / 7.6796875
const WALK_REFERENCE := 1.22 # m/s implied by the authored stance path at 1x
const RUN_REFERENCE := 2.80
var quality := 1
var model: Node3D
var skeleton: Skeleton3D
var animator: AnimationPlayer
var body_mesh: MeshInstance3D
var head_mesh: MeshInstance3D
var active_clip := "Idle"
var playback_rate := 1.0
var reaching := false

func _ready() -> void:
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
	animator.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_PHYSICS
	for clip in ["Idle", "Walk", "Run"]:
		animator.get_animation(clip).loop_mode = Animation.LOOP_LINEAR
	animator.get_animation("Reach").loop_mode = Animation.LOOP_NONE
	animator.play(active_clip)
	animator.speed_scale = playback_rate
	animator.seek(previous_phase * animator.current_animation_length, true)
	animator.advance(0.0)

func reach_for(_target: Node3D) -> void:
	if not is_instance_valid(animator):
		return
	reaching = true
	active_clip = "Reach"
	playback_rate = 1.0
	animator.speed_scale = 1.0
	animator.play(active_clip, 0.12)
	animator.seek(0.0, true)

func pose(delta: float, local_velocity: Vector3, grounded: bool, sprinting: bool) -> void:
	if not is_instance_valid(animator):
		return
	var speed := Vector2(local_velocity.x, local_velocity.z).length()
	if reaching:
		if animator.is_playing():
			return
		reaching = false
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
