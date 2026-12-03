extends Node3D

const Door = preload("res://game/door.gd")

var yard
var pavers: StandardMaterial3D
var old_metal: StandardMaterial3D
var cardboard: StandardMaterial3D
var water: StandardMaterial3D
var warning: StandardMaterial3D
var faulty_lights: Array[OmniLight3D] = []
var sparks: Array[MeshInstance3D] = []
var drips: Array[AudioStreamPlayer3D] = []
var clock := 0.0
var next_drip := 2.0
var droplet: MeshInstance3D
var seepage_origin := Vector3(-5.45,-0.98,57.42)
var dripped_at := -5.0

func setup(map: Node3D) -> void:
	yard = map
	pavers = yard.textured("#c2b4a4", preload("res://game/art/pavers.jpg"), 0.48)
	old_metal = yard.textured("#8f8676", preload("res://game/art/metal.jpg"), 0.48)
	old_metal.metallic = 0.48
	old_metal.roughness = 0.68
	cardboard = yard.textured("#ba9360", preload("res://game/textures/concrete.jpg"), 1.8)
	warning = yard.material("#deac54")
	warning.metallic = 0.33
	water = yard.material("#78898a")
	water.roughness = 0.16
	water.metallic = 0.35
	build_extension()
	build_garage()
	build_power_room()
	build_guardroom()
	build_bunker()
	build_annex_link()
	dress_original_yard()
	build_horizon()

func build_extension() -> void:
	# The center strip leaves two actual holes in the surface for the stair shafts.
	for limits in [Vector2(-34,-17), Vector2(-13,13), Vector2(17,34)]:
		tile(limits, Vector2(34,64), yard.asphalt)
	for axis in [-15.0, 15.0]:
		tile(Vector2(axis - 2, axis + 2), Vector2(34,45), yard.concrete)
		tile(Vector2(axis - 2, axis + 2), Vector2(53,64), yard.asphalt)
	for x in [-34.0,34.0]:
		yard.box("Wing boundary", Vector3(x, 1.65, 49), Vector3(0.40, 3.3, 30), yard.concrete)
	yard.box("Rear perimeter", Vector3(0, 1.65, 64), Vector3(68, 3.3, 0.45), yard.brick)
	for x in [-22.0, 22.0]:
		yard.box("Cobbled walkway", Vector3(x, 0.012, 37.6), Vector3(16, 0.024, 2.5), pavers)
		scrub(Vector3(x + 4.0, 0, 36.1), 0.46)
	fence(Vector3(-27.5, 0, 35.1), 12, 0.0)
	fence(Vector3(25.5, 0, 35.1), 9, 0.0)

func tile(x: Vector2, z: Vector2, finish: StandardMaterial3D) -> void:
	yard.box("Ground section", Vector3((x.x + x.y) * 0.5, -0.27, (z.x + z.y) * 0.5),
		Vector3(x.y - x.x, 0.54, z.y - z.x), finish)

func shell(center: Vector3, size: Vector3, doorway: float, finish: Material, reverse := false) -> void:
	var entry_z := center.z - size.z * 0.5
	var exit_z := center.z + size.z * 0.5
	var y := center.y + size.y * 0.5
	for side in [-1.0,1.0]:
		yard.box("Room side wall", Vector3(center.x + size.x * side * 0.5, y, center.z),
			Vector3(0.32, size.y, size.z), finish)
		var wing := (size.x - doorway) * 0.5
		yard.box("Entrance side wall", Vector3(center.x + side * (doorway + wing) * 0.5, y, entry_z),
			Vector3(wing, size.y, 0.31), finish)
	yard.box("Room back wall", Vector3(center.x, y, exit_z), Vector3(size.x, size.y, 0.32), finish)
	yard.box("Room roof", Vector3(center.x, center.y + size.y, center.z),
		Vector3(size.x + 0.3, 0.26, size.z + 0.32), yard.ceiling)
	yard.box("Door header", Vector3(center.x, center.y + (size.y + 2.2) * 0.5, entry_z),
		Vector3(doorway, size.y - 2.2, 0.34), finish)
	door_at(Vector3(center.x - doorway * 0.5, center.y, entry_z), doorway, 0.0)
	if reverse:
		yard.box("Rear safety stripe", Vector3(center.x, center.y + 0.48, exit_z - 0.18),
			Vector3(size.x - 0.45, 0.12, 0.032), warning, false)

func door_at(hinge: Vector3, width: float, angle: float) -> void:
	for side in [0.0, 1.0]:
		var span := Vector3(cos(angle), 0, -sin(angle))
		yard.box("Steel door jamb", hinge + span * (width * side + (side - 0.5) * 0.14)
			+ Vector3.UP * 1.1, Vector3(0.12, 2.2, 0.23), old_metal)
	var slab := Door.new()
	slab.setup(hinge, width, angle, old_metal, yard.steel)
	add_child(slab)

func build_garage() -> void:
	shell(Vector3(-15, 0, 46), Vector3(14, 4.5, 15), 2.0, yard.brick, true)
	sign_at(Vector3(-15, 2.81, 38.31), "SERVICE GARAGE", Vector2(3.4,0.56), PI)
	poster(Vector3(-19.5, 1.82, 38.34), preload("res://game/art/skyline.jpg"), PI, true)
	poster(Vector3(-19.49, 1.83, 38.30), preload("res://game/art/mountains.jpg"), PI, false)
	poster(Vector3(-19.2, 2.15, 53.29), preload("res://game/art/forest.jpg"), PI, false, true)
	var bench := Vector3(-20.3, 0, 43.2)
	yard.box("Workshop bench top", bench + Vector3(0,0.91,0), Vector3(2.6,0.12,1.10), yard.wood)
	for x in [-1.05,1.05]:
		for z in [-0.41,0.41]:
			yard.box("Bench leg", bench + Vector3(x,0.45,z), Vector3(0.12,0.90,0.12), yard.steel)
	yard.box("Tool board", bench + Vector3(0,1.6,0.59), Vector3(2.67,0.95,0.11), yard.wood)
	for i in range(6):
		var tool: Node3D = yard.box("Hanging hand tool", bench + Vector3(-0.94 + 0.32 * i,1.61,0.509),
			Vector3(0.044,0.27 + 0.031 * (i % 3),0.036), old_metal, false)
		tool.rotation.z = 0.19 * sin(float(i))
	mug(bench + Vector3(0.77,0.98,0.18))
	var tape_roll := TorusMesh.new()
	tape_roll.outer_radius = 0.058
	tape_roll.inner_radius = 0.032
	yard.place_mesh(tape_roll, bench+Vector3(0.17,0.99,-0.12),warning)
	var rubber := yard.material("#3c3934") as StandardMaterial3D
	for i in range(2):
		var tire_scuff: Node3D = yard.box("Old tire scuff",Vector3(-15.65 + i*1.35,0.007,41.1),
			Vector3(0.22,0.012,4.15),rubber,false)
		tire_scuff.rotation.y = -0.08
	cargo(Vector3(-11.4,0,42.7), Vector3(0.78,0.68,0.60), 0.26, true)
	cargo(Vector3(-10.45,0,43.1), Vector3(1.10,0.86,0.86), -0.21, false)
	cargo(Vector3(-10.3,0.86,43.13), Vector3(0.59,0.40,0.46), 0.38, false)
	cargo(Vector3(-20.4,0,50.1), Vector3(0.70,0.55,1.06), 0.54, true)
	yard.box("Mechanic floor grate", Vector3(-15,0.017,42),Vector3(1.9,0.034,1.18),old_metal)
	yard.box("Oil-marked workshop slab", Vector3(-18.4,0.005,42.6),
		Vector3(3.9,0.010,2.3), yard.asphalt, false)
	for x in [-19.0,-11.0]:
		bunker_lamp(Vector3(x,4.14,44.7), false)
	for x in [-17.12,-12.88]:
		yard.box("Shaft side rail", Vector3(x,0.57,48.8),Vector3(0.13,1.12,7.65),yard.steel)
	sign_at(Vector3(-17.2,1.25,44.0),"BASEMENT  >",Vector2(1.55,0.35),0.0)

func build_power_room() -> void:
	shell(Vector3(15,0,45.9),Vector3(11,3.65,15.1),1.45,yard.concrete)
	sign_at(Vector3(15,2.62,38.17),"DANGER  /  ELECTRICAL",Vector2(2.9,0.57),PI)
	var cabinet := Vector3(19.4,1.15,43.4)
	yard.box("Breaker cabinet",cabinet,Vector3(1.05,2.13,1.2),yard.steel)
	for i in range(4):
		yard.box("Breaker switch",cabinet + Vector3(-0.54,0.4-i*0.21,-0.15),
			Vector3(0.06,0.087,0.41),old_metal,false)
	yard.box("Power lamp",cabinet + Vector3(-0.57,0.73,0.20),Vector3(0.07,0.08,0.08),yard.lamp,false)
	for x in [18.8,19.0,19.2]:
		yard.box("Exposed power conduit",Vector3(x,3.04,45.2),Vector3(0.055,0.064,8.0),old_metal,false)
	yard.box("Power-room grate",Vector3(15,0.020,42.0),Vector3(3.65,0.040,1.4),old_metal)
	for x in [12.88,17.12]:
		yard.box("Shaft side rail", Vector3(x,0.57,48.8),Vector3(0.13,1.12,7.65),yard.steel)
	bunker_lamp(Vector3(15,3.32,42.6),false)
	ambient_at(cabinet,preload("res://game/audio/hum.wav"),-20,true)

func build_guardroom() -> void:
	shell(Vector3(2,0,36.8),Vector3(7.2,3.1,4.7),1.2,yard.concrete)
	sign_at(Vector3(2,2.63,34.26),"GATE OFFICE",Vector2(2.2,0.39),PI)
	yard.box("Office floor finish",Vector3(2,0.012,36.8),Vector3(6.7,0.024,4.25),pavers)
	yard.box("Guard station desk",Vector3(4.36,0.44,36.75),Vector3(1.55,0.88,0.85),yard.wood)
	var paper: StandardMaterial3D = yard.material("#d1c8a8")
	for i in range(3):
		var sheet: Node3D = yard.box("Visitor log sheet",Vector3(4.1+0.055*i,0.889+0.002*i,36.57),
			Vector3(0.28,0.002,0.21),paper,false)
		sheet.rotation.y = -0.31 + 0.11 * i
	mug(Vector3(4.72,0.89,36.9))
	poster(Vector3(3.8,1.96,38.98),preload("res://game/art/mountains.jpg"),PI,false,true)
	sign_at(Vector3(-0.07,1.85,38.98),"GARAGE   /   BAY 02\nTUNNEL   /   POWER",Vector2(2.05,0.55),PI)
	bunker_lamp(Vector3(2,2.78,36.6),false)

func build_bunker() -> void:
	var floor_y := -3.85
	# Both stairs open onto the transverse corridor. A side chamber branches north.
	for x in [-15.0,15.0]:
		descending_stairs(x, floor_y)
		yard.box("Underground landing",Vector3(x,floor_y-0.12,53.84),Vector3(4.1,0.24,2.3),yard.concrete)
		for side in [-1.0,1.0]:
			yard.box("Stair retaining wall",Vector3(x+2.03*side,-2.01,49.7),
				Vector3(0.2,4.0,9.4),yard.concrete)
		bunker_lamp(Vector3(x,-0.58,51.72),false)
	yard.box("Bunker corridor floor",Vector3(0,floor_y-0.16,56.9),Vector3(34.3,0.32,4.6),pavers)
	yard.box("Bunker corridor ceiling",Vector3(0,-0.51,56.9),Vector3(34.3,0.24,4.6),yard.ceiling)
	yard.box("Corridor south wall",Vector3(0,-2.18,59.23),Vector3(34.3,3.35,0.28),yard.brick)
	for side in [-1.0,1.0]:
		yard.box("Corridor end",Vector3(17.13*side,-2.18,56.9),Vector3(0.24,3.35,4.6),yard.brick)
		for x in [3.10,9.5]:
			yard.box("Corridor north wall",Vector3(x*side,-2.18,54.57),
				Vector3(5.98,3.35,0.24),yard.brick)
	yard.box("Bunker branch floor",Vector3(0,floor_y-0.14,50.8),Vector3(4.0,0.28,8.5),yard.concrete)
	yard.box("Bunker branch ceiling",Vector3(0,-0.52,50.8),Vector3(4.0,0.24,8.5),yard.ceiling)
	for x in [-2.17,2.17]:
		yard.box("Bunker branch sides",Vector3(x,-2.14,50.58),Vector3(0.32,3.40,8.45),yard.brick)
	yard.box("Shelter chamber floor",Vector3(0,floor_y-0.135,43.65),Vector3(8,0.27,6.3),yard.concrete)
	yard.box("Shelter chamber ceiling",Vector3(0,-0.52,43.65),Vector3(8,0.24,6.3),yard.ceiling)
	yard.box("Shelter rear wall",Vector3(0,-2.13,40.4),Vector3(8,3.45,0.35),yard.brick)
	for side in [-1.0,1.0]:
		yard.box("Shelter return wall",Vector3(side*3.0,-2.13,46.73),Vector3(2,3.45,0.20),yard.brick)
		if side > 0:
			yard.box("Shelter side wall",Vector3(4,-2.13,43.65),Vector3(0.3,3.45,6.5),yard.brick)
	for z in [41.03,46.22]:
		yard.box("Shelter side return",Vector3(-4,-2.13,z),Vector3(0.3,3.45,1.1),yard.brick)
	door_at(Vector3(-0.73,floor_y,50.0),1.46,0.0)
	for x in [-1.45,1.45]:
		yard.box("Shelter door partition",Vector3(x,floor_y+1.52,50),Vector3(1.48,3.05,0.25),yard.concrete)
	yard.box("Shelter door lintel",Vector3(0,floor_y+2.64,50),Vector3(1.52,0.9,0.25),yard.concrete)
	for x in [-13.0,-8.7,-4.5,0.0,4.5,8.7,13.0]:
		bunker_lamp(Vector3(x,-0.79,56.55),x == -8.7 or x == 4.5)
	for z in [43.4,48.0,52.2]:
		bunker_lamp(Vector3(0,-0.79,z),z == 48.0)
	sign_at(Vector3(-11.4,-2.18,59.05),"GARAGE STAIR  /  01",Vector2(2.0,0.39),PI)
	sign_at(Vector3(11.45,-2.18,59.05),"POWER STAIR  /  02",Vector2(2.0,0.39),PI)
	sign_at(Vector3(2.2,-2.16,54.43),"SHELTER  <",Vector2(1.55,0.35),PI)
	for x in [-15.0,-14.82,14.82,15.0]:
		yard.box("Ceiling conduit",Vector3(x,-0.84,56.7),Vector3(0.046,0.07,3.8),old_metal,false)
	yard.box("Seepage puddle",Vector3(-5.0,floor_y+0.012,57.5),Vector3(1.85,0.024,0.85),water,false)
	drips.append(ambient_at(Vector3(-5.45,-3.7,57.42),preload("res://game/audio/drip.wav"),-13,false))
	droplet = yard.place_mesh(SphereMesh.new(),seepage_origin,water)
	droplet.scale = Vector3(0.065,0.10,0.065)
	droplet.hide()
	ambient_at(Vector3(10.5,-1.7,58.6),preload("res://game/audio/hum.wav"),-23,true)
	yard.box("Shelter bench",Vector3(-2.44,floor_y+0.43,41.0),Vector3(2.51,0.86,0.66),yard.wood)
	cargo(Vector3(2.65,floor_y,42.1),Vector3(0.89,0.70,0.69),0.33,true)

func descending_stairs(x: float, floor_y: float, start_z := 45.03, direction := 1.0) -> void:
	var run := 7.95
	var height := -floor_y
	var steps := 24
	for n in range(steps):
		var tread_height := -height * float(n + 1) / steps
		var z := start_z + direction * (n + 0.5) * run / steps
		yard.box("Precast bunker stair",Vector3(x,tread_height-0.095,z),
			Vector3(3.72,0.19,run/steps),yard.concrete,false)
		yard.box("Stair edge strip",Vector3(x,tread_height+0.003,z+direction*0.104),
			Vector3(3.7,0.01,0.056),old_metal,false)
	var ramp: Node3D = yard.box("Bunker stair collision",Vector3(x,floor_y*0.5-0.111,start_z+direction*run*0.5),
		Vector3(3.77,0.23,Vector2(run,height).length()),yard.concrete)
	ramp.get_child(1).hide()
	ramp.rotation.x = direction * atan2(height,run)

func build_annex_link() -> void:
	var floor_y := -3.85
	descending_stairs(-22.0,floor_y,-1.03,-1.0)
	yard.box("Annex lower landing",Vector3(-22,floor_y-0.14,-10.51),
		Vector3(4.0,0.28,3.1),yard.concrete)
	for x in [-24.13,-19.87]:
		yard.box("Annex shaft retaining wall",Vector3(x,-1.92,-5.3),Vector3(0.26,3.88,9.3),yard.brick)
		yard.box("Annex shaft lip rail",Vector3(x,0.52,-5.1),Vector3(0.10,1.04,8.48),yard.steel)
	yard.box("Annex shaft far rail",Vector3(-22,0.52,-9.14),Vector3(3.9,1.04,0.12),yard.steel)
	# A west passage bends around the stair shaft and runs back to the shelter.
	yard.box("Service passage floor",Vector3(-26,floor_y-0.14,17.28),Vector3(3.9,0.28,56.94),yard.concrete)
	yard.box("Service passage roof",Vector3(-26,-0.50,16.81),Vector3(3.9,0.22,56.0),yard.ceiling)
	yard.box("Service passage west wall",Vector3(-28.06,-2.16,16.81),Vector3(0.25,3.38,56.1),yard.brick)
	yard.box("Service passage east wall",Vector3(-23.96,-2.16,16.82),Vector3(0.25,3.38,51.44),yard.brick)
	yard.box("Annex landing north wall",Vector3(-23.95,-2.15,-12.16),Vector3(8.25,3.4,0.24),yard.brick)
	yard.box("Annex landing cover",Vector3(-23.95,-0.49,-10.57),Vector3(8.0,0.22,3.03),yard.ceiling)
	yard.box("Annex crossover floor",Vector3(-24.0,floor_y-0.14,-10.56),Vector3(4.3,0.28,3.11),yard.concrete)
	yard.box("Shelter west link floor",Vector3(-14.98,floor_y-0.14,43.68),Vector3(22.0,0.28,4.0),pavers)
	yard.box("Shelter west link roof",Vector3(-14.0,-0.49,43.68),Vector3(24.3,0.23,4.0),yard.ceiling)
	yard.box("Shelter west link north wall",Vector3(-13.96,-2.17,41.60),Vector3(20.0,3.36,0.22),yard.brick)
	yard.box("Shelter west link south wall",Vector3(-15.94,-2.17,45.75),Vector3(24.32,3.36,0.22),yard.brick)
	for z in [-9.95,-3.3,3.7,10.7,17.7,24.7,31.7,38.7,43.7]:
		bunker_lamp(Vector3(-26,-0.77,z), z == 17.7)
	for x in [-22.0,-15.6,-9.2]:
		bunker_lamp(Vector3(x,-0.77,43.7),false)
	sign_at(Vector3(-22,1.16,-9.68),"SERVICE STAIR  /  03",Vector2(2.30,0.42),0.0)
	sign_at(Vector3(-5.1,-2.11,45.59),"ANNEX  /  03  >",Vector2(1.65,0.37),PI)

func bunker_lamp(center: Vector3, faulty: bool) -> void:
	var lens := CapsuleMesh.new()
	lens.radius = 0.115
	lens.height = 0.86
	lens.radial_segments = 12
	lens.rings = 5
	var body: MeshInstance3D = yard.place_mesh(lens, center, yard.lamp)
	body.rotation.z = PI * 0.5
	yard.box("Lamp backing",center + Vector3.UP * 0.08,Vector3(0.95,0.13,0.36),old_metal,false)
	for x in range(-3,4):
		yard.box("Lamp guard rib",center+Vector3(x*0.112,-0.102,0),
			Vector3(0.018,0.035,0.27),yard.steel,false)
	for z in [-0.133,0.133]:
		yard.box("Lamp guard edge",center+Vector3(0,-0.102,z),
			Vector3(0.88,0.041,0.024),yard.steel,false)
	var light := OmniLight3D.new()
	light.position = center - Vector3.UP * 0.26
	light.light_color = Color("#ffbf66")
	light.light_energy = 1.46
	light.omni_range = 5.6
	add_child(light)
	if faulty:
		faulty_lights.append(light)
		var spark: MeshInstance3D = yard.place_mesh(PrismMesh.new(),center + Vector3(0.32,-0.30,0.08),yard.lamp)
		spark.scale = Vector3(0.016,0.16,0.015)
		spark.hide()
		sparks.append(spark)

func _physics_process(delta: float) -> void:
	clock += delta
	for i in range(faulty_lights.size()):
		var cycle := fmod(clock + 2.13 * i, 9.8 + i)
		var outage := cycle > 6.4 and cycle < 6.94 and sin(cycle * 89.0) > 0.06
		faulty_lights[i].light_energy = 0.21 if outage else 1.38 + sin(clock * 6.0 + i) * 0.08
		sparks[i].visible = cycle > 6.44 and cycle < 6.58 and not outage
		sparks[i].rotation.z = sin(clock * 53.0) * 0.85
	if clock >= next_drip:
		next_drip = clock + randf_range(2.7,6.4)
		dripped_at = clock
		droplet.show()
	var falling_for := clock - dripped_at
	if droplet.visible:
		droplet.position = seepage_origin - Vector3.UP * 4.9 * falling_for * falling_for
		if droplet.position.y < -3.81:
			droplet.hide()
			for drip in drips:
				if DisplayServer.get_name() != "headless":
					drip.play()

func ambient_at(center: Vector3, stream: AudioStreamWAV, volume: float, looped: bool) -> AudioStreamPlayer3D:
	var audio := AudioStreamPlayer3D.new()
	audio.stream = stream
	if looped:
		var loop := stream.duplicate() as AudioStreamWAV
		loop.loop_mode = AudioStreamWAV.LOOP_FORWARD
		loop.loop_begin = 0
		loop.loop_end = int(loop.get_length() * loop.mix_rate)
		audio.stream = loop
	audio.position = center
	audio.unit_size = 2.6
	audio.max_distance = 9
	audio.volume_db = volume
	add_child(audio)
	if looped and DisplayServer.get_name() != "headless":
		audio.play()
	return audio

func sign_at(center: Vector3, wording: String, dimensions: Vector2, angle: float) -> void:
	var sign_root := Node3D.new()
	sign_root.position = center
	sign_root.rotation.y = angle
	add_child(sign_root)
	var mesh := SurfaceTool.new()
	mesh.begin(Mesh.PRIMITIVE_TRIANGLES)
	for grid_y in range(2):
		for grid_x in range(5):
			for corner in [Vector2(0,0),Vector2(1,0),Vector2(0,1),Vector2(1,0),Vector2(1,1),Vector2(0,1)]:
				var uv := Vector2((grid_x + corner.x)/5.0, (grid_y + corner.y)/2.0)
				var bend := 0.077 * pow(uv.x,5.0) * (1.0-uv.y) - 0.027 * sin(uv.x*PI)
				mesh.set_uv(uv)
				mesh.add_vertex(Vector3((uv.x-0.5)*dimensions.x,(uv.y-0.5)*dimensions.y,bend))
	mesh.generate_normals()
	var plate := MeshInstance3D.new()
	plate.mesh = mesh.commit()
	var finish := yard.textured("#e1bc71",preload("res://game/art/metal.jpg"),0.8) as StandardMaterial3D
	finish.metallic = 0.28
	finish.cull_mode = BaseMaterial3D.CULL_DISABLED
	plate.material_override = finish
	sign_root.add_child(plate)
	small_part(sign_root,Vector3(0,-dimensions.y*0.48,-0.012),
		Vector3(dimensions.x,0.022,0.035),old_metal)
	for x in [-0.45,0.45]:
		for y in [-0.37,0.37]:
			small_part(sign_root,Vector3(x*dimensions.x,y*dimensions.y,0.055),
				Vector3(0.034,0.035,0.033),old_metal)
	var rust := yard.material("#77523b") as StandardMaterial3D
	for i in range(5):
		var chip := small_part(sign_root,Vector3((0.22+i*0.069)*dimensions.x,
			(-0.45+0.021*i)*dimensions.y,0.057),Vector3(0.025+i*0.005,0.026,0.005),rust)
		chip.rotation.z = sin(i*1.7)*0.22
	var label := Label3D.new()
	label.text = wording
	label.font_size = 48
	label.pixel_size = minf(dimensions.x / (maxi(12,wording.length())*29.0),dimensions.y/85.0)
	label.outline_size = 0
	label.modulate = Color("#201c18")
	label.position.z = 0.048
	label.shaded = true
	label.double_sided = false
	sign_root.add_child(label)

func poster(center: Vector3, photo: Texture2D, angle: float, under: bool, framed := false) -> void:
	var poster_root := Node3D.new()
	poster_root.position = center
	poster_root.rotation.y = angle
	poster_root.rotation.z = 0.071 if under else -0.047
	add_child(poster_root)
	var verts := PackedVector3Array([
		Vector3(-0.63,-0.42,0),Vector3(0.45,-0.40,0),Vector3(0.33,-0.22,0.02),
		Vector3(0.61,-0.11,0.058),Vector3(0.63,0.42,0.003),Vector3(-0.63,0.42,0.0)])
	if under or framed:
		verts[1] = Vector3(0.62,-0.42,0)
		verts[2] = Vector3(0.63,-0.25,0)
		verts[3] = Vector3(0.63,0.05,0)
	var mesh := SurfaceTool.new()
	mesh.begin(Mesh.PRIMITIVE_TRIANGLES)
	for index in [0,1,2,0,2,5,2,3,4,2,4,5]:
		var v := verts[index]
		mesh.set_uv(Vector2(v.x/1.26 + 0.5,0.5-v.y/0.84))
		mesh.add_vertex(v)
	mesh.generate_normals()
	var image := MeshInstance3D.new()
	image.mesh = mesh.commit()
	var finish := StandardMaterial3D.new()
	finish.albedo_color = Color("#a7a096") if not framed else Color("#cfc9b9")
	finish.albedo_texture = photo
	finish.cull_mode = BaseMaterial3D.CULL_DISABLED
	finish.roughness = 0.95
	image.material_override = finish
	poster_root.add_child(image)
	for x in [-0.47,0.44]:
		small_part(poster_root,Vector3(x,0.381,0.019),Vector3(0.09,0.054,0.011),warning)
	if framed:
		for x in [-0.65,0.65]:
			small_part(poster_root,Vector3(x,0,0.024),Vector3(0.055,0.92,0.045),yard.wood)
		for y in [-0.43,0.43]:
			small_part(poster_root,Vector3(0,y,0.024),Vector3(1.34,0.055,0.045),yard.wood)

func cargo(origin: Vector3, size: Vector3, angle: float, opened: bool) -> void:
	var root := AnimatableBody3D.new()
	root.position = origin
	root.rotation.y = angle
	add_child(root)
	var shape := BoxShape3D.new()
	shape.size = size
	var collision := CollisionShape3D.new()
	collision.shape = shape
	collision.position.y = size.y*0.5
	root.add_child(collision)
	var tape: StandardMaterial3D = yard.material("#8c623e")
	var paper: StandardMaterial3D = yard.material("#d5cbb5")
	if not opened:
		small_part(root,Vector3.UP*size.y*0.5,size,cardboard)
		small_part(root,Vector3(0,size.y+0.006,0),Vector3(size.x*0.91,0.008,0.09),tape)
	else:
		small_part(root,Vector3(0,0.028,0),Vector3(size.x,0.056,size.z),cardboard)
		for side in [-1.0,1.0]:
			small_part(root,Vector3(side*(size.x-0.025)*0.5,size.y*0.5,0),
				Vector3(0.025,size.y,size.z),cardboard)
			small_part(root,Vector3(0,size.y*0.5,side*(size.z-0.025)*0.5),
				Vector3(size.x,size.y,0.025),cardboard)
			var flap := small_part(root,Vector3(side*(size.x*0.5+0.082),size.y+0.039,0),
				Vector3(size.x*0.31,0.019,size.z*0.99),cardboard)
			flap.rotation.z = side * 0.31
	small_part(root,Vector3(-0.12,size.y*0.58,size.z*0.5+0.002),
		Vector3(0.19,0.128,0.006),paper)
	for i in range(7):
		small_part(root,Vector3(-0.194+i*0.019,size.y*0.58-0.037,size.z*0.5+0.007),
			Vector3(0.007+0.002*(i%3),0.033,0.004),yard.ceiling)

func mug(center: Vector3) -> void:
	var enamel: StandardMaterial3D = yard.material("#b2a091")
	var coffee: StandardMaterial3D = yard.material("#392b24")
	var cup := CylinderMesh.new()
	cup.top_radius = 0.048
	cup.bottom_radius = 0.039
	cup.height = 0.10
	cup.radial_segments = 18
	yard.place_mesh(cup,center+Vector3.UP*0.05,enamel)
	var rim := TorusMesh.new()
	rim.inner_radius = 0.039
	rim.outer_radius = 0.05
	rim.rings = 16
	rim.ring_segments = 9
	yard.place_mesh(rim,center+Vector3.UP*0.1,enamel)
	var fill := CylinderMesh.new()
	fill.top_radius = 0.038
	fill.bottom_radius = 0.038
	fill.height = 0.003
	yard.place_mesh(fill,center+Vector3.UP*0.099,coffee)
	var grip := TorusMesh.new()
	grip.outer_radius = 0.033
	grip.inner_radius = 0.022
	grip.rings = 12
	grip.ring_segments = 8
	var handle: MeshInstance3D = yard.place_mesh(grip,center+Vector3(0.059,0.056,0),enamel)
	handle.rotation.x = PI*0.5

func small_part(root: Node3D, center: Vector3, dimensions: Vector3, finish: Material) -> MeshInstance3D:
	var visual := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = dimensions
	visual.mesh = box
	visual.material_override = finish
	visual.position = center
	if maxf(dimensions.x,maxf(dimensions.y,dimensions.z)) < 0.34:
		visual.visibility_range_end = 18.0
		visual.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(visual)
	return visual

func fence(center: Vector3, width: float, angle: float) -> void:
	var root := StaticBody3D.new()
	root.position = center
	root.rotation.y = angle
	add_child(root)
	var barrier := BoxShape3D.new()
	barrier.size = Vector3(width,2.1,0.13)
	var collision := CollisionShape3D.new()
	collision.shape = barrier
	collision.position.y = 1.05
	root.add_child(collision)
	for x in [-width/2,-width/4,0,width/4,width/2]:
		small_part(root,Vector3(x,1.10,0),Vector3(0.082,2.2,0.083),old_metal)
	for y in [0.18,2.05]:
		small_part(root,Vector3(0,y,0),Vector3(width,0.064,0.063),yard.steel)
	var mesh := SurfaceTool.new()
	mesh.begin(Mesh.PRIMITIVE_LINES)
	for i in range(int(width/0.15)+12):
		for side in [-1.0,1.0]:
			var x := -width*0.5-1.05+i*0.15
			var a := maxf(-width*0.5, x)
			var b := minf(width*0.5, x+1.05)
			if b > a:
				mesh.add_vertex(Vector3(a,1.15 + side*(-0.95+(a-x)*1.8),0))
				mesh.add_vertex(Vector3(b,1.15 + side*(-0.95+(b-x)*1.8),0))
	var wire := MeshInstance3D.new()
	wire.mesh = mesh.commit()
	wire.material_override = old_metal
	root.add_child(wire)

func scrub(center: Vector3, scale: float) -> void:
	var mesh := SurfaceTool.new()
	mesh.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(14):
		var angle := i * 2.399
		var direction := Vector3(cos(angle),0,sin(angle))
		var root := center + direction * (0.036 * (i%6))
		var width := direction.cross(Vector3.UP) * 0.021
		mesh.add_vertex(root-width)
		mesh.add_vertex(root+width)
		mesh.add_vertex(root+direction*0.15 + Vector3.UP*(0.17+0.021*(i%5))*scale)
	mesh.generate_normals()
	var material := yard.material("#66744a") as StandardMaterial3D
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	yard.place_mesh(mesh.commit(),Vector3.ZERO,material)

func dress_original_yard() -> void:
	fence(Vector3(18.8,0,0.8),10.3,PI*0.5)
	sign_at(Vector3(13.2,2.35,-6.6),"LOADING  /  BAY 02",Vector2(2.55,0.53),0.0)
	sign_at(Vector3(-2.0,4.3,-3.64),"STORAGE  /  01",Vector2(3.4,0.6),0.0)
	sign_at(Vector3(-24.0,5.84,2.75),"MAINTENANCE  /  OFFICE",Vector2(3.0,0.5),0.0)
	door_at(Vector3(-24.77,3,2.47),1.54,0.0)
	for x in [-26.18,-21.82]:
		yard.box("Upper office entry wall",Vector3(x,4.10,2.50),Vector3(2.83,2.20,0.38),yard.brick)
	yard.box("Upper office door lintel",Vector3(-24,5.51,2.50),Vector3(6.0,0.66,0.38),yard.brick)
	yard.box("Upper office desk",Vector3(-28.3,3.48,0.4),Vector3(1.72,0.96,0.76),yard.wood)
	mug(Vector3(-28.03,3.965,0.42))
	poster(Vector3(-27.7,4.7,-10.25),preload("res://game/art/forest.jpg"),0.0,false,true)
	yard.box("Upper office filing cabinet",Vector3(-19,3.69,-8.5),Vector3(0.72,1.38,0.62),yard.steel)
	for i in range(3):
		yard.box("Office cabinet drawer",Vector3(-19,3.23+i*0.40,-8.15+i*0.04),
			Vector3(0.65,0.34,0.14),old_metal,false)
	for i in range(6):
		var patch: Node3D = yard.box("Asphalt repair seam",Vector3(-9.3+i*3.7,0.008,25.5+sin(float(i))*3),
			Vector3(1.15+i*0.12,0.015,1.55),yard.concrete,false)
		patch.rotation.y = sin(i*2.0)*0.55
		scrub(patch.position + Vector3(0.44,0.004,0.72),0.8)
	for x in [-3.65,4.15]:
		var plate: Node3D = yard.box("Bolted yard plate",Vector3(x,0.019,20),Vector3(2.0,0.038,1.65),old_metal)
		plate.rotation.y = x*0.05
		for bolt in [Vector2(-0.87,-0.7),Vector2(-0.87,0.7),Vector2(0.87,-0.7),Vector2(0.87,0.7)]:
			small_part(plate,Vector3(bolt.x,0.025,bolt.y),Vector3(0.072,0.025,0.072),yard.ceiling)
	yard.box("Rain puddle",Vector3(-8,0.019,27.8),Vector3(3.6,0.014,1.18),water,false)
	for i in range(11):
		yard.box("Steel drain bar",Vector3(-11.16+i*0.115,0.024,27.18),
			Vector3(0.058,0.031,0.43),old_metal,false)
	for i in range(18):
		var z := 1.75+i*0.41
		var x := 3.8+0.094*i*i/3.0
		for side in [-1.0,1.0]:
			var track: Node3D = yard.box("Faded freight trolley track",Vector3(x+side*0.42,0.01,z),
				Vector3(0.051,0.009,0.48),yard.ceiling,false)
			track.rotation.y = atan2(0.0627*i,0.41)
	yard.box("Bay rubber bumper",Vector3(12.37,1.1,-4.89),Vector3(0.35,0.56,0.19),yard.ceiling)
	yard.box("Bay rubber bumper",Vector3(16.63,1.1,-4.89),Vector3(0.35,0.56,0.19),yard.ceiling)
	for i in range(3):
		cargo(Vector3(-8.25+i*1.04,0,-11.5+sin(float(i))*0.44),
			Vector3(0.65+i*0.11,0.47+i*0.13,0.60),i*0.34-0.26,i==1)
	for x in [-12.5,4.5]:
		yard.box("Warehouse shelving upright",Vector3(x,1.3,-16.5),Vector3(0.15,2.60,0.16),old_metal)
		yard.box("Warehouse shelving upright",Vector3(x+2.4,1.3,-16.5),Vector3(0.15,2.60,0.16),old_metal)
		for y in [0.28,1.21,2.15]:
			yard.box("Warehouse shelf",Vector3(x+1.2,y,-16.5),Vector3(2.5,0.11,0.79),yard.wood)

func build_horizon() -> void:
	var distant: StandardMaterial3D = yard.material("#596468")
	for i in range(12):
		var height := 3.3 + 4.2 * absf(sin(i*1.9))
		var center := Vector3(-49+i*9.0,height*0.5,-36.0-3.0*(i%3))
		yard.box("Distant roofline",center,Vector3(6.8,height,6.3),distant,false)
		yard.box("Roof edge",center+Vector3.UP*height*0.49,Vector3(7.18,0.23,6.61),yard.ceiling,false)
	for x in [-38,23,46]:
		yard.box("Distant utility mast",Vector3(x,7,-44),Vector3(0.24,14,0.27),distant,false)
		yard.box("Utility crossarm",Vector3(x,12.7,-44),Vector3(3.5,0.18,0.19),distant,false)
