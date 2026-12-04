extends Node3D
## Non-damaging virtual interaction with the level geometry.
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
	source_flash.show_pulse(source, Color(0.4, 0.9, 1.0), 0.11, 0.09)
	var start := view.global_position
	var query := PhysicsRayQueryParameters3D.create(start, start - view.global_basis.z * REACH, 1, [excluded])
	last_contact = get_world_3d().direct_space_state.intersect_ray(query)
	surface_flash.clear()
	if not last_contact.is_empty():
		surface_flash.show_pulse(last_contact.position + last_contact.normal * 0.025,
			Color(0.65, 0.9, 1.0), 0.09, 0.16)

func advance(delta: float) -> void:
	source_flash.advance(delta)
	surface_flash.advance(delta)

func clear() -> void:
	source_flash.clear()
	surface_flash.clear()
	last_contact.clear()
