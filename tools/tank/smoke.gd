extends SceneTree
const Flow = preload("res://game/ui/game_flow.gd")
const Terrain = preload("res://game/tank/terrain.gd")
func _initialize() -> void:
	call_deferred("verify")
func verify() -> void:
	assert(Flow.MAPS.size()==3 and Flow.MAPS.filter(func(x):return x.type=="tank").size()==1)
	assert(Flow.launch(self,"offline","dust_basin","",Flow.DEFAULT_PORT,120,0)==OK)
	await scene_changed
	var w: Node = current_scene
	assert(w.MAP_ID=="dust_basin" and w.actors.size()==7)
	var debug: Node = w.debug_menu
	var pause_menu: Node = w.pause_menu
	assert(debug.tank_mode and pause_menu.tank_mode)
	debug.settings.select_profile("potato")
	debug.settings.apply(w)
	assert(w.atmosphere.light_budget==0 and not w.atmosphere.sun.shadow_enabled)
	debug.settings.select_profile("high")
	debug.settings.apply(w)
	assert(w.atmosphere.light_budget==4 and w.atmosphere.sun.shadow_enabled and w.landscape.optimized)
	assert(w.atmosphere.env.fog_density < debug.settings.values.fog_density)
	debug.settings.select_profile("medium")
	debug.settings.apply(w)
	assert(debug.settings.current_profile()=="medium" and is_equal_approx(root.scaling_3d_scale,0.85))
	assert(w.atmosphere.light_budget==2)
	# Saved presets remain portable between the two map types; custom settings stay custom.
	var settings_class = preload("res://game/debug/render_settings.gd")
	var shared = settings_class.new()
	shared.config_path = "user://tank-preset-test.cfg"
	shared.select_profile("medium")
	shared.save()
	var tank_config = settings_class.new()
	tank_config.config_path = shared.config_path
	tank_config.tank_mode = true
	tank_config.load_saved()
	assert(tank_config.current_profile()=="medium" and is_equal_approx(tank_config.values.scale,0.85))
	tank_config.save()
	shared.load_saved()
	assert(shared.current_profile()=="medium" and shared.values.scale==1.0)
	DirAccess.remove_absolute(shared.config_path)
	# Production bake is a linear data atlas (not a color-corrected albedo).
	var lighting: Texture2D = w.landscape.BakedLighting
	var baked: Image = lighting.get_image()
	assert(baked.get_width()==2064 and baked.get_height()==1032)
	assert(baked.get_format()==Image.FORMAT_RGBA8)
	var dark := 0
	var soft := 0
	var bright := 0
	var ao := 0
	var spill := 0
	var different_height := 0
	for y in range(2,514,4):
		for x in range(2,514,4):
			var c := baked.get_pixel(x,y)
			if c.r<.15: dark+=1
			elif c.r>.95: bright+=1
			else: soft+=1
			if c.g<.75: ao+=1
			if absf(c.a-.5)>.02: spill+=1
			if absf(c.r-baked.get_pixel(x+516,y).r)>.15: different_height+=1
	assert(dark>30 and bright>100 and soft>100 and ao>30 and spill>10 and different_height>30)
	assert(w.landscape.optimized and w.landscape.fast_materials.size()>0)
	for material in w.landscape.fast_materials.values()+w.landscape.culled_materials.values():
		assert(material.get_shader_parameter("baked_lighting")==lighting)
		assert(material.get_shader_parameter("bake_enabled")==true)
	w.landscape.set_baked_field_enabled(false)
	for material in w.landscape.fast_materials.values()+w.landscape.culled_materials.values():
		assert(material.get_shader_parameter("bake_enabled")==false)
	w.landscape.set_baked_field_enabled(true)
	print("PASS: baked direct/soft shadows, sky visibility, colored spill, height layers and benchmark toggle")
	debug.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	assert(pause_menu.opened and w.paused_local)
	pause_menu.open_settings()
	assert(debug.opened and not pause_menu.center.visible)
	debug.open_control_editor()
	assert(w.hud.editing_controls and debug.control_editor.editable_keys==["move","fire"])
	var before: Dictionary = w.hud.control_layout.values.duplicate(true)
	var screen: Vector2 = w.hud.get_viewport_rect().size
	w.hud.control_layout.place("fire",screen*.5,1.5,screen)
	assert(w.hud.control_rect("fire").size.x==120)
	debug.control_editor.close_editor(false)
	assert(w.hud.control_layout.values==before)
	debug.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	assert(pause_menu.center.visible and w.paused_local)
	pause_menu.resume()
	assert(not w.paused_local and not pause_menu.opened)
	print("PASS: shared graphics presets, pause/settings navigation, touch layout editing")
	var counts: Dictionary=w.landscape.get_meta("counts")
	assert(counts.trees==182 and counts.ruins==12 and counts.grass==4120)
	var mesh: MeshInstance3D=w.landscape.get_node("land_01")
	var terrain_mat: StandardMaterial3D = mesh.mesh.surface_get_material(0)
	assert(terrain_mat.vertex_color_use_as_albedo)
	assert(terrain_mat.albedo_texture!=null)
	var textures := {}
	var placements := 0
	var batches := 0
	for node in w.landscape.get_children():
		var geometry: Mesh
		if node is MeshInstance3D: geometry=node.mesh
		elif node is MultiMeshInstance3D:
			geometry=node.multimesh.mesh
			var data: PackedFloat32Array=node.get_meta("pages_placements")
			assert(data.size()==node.multimesh.instance_count*13)
			assert(node.multimesh.custom_aabb.size.length()>0)
			assert(geometry.surface_get_material(0).vertex_color_use_as_albedo)
			placements+=data.size()/13
			batches+=1
		if not geometry: continue
		for i in range(geometry.get_surface_count()):
			var material: StandardMaterial3D=geometry.surface_get_material(i)
			var tex:=material.albedo_texture
			if tex and not textures.has(tex.resource_path):
				assert(tex.resource_path.begins_with("res://game/tank/assets/dust_textures/"))
				var image:=tex.get_image()
				assert(image!=null and not image.is_empty())
				if image.is_compressed(): image.decompress()
				assert(image.get_used_rect().has_area())
				var nonblack := false
				for y in range(0,image.get_height(),8):
					for x in range(0,image.get_width(),8):
						var c:=image.get_pixel(x,y)
						if c.a>.1 and c.r+c.g+c.b>.15: nonblack=true
				assert(nonblack, "Original texture contains no usable colors")
				textures[tex.resource_path]=true
	assert(textures.size()==8 and batches>52 and placements==5735)
	print("PASS: eight nonempty original Pages textures, vertex colors, all 5735 placements and spatial foliage bounds")
	# Source geometry must still be available, and a far view must reduce actual
	# submitted cards/placements; nearest batches must retain full detail.
	w.landscape.update_detail(Vector3(0,3,0))
	var reduced_cards := 0
	var full_foliage_indices := 0
	var active_foliage_indices := 0
	var reduced_instances := 0
	var near_batches := 0
	var checked_card_meshes := {}
	var zero_grass_batches := 0
	for node in w.landscape.foliage:
		var mm: MultiMesh = node.multimesh
		var detail: Array = node.get_meta("detail_meshes")
		var tier: int = node.get_meta("detail_tier")
		var kind: int = node.get_meta("plant_kind")
		var source_indices: PackedInt32Array = detail[0].surface_get_arrays(0)[Mesh.ARRAY_INDEX]
		var selected_indices: PackedInt32Array = mm.mesh.surface_get_arrays(0)[Mesh.ARRAY_INDEX]
		full_foliage_indices+=source_indices.size()*mm.instance_count
		active_foliage_indices+=selected_indices.size()*mm.visible_instance_count
		if tier>0:
			var full_indices: PackedInt32Array = detail[0].surface_get_arrays(0)[Mesh.ARRAY_INDEX]
			var reduced_indices: PackedInt32Array = mm.mesh.surface_get_arrays(0)[Mesh.ARRAY_INDEX]
			assert(reduced_indices.size()<full_indices.size())
			reduced_cards+=1
		if mm.visible_instance_count<mm.instance_count: reduced_instances+=1
		var bounds := mm.custom_aabb
		if bounds.position.x<=0 and bounds.end.x>=0 and bounds.position.z<=0 and bounds.end.z>=0:
			assert(tier==0 and mm.visible_instance_count==mm.instance_count)
			near_batches+=1
		if kind in [1,3,5,7]:
			assert(detail[0]!=detail[1] and detail[1]!=detail[2])
			if not checked_card_meshes.has(kind):
				checked_card_meshes[kind]=true
				for i in [1,2]:
					var reduced := ImporterMesh.from_mesh(detail[i])
					assert(reduced.get_surface_lod_count(0)>0, "Reduced trees must retain native index LODs")
		elif kind in [8,9,10]:
			assert(detail[0]==detail[1] and detail[1]==detail[2])
		if kind==11 and mm.visible_instance_count==0: zero_grass_batches+=1
		assert(node.material_override.get_shader_parameter("vertex_bake")==true)
	assert(reduced_cards>0 and reduced_instances>0 and near_batches>0 and zero_grass_batches>0)
	assert(checked_card_meshes.size()==4)
	assert(active_foliage_indices<full_foliage_indices)
	w.landscape.set_foliage_lod_enabled(false)
	for node in w.landscape.foliage:
		assert(node.get_meta("detail_tier")==0 and node.multimesh.visible_instance_count==node.multimesh.instance_count and is_equal_approx(node.lod_bias,1.0))
	print("PASS: near vegetation preserved; reduced distant card batches ",reduced_cards,", thinned batches ",reduced_instances,"; foliage triangle budget ",active_foliage_indices/3," / ",full_foliage_indices/3)
	var triangle_count := 0
	for node in w.landscape.render_nodes:
		var geometry: Mesh = node.multimesh.mesh if node is MultiMeshInstance3D else node.mesh
		var instances: int = node.multimesh.instance_count if node is MultiMeshInstance3D else 1
		for surface in range(geometry.get_surface_count()):
			var arrays := geometry.surface_get_arrays(surface)
			var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
			triangle_count += (indices.size() if not indices.is_empty() else arrays[Mesh.ARRAY_VERTEX].size())/3*instances
	assert(triangle_count==409386)
	w.landscape.set_foliage_lod_enabled(true)
	var tank_surfaces := 0
	for node in w.local.model.find_children("*","GeometryInstance3D",true,false):
		var geometry: Mesh = node.multimesh.mesh if node is MultiMeshInstance3D else node.mesh
		tank_surfaces += geometry.get_surface_count()
	assert(tank_surfaces<50)
	print("PASS: all 409386 source triangles preserved, tank rendering surfaces ",tank_surfaces)
	assert(w.local.turret.get_parent()==w.local.chassis.get_parent())
	assert(w.local.tube.get_parent()==w.local.turret and w.local.tracks.size()>0)
	assert(w.local.wheels.size()==72)
	var before_updates: int = w.local.track_updates
	w.local.animate_tracks(0,0)
	assert(w.local.track_updates==before_updates)
	w.local.animate_tracks(.5,0)
	assert(w.local.track_updates==before_updates+1)
	print("PASS: stationary animation skips, moving animation updates, all 72 wheel surfaces batched")
	assert(w.landscape.lod_meshes.size()>10 and w.landscape.generated_lod_surfaces>0)
	assert(w.obstacle_cells.size()>0)
	print("PASS: generated mesh LODs and spatial obstacle broadphase")
	assert(Terrain.wet(50,0) and not Terrain.wet(50,12))
	assert(w.standable(Vector2(50,12)) and not w.standable(Vector2(50,0)))
	assert(w.can_occupy(Vector2(50,12),PI/2) and not w.can_occupy(Vector2(50,0),PI/2))
	assert(w.nav.get_point_path(w.nearest_cell(Vector3(-86,0,12)),w.nearest_cell(Vector3(106,0,12))).size()>10)
	for a in w.actors.values():
		for b in w.actors.values():
			if a!=b: assert(a.position.distance_to(b.position)>5)
	# Side clearance must no longer use a circular exclusion zone.
	assert(not w.hull_overlap(Vector2.ZERO,0,Vector2(4.1,0),0))
	assert(w.hull_overlap(Vector2.ZERO,0,Vector2(3.5,0),0))
	assert(w.hull_overlap(Vector2.ZERO,0,Vector2(0,5.9),0))
	assert(not w.hull_overlap(Vector2.ZERO,0,Vector2(0,6.2),0))
	assert(w.hull_overlap(Vector2.ZERO,PI/2,Vector2(4.5,0),0))
	# Debug counts are independently adjustable down to zero and preserve the human.
	assert(debug.blue_count.value==3 and debug.red_count.value==3)
	debug.blue_count.value=0
	debug.red_count.value=6
	assert(w.counts==[0,6] and w.actors.size()==7 and w.actors.has(1))
	for a in w.actors.values():
		assert(w.pose_clear(Vector2(a.position.x,a.position.z),a.rotation.y,a))
	debug.blue_count.value=3
	debug.red_count.value=3
	assert(w.counts==[3,3] and w.actors.size()==7 and w.actors.has(-4))
	var original: Node=w.actors[-1]
	original.blocked_time=1.0
	w.bot_input(original,.016)
	assert(original.recovery_left>0 and original.move.y>0)
	original.reset_at(original.position,original.rotation.y)
	var rect: Rect2=w.hud.control_rect("move")
	w.hud.move_stick(rect.get_center()+Vector2(1,0))
	assert(w.hud.stick==Vector2.ZERO)
	print("PASS: oriented hull contacts, adjustable tank counts, recovery and touch dead zone")
	w.round_phase="live"
	w.round_left=100
	var tank: Node=w.local
	var start: Vector3=tank.position
	for i in range(120):
		w.hud.stick=Vector2(0,-1)
		await physics_frame
	w.hud.stick=Vector2.ZERO
	assert(tank.position.distance_to(start)>3)
	var heading: float=tank.rotation.y
	w.view_yaw+=.9
	for i in range(45): await physics_frame
	assert(absf(angle_difference(heading,tank.rotation.y))<.1 and absf(tank.turret.rotation.y)>.15)
	# Fire from the actual GLB pivot, then check cosmetic recoil, shell, sound assets.
	w.fire(tank)
	assert(tank.cooldown>0 and tank.recoil>0 and w.shells.size()>0)
	assert(w.FIRE_SOUND.get_length()>0 and w.IMPACT_SOUND.get_length()>0)
	var target: Node=w.actors[-4]
	# Actual projectile collision on the bridge, with all other actors out of the way.
	w.set_physics_process(false)
	for shell in w.shells: shell.node.queue_free()
	w.shells.clear()
	for a in w.actors.values():
		if a!=tank and a!=target: a.position=Vector3(-100,10,-100)
	tank.reset_at(Vector3(35,2.56,12),-PI/2)
	target.reset_at(Vector3(55,2.56,12),PI/2)
	tank.model.rotation=Vector3.ZERO
	tank.model.position=Vector3.ZERO
	tank.tube.position=tank.tube_rest
	tank.tube.rotation.x=-.03
	await physics_frame
	await physics_frame
	w.fire(tank)
	for i in range(45):
		w.advance_shells(1.0/60,true)
		await physics_frame
	assert(target.hp==55, "Shell must collide with the enemy tank")
	w.damage(target,1,100)
	w.set_physics_process(true)
	assert(target.hp==0 and w.scores[0]==1 and tank.stats.x==1)
	w.finish()
	assert(w.round_phase=="results" and w.standings.size()==7)
	for i in range(200):
		if current_scene!=w: break
		await physics_frame
	assert(current_scene.scene_file_path==Flow.RESULTS)
	current_scene.continue_button.pressed.emit()
	await scene_changed
	assert(current_scene.scene_file_path==Flow.MENU)
	print("PASS: exact map, bridge and navigation, independent pivots/tracks, movement, recoil, damage and results")
	quit()
