extends Node3D

const Player = preload("res://game/player.gd")

var concrete := material("#7f8a8a")
var asphalt := material("#303b41")
var steel := material("#1e4550")
var orange := material("#c36338")
var paint := material("#ebbf63")
var ceiling := material("#263039")
var pale := material("#c4cecb")
var player := Player.new()

func _ready() -> void:
	var sky_material := ProceduralSkyMaterial.new()
	sky_material.sky_top_color = Color("#5686a1")
	sky_material.sky_horizon_color = Color("#b9d3d7")
	var sky := Sky.new()
	sky.sky_material = sky_material
	var environment := Environment.new()
	environment.background_mode = Environment.BG_SKY
	environment.sky = sky
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color("#acbed5")
	environment.ambient_light_energy = 0.58
	var world := WorldEnvironment.new()
	world.environment = environment
	add_child(world)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-51, -37, 0)
	sun.light_color = Color("#ffe1ac")
	sun.light_energy = 0.95
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 48.0
	add_child(sun)

	build_yard()
	player.position = Vector3(0, 0.1, 15)
	add_child(player)

	var canvas := CanvasLayer.new()
	add_child(canvas)
	var hud := Control.new()
	hud.set_script(preload("res://game/hud.gd"))
	hud.player = player
	hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	canvas.add_child(hud)

func build_yard() -> void:
	box("Asphalt floor", Vector3(0, -0.3, 0), Vector3(40, 0.6, 44), asphalt)
	box("West boundary", Vector3(-20, 2, 0), Vector3(0.5, 4, 44), concrete)
	box("East boundary", Vector3(20, 2, 0), Vector3(0.5, 4, 44), concrete)
	box("South boundary", Vector3(0, 2, 22), Vector3(40, 4, 0.5), concrete)
	box("North boundary", Vector3(0, 2, -22), Vector3(40, 4, 0.5), concrete)

	box("Warehouse west wall", Vector3(-15, 2.5, -13), Vector3(0.5, 5, 18), steel)
	box("Warehouse east wall", Vector3(10, 2.5, -13), Vector3(0.5, 5, 18), steel)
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

	for z in range(-2, 21, 3):
		box("Lane dash", Vector3(0, 0.008, z), Vector3(0.14, 0.012, 1.4), paint, false)
	for x in range(-18, 19, 3):
		box("Concrete joint", Vector3(x, 0.006, 16), Vector3(0.025, 0.01, 11.6), ceiling, false)
	for x in [-18, 18]:
		box("Yard curb", Vector3(x, 0.11, 10), Vector3(0.3, 0.22, 23), pale)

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

func box(label: String, center: Vector3, dimensions: Vector3, finish: StandardMaterial3D,
		solid := true) -> Node3D:
	var piece: Node3D
	if solid:
		piece = StaticBody3D.new()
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
	piece.add_child(visual)
	add_child(piece, true)
	return piece
