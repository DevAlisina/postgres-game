extends CharacterBody3D

const SPEED := 5.5
const SENSITIVITY := 0.003
const STICK_RADIUS := 62.0

var camera := Camera3D.new()
var move_finger := -1
var look_finger := -1
var stick_origin := Vector2.ZERO
var stick_offset := Vector2.ZERO
var mouse_captured := false
var touch_seen := false

func _ready() -> void:
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.32
	capsule.height = 1.75
	var collision := CollisionShape3D.new()
	collision.shape = capsule
	collision.position.y = 0.875
	add_child(collision)
	camera.position.y = 1.57
	camera.fov = 77.0
	camera.current = true
	add_child(camera)
	floor_snap_length = 0.35

func _physics_process(delta: float) -> void:
	var keyboard := Vector2(
		float(Input.is_physical_key_pressed(KEY_D)) - float(Input.is_physical_key_pressed(KEY_A)),
		float(Input.is_physical_key_pressed(KEY_S)) - float(Input.is_physical_key_pressed(KEY_W))
	)
	var movement := (keyboard + stick_offset / STICK_RADIUS).limit_length()
	var direction := transform.basis * Vector3(movement.x, 0.0, movement.y)
	velocity.x = move_toward(velocity.x, direction.x * SPEED, 25.0 * delta)
	velocity.z = move_toward(velocity.z, direction.z * SPEED, 25.0 * delta)
	if not is_on_floor():
		velocity.y -= 19.0 * delta
	move_and_slide()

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
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		mouse_captured = true
	elif event is InputEventMouseMotion and mouse_captured:
		look(event.relative)
	elif event.is_action_pressed("ui_cancel") and mouse_captured:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		mouse_captured = false

func look(relative: Vector2) -> void:
	rotate_y(-relative.x * SENSITIVITY)
	camera.rotation.x = clampf(camera.rotation.x - relative.y * SENSITIVITY, -1.45, 1.45)
