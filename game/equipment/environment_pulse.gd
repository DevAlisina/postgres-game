extends Node3D
## Virtual ballistic raycast with muzzle flash, tracer and surface sparks.
## Rendering and the instantaneous environment query remain separate.
const Flash = preload("res://game/equipment/preview_flash.gd")
const REACH := 60.0
var source_flash := Flash.new()
var surface_flash := Flash.new()
var last_contact: Dictionary = {}

func _ready() -> void:
	add_child(source_flash)
	add_child(surface_flash)
	source_flash.top_level = true
	surface_flash.top_level = true

func trigger(source: Vector3, view: Camera3D, excluded: RID) -> void:
	var start := view.global_position
	var aim_end := start - view.global_basis.z * REACH
	var query := PhysicsRayQueryParameters3D.create(start, aim_end, 1, [excluded])
	last_contact = get_world_3d().direct_space_state.intersect_ray(query)

	var target_point := aim_end if last_contact.is_empty() else last_contact.position
	var shot_dir := (target_point - source).normalized()
	if shot_dir.is_zero_approx():
		shot_dir = -view.global_basis.z
	var tracer_len := minf(source.distance_to(target_point), REACH)

	# Brief ~42 ms warm muzzle flash + tracer streak.
	source_flash.show_pulse(source, Color(1.0, 0.72, 0.28), 0.16, 0.042,
		Flash.Mode.MUZZLE, shot_dir, tracer_len)

	surface_flash.clear()
	if not last_contact.is_empty():
		var hit_normal: Vector3 = last_contact.normal
		var spark_dir := (-shot_dir).reflect(hit_normal).lerp(hit_normal, 0.45).normalized()
		surface_flash.show_pulse(last_contact.position + hit_normal * 0.02,
			Color(1.0, 0.85, 0.45), 0.12, 0.15, Flash.Mode.SPARKS, spark_dir)

func advance(delta: float) -> void:
	source_flash.advance(delta)
	surface_flash.advance(delta)

func clear() -> void:
	source_flash.clear()
	surface_flash.clear()
	last_contact.clear()