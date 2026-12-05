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
	assert(is_instance_valid(p.equipment.effect_marker))
	assert(p.avatar.carry_pose.arm_ik.setting_count == 2)
	p.set_character_quality(0)
	assert(p.avatar.quality == 0)
	assert(p.equipment.get_parent() == p.avatar.equipment_anchor)
	assert(p.avatar.carry_pose.arm_ik.setting_count == 2)
	assert(p.equipment.get_parent() == p.avatar.equipment_anchor)
	assert(not p.equipment.inspecting)
	var touch := InputEventScreenTouch.new()
	touch.index = 2
	touch.position = p.equipment_button_center()
	touch.pressed = true
	p._input(touch)
	assert(not p.equipment.inspecting, "The removed touch button must not open inspection")
	p.reset_controls()
	var inspect_key := InputEventKey.new()
	inspect_key.physical_keycode = KEY_I
	inspect_key.pressed = true
	p._input(inspect_key)
	assert(p.equipment.inspecting)
	assert(p.equipment.get_parent() == p.camera)
	assert(p.look_finger == -1)
	assert(p.move_finger == -1)
	var angle: float = p.equipment.inspection_angle
	p.equipment._process(0.2)
	assert(p.equipment.inspection_angle > angle)
	p._input(inspect_key)
	assert(not p.equipment.inspecting)
	assert(p.equipment.get_parent() == p.avatar.equipment_anchor)
	touch.position = p.fire_button_center()
	p._input(touch)
	assert(p.avatar.preview_time == 0.0 and p.look_finger == -1)
	var initial := p.avatar.equipment_anchor.transform
	# Advance past ready rise (0.14 s) so the first shot fires and recoils.
	for step in range(10):
		p.avatar.pose(0.02, Vector3.ZERO, true, false)
	assert(p.environment_pulse.source_flash.visible)
	assert(not p.avatar.equipment_anchor.transform.is_equal_approx(initial))
	await p.avatar.carry_pose.modification_processed
	for i in range(2):
		assert(p.avatar.carry_pose.arm_ik.endpoint_error(i) < 0.001)
	# Release trigger and let ready hold + spring settle back to carry pose.
	touch.pressed = false
	touch.position = Vector2.ZERO
	p._input(touch)
	assert(not p.avatar.fire_preview_held)
	for step in range(45):
		p.avatar.pose(0.02, Vector3.ZERO, true, false)
	assert(p.avatar.preview_time < 0.0 and p.avatar.equipment_anchor.transform.is_equal_approx(initial))
	p.toggle_equipment_preview()
	assert(not p.environment_pulse.source_flash.visible)
	print("PASS: asset, bone attachment, inspection keyboard mechanism, removed touch button, preview flash and clear")
	quit()