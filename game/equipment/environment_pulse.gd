extends Node3D
## Virtual ballistic raycast with muzzle flash, tracer and surface sparks.
## Rendering and the instantaneous environment query remain separate.
const Flash = preload("res://game/equipment/preview_flash.gd")
const Audio = preload("res://game/audio/arena_audio.gd")
const REACH := 60.0
const METAL_IMPACT = preload("res://game/audio/impact-metal.wav")
const GRIT_IMPACT = preload("res://game/audio/impact-grit.wav")
var impact_voices: Array[AudioStreamPlayer3D] = []
var marks: Array[MeshInstance3D] = []
var mark_cursor := 0
var next_impact := 0
var source_flash := Flash.new()
var surface_flash := Flash.new()
var contact_pool: Array[Node3D] = []
var contact_cursor := 0
var last_contact: Dictionary = {}

func _ready() -> void:
	var disc := CylinderMesh.new()
	disc.top_radius = 0.035
	disc.bottom_radius = 0.035
	disc.height = 0.001
	disc.radial_segments = 8
	var ink := StandardMaterial3D.new()
	ink.albedo_color = Color("#342f30")
	disc.material = ink
	for i in range(36):
		var mark := MeshInstance3D.new()
		mark.mesh = disc
		add_child(mark)
		mark.top_level = true
		mark.hide()
		marks.append(mark)
	Audio.ensure_buses()
	for i in range(4):
		var voice := AudioStreamPlayer3D.new()
		voice.volume_db = -13
		add_child(voice)
		voice.top_level = true
		impact_voices.append(voice)
	add_child(source_flash)
	for i in range(4):
		var effect := surface_flash if i == 0 else Flash.new()
		add_child(effect)
		effect.top_level = true
		contact_pool.append(effect)
	source_flash.top_level = true
	surface_flash.top_level = true

func trigger(source: Vector3, view: Camera3D, excluded: RID, spread_pixels := 0.0, weapon := 0) -> void:
	var start := view.global_position
	var offset := Vector2.RIGHT.rotated(randf() * TAU) * sqrt(randf()) * spread_pixels
	var screen_center := view.get_viewport().get_visible_rect().get_center()
	var aim_end := start + view.project_ray_normal(screen_center + offset) * REACH
	var query := PhysicsRayQueryParameters3D.create(start, aim_end, 5, [excluded])
	last_contact = get_world_3d().direct_space_state.intersect_ray(query)

	var target_point: Vector3 = aim_end if last_contact.is_empty() else last_contact.position
	# Resolve cover between the prop and the point under the reticle.
	query.from = source
	query.to = target_point
	query.hit_from_inside = true
	var obstruction := get_world_3d().direct_space_state.intersect_ray(query)
	if not obstruction.is_empty():
		last_contact = obstruction
		target_point = obstruction.position
	var shot_dir := source.direction_to(target_point)
	if DisplayServer.get_name() != "headless": Audio.play_at(self,source,Audio.shot(weapon),-12,30)
	source_flash.show_pulse(source, [Color("#ffc373"),Color("#ffad58"),Color("#ffe2a0")][clampi(weapon,0,14) / 5], 0.115 + 0.009 * (weapon % 5), 0.045,
		Flash.Mode.MUZZLE, shot_dir)

	if not last_contact.is_empty():
		var metal: bool = last_contact.collider.get_meta("surface_sound", "") == "metal"
		var voice := impact_voices[next_impact]
		next_impact = (next_impact + 1) % impact_voices.size()
		voice.global_position = last_contact.position
		voice.stream = METAL_IMPACT if metal else GRIT_IMPACT
		voice.bus = Audio.spatial_bus(self,last_contact.position)
		voice.pitch_scale = randf_range(0.92, 1.08)
		voice.play()
		var hit_normal: Vector3 = last_contact.normal
		if hit_normal.length_squared() > 0.5 and last_contact.collider is StaticBody3D:
			var mark := marks[mark_cursor]
			mark_cursor = (mark_cursor + 1) % marks.size()
			mark.global_transform = Transform3D(Basis(Quaternion(Vector3.UP, hit_normal.normalized())), target_point + hit_normal * 0.003)
			mark.show()
		var spark_dir := (-shot_dir).reflect(hit_normal).lerp(hit_normal, 0.45).normalized()
		surface_flash = contact_pool[contact_cursor]
		contact_cursor = (contact_cursor + 1) % contact_pool.size()
		surface_flash.show_pulse(last_contact.position + hit_normal * 0.02,
			Color(1.0, 0.85, 0.45) if metal else Color(0.52, 0.45, 0.38), 0.12 if metal else 0.055, 0.15, Flash.Mode.SPARKS, spark_dir)

func advance(delta: float) -> void:
	source_flash.advance(delta)
	for effect in contact_pool: effect.advance(delta)

func clear() -> void:
	source_flash.clear()
	for effect in contact_pool: effect.clear()
	last_contact.clear()