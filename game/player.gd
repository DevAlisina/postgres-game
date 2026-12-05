extends CharacterBody3D

const WALK_SPEED := 1.65
const RUN_SPEED := 3.60
const RUN_ENTER := 0.88
const RUN_EXIT := 0.73
const RUN_FORWARD_CONE := 0.75
const SENSITIVITY := 0.003
const STICK_RADIUS := 86.0
const ACTION_RADIUS := 40.0
# V08 iris centers: source Y=7.008, Z=0.411 at 1.78 m model scale.
# A small forward clearance keeps the first-person near plane out of clothing.
const EYE_HEIGHT := 1.624
const EYE_FORWARD := 0.145
const BASE_FOV := 110.0 # horizontal, independent of mobile screen aspect
const CAMERA_RECOIL_STIFFNESS := 105.0
const CAMERA_RECOIL_DAMPING := 16.0
const FOOTSTEPS := {
	"asphalt": preload("res://game/audio/asphalt.wav"),
	"concrete": preload("res://game/audio/concrete.wav"),
	"grass": preload("res://game/audio/grass.wav"),
	"metal": preload("res://game/audio/metal.wav"),
}
const Explorer = preload("res://game/character/explorer.gd")
const EquipmentPreview = preload("res://game/equipment/equipment_preview.gd")
const EnvironmentPulse = preload("res://game/equipment/environment_pulse.gd")

const ControlLayout = preload("res://game/ui/control_layout.gd")
var control_layout := ControlLayout.new()
var editing_controls := false
var loadout := [0, 10]
var active_slot := 0
var catalog_slot := 0
var slot_ammo := [Vector2i(34,4), Vector2i(16,4)]
var auto_open_doors := false
var nearby_doors := {}
var preview_visual: Node3D
const ThrowPreview = preload("res://game/ui/throw_preview.gd")
var camera := Camera3D.new()
var move_finger := -1
var look_finger := -1
var death_time := 0.0
var blind := 0.0
var reduced_flash := false
var smoke_cover := 0.0
var reload_sound_phase := 0
var last_audio_impairment := 0.0
const Audio = preload("res://game/audio/arena_audio.gd")
var throwable := 0
var throw_stock := [2, 2, 2]
var throw_menu := false
var throw_aim := false
var throw_prop: Node3D
var throw_preview_left := 0.0
var throw_path := PackedVector3Array()
var health := 100
var arena: Node
var shot_glow := 0.0
var damage_flash := 0.0
var menu_open := false
var catalog_open := false
var catalog_group := 0
var catalog_mouse := false
var jump_requested := false
var fire_finger := -1
var fire_mouse_held := false
var stick_origin := Vector2.ZERO
var stick_offset := Vector2.ZERO
var mouse_captured := false
var touch_seen := false
var stride_phase := 0.0
var stride_weight := 0.0
var view_pitch := 0.0
var camera_roll := 0.0
var recoil_angles := Vector3.ZERO
var recoil_angles_vel := Vector3.ZERO
var recoil_fov := 0.0
var avatar := Explorer.new()
var equipment := EquipmentPreview.new()
var environment_pulse := EnvironmentPulse.new()
var sprinting := false
var sprint_weight := 0.0
var focused_door: AnimatableBody3D
var footstep := AudioStreamPlayer.new()
var footstep_distance := 0.0
var use_queued := false
var reverb := AudioEffectReverb.new()

func _ready() -> void:
	control_layout.load_saved()
	collision_layer = 4
	collision_mask = 1
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.32
	capsule.height = 1.75
	var collision := CollisionShape3D.new()
	collision.shape = capsule
	collision.position.y = 0.875
	add_child(collision)
	camera.position = Vector3(0, EYE_HEIGHT, -EYE_FORWARD)
	camera.keep_aspect = Camera3D.KEEP_WIDTH
	camera.fov = BASE_FOV
	camera.near = 0.055
	camera.current = true
	add_child(camera)
	floor_snap_length = 0.35
	add_child(avatar)
	add_child(equipment)
	equipment.setup(avatar.equipment_anchor, camera)
	add_child(environment_pulse)
	avatar.preview_pulse.connect(_on_preview_pulse)
	Audio.ensure_buses()
	Audio.impairment(0)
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
	AudioServer.set_bus_send(bus_index,Audio.WORLD_BUS)
	footstep.bus = "Footsteps"
	add_child(footstep)

func _physics_process(delta: float) -> void:
	if is_instance_valid(arena) and arena.round_phase == "results": return
	blind = maxf(0,blind-delta)
	if health <= 0: blind = 0
	var impairment := flash_strength()
	if not is_equal_approx(impairment,last_audio_impairment):
		Audio.impairment(impairment)
		last_audio_impairment = impairment
	death_time = death_time+delta if health <= 0 else 0.0
	avatar.visible = death_time < 0.85
	shot_glow = maxf(0.0, shot_glow - delta * 13.0)
	damage_flash = maxf(0.0, damage_flash - delta * 1.65)
	var keyboard := Vector2(
		float(Input.is_physical_key_pressed(KEY_D)) - float(Input.is_physical_key_pressed(KEY_A)),
		float(Input.is_physical_key_pressed(KEY_S)) - float(Input.is_physical_key_pressed(KEY_W))
	)
	var touch_strength := stick_offset.length() / move_radius()
	var touch_move := stick_offset.normalized() * smoothstep(0.09, RUN_ENTER, touch_strength)
	var movement := (keyboard + touch_move).limit_length()
	sprinting = wants_sprint(stick_offset, keyboard, Input.is_physical_key_pressed(KEY_SHIFT))
	if menu_open or catalog_open or health <= 0 or (is_instance_valid(arena) and arena.round_phase == "results"):
		movement = Vector2.ZERO
		sprinting = false
		jump_requested = false
		avatar.fire_preview_held = false
	if is_instance_valid(arena) and arena.mode == "client":
		arena.client_input(movement, sprinting, avatar.fire_preview_held and not equipment.inspecting, jump_requested)
		if not arena.client_ready:
			movement = Vector2.ZERO
			jump_requested = false
	var direction := transform.basis * Vector3(movement.x, 0.0, movement.y)
	var max_speed := RUN_SPEED if sprinting else WALK_SPEED
	velocity.x = move_toward(velocity.x, direction.x * max_speed, 11.0 * delta)
	velocity.z = move_toward(velocity.z, direction.z * max_speed, 11.0 * delta)
	if jump_requested and is_on_floor():
		velocity.y = 6.2
	jump_requested = false
	if not is_on_floor():
		velocity.y -= 19.0 * delta
	move_and_slide()
	if is_instance_valid(arena):
		arena.confine_spawn(self, arena.local_spawn)
	update_camera(delta)
	update_door_focus()
	update_auto_doors()
	if use_queued:
		use_queued = false
		if is_instance_valid(focused_door):
			if is_instance_valid(arena):
				arena.use_door(focused_door)
			else:
				focused_door.toggle(self)
			avatar.reach_for(focused_door.handle)
	play_steps(delta)
	environment_pulse.advance(delta)
	avatar.pose(delta, global_basis.inverse() * get_real_velocity(), is_on_floor(), sprinting)
	equipment.pose_magazine(avatar.reload_left, avatar.reload_duration)
	var phase := Audio.reload_phase(avatar.reload_left,avatar.reload_duration,reload_sound_phase) if health > 0 else 0
	if phase > reload_sound_phase:
		Audio.play_at(self,equipment.global_position,Audio.gear_phase(avatar.weapon,phase),-14,16)
	reload_sound_phase = phase
	equipment.visible = death_time < 0.85 and (equipment.inspecting or not avatar.reaching)
	if is_instance_valid(throw_prop):
		throw_prop.visible = throw_aim and health > 0 and not menu_open and not catalog_open
		if throw_prop.visible:
			equipment.hide()
			throw_preview_left -= delta
			if throw_preview_left <= 0.0:
				throw_path = arena.preview_throw()
				throw_preview_left = 0.08
				if is_instance_valid(preview_visual): preview_visual.update_points(throw_path)
	if is_instance_valid(preview_visual):
		preview_visual.visible = throw_aim and health > 0 and not menu_open and not catalog_open and not throw_path.is_empty()
	if health <= 0:
		set_throw_aim(false)
		var fall := smoothstep(0,0.65,death_time)
		camera.position.y = lerpf(EYE_HEIGHT,0.28,fall)
		camera.rotation.z = fall*0.98

func _on_preview_pulse() -> void:
	if health > 0 and not catalog_open and not menu_open and not equipment.inspecting and not avatar.reaching:
		shot_glow = 1.0
		environment_pulse.trigger(equipment.visual_effect_position(), camera, get_rid(), avatar.spread_pixels(),avatar.weapon)
		if is_instance_valid(arena): arena.local_pulse(environment_pulse.last_contact)
		recoil_angles.x += deg_to_rad(0.26)
		recoil_angles_vel += Vector3(
			randf_range(0.22, 0.34),
			randf_range(-0.14, 0.14),
			randf_range(-0.18, 0.18)
		)
		recoil_fov = minf(recoil_fov + 0.55, 1.4)

func update_camera(delta: float) -> void:
	var travel := get_real_velocity()
	var speed := Vector2(travel.x, travel.z).length()
	var blend := 1.0 - exp(-12.0 * delta)
	var gait := clampf(speed / WALK_SPEED, 0.0, 1.0) if is_on_floor() else 0.0
	sprint_weight = lerpf(sprint_weight, clampf((speed-WALK_SPEED)/(RUN_SPEED-WALK_SPEED),0.0,1.0) if sprinting and is_on_floor() else 0.0,blend)
	stride_weight = lerpf(stride_weight, gait, blend)
	var step_length := lerpf(0.61, 0.98, sprint_weight)
	stride_phase = fmod(stride_phase + speed * delta * PI / step_length, TAU)

	var step := minf(delta, 0.033)
	var recoil_acc := -CAMERA_RECOIL_STIFFNESS * recoil_angles - CAMERA_RECOIL_DAMPING * recoil_angles_vel
	recoil_angles_vel += recoil_acc * step
	recoil_angles += recoil_angles_vel * step
	recoil_fov = lerpf(recoil_fov, 0.0, 1.0 - exp(-18.0 * delta))

	var local_speed := global_basis.inverse() * travel
	var side_sway := sin(stride_phase) * lerpf(0.006, 0.012, sprint_weight) * stride_weight
	var step_bob := (0.5 - 0.5 * cos(stride_phase * 2.0)) * lerpf(0.009, 0.021, sprint_weight) * stride_weight
	var rise := clampf(travel.y * 0.025, -0.045, 0.055)
	camera.position = camera.position.lerp(Vector3(side_sway, EYE_HEIGHT + step_bob - rise - 0.035 * sprint_weight, -EYE_FORWARD - 0.020 * sprint_weight), blend)
	camera_roll = lerpf(camera_roll, -local_speed.x * 0.004 + side_sway * 0.13, blend)
	var total_pitch := clampf(view_pitch + recoil_angles.x, -1.5, 1.5)
	camera.rotation = Vector3(total_pitch, recoil_angles.y, camera_roll + recoil_angles.z)
	camera.fov = lerpf(camera.fov, BASE_FOV + 3.0 * sprint_weight + recoil_fov, blend)
	reverb.wet = lerpf(reverb.wet, 0.28 if global_position.y < -1.7 else 0.0, blend)

func update_door_focus() -> void:
	var start := camera.global_position
	var end := start - camera.global_basis.z * 2.3
	var ray := PhysicsRayQueryParameters3D.create(start, end, 1, [get_rid()])
	var hit := get_world_3d().direct_space_state.intersect_ray(ray)
	focused_door = null
	if not hit.is_empty() and hit.collider.is_in_group("interactive_door"):
		focused_door = hit.collider

func update_auto_doors() -> void:
	if not auto_open_doors or menu_open or catalog_open or health <= 0 or not is_instance_valid(arena) or arena.round_phase == "results":
		nearby_doors.clear()
		return
	if not is_instance_valid(arena.district): return
	var inside := {}
	var selected: Node
	var distance := INF
	for id in arena.district.doors:
		var door: Node = arena.district.doors[id]
		var radius := 1.45 if nearby_doors.has(id) else 1.15
		if not arena.door_in_range(door,self,radius): continue
		inside[id] = true
		if not nearby_doors.has(id) and not door.opened:
			var d: float = global_position.distance_squared_to(door.global_position)
			if d < distance:
				selected = door
				distance = d
	nearby_doors = inside
	if is_instance_valid(selected):
		arena.open_door(selected)
		avatar.reach_for(selected.handle)

func equipment_button_center() -> Vector2:
	var screen := get_viewport().get_visible_rect().size
	return Vector2(screen.x - 54.0, screen.y * 0.28)

func control_rect(key: String) -> Rect2:
	return control_layout.rect(key,get_viewport().get_visible_rect().size)

func control_scale(key: String) -> float:
	return control_rect(key).size.x / control_layout.base_rect(key,get_viewport().get_visible_rect().size).size.x

func move_radius() -> float:
	return control_rect("move").size.x * .5

func fire_radius() -> float:
	return control_rect("fire").size.x * .5

func jump_radius() -> float:
	return control_rect("jump").size.x * .5

func fire_button_center() -> Vector2:
	return control_rect("fire").get_center()

func jump_center() -> Vector2:
	return control_rect("jump").get_center()

func weapon_slot(index: int = -1) -> Rect2:
	var rect := control_rect("weapon")
	if index < 0: return rect
	return Rect2(rect.position + Vector2(rect.size.x*.5*index,0),Vector2(rect.size.x*.5,rect.size.y))

func press_weapon_slot(index: int) -> void:
	set_throw_aim(false)
	if index != active_slot and is_instance_valid(arena):
		reset_controls()
		arena.activate_slot(index)

func weapon_slot_at(point: Vector2) -> int:
	for i in range(2):
		if weapon_slot(i).has_point(point): return i
	return -1

func ammo_for_slot(index: int) -> Vector2i:
	if index == active_slot: return Vector2i(avatar.rounds, avatar.mags)
	if is_instance_valid(arena) and arena.mode == "client": return slot_ammo[index]
	return get_meta("ammo_stash", {}).get(loadout[index], Vector2i(avatar.Gear.ITEMS[loadout[index]][1], avatar.MAX_MAGS))

func update_fire_preview_input() -> void:
	if is_instance_valid(arena) and not arena.combat_active(): return
	avatar.fire_preview_held = fire_finger != -1 or fire_mouse_held
	if avatar.fire_preview_held:
		avatar.play_fire_preview()

func toggle_equipment_preview() -> void:
	equipment.set_inspecting(not equipment.inspecting)
	if equipment.inspecting:
		environment_pulse.clear()
	avatar.carrying_equipment = not equipment.inspecting
	avatar.update_carry_pose()

func interaction_rect() -> Rect2:
	return control_rect("door")

func wants_sprint(offset: Vector2, keyboard: Vector2, shift: bool) -> bool:
	# Hysteresis keeps the mode from flickering at the outer ring.
	var threshold := RUN_EXIT if sprinting else RUN_ENTER
	var touch_run := offset.length() >= move_radius() * threshold and offset.normalized().y <= -RUN_FORWARD_CONE
	var keyboard_run := shift and keyboard.y < 0.0 and keyboard.normalized().y <= -RUN_FORWARD_CONE
	return (touch_run or keyboard_run) and (keyboard + offset / move_radius()).y < -0.1

func set_character_quality(quality: int) -> void:
	avatar.set_quality(quality)

func play_steps(delta: float) -> void:
	var real_speed := Vector2(get_real_velocity().x, get_real_velocity().z).length()
	if not is_on_floor() or real_speed < 0.45:
		footstep_distance = 0.0
		return
	footstep_distance += real_speed * delta
	if footstep_distance < lerpf(0.61, 0.98, sprint_weight):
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
		fire_finger = -1
		fire_mouse_held = false
		avatar.fire_preview_held = false
		move_finger = -1
		look_finger = -1
		stick_offset = Vector2.ZERO
		sprinting = false
		mouse_captured = false
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func _input(event: InputEvent) -> void:
	if editing_controls or menu_open or health <= 0 or (is_instance_valid(arena) and arena.round_phase == "results"): return
	if is_instance_valid(arena):
		var point := Vector2(-999,-999)
		if event is InputEventScreenTouch and event.pressed: point = event.position
		if event is InputEventMouseButton and event.pressed and not mouse_captured: point = event.position
		if event is InputEventMouseButton and event.pressed and mouse_captured and event.button_index == MOUSE_BUTTON_LEFT and throw_aim:
			release_throw()
			get_viewport().set_input_as_handled()
			return
		var key: int = event.physical_keycode if event is InputEventKey and event.pressed and not event.echo else 0
		if not catalog_open and control_rect("reload").has_point(point):
			request_reload()
			get_viewport().set_input_as_handled()
			return
		if catalog_open:
			if key == KEY_Q or catalog_box(0, 0).has_point(point):
				toggle_catalog()
				get_viewport().set_input_as_handled()
				return
			for i in range(2):
				if catalog_box(3, i).has_point(point): catalog_slot = i
			for i in range(3):
				if catalog_box(1, i).has_point(point): catalog_group = i
			for i in range(5):
				if catalog_box(2, i).has_point(point):
					arena.configure_slot(catalog_slot, catalog_group * 5 + i)
					toggle_catalog()
					break
			get_viewport().set_input_as_handled()
			return
		if key == KEY_Q or gear_button(0).has_point(point):
			toggle_catalog()
			get_viewport().set_input_as_handled()
			return
		if throw_menu and key == 0:
			for i in range(1, 3):
				if throw_box(i).has_point(point):
					var was_aiming := throw_aim
					set_throw_aim(false)
					throwable = (throwable+i)%3
					if was_aiming: set_throw_aim(true)
					throw_menu = false
					get_viewport().set_input_as_handled()
					return
		if key == KEY_T or throw_chevron().has_point(point):
			throw_menu = not throw_menu
			get_viewport().set_input_as_handled()
			return
		if key == KEY_G or throw_box(0).has_point(point):
			if throw_aim and key == KEY_G: release_throw()
			else: set_throw_aim(not throw_aim)
			throw_menu = false
			get_viewport().set_input_as_handled()
			return
		if throw_aim and fire_button_center().distance_to(point) <= fire_radius():
			release_throw()
			get_viewport().set_input_as_handled()
			return
	if event is InputEventScreenTouch:
		touch_seen = true
		if event.pressed:
			if event.position.distance_to(jump_center()) <= jump_radius():
				jump_requested = true
				return
			if weapon_slot_at(event.position) >= 0:
				press_weapon_slot(weapon_slot_at(event.position))
				return
			if event.position.distance_to(fire_button_center()) <= fire_radius():
				if fire_finger == -1:
					fire_finger = event.index
					update_fire_preview_input()
				get_viewport().set_input_as_handled()
				return
			if is_instance_valid(focused_door) and interaction_rect().has_point(event.position):
				use_queued = true
				return
			if (control_rect("move").has_point(event.position) if control_layout.values.has("move") else event.position.x < get_viewport().get_visible_rect().size.x * 0.5):
				if move_finger == -1:
					move_finger = event.index
					stick_origin = control_rect("move").get_center() if control_layout.values.has("move") else event.position
					stick_offset = Vector2.ZERO
			elif look_finger == -1:
				look_finger = event.index
		else:
			if event.index == fire_finger:
				fire_finger = -1
				update_fire_preview_input()
				get_viewport().set_input_as_handled()
				return
			if event.index == move_finger:
				move_finger = -1
				stick_offset = Vector2.ZERO
			if event.index == look_finger:
				look_finger = -1
	elif event is InputEventScreenDrag:
		if event.index == move_finger:
			stick_offset = (event.position - stick_origin).limit_length(move_radius())
		elif event.index == fire_finger or event.index == look_finger:
			# The captured action finger keeps firing until release, even outside the fixed button.
			look(event.relative)
			get_viewport().set_input_as_handled()
	elif event is InputEventKey and event.physical_keycode == KEY_E and event.pressed and not event.echo:
		use_queued = true
	elif event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_SPACE:
		jump_requested = true
	elif event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_R:
		request_reload()
	elif event is InputEventKey and event.physical_keycode == KEY_I and event.pressed and not event.echo:
		toggle_equipment_preview()
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if not event.pressed:
			fire_mouse_held = false
			update_fire_preview_input()
			return
		if not mouse_captured and is_instance_valid(focused_door) and interaction_rect().has_point(event.position):
			use_queued = true
			return
		if not mouse_captured and event.position.distance_to(jump_center()) <= jump_radius():
			jump_requested = true
			return
		if not mouse_captured and weapon_slot_at(event.position) >= 0:
			press_weapon_slot(weapon_slot_at(event.position))
			return
		if mouse_captured or event.position.distance_to(fire_button_center()) <= fire_radius():
			fire_mouse_held = true
			update_fire_preview_input()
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

func request_reload() -> void:
	if health <= 0 or (is_instance_valid(arena) and arena.round_phase == "results"): return
	if is_instance_valid(arena) and arena.mode == "client": arena.client_reload()
	else: avatar.start_reload()

func take_damage(amount: int) -> void:
	health = maxi(0, health - amount)
	damage_flash = 1.0
	if health == 0:
		if catalog_open: toggle_catalog()
		collision_layer = 0
		reset_controls()

func reset_controls() -> void:
	fire_finger = -1
	fire_mouse_held = false
	avatar.fire_preview_held = false
	move_finger = -1
	look_finger = -1
	stick_offset = Vector2.ZERO
	jump_requested = false
	use_queued = false

func gear_button(_i: int) -> Rect2:
	return control_rect("loadout")

func apply_flash(duration: float) -> void:
	if health > 0: blind = maxf(blind,duration)

func flash_strength() -> float:
	return smoothstep(0.0,2.8,blind)

func _exit_tree() -> void:
	Audio.impairment(0)

func toggle_catalog() -> void:
	catalog_open = not catalog_open
	if catalog_open:
		set_throw_aim(false)
		throw_menu = false
		catalog_slot = active_slot
		catalog_group = avatar.weapon / 5
		catalog_mouse = mouse_captured
		reset_controls()
		mouse_captured = false
	else:
		mouse_captured = catalog_mouse
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if mouse_captured else Input.MOUSE_MODE_VISIBLE

func catalog_box(kind: int, index: int) -> Rect2:
	var screen := get_viewport().get_visible_rect().size
	var width := minf(screen.x - 32.0, 540.0)
	var height := minf(screen.y - 24.0, 376.0)
	var origin := (screen - Vector2(width, height)) * 0.5
	var row_height := (height - 124.0) / 5.0
	match kind:
		3: return Rect2(origin + Vector2(12 + index*(width-24)/2, 43),Vector2((width-24)/2-4,32))
		0: return Rect2(origin + Vector2(width - 76, 8), Vector2(64, 30))
		1: return Rect2(origin + Vector2(12 + index * (width - 24) / 3, 80), Vector2((width - 24) / 3 - 4, 33))
		2: return Rect2(origin + Vector2(12, 119 + index * row_height), Vector2(width - 24, row_height - 4))
	return Rect2(origin, Vector2(width, height))

func throw_box(row: int) -> Rect2:
	var box := control_rect("throw")
	return Rect2(box.position + Vector2(0, row*(box.size.y+8*control_scale("throw"))*throw_direction()), box.size)

func throw_direction() -> float:
	return 1.0 if control_rect("throw").position.y < 144*control_scale("throw") else -1.0

func throw_chevron() -> Rect2:
	var box := throw_box(0)
	var size := 26*control_scale("throw")
	# Separate it from the two option rows, toward the right.
	return Rect2(box.position + Vector2(box.size.x-size*.25,-size*.2),Vector2(size,size))

func set_throw_aim(enabled: bool) -> void:
	throw_aim = enabled and throw_stock[throwable] > 0
	if is_instance_valid(throw_prop): throw_prop.queue_free()
	throw_prop = null
	throw_path.clear()
	if is_instance_valid(preview_visual): preview_visual.hide()
	throw_preview_left = 0.0
	if throw_aim:
		if not is_instance_valid(preview_visual):
			preview_visual = ThrowPreview.new()
			arena.add_child(preview_visual)
		reset_controls()
		avatar.reset_equipment_motion()
		var scene: PackedScene = arena.THROW_MODELS[throwable]
		throw_prop = scene.instantiate() as Node3D
		avatar.equipment_anchor.add_child(throw_prop)
		throw_prop.position = Vector3(-0.13,-0.065,-0.055)

func release_throw() -> void:
	arena.throw_item(throwable)
	set_throw_aim(false)
