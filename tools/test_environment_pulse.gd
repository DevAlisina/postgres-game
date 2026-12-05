extends SceneTree

const Pulse = preload("res://game/equipment/environment_pulse.gd")

func _initialize() -> void:
	call_deferred("verify")

func verify() -> void:
	var level := Node3D.new()
	root.add_child(level)
	var view := Camera3D.new()
	level.add_child(view)
	var pulse := Pulse.new()
	level.add_child(pulse)
	var wall := StaticBody3D.new()
	var collider := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(4, 4, 0.5)
	collider.shape = shape
	wall.add_child(collider)
	level.add_child(wall)
	wall.position = Vector3(0, 0, -4)
	var excluded := StaticBody3D.new()
	level.add_child(excluded)
	await physics_frame
	await physics_frame
	var pooled_nodes := pulse.get_children()
	pulse.trigger(Vector3(1, 0, 0), view, excluded.get_rid())
	assert(pulse.last_contact.get("collider") == wall)
	assert(pulse.source_flash.visible and pulse.surface_flash.visible)
	assert(pulse.source_flash.global_position.is_equal_approx(Vector3(1, 0, 0)))
	pulse.advance(0.2)
	assert(not pulse.source_flash.visible and not pulse.surface_flash.visible)
	view.rotation.y = PI
	pulse.trigger(Vector3.ZERO, view, excluded.get_rid())
	assert(pulse.last_contact.is_empty())
	assert(pulse.source_flash.visible and not pulse.surface_flash.visible)
	assert(pulse.get_children() == pooled_nodes)
	pulse.clear()
	assert(not pulse.source_flash.visible and pulse.last_contact.is_empty())
	print("PASS: environmental contact, flash lifetime, miss, reuse and clear")
	quit()
