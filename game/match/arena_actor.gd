extends CharacterBody3D
## Lightweight third-person arena participant. No first-person IK, camera or audio pools.
const MODEL = preload("res://game/character/explorer_low.glb")
var team := 0
var health := 100
var participant_id := 0
var bot := true
var model: Node3D
var animator: AnimationPlayer
var marker := Label3D.new()
var target_position := Vector3.ZERO
var target_yaw := 0.0
var replica := false
var path := PackedVector2Array()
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
var rounds := 30
var mags := 4
var reload_left := 0.0
var last_jump := 0
var last_reload := 0
var visual_position := Vector3.ZERO
var flash := 0.0
var indicator: MeshInstance3D

func _ready() -> void:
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
	model = MODEL.instantiate()
	model.scale = Vector3.ONE * (1.78 / 7.6796875)
	model.rotation.y = PI
	add_child(model)
	for mesh in model.find_children("*", "MeshInstance3D", true, false):
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	animator = model.find_child("AnimationPlayer", true, false) as AnimationPlayer
	for clip in ["Idle", "Walk", "Run"]:
		animator.get_animation(clip).loop_mode = Animation.LOOP_LINEAR
	animator.play("Idle")
	marker.text = "BLUE" if team == 0 else "RED"
	marker.modulate = Color("#68bcff") if team == 0 else Color("#ff777c")
	marker.position.y = 2.02
	marker.font_size = 24
	marker.pixel_size = 0.006
	marker.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	add_child(marker)
	var band := MeshInstance3D.new()
	var ring := TorusMesh.new()
	ring.inner_radius = 0.32
	ring.outer_radius = 0.40
	ring.rings = 16
	ring.ring_segments = 8
	var team_material := StandardMaterial3D.new()
	team_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	team_material.albedo_color = marker.modulate
	ring.material = team_material
	band.mesh = ring
	band.position.y = 0.07
	band.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(band)
	indicator = MeshInstance3D.new()
	var orb := SphereMesh.new()
	orb.radius = 0.085
	orb.height = 0.17
	orb.radial_segments = 8
	orb.rings = 4
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = marker.modulate
	orb.material = material
	indicator.mesh = orb
	indicator.position = Vector3(0.24, 1.30, -0.32)
	indicator.hide()
	add_child(indicator)
	target_position = position
	visual_position = position

func animate(delta: float) -> void:
	visible = health > 0
	collision_layer = 4 if health > 0 else 0
	var speed := Vector2(velocity.x, velocity.z).length()
	if replica:
		speed = Vector2(position.x - visual_position.x, position.z - visual_position.z).length() / maxf(delta, 0.001)
	visual_position = position
	var clip := "Idle" if speed < 0.15 else ("Run" if speed > 2.1 else "Walk")
	if animator.current_animation != clip:
		animator.play(clip, 0.15)
	animator.speed_scale = 1.0 if clip == "Idle" else clampf(speed / (2.8 if clip == "Run" else 1.22), 0.25, 1.8)
	flash = maxf(0, flash - delta)
	indicator.visible = flash > 0
