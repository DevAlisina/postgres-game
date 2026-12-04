extends SceneTree
const Player = preload("res://game/player.gd")
const HUD = preload("res://game/hud.gd")
func _initialize() -> void:
	call_deferred("verify")
func verify() -> void:
	var p := Player.new()
	root.add_child(p)
	p.set_physics_process(false)
	var hud := HUD.new()
	hud.player = p
	root.add_child(hud)
	await process_frame
	assert(p.equipment.art != null)
	assert(p.equipment.get_parent() == p.workwear.skeleton.get_node("hand_R_visual"))
	assert(not p.equipment.inspecting)
	var touch := InputEventScreenTouch.new()
	touch.index = 2
	touch.position = p.equipment_button_center()
	touch.pressed = true
	p._input(touch)
	assert(p.equipment.inspecting)
	assert(p.equipment.get_parent() == p.camera)
	assert(p.look_finger == -1)
	assert(p.move_finger == -1)
	var angle: float = p.equipment.inspection_angle
	p.equipment._process(0.2)
	assert(p.equipment.inspection_angle > angle)
	p._input(touch)
	assert(not p.equipment.inspecting)
	assert(p.equipment.get_parent() == p.workwear.skeleton.get_node("hand_R_visual"))
	print("PASS: asset, bone attachment, inspection display, touch without camera drag")
	quit()
