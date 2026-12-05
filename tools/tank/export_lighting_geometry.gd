extends SceneTree
## Export the actual packed terrain triangles, opaque architecture and foliage
## placements for the offline light field baker. No rendering or game startup.
func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty():
		push_error("Pass the output directory after --")
		quit(1)
		return
	var folder := args[0]
	DirAccess.make_dir_recursive_absolute(folder)
	var landscape = load("res://game/tank/assets/dust_basin.scn").instantiate()
	var triangles := FileAccess.open(folder.path_join("opaque.bin"), FileAccess.WRITE)
	var trees := FileAccess.open(folder.path_join("canopies.bin"), FileAccess.WRITE)
	for node in landscape.get_children():
		if node is MeshInstance3D:
			var index := int(str(node.name).get_slice("_",1))
			# Playable ground, bridge and opaque architecture; skip visual road
			# overlays and water, which must not cast shadows onto the terrain.
			if index != 1 and index < 23: continue
			for surface in range(node.mesh.get_surface_count()):
				var arrays: Array = node.mesh.surface_get_arrays(surface)
				var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
				var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
				if indices.is_empty():
					for i in range(vertices.size()): indices.append(i)
				for i in indices:
					var p: Vector3 = node.transform * vertices[i]
					triangles.store_float(p.x)
					triangles.store_float(p.y)
					triangles.store_float(p.z)
		elif node is MultiMeshInstance3D:
			var index := int(str(node.name).get_slice("_",1))
			# Canopy and shrubs only; the alpha-cutout planes are represented
			# as translucent ellipsoids instead of opaque rectangles.
			if index not in [1,3,5,7,8,9,10]: continue
			var box: AABB = node.multimesh.mesh.get_aabb()
			var data: PackedFloat32Array = node.get_meta("pages_placements")
			for j in range(0,data.size(),13):
				var basis := Basis(Quaternion(data[j+3],data[j+4],data[j+5],data[j+6]).normalized()).scaled_local(Vector3(data[j+7],data[j+8],data[j+9]))
				var pose := Transform3D(basis, Vector3(data[j],data[j+1],data[j+2]))
				var center := pose * box.get_center()
				var radius := box.size * Vector3(data[j+7],data[j+8],data[j+9]) * .42
				for v in [center.x,center.y,center.z,radius.x,radius.y,radius.z]:
					trees.store_float(v)
	triangles.close()
	trees.close()
	landscape.free()
	quit()
