extends Node3D
## CPU source placement data remains intact. Group into smaller world cells,
## then restore buffers and LODs once, not per frame.
const Surface = preload("res://game/tank/dust_surface.gdshader")
const BakedLighting = preload("res://game/tank/assets/dust_lighting.png")
const CELL := 60.0
var render_nodes: Array[GeometryInstance3D] = []
var fast_materials := {}
var culled_materials := {}
var lod_meshes := {}
var shaders := {}
var foliage: Array[MultiMeshInstance3D] = []
var occluders: Node3D
var lod_factor := 1.5
var optimized := true
var safe_cull := true
var baked_field_enabled := true
var foliage_lod_enabled := true
var foliage_meshes := {}
var detail_center := Vector3.ZERO
var generated_lod_surfaces := 0

func mesh_with_lods(source: Mesh) -> ArrayMesh:
	var key := source.get_instance_id()
	if lod_meshes.has(key): return lod_meshes[key]
	var importer := ImporterMesh.from_mesh(source)
	importer.generate_lods(25,60,[])
	for i in range(importer.get_surface_count()):
		if importer.get_surface_lod_count(i)>0: generated_lod_surfaces+=1
	var mesh := importer.get_mesh()
	lod_meshes[key] = mesh
	return mesh

func _ready() -> void:
	for child in get_children():
		if child is MultiMeshInstance3D:
			split_foliage(child)
		elif child is MeshInstance3D:
			var box: AABB = child.mesh.get_aabb()
			if child.name not in [&"land_00",&"land_21"] and box.size.x>CELL and box.size.z>CELL:
				split_static(child)
			else:
				if child.name != &"land_21": child.mesh = mesh_with_lods(child.mesh)
				render_nodes.append(child)
	# Only the solid terrain and opaque wall surfaces can serve as occluders.
	# Ruins have open windows; never use enclosing building boxes.
	occluders = Node3D.new()
	add_child(occluders)
	create_terrain_occluder()

# Preserve the first two / one of each three intersecting leaf cards.
# Keep the full source vertex buffer and its material; only the index buffer
# changes. Rotating the kept plane per cluster retains the canopy silhouette.
func card_lods(source: Mesh) -> Array[Mesh]:
	if foliage_meshes.has(source): return foliage_meshes[source]
	var levels: Array[Mesh] = [source,source,source]
	var arrays := source.surface_get_arrays(0)
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	if indices.is_empty() or indices.size()%18!=0: return levels
	for start in range(0,indices.size(),6):
		var corners := {}
		for i in range(6): corners[indices[start+i]]=true
		if corners.size()!=4: return levels
	for tier in [1,2]:
		var reduced := PackedInt32Array()
		for cluster in range(indices.size()/18):
			var skip := cluster%3
			for card in range(3):
				if (tier==1 and card==skip) or (tier==2 and card!=skip): continue
				var start := cluster*18+card*6
				reduced.append_array(indices.slice(start,start+6))
		var data := arrays.duplicate()
		data[Mesh.ARRAY_INDEX] = reduced
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,data)
		mesh.surface_set_material(0,source.surface_get_material(0))
		# The full mesh already has Godot's screen-space index LODs.
		# Generate them here too: otherwise a reduced card mesh can submit
		# MORE triangles than the full mesh at the same distance.
		levels[tier] = mesh_with_lods(mesh)
	foliage_meshes[source] = levels
	return levels

func split_foliage(original: MultiMeshInstance3D) -> void:
	var values: PackedFloat32Array = original.get_meta("pages_placements")
	var bins := {}
	for j in range(0,values.size(),13):
		var cell := Vector2i(floori(values[j]/CELL),floori(values[j+2]/CELL))
		if not bins.has(cell): bins[cell]=PackedFloat32Array()
		var data: PackedFloat32Array = bins[cell]
		data.append_array(values.slice(j,j+13))
		bins[cell]=data
	var source := mesh_with_lods(original.multimesh.mesh)
	var old_name := str(original.name)
	var kind := int(old_name.get_slice("_",1))
	var levels: Array[Mesh] = [source,source,source]
	# LOD generation can reorder indices; build card reductions from the
	# original packed mesh whose card groups are intact.
	if kind in [1,3,5,7]:
		levels = card_lods(original.multimesh.mesh).duplicate()
		levels[0] = source
	for cell in bins:
		var data: PackedFloat32Array = bins[cell]
		var count := data.size()/13
		var node := MultiMeshInstance3D.new()
		node.name = "%s_%s_%s" % [old_name,cell.x,cell.y]
		node.set_meta("pages_placements",data)
		node.set_meta("grass",kind==11)
		node.set_meta("plant_kind",kind)
		node.set_meta("detail_meshes",levels)
		node.set_meta("detail_tier",0)
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = source
		mm.instance_count = count
		var bounds := AABB()
		for i in range(count):
			var j := i*13
			var basis := Basis(Quaternion(data[j+3],data[j+4],data[j+5],data[j+6]).normalized()).scaled_local(Vector3(data[j+7],data[j+8],data[j+9]))
			var pose := Transform3D(basis,Vector3(data[j],data[j+1],data[j+2]))
			mm.set_instance_transform(i,pose)
			mm.set_instance_color(i,Color(data[j+10],data[j+11],data[j+12]))
			var box := pose * source.get_aabb()
			bounds = box if i==0 else bounds.merge(box)
		mm.custom_aabb = bounds
		node.multimesh = mm
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(node)
		foliage.append(node)
		render_nodes.append(node)
	remove_child(original)
	original.queue_free()

func split_static(original: MeshInstance3D) -> void:
	# The source collision mesh stays on the original node; only its visual
	# geometry is replaced. Preserve every original triangle and attribute.
	var groups := {}
	var arrays := original.mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	if indices.is_empty():
		for i in range(vertices.size()): indices.append(i)
	for i in range(0,indices.size(),3):
		var pos := (vertices[indices[i]]+vertices[indices[i+1]]+vertices[indices[i+2]])/3.0
		var cell := Vector2i(floori(pos.x/CELL),floori(pos.z/CELL))
		if not groups.has(cell): groups[cell]=PackedInt32Array()
		var list: PackedInt32Array = groups[cell]
		list.append_array(indices.slice(i,i+3))
		groups[cell]=list
	for cell in groups:
		var local_indices := PackedInt32Array()
		var old_indices := PackedInt32Array()
		var remap := {}
		for index in groups[cell]:
			if not remap.has(index):
				remap[index]=old_indices.size()
				old_indices.append(index)
			local_indices.append(remap[index])
		var chunk: Array = []
		chunk.resize(Mesh.ARRAY_MAX)
		for channel in range(Mesh.ARRAY_MAX):
			if channel==Mesh.ARRAY_INDEX or arrays[channel]==null: continue
			var packed = arrays[channel].slice(0,0)
			var stride: int = arrays[channel].size()/vertices.size()
			for index in old_indices:
				for v in range(stride): packed.append(arrays[channel][index*stride+v])
			chunk[channel]=packed
		chunk[Mesh.ARRAY_INDEX]=local_indices
		var source := ArrayMesh.new()
		source.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,chunk)
		source.surface_set_material(0,original.mesh.surface_get_material(0))
		var node := MeshInstance3D.new()
		node.name = "%s_cell_%s_%s" % [original.name,cell.x,cell.y]
		node.mesh = mesh_with_lods(source)
		node.transform = original.transform
		add_child(node)
		render_nodes.append(node)
	if original.name==&"land_01" or original.get_child_count()>0:
		original.hide()
	else:
		remove_child(original)
		original.queue_free()

func create_terrain_occluder() -> void:
	# Conservative terrain occluder: flat patches beneath the minimum
	# vertices in each cell. Do not occlude through hollow buildings.
	var ground: MeshInstance3D = get_node("land_01")
	var arrays := ground.mesh.surface_get_arrays(0)
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var minima := {}
	for p in points:
		var cell := Vector2i(floori(p.x/12.0),floori(p.z/12.0))
		minima[cell]=minf(minima.get(cell,INF),p.y)
	var vertices := PackedVector3Array()
	var indices := PackedInt32Array()
	for cell in minima:
		var x: float = cell.x*12.0+1.5
		var z: float = cell.y*12.0+1.5
		if absf(x)>118 or absf(z)>118: continue
		var y: float = minima[cell]-1.0
		var start := vertices.size()
		vertices.append_array(PackedVector3Array([Vector3(x,y,z),Vector3(x,y,z+9),Vector3(x+9,y,z+9),Vector3(x+9,y,z)]))
		indices.append_array(PackedInt32Array([start,start+1,start+2,start,start+2,start+3]))
	var mesh := ArrayOccluder3D.new()
	mesh.set_arrays(vertices,indices)
	var node := OccluderInstance3D.new()
	node.occluder = mesh
	node.transform = ground.transform
	occluders.add_child(node)

func fast_material(original: StandardMaterial3D, cull: bool, vertex_bake: bool = false, ground_bake: bool = false) -> ShaderMaterial:
	var cache := culled_materials if cull else fast_materials
	var cache_key := "%d:%d:%d" % [original.get_instance_id(),int(vertex_bake),int(ground_bake)]
	if cache.has(cache_key): return cache[cache_key]
	var key := Vector2i(int(cull),original.transparency)
	if not shaders.has(key):
		var shader := Shader.new()
		var code := Surface.code
		if cull: code = code.replace("cull_disabled","cull_back")
		if original.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR:
			code = code.replace("vec3 base = tex.rgb", "if (tex.a < 0.48) { discard; }\n\tvec3 base = tex.rgb")
		shader.code = code
		shaders[key] = shader
	var mat := ShaderMaterial.new()
	mat.shader = shaders[key]
	if original.albedo_texture: mat.set_shader_parameter("albedo_texture",original.albedo_texture)
	mat.set_shader_parameter("base_color",original.albedo_color)
	mat.set_shader_parameter("baked_lighting", BakedLighting)
	mat.set_shader_parameter("bake_enabled",baked_field_enabled)
	mat.set_shader_parameter("vertex_bake",vertex_bake)
	mat.set_shader_parameter("ground_bake",ground_bake)
	mat.set_shader_parameter("foliage", original.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR)
	mat.set_shader_parameter("roughness", original.roughness)
	mat.set_shader_parameter("metalness", original.metallic)
	mat.set_shader_parameter("uv_scale",Vector2(original.uv1_scale.x,original.uv1_scale.y))
	mat.set_shader_parameter("vertex_color",original.vertex_color_use_as_albedo)
	cache[cache_key] = mat
	return mat

func apply_quality(values: Dictionary, force_standard := false) -> void:
	lod_factor = values.lod_threshold
	optimized = not force_standard
	safe_cull = values.backface
	get_viewport().mesh_lod_threshold = lod_factor
	get_viewport().use_occlusion_culling = values.occlusion
	occluders.visible = values.occlusion
	for n in render_nodes:
		if n.name == &"land_21": continue
		var mesh: Mesh = n.multimesh.mesh if n is MultiMeshInstance3D else n.mesh
		var original: StandardMaterial3D = mesh.surface_get_material(0)
		# Only already one-sided surfaces are safe; new culling of hollow ruins
		# or two-sided foliage would remove legitimate triangles.
		var cull := safe_cull and original.cull_mode==BaseMaterial3D.CULL_BACK
		var mat: Material = original
		if optimized and original.transparency in [BaseMaterial3D.TRANSPARENCY_DISABLED,BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR]:
			# Terrain and conforming roads already lie on the first layer;
			# avoid unnecessary interpolated height samples per pixel.
			var ground_bake := n is MeshInstance3D and str(n.name).begins_with("land_") and int(str(n.name).get_slice("_",1)) in range(1,21)
			mat = fast_material(original,cull,n is MultiMeshInstance3D,ground_bake)
			mat.set_shader_parameter("ambient_energy",values.ambient)
			mat.set_shader_parameter("normal_detail",values.normal_detail)
			mat.set_shader_parameter("spill_strength",values.emissive_spill)
		n.material_override = mat
		n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if values.shadows>0 and n.name != &"land_00" and (n is MeshInstance3D) else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		n.lod_bias = 1.0
	update_detail(detail_center)

func set_baked_field_enabled(enabled: bool) -> void:
	baked_field_enabled = enabled
	for mat in fast_materials.values() + culled_materials.values():
		mat.set_shader_parameter("bake_enabled",enabled)

func set_foliage_lod_enabled(enabled: bool) -> void:
	foliage_lod_enabled = enabled
	update_detail(detail_center)

func update_detail(center: Vector3) -> void:
	detail_center = center
	for node in foliage:
		var mm := node.multimesh
		var bounds := mm.custom_aabb
		# Measure the nearest edge, never the center of a 60m batch. Nearby
		# plants remain full even when the camera crosses a spatial cell.
		var nearest := center.clamp(bounds.position,bounds.end)
		var distance := Vector2(center.x-nearest.x,center.z-nearest.z).length()
		var kind: int = node.get_meta("plant_kind")
		var tier := 0
		var fraction := 1.0
		if foliage_lod_enabled and lod_factor>0.0:
			var strength := maxf(0.5,lod_factor)
			if kind in [1,3,5,7]:
				var near := 50.0/strength
				var far := 120.0/strength
				var previous: int = node.get_meta("detail_tier")
				# Hysteresis at thresholds avoids toggling while moving.
				tier = 2 if distance>far+(4.0 if previous<2 else -4.0) else (1 if distance>near+(4.0 if previous==0 else -4.0) else 0)
			if kind==11:
				var near := 42.0/strength
				fraction = lerpf(1.0,0.0,smoothstep(near,near+42.0,distance))
			elif kind in [8,9,10]:
				var near := 60.0/strength
				fraction = lerpf(1.0,0.18,smoothstep(near,near+60.0,distance))
		if tier!=int(node.get_meta("detail_tier")):
			var levels: Array = node.get_meta("detail_meshes")
			mm.mesh = levels[tier]
			node.set_meta("detail_tier",tier)
		# A zero-instance grass batch does not submit distant subpixel cards.
		# All source transforms remain available when the camera returns.
		# Small bushes already have very cheap native LODs. Keep those meshes
		# instead of replacing them with more expensive manual card tiers.
		var bias := 1.0
		if foliage_lod_enabled and lod_factor>0.0:
			if tier>0: bias = 0.65 if tier==1 else 0.35
			elif kind in [8,9,10,11] and fraction<1.0: bias = lerpf(0.45,1.0,fraction)
		if not is_equal_approx(node.lod_bias,bias): node.lod_bias = bias
		var count := clampi(ceili(mm.instance_count*fraction),0,mm.instance_count)
		if mm.visible_instance_count!=count: mm.visible_instance_count = count
