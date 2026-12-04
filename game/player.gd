extends CharacterBody3D

const SPEED := 5.5
const SENSITIVITY := 0.003
const STICK_RADIUS := 62.0
const EYE_HEIGHT := 1.57
const BASE_FOV := 70.0
const FOOTSTEPS := {
	"asphalt": preload("res://game/audio/asphalt.wav"),
	"concrete": preload("res://game/audio/concrete.wav"),
	"grass": preload("res://game/audio/grass.wav"),
	"metal": preload("res://game/audio/metal.wav"),
}
const Workwear = preload("res://game/workwear.gd")
const EquipmentPreview = preload("res://game/equipment/equipment_preview.gd")

var camera := Camera3D.new()
var move_finger := -1
var look_finger := -1
var stick_origin := Vector2.ZERO
var stick_offset := Vector2.ZERO
var mouse_captured := false
var touch_seen := false
var stride_phase := 0.0
var stride_weight := 0.0
var view_pitch := 0.0
var camera_roll := 0.0
var workwear := Workwear.new()
var equipment := EquipmentPreview.new()
var focused_door: AnimatableBody3D
var footstep := AudioStreamPlayer.new()
var footstep_distance := 0.0
var use_queued := false
var reverb := AudioEffectReverb.new()

func _ready() -> void:
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.32
	capsule.height = 1.75
	var collision := CollisionShape3D.new()
	collision.shape = capsule
	collision.position.y = 0.875
	add_child(collision)
	camera.position.y = EYE_HEIGHT
	camera.fov = BASE_FOV
	camera.near = 0.055
	camera.current = true
	add_child(camera)
	floor_snap_length = 0.35
	add_child(workwear)
	add_child(equipment)
	equipment.setup(workwear.skeleton.get_node("hand_R_visual") as Node3D, camera)
	footstep.volume_db = -13
	var bus_index := AudioServer.get_bus_index("Footsteps")
	if bus_index < 0:
		AudioServer.add_bus()
		bus_index = AudioServer.bus_count - 1
		AudioServer.set_bus_name(bus_index, "Footsteps")
		AudioServer.add_bus_effect(bus_index, reverb)
	else:
		reverb = AudioServer.get_bus_effect(bus_index, 0) as AudioEffectReverb
	reverb.room_size = 0.53
	reverb.damping = 0.54
	reverb.wet = 0.0
	footstep.bus = "Footsteps"
	add_child(footstep)

func _physics_process(delta: float) -> void:
	var keyboard := Vector2(
		float(Input.is_physical_key_pressed(KEY_D)) - float(Input.is_physical_key_pressed(KEY_A)),
		float(Input.is_physical_key_pressed(KEY_S)) - float(Input.is_physical_key_pressed(KEY_W))
	)
	var touch_strength := stick_offset.length() / STICK_RADIUS
	var touch_move := stick_offset.normalized() * smoothstep(0.09, 1.0, touch_strength)
	var movement := (keyboard + touch_move).limit_length()
	var direction := transform.basis * Vector3(movement.x, 0.0, movement.y)
	velocity.x = move_toward(velocity.x, direction.x * SPEED, 20.0 * delta)
	velocity.z = move_toward(velocity.z, direction.z * SPEED, 20.0 * delta)
	if not is_on_floor():
		velocity.y -= 19.0 * delta
	move_and_slide()
	update_camera(delta)
	update_door_focus()
	if use_queued:
		use_queued = false
		if is_instance_valid(focused_door):
			focused_door.toggle(self)
			workwear.reach_for(focused_door.handle)
	play_steps(delta)
	update_foot_grounding()
	workwear.pose(delta, stride_phase, stride_weight)

func update_camera(delta: float) -> void:
	var travel := get_real_velocity()
	var speed := Vector2(travel.x, travel.z).length()
	var blend := 1.0 - exp(-12.0 * delta)
	var gait := clampf(speed / SPEED, 0.0, 1.0) if is_on_floor() else 0.0
	stride_weight = lerpf(stride_weight, gait, blend)
	stride_phase = fmod(stride_phase + speed * delta * 1.75, TAU)

	var local_speed := global_basis.inverse() * travel
	var side_sway := sin(stride_phase) * 0.032 * stride_weight
	var step_bob := (0.5 - 0.5 * cos(stride_phase * 2.0)) * 0.064 * stride_weight
	var rise := clampf(travel.y * 0.025, -0.045, 0.055)
	camera.position = camera.position.lerp(Vector3(side_sway, EYE_HEIGHT + step_bob - rise, 0), blend)
	camera_roll = lerpf(camera_roll, -local_speed.x * 0.004 + side_sway * 0.13, blend)
	camera.rotation = Vector3(view_pitch, 0.0, camera_roll)
	camera.fov = lerpf(camera.fov, BASE_FOV + 2.5 * stride_weight, blend)
	reverb.wet = lerpf(reverb.wet, 0.28 if global_position.y < -1.7 else 0.0, blend)

func update_door_focus() -> void:
	var start := camera.global_position
	var end := start - camera.global_basis.z * 2.3
	var ray := PhysicsRayQueryParameters3D.create(start, end, 1, [get_rid()])
	var hit := get_world_3d().direct_space_state.intersect_ray(ray)
	focused_door = null
	if not hit.is_empty() and hit.collider.is_in_group("interactive_door"):
		focused_door = hit.collider

func equipment_button_center() -> Vector2:
	var screen := get_viewport().get_visible_rect().size
	return Vector2(screen.x - 64.0, screen.y * 0.5)

func toggle_equipment_preview() -> void:
	equipment.set_inspecting(not equipment.inspecting)

func interaction_rect() -> Rect2:
	var screen := get_viewport().get_visible_rect().size
	return Rect2(Vector2(screen.x - 170.0, screen.y - 130.0), Vector2(145.0, 56.0))

func update_foot_grounding() -> void:
	if not is_on_floor():
		workwear.sole_adjustments = Vector2.ZERO
		return
	for i in range(2):
		var side := -1.0 if i == 0 else 1.0
		var foot_z := -0.07 + sin(stride_phase + i * PI) * 0.23 * stride_weight
		var foot := global_transform * Vector3(side * 0.118, 0.0, foot_z)
		var query := PhysicsRayQueryParameters3D.create(foot + Vector3.UP * 0.35,
			foot - Vector3.UP * 0.34, 1, [get_rid()])
		var result := get_world_3d().direct_space_state.intersect_ray(query)
		workwear.sole_adjustments[i] = 0.0 if result.is_empty() else clampf(result.position.y - foot.y, -0.09, 0.13)

func play_steps(delta: float) -> void:
	var real_speed := Vector2(get_real_velocity().x, get_real_velocity().z).length()
	if not is_on_floor() or real_speed < 0.45:
		footstep_distance = 0.52
		return
	footstep_distance += real_speed * delta
	if footstep_distance < PI / 1.75:
		return
	footstep_distance = 0.0
	var ray := PhysicsRayQueryParameters3D.create(global_position + Vector3.UP * 0.2,
		global_position - Vector3.UP * 0.45, 1, [get_rid()])
	var floor_hit := get_world_3d().direct_space_state.intersect_ray(ray)
	var floor_type: String = "concrete"
	if not floor_hit.is_empty():
		floor_type = floor_hit.collider.get_meta("surface_sound", "concrete")
	footstep.stream = FOOTSTEPS.get(floor_type, FOOTSTEPS.concrete)
	footstep.pitch_scale = randf_range(0.88, 1.12)
	if DisplayServer.get_name() != "headless":
		footstep.play()

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		move_finger = -1
		look_finger = -1
		stick_offset = Vector2.ZERO
		mouse_captured = false
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		touch_seen = true
		if event.pressed:
			if event.position.distance_to(equipment_button_center()) <= 34.0:
				toggle_equipment_preview()
				get_viewport().set_input_as_handled()
				return
			if is_instance_valid(focused_door) and interaction_rect().has_point(event.position):
				use_queued = true
				return
			if event.position.x < get_viewport().get_visible_rect().size.x * 0.5:
				if move_finger == -1:
					move_finger = event.index
					stick_origin = event.position
					stick_offset = Vector2.ZERO
			elif look_finger == -1:
				look_finger = event.index
		else:
			if event.index == move_finger:
				move_finger = -1
				stick_offset = Vector2.ZERO
			if event.index == look_finger:
				look_finger = -1
	elif event is InputEventScreenDrag:
		if event.index == move_finger:
			stick_offset = (event.position - stick_origin).limit_length(STICK_RADIUS)
		elif event.index == look_finger:
			look(event.relative)
	elif event is InputEventKey and event.physical_keycode == KEY_I and event.pressed and not event.echo:
		toggle_equipment_preview()
	elif event is InputEventKey and event.physical_keycode == KEY_E and event.pressed and not event.echo:
		use_queued = true
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if not mouse_captured and event.position.distance_to(equipment_button_center()) <= 34.0:
			toggle_equipment_preview()
			get_viewport().set_input_as_handled()
			return
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		mouse_captured = true
	elif event is InputEventMouseMotion and mouse_captured:
		look(event.relative)
	elif event.is_action_pressed("ui_cancel") and mouse_captured:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		mouse_captured = false

func look(relative: Vector2) -> void:
	rotate_y(-relative.x * SENSITIVITY)
	view_pitch = clampf(view_pitch - relative.y * SENSITIVITY, -1.45, 1.45)
