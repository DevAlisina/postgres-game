extends SceneTree
## Offline packing: retain CPU placement data, and reference original PNGs directly.
const ROOT := "res://game/tank/assets/map/"
func _initialize() -> void:
	call_deferred("pack")

var meshes := {}
func embedded(source: Mesh, texture_file: String, repeat: Array, instanced := false) -> ArrayMesh:
	if meshes.has(source): return meshes[source]
	var mesh := ArrayMesh.new()
	for i in range(source.get_surface_count()):
		mesh.add_surface_from_arrays(source.surface_get_primitive_type(i),source.surface_get_arrays(i))
		var old: StandardMaterial3D = source.surface_get_material(i)
		if old:
			var mat: StandardMaterial3D = old.duplicate()
			mat.resource_path = ""
			# Import PNGs normally; no dummy renderer texture readback during packing.
			if not texture_file.is_empty():
				mat.albedo_texture = load("res://game/tank/assets/dust_textures/"+texture_file)
				assert(mat.albedo_texture != null)
				mat.uv1_scale = Vector3(repeat[0],repeat[1],1)
				mat.texture_repeat = true
			mat.vertex_color_use_as_albedo = instanced or source.surface_get_arrays(i)[Mesh.ARRAY_COLOR] != null
			mat.vertex_color_is_srgb = false
			mesh.surface_set_material(i,mat)
	meshes[source]=mesh
	return mesh

func pack() -> void:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(ROOT+"map.json"))
	var landscape := Node3D.new()
	landscape.name = "DustBasinLandscape"
	root.add_child(landscape)
	for part in data.parts:
		var source: Node3D = load(ROOT+part.file+".glb").instantiate()
		landscape.add_child(source)
		for mesh in source.find_children("*","MeshInstance3D",true,false):
			var instance := MeshInstance3D.new()
			instance.name = str(part.file)
			instance.mesh = embedded(mesh.mesh,part.texture,part.repeat)
			instance.transform = mesh.global_transform
			instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			landscape.add_child(instance)
			instance.owner = landscape
			if part.ground:
				instance.create_trimesh_collision()
				for child in instance.get_children():
					child.owner = landscape
					for sub in child.get_children(): sub.owner = landscape
		source.free()
	for entry in data.instances:
		var source: Node3D = load(ROOT+entry.file+".glb").instantiate()
		var mesh: MeshInstance3D = source.find_children("*","MeshInstance3D",true,false)[0]
		var group_index := 0
		for group in entry.groups:
			var instance := MultiMeshInstance3D.new()
			instance.name = "%s_%d" % [entry.file,group_index]
			group_index += 1
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.use_colors = true
			mm.mesh = embedded(mesh.mesh,entry.texture,entry.repeat,true)
			# A dummy/headless RenderingServer cannot persist MultiMesh buffers.
			# Keep the source transforms as ordinary serializable CPU floats.
			var placement := PackedFloat32Array()
			for v in group: placement.append_array(PackedFloat32Array(v))
			instance.set_meta("pages_placements",placement)
			instance.multimesh = mm
			instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			landscape.add_child(instance)
			instance.owner = landscape
		source.free()
	var solids := StaticBody3D.new()
	solids.name = "Obstacles"
	landscape.add_child(solids)
	solids.owner = landscape
	for box in data.boxes:
		var collision := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = Vector3(box.w,box.h,box.d)
		collision.shape = shape
		collision.position = Vector3(box.x,box.y+box.h/2,box.z)
		solids.add_child(collision)
		collision.owner = landscape
	# Bridge road surface, independent of terrain beneath the lake.
	var deck := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(80,.74,9.2)
	deck.shape = shape
	deck.position = Vector3(50,2.13,12)
	solids.add_child(deck)
	deck.owner = landscape
	landscape.set_meta("counts",data.counts)
	landscape.set_script(load("res://game/tank/dust_landscape.gd"))
	var packed := PackedScene.new()
	assert(packed.pack(landscape)==OK)
	assert(ResourceSaver.save(packed,"res://game/tank/assets/dust_basin.scn",ResourceSaver.FLAG_COMPRESS)==OK)
	print("PACKED ",data.counts," / ",landscape.get_child_count())
	quit()
