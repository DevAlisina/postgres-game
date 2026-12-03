extends Node3D

const Player = preload("res://game/player.gd")
const ServiceWing = preload("res://game/service_wing.gd")

var concrete := textured("#bbc9c7", preload("res://game/textures/concrete.jpg"), 0.65)
var brick := textured("#f4d8c2", preload("res://game/textures/brick.jpg"), 0.48)
var grass := textured("#b6b89a", preload("res://game/textures/grass.jpg"), 0.7)
var wood := textured("#c4a885", preload("res://game/textures/wood.jpg"), 0.75)
var stone := textured("#b7c2c4", preload("res://game/textures/rock.jpg"), 0.55)
var leaves := material("#53703f")
var new_leaves := material("#6e884d")
var glass := material("#365866")
var lamp := material("#ffe6a9")
var asphalt := textured("#a6a9a4", preload("res://game/textures/asphalt.jpg"), 0.55)
var steel := material("#1e4550")
var orange := material("#c36338")
var paint := material("#ebbf63")
var ceiling := material("#263039")
var pale := material("#c4cecb")
var player := Player.new()
var treetops: Array[MeshInstance3D] = []
var wind_time := 0.0

func _ready() -> void:
	var sky_material := ShaderMaterial.new()
	sky_material.shader = preload("res://game/overcast.gdshader")
	var sky := Sky.new()
	sky.sky_material = sky_material
	sky.radiance_size = Sky.RADIANCE_SIZE_64
	var environment := Environment.new()
	environment.background_mode = Environment.BG_SKY
	environment.sky = sky
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color("#acbed5")
	environment.ambient_light_energy = 0.43
	environment.fog_enabled = true
	environment.fog_light_color = Color("#9eb9c1")
	environment.fog_density = 0.004
	lamp.emission_enabled = true
	lamp.emission = Color("#ffd88d")
	lamp.emission_energy_multiplier = 1.6
	var world := WorldEnvironment.new()
	world.environment = environment
	add_child(world)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-35, -40, 0)
	sun.light_color = Color("#ffe1ac")
	sun.light_energy = 0.78
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 64.0
	add_child(sun)

	build_yard()
	build_service_annex()
	build_tunnel()
	build_landscaping()
	var wing := ServiceWing.new()
	add_child(wing)
	wing.setup(self)
	player.position = Vector3(0, 0.1, 23)
	add_child(player)

	var canvas := CanvasLayer.new()
	add_child(canvas)
	var hud := Control.new()
	hud.set_script(preload("res://game/hud.gd"))
	hud.player = player
	hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	canvas.add_child(hud)

func _physics_process(delta: float) -> void:
	wind_time += delta
	for i in range(treetops.size()):
		treetops[i].rotation.z = sin(wind_time * 0.89 + i * 0.71) * 0.018

func build_yard() -> void:
	# Leave the annex basement opening clear in both the yard and the building slab.
	for section in [Vector4(-34,-24,-26,34),Vector4(-20,34,-26,34),
			Vector4(-24,-20,-26,-9),Vector4(-24,-20,-1,34)]:
		box("Asphalt floor", Vector3((section.x+section.y)*0.5,-0.3,(section.z+section.w)*0.5),
			Vector3(section.y-section.x,0.6,section.w-section.z),asphalt)
	box("West boundary", Vector3(-34, 2, 4), Vector3(0.5, 4, 60), concrete)
	box("East boundary", Vector3(34, 2, 4), Vector3(0.5, 4, 60), concrete)
	box("North boundary", Vector3(0, 2, -26), Vector3(68, 4, 0.5), concrete)

	box("Warehouse west wall", Vector3(-15, 2.5, -13), Vector3(0.5, 5, 18), steel)
	box("Warehouse east wall", Vector3(10, 2.5, -13), Vector3(0.5, 5, 18), steel)
	box("Warehouse back wall", Vector3(-2.5, 2.5, -22), Vector3(25, 5, 0.5), concrete)
	box("Warehouse roof", Vector3(-2.5, 5, -13), Vector3(25, 0.4, 18), ceiling)
	box("West loading bay", Vector3(-11.5, 2.5, -4), Vector3(7, 5, 0.55), steel)
	box("East loading bay", Vector3(6.5, 2.5, -4), Vector3(7, 5, 0.55), steel)
	box("Loading bay lintel", Vector3(-2.5, 4.4, -4), Vector3(11, 1.2, 0.55), orange)
	box("Warehouse floor finish", Vector3(-2.5, 0.003, -13), Vector3(24.5, 0.004, 17.5), concrete, false)
	for x in [-12, -6, 0, 6]:
		box("Roof beam", Vector3(x, 4.55, -13), Vector3(0.34, 0.45, 17), ceiling)
		box("Wall panel", Vector3(x, 2.9, -21.68), Vector3(5.7, 2.8, 0.12), steel, false)
	for x in [-7.8, 2.8]:
		box("Door safety paint", Vector3(x, 1.3, -3.69), Vector3(0.25, 2.6, 0.04), paint, false)

	box("Raised east dock", Vector3(14.5, 0.7, -11), Vector3(6, 1.4, 12), concrete)
	box("Dock edge", Vector3(14.5, 1.42, -5.08), Vector3(6, 0.04, 0.18), paint, false)
	var ramp := box("Dock ramp", Vector3(14.5, 0.49, -1.5), Vector3(4, 0.4, 7.13), concrete)
	ramp.rotation.x = deg_to_rad(11.45)

	container_at(Vector3(-11, 0, 7), steel)
	container_at(Vector3(7.5, 0, 9), orange)
	container_at(Vector3(-10, 0, -15), orange)
	box("Yard pallet", Vector3(-6, 0.2, 3), Vector3(2.3, 0.4, 1.6), orange)
	box("Stacked cargo", Vector3(-6.35, 0.95, 3), Vector3(1.4, 1.1, 1.45), steel)
	box("Dock crate", Vector3(15.5, 2.15, -13), Vector3(2, 1.5, 2.4), steel)

	for z in range(-2, 29, 3):
		box("Lane dash", Vector3(0, 0.008, z), Vector3(0.14, 0.012, 1.4), paint, false)
	for x in range(-18, 19, 3):
		box("Concrete joint", Vector3(x, 0.006, 16), Vector3(0.025, 0.01, 11.6), ceiling, false)
	for x in [-18, 18]:
		box("Yard curb", Vector3(x, 0.11, 10), Vector3(0.3, 0.22, 23), pale)

	for x in [-13.5, 7.5]:
		for z in [-18.0, -10.0]:
			box("Warehouse column", Vector3(x, 2.3, z), Vector3(0.38, 4.6, 0.38), steel)
			box("Column guard", Vector3(x, 0.31, z), Vector3(0.55, 0.62, 0.55), paint, false)
	for z in [-19.0, -11.5, -6.0]:
		box("Warehouse strip light", Vector3(-1, 4.53, z), Vector3(4.2, 0.10, 0.29), lamp, false)
		light_at(Vector3(-1, 3.8, z), 7.0, Color("#d4edff"), 1.3)
	for x in [-11.0, 6.0]:
		cargo_crate(Vector3(x, 0, -8), 1.25)
		cargo_crate(Vector3(x + 1.5, 0, -8.5), 0.85)
	for x in range(-16, 17, 2):
		box("Crosswalk", Vector3(x, 0.009, 20.5), Vector3(0.72, 0.015, 2.4), pale, false)

func build_service_annex() -> void:
	var center_x := -24.0
	for section in [Vector4(-31,-24,-10.5,2.5),Vector4(-20,-17,-10.5,2.5),
			Vector4(-24,-20,-10.5,-9),Vector4(-24,-20,-1,2.5)]:
		box("Annex slab",Vector3((section.x+section.y)*0.5,-0.12,(section.z+section.w)*0.5),
			Vector3(section.y-section.x,0.25,section.w-section.z),concrete)
	box("Annex back", Vector3(center_x, 3.5, -10.5), Vector3(14, 7, 0.45), brick)
	for x in [-31.0, -17.0]:
		box("Annex side", Vector3(x, 3.5, -4), Vector3(0.45, 7, 13), brick)
	box("Annex upper floor", Vector3(center_x, 2.86, -4), Vector3(14, 0.28, 13), concrete)
	box("Annex roof", Vector3(center_x, 7.06, -4), Vector3(14.5, 0.38, 13.65), ceiling)
	for x in [-29.0, -19.0]:
		box("Annex ground facade", Vector3(x, 1.5, 2.5), Vector3(4, 3, 0.42), brick)
		box("Annex upper facade", Vector3(x, 5, 2.5), Vector3(4, 4, 0.42), brick)
		box("Window surround", Vector3(x, 5.22, 2.75), Vector3(2.65, 1.85, 0.16), pale, false)
		box("Window glass", Vector3(x, 5.25, 2.84), Vector3(2.32, 1.56, 0.07), glass, false)
		box("Window mullion", Vector3(x, 5.25, 2.90), Vector3(0.13, 1.58, 0.09), steel, false)
	box("Upper doorway header", Vector3(center_x, 6.33, 2.5), Vector3(6, 1.34, 0.42), brick)
	box("Annex balcony", Vector3(center_x, 2.86, 4.08), Vector3(13.7, 0.28, 3.2), concrete)
	box("Balcony rail west", Vector3(-29.3, 3.55, 5.57), Vector3(2.8, 1.1, 0.12), steel)
	box("Balcony rail east", Vector3(-19.0, 3.55, 5.57), Vector3(3.6, 1.1, 0.12), steel)
	for x in [-30.8, -17.2]:
		box("Balcony side rail", Vector3(x, 3.55, 4.1), Vector3(0.12, 1.1, 2.9), steel)
	var start_z := 11.4
	var stair_x := -24.0
	var step_depth := 0.32
	var step_height := 3.0 / 18.0
	for i in range(18):
		var y := (i + 1) * step_height
		var z := start_z - (i + 0.5) * step_depth
		box("Stair tread", Vector3(stair_x, y * 0.5, z), Vector3(3.0, y, step_depth), concrete, false)
		box("Stair nosing", Vector3(stair_x, y + 0.008, z + 0.12), Vector3(2.98, 0.016, 0.065), paint, false)
	var run := step_depth * 18
	var slope := atan2(3.0, run)
	var length := Vector2(run, 3.0).length()
	var ramp := box("Stair walk surface", Vector3(stair_x, 1.40, start_z - run * 0.5),
		Vector3(3.0, 0.22, length), concrete)
	ramp.get_child(1).hide()
	ramp.rotation.x = slope
	for x in [stair_x - 1.55, stair_x + 1.55]:
		for i in range(4):
			var t := float(i) / 3.0
			box("Stair rail post", Vector3(x, 0.5 + 3.0 * t, start_z - run * t),
				Vector3(0.13, 1, 0.13), steel)
		var handrail := box("Stair handrail", Vector3(x, 2.49, start_z - run * 0.5),
			Vector3(0.16, 0.15, length), steel)
		handrail.rotation.x = slope
	light_at(Vector3(center_x, 2.35, -3), 8.0, Color("#ffe0a3"), 1.45)
	light_at(Vector3(center_x, 6.25, -4), 8.0, Color("#d5ebff"), 1.25)
	cargo_crate(Vector3(-28, 0, -5), 1.5)
	cargo_crate(Vector3(-20, 3, -6), 1.15)

func build_tunnel() -> void:
	var axis := 24.0
	box("Tunnel floor", Vector3(axis, 0.001, -6), Vector3(6, 0.035, 17), concrete)
	for x in [axis - 3.0, axis + 3.0]:
		box("Tunnel retaining wall", Vector3(x, 1.65, -6), Vector3(0.65, 3.3, 17.0), brick)
		box("Tunnel wall base", Vector3(x, 0.32, -6), Vector3(0.85, 0.64, 17), concrete)
	box("Tunnel deck", Vector3(axis, 3.45, -6), Vector3(6.8, 0.65, 17.4), concrete)
	for z in [2.45, -1.75, -6.0, -10.25, -14.45]:
		for x in [axis - 2.85, axis + 2.85]:
			box("Tunnel portal pier", Vector3(x, 1.55, z), Vector3(0.55, 3.1, 0.47), concrete)
		box("Tunnel portal beam", Vector3(axis, 2.98, z), Vector3(6.2, 0.35, 0.47), concrete)
		box("Tunnel lamp", Vector3(axis, 2.82, z), Vector3(1.25, 0.12, 0.2), lamp, false)
		light_at(Vector3(axis, 2.52, z), 4.8, Color("#ffc77e"), 1.65)
	for z in range(-14, 4):
		box("Tunnel guide dash", Vector3(axis - 1.7, 0.024, z), Vector3(0.12, 0.014, 0.45), paint, false)
	for z in [3.4, -15.6]:
		for x in [axis - 2.45, axis + 2.45]:
			box("Portal bollard", Vector3(x, 0.48, z), Vector3(0.25, 0.96, 0.25), paint)

func build_landscaping() -> void:
	for patch in [
		Vector3(-25, 0.10, 22), Vector3(25, 0.10, 18), Vector3(24, 0.10, -21)
	]:
		box("Raised grass bed", patch, Vector3(10.5, 0.24, 7.6), grass)
		for x in [-5.2, 5.2]:
			box("Planter edge", patch + Vector3(x, 0.045, 0), Vector3(0.23, 0.32, 7.8), concrete)
		for z in [-3.8, 3.8]:
			box("Planter edge", patch + Vector3(0, 0.045, z), Vector3(10.6, 0.32, 0.23), concrete)
		tree_at(patch + Vector3(-2.5, 0.14, -1.15), 1.0)
		tree_at(patch + Vector3(2.7, 0.14, 1.5), 0.78)
		rock_at(patch + Vector3(2.0, 0.46, -2.2), Vector3(1.05, 0.42, 0.72), 0.9)
		rock_at(patch + Vector3(3.15, 0.39, -2.6), Vector3(0.55, 0.28, 0.46), -0.7)

func tree_at(origin: Vector3, size: float) -> void:
	var trunk := CylinderMesh.new()
	trunk.top_radius = 0.13 * size
	trunk.bottom_radius = 0.31 * size
	trunk.height = 3.7 * size
	trunk.radial_segments = 12
	place_mesh(trunk, origin + Vector3.UP * (1.85 * size), wood)
	var trunk_shape := CylinderShape3D.new()
	trunk_shape.radius = trunk.bottom_radius
	trunk_shape.height = trunk.height
	add_obstacle("Tree trunk", origin + Vector3.UP * (1.85 * size), trunk_shape)
	var limb := CylinderMesh.new()
	limb.top_radius = 0.07 * size
	limb.bottom_radius = 0.13 * size
	limb.height = 1.7 * size
	limb.radial_segments = 9
	for side in [-1.0, 1.0]:
		var branch := place_mesh(limb, origin + Vector3(side * 0.48, 2.95, 0) * size, wood)
		branch.rotation.z = -side * 0.59
	var crown := SphereMesh.new()
	crown.radial_segments = 16
	crown.rings = 9
	for offset in [Vector3(0, 4.8, 0), Vector3(-1.05, 4.0, 0.25),
			Vector3(0.9, 4.1, 0.45), Vector3(0.22, 4.1, -0.93), Vector3(-0.3, 3.7, 0.88)]:
		var canopy := place_mesh(crown, origin + offset * size, leaves if offset.x < 0 else new_leaves)
		canopy.scale = Vector3(2.65, 2.25, 2.6) * size
		canopy.rotation.y = offset.z
		treetops.append(canopy)

func rock_at(center: Vector3, dimensions: Vector3, angle: float) -> void:
	var mesh := SphereMesh.new()
	mesh.radial_segments = 14
	mesh.rings = 8
	var surface := SurfaceTool.new()
	surface.create_from(mesh, 0)
	var data := MeshDataTool.new()
	data.create_from_surface(surface.commit(), 0)
	for i in range(data.get_vertex_count()):
		var point := data.get_vertex(i)
		var variation := 1.0 + 0.12 * sin(point.x * 17.0 + point.z * 11.0) * cos(point.y * 13.0)
		data.set_vertex(i, point * variation)
	var irregular := ArrayMesh.new()
	data.commit_to_surface(irregular)
	var boulder := place_mesh(irregular, center, stone)
	boulder.scale = dimensions * 2.0
	boulder.rotation.y = angle
	var mound := SphereShape3D.new()
	mound.radius = dimensions.y
	add_obstacle("Rock collision", center, mound)

func cargo_crate(origin: Vector3, size: float) -> void:
	box("Wooden packing crate", origin + Vector3.UP * size * 0.5, Vector3.ONE * size, wood)
	for x in [-0.39, 0.39]:
		for z in [-0.51, 0.51]:
			box("Packing crate brace", origin + Vector3(x, 0.5, z) * size,
				Vector3(0.12, 1.0, 0.05) * size, concrete, false)

func light_at(center: Vector3, radius: float, color: Color, energy: float) -> void:
	var light := OmniLight3D.new()
	light.position = center
	light.omni_range = radius
	light.light_color = color
	light.light_energy = energy
	add_child(light)

func add_obstacle(label: String, center: Vector3, shape: Shape3D) -> void:
	var body := StaticBody3D.new()
	body.name = label
	body.position = center
	var collision := CollisionShape3D.new()
	collision.shape = shape
	body.add_child(collision)
	add_child(body, true)

func place_mesh(mesh: Mesh, center: Vector3, finish: StandardMaterial3D) -> MeshInstance3D:
	var visual := MeshInstance3D.new()
	visual.mesh = mesh
	visual.material_override = finish
	visual.position = center
	add_child(visual)
	return visual

func container_at(origin: Vector3, finish: StandardMaterial3D) -> void:
	box("Shipping container", origin + Vector3(0, 1.25, 0), Vector3(3, 2.5, 6.2), finish)
	for side in [-1.0, 1.0]:
		for z in range(-5, 6):
			box("Container rib", origin + Vector3(side * 1.52, 1.25, z * 0.52),
				Vector3(0.08, 2.3, 0.13), finish, false)
	for x in [-1.16, 1.16]:
		box("Container latch", origin + Vector3(x, 1.28, 3.14), Vector3(0.06, 1.95, 0.08), pale, false)

func material(color: String) -> StandardMaterial3D:
	var result := StandardMaterial3D.new()
	result.albedo_color = Color(color)
	result.roughness = 0.89
	return result

func textured(tint: String, texture: Texture2D, tiles_per_meter: float) -> StandardMaterial3D:
	var finish := material(tint)
	finish.albedo_texture = texture
	finish.uv1_triplanar = true
	finish.uv1_world_triplanar = true
	finish.uv1_scale = Vector3.ONE * tiles_per_meter
	return finish

func box(label: String, center: Vector3, dimensions: Vector3, finish: StandardMaterial3D,
		solid := true) -> Node3D:
	var piece: Node3D
	if solid:
		piece = StaticBody3D.new()
		if finish == asphalt:
			piece.set_meta("surface_sound", "asphalt")
		elif finish == grass:
			piece.set_meta("surface_sound", "grass")
		elif finish == steel or finish.metallic > 0.4:
			piece.set_meta("surface_sound", "metal")
		var shape := BoxShape3D.new()
		shape.size = dimensions
		var collision := CollisionShape3D.new()
		collision.shape = shape
		piece.add_child(collision)
	else:
		piece = Node3D.new()
	piece.name = label
	piece.position = center
	var mesh := BoxMesh.new()
	mesh.size = dimensions
	var visual := MeshInstance3D.new()
	visual.mesh = mesh
	visual.material_override = finish
	if not solid and maxf(dimensions.x, maxf(dimensions.y, dimensions.z)) < 0.65:
		visual.visibility_range_end = 24.0
		visual.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	piece.add_child(visual)
	add_child(piece, true)
	return piece
