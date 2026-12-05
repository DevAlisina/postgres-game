extends SceneTree

func _initialize() -> void:
	call_deferred("verify")

func verify() -> void:
	var scene: Node3D = load("res://game/sector07/district.tscn").instantiate()
	root.add_child(scene)
	var arena: Node = scene.arena
	assert(arena.actors.size() == 10)
	assert(arena.counts == [5,5])
	var solo_rows: Array = arena.human_team_roster()
	assert(solo_rows.size()==1 and solo_rows[0].number==1 and solo_rows[0].hp==100)
	var ally: Node = arena.add_actor(420,arena.local_team,false,arena.spawn_position(arena.local_team,7))
	arena.set_participant_profile(420,arena.local_team,"Ally")
	var opponent: Node = arena.add_actor(110,1-arena.local_team,false,arena.spawn_position(1-arena.local_team,7))
	assert(arena.participant_number(420)==2 and arena.participant_number(110)==3)
	assert(ally.marker.text=="2" and opponent.marker.text=="3")
	ally.health = 0
	ally.animate(.1)
	assert(not ally.marker.visible and not ally.marker_background.visible)
	var rows: Array = arena.human_team_roster()
	assert(rows.size()==2 and rows[1].name=="Ally" and rows[1].hp==0)
	ally.health = 100
	ally.animate(.1)
	assert(ally.marker.visible and ally.marker_background.visible and ally.marker.text=="2")
	ally.rounds = 1
	ally.action_left = 0
	ally.action = true
	arena.remote_step(ally,0.016)
	assert(ally.rounds == 0 and ally.reload_left > 0)
	var remote_reserve: int = ally.mags
	assert(arena.switch_slot(ally,1))
	arena.switch_after.clear()
	assert(arena.switch_slot(ally,0))
	assert(ally.rounds == 0 and ally.reload_left == 0 and ally.mags == remote_reserve)
	arena.remove_actor(420)
	var next: Node = arena.add_actor(208,arena.local_team,false,arena.spawn_position(arena.local_team,7))
	assert(next.marker.text=="4" and arena.participant_number(110)==3)
	arena.remove_actor(208)
	arena.remove_actor(110)
	assert(arena.human_team_roster().size()==1)
	var first: Node = arena.actors.values()[0]
	assert(first.marker.text=="B1" and first.marker_background.mesh is QuadMesh)
	var origin: Vector3 = first.position
	for unit in arena.actors.values():
		assert(not arena.grid.is_point_solid(arena.nearest_cell(unit.position)))
	assert(arena.grid.get_point_path(Vector2i(0,20),Vector2i(0,-20)).size() > 20)
	for i in range(180):
		await physics_frame
	assert(first.position.distance_to(origin) > 0.8, "NPC must actually move")
	assert(first.avatar.third_person and first.avatar.quality == 0)
	assert(first.avatar.skeleton.get_bone_count() == 52)
	assert(first.avatar.head_mesh.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
	assert(first.avatar.carry_pose.arm_ik.setting_count == 2)
	assert(first.equipment.get_parent() == first.avatar.equipment_anchor)
	var second: Node = arena.actors.values()[1]
	assert(first.equipment.shared_body == second.equipment.shared_body)
	assert(first.equipment.shared_body.get_surface_count() == 1)
	assert(first.equipment.shared_accessory.get_surface_count() == 1)
	var visual_triangles: int = (first.equipment.shared_body.surface_get_array_index_len(0) + first.equipment.shared_accessory.surface_get_array_index_len(0)) / 3
	assert(visual_triangles > 2000 and visual_triangles < 5000)
	first.avatar.pose(0.1, Vector3(0, 0, 1.0), true, false)
	assert(first.avatar.active_clip == "Walk" and first.avatar.playback_rate < 0.0)
	first.avatar.pose(0.1, Vector3(0, 0, -3.0), true, true)
	assert(first.avatar.active_clip == "Run")
	first.avatar.pose(0.1, Vector3.UP, false, false)
	assert(first.avatar.jump_weight > 0.0)
	first.note_pulse()
	first.animate(0.016)
	assert(first.avatar.ready_weight > 0.0 and first.indicator.visible)
	first.reload_duration = 2.4
	first.reload_left = 1.2
	first.animate(0.016)
	assert(first.equipment.magazine.position.y < first.equipment.magazine_rest.y)
	first.avatar.reach_for(null)
	first.animate(0.016)
	assert(first.avatar.active_clip == "Reach" and not first.equipment.visible)
	arena.set_counts(12,12)
	assert(arena.actors.size() == 24)
	for i in range(25): await physics_frame
	assert(scene.player.fire_button_center().x > root.get_visible_rect().size.x * 0.5)
	assert(scene.player.jump_center().y > scene.player.fire_button_center().y)
	# Two independent touch fingers: fixed fire button, dragging still looks
	# and the release outside its hit area ends the held action.
	var player: CharacterBody3D = scene.player
	var move_touch := InputEventScreenTouch.new()
	move_touch.index = 0
	move_touch.position = Vector2(150, 320)
	move_touch.pressed = true
	player._input(move_touch)
	var touch := InputEventScreenTouch.new()
	touch.index = 1
	var fixed: Vector2 = player.fire_button_center()
	touch.position = fixed
	touch.pressed = true
	player._input(touch)
	var drag := InputEventScreenDrag.new()
	drag.index = 1
	drag.position = fixed + Vector2(-90, -60)
	drag.relative = Vector2(-90, -60)
	var yaw: float = player.rotation.y
	player._input(drag)
	assert(player.rotation.y != yaw and player.fire_finger == 1 and player.avatar.fire_preview_held)
	assert(player.move_finger == 0 and player.fire_button_center() == fixed)
	touch.pressed = false
	touch.position = drag.position
	player._input(touch)
	assert(player.fire_finger == -1 and not player.avatar.fire_preview_held)
	assert(player.move_finger == 0)
	player.reset_controls()
	assert(player.STICK_RADIUS == 86.0)
	arena.set_counts(0,0)
	assert(arena.actors.is_empty())
	assert(arena.assign_slot(player,1,11))
	assert(player.loadout == [0,11] and player.active_slot == 0)
	player.avatar.rounds = 0
	assert(arena.switch_slot(player,1) and player.avatar.weapon == 11)
	arena.switch_after.clear()
	player.press_weapon_slot(0)
	assert(player.active_slot == 0 and player.avatar.rounds == 0 and player.avatar.reload_left == 0)
	player.press_weapon_slot(0)
	assert(player.avatar.reload_left == 0)
	var reload_touch := InputEventScreenTouch.new()
	reload_touch.pressed = true
	reload_touch.position = player.control_rect("reload").get_center()
	player._input(reload_touch)
	assert(player.avatar.reload_left > 0)
	var reserve: int = player.avatar.mags
	arena.switch_after.clear()
	assert(arena.switch_slot(player,1))
	arena.switch_after.clear()
	assert(arena.switch_slot(player,0))
	assert(player.avatar.reload_left == 0 and player.avatar.rounds == 0 and player.avatar.mags == reserve)
	player.avatar.rounds = 1
	player.avatar.trigger_shot()
	assert(player.avatar.rounds == 0 and player.avatar.reload_left > 0)
	player.avatar.reload_left = 0
	player.avatar.rounds = player.avatar.CAPACITY
	assert(player.weapon_slot(0).end.x == player.weapon_slot(1).position.x)
	player.set_throw_aim(true)
	for i in range(8): await physics_frame
	assert(is_instance_valid(player.preview_visual) and player.preview_visual.visible)
	assert(not player.throw_path.is_empty() and player.preview_visual.endpoint.visible)
	assert(player.preview_visual.endpoint.position.is_equal_approx(player.throw_path[-1]+Vector3.UP*.035))
	player.set_throw_aim(false)
	assert(not player.preview_visual.visible)
	arena.set_counts(2,3)
	assert(arena.actors.size() == 5)
	arena.damage(scene.player, 20, 1)
	assert(scene.player.health == 80 and scene.player.damage_flash == 1.0)
	# The HUD draws a live progress ring and never divides by zero.
	scene.player.avatar.rounds = 20
	scene.player.avatar.start_reload()
	for i in range(14): await process_frame
	var hud: Node = null
	for candidate in scene.find_children("*", "Control", true, false):
		if candidate.get_script() == preload("res://game/hud.gd"):
			hud = candidate
			break
	assert(is_instance_valid(hud) and hud.reload_mix > 0.0)
	arena.damage(scene.player, 20, 0)
	assert(scene.player.health == 80)
	for i in range(45):
		await physics_frame
	assert(scene.player.damage_flash == 0)
	arena.damage(scene.player, 100, 1)
	assert(scene.player.health == 0 and arena.scores[1] == 1)
	await process_frame
	await process_frame
	assert(hud.death_tint.visible)
	for i in range(165):
		await physics_frame
	assert(scene.player.health > 0)
	await process_frame
	assert(not hud.death_tint.visible)
	print("PASS: stable numbered badges, human-only roster, team counts, pathfinding, movement, controls, two slots, reload cancellation and automatic reload, damage pulse, local death tint, respawn")
	quit()
