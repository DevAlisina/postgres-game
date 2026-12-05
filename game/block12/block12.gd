extends "res://game/match/match_world.gd"
## Engine adapter for the approved Block 12 Pages layout. Source of truth:
## tools/block12/layout.mjs and stairs.mjs; regenerate with export_layout.mjs.
const Door = preload("res://game/door.gd")
const ROOT := "res://game/block12/"
const PALETTE := {
	"plaster":"72645a", "concrete":"59514b", "wainscot":"323e3d", "trim":"71685a",
	"skirting":"2c302f", "wood":"665042", "tile":"766f65", "smalltile":"65716e",
	"tilewall":"617f7c", "ceiling":"3f4746", "frame":"303b3c", "steel":"526161",
	"brass":"89714b", "black":"222928", "dark":"2a3333", "door":"444e49",
	"glass":"426565", "rubber":"222727", "rug":"4a3a39", "crate":"78533e",
	"worktop":"71736c", "rubble":"5a5550", "hazard":"b9813b", "cyan":"70e3d9",
	"red":"e74731", "amber":"f9a34f", "warm":"f5e1af", "cream":"dcd0a6", "rust":"64412f"
}
var levels: Array = []
var config: Dictionary = {}
var finishes: Dictionary = {}
var batches: Dictionary = {}
var templates: Dictionary = {}
var geometry := Node3D.new()
var collisions := Node3D.new()
var door_root := Node3D.new()
var cube := BoxMesh.new()
var noise := FastNoiseLite.new()

func update_dynamic_lights(center: Vector3) -> void:
	var lights := $DistrictLights.get_children()
	var current_floor := roundi(center.y/float(config.get("height",3.35)))
	lights.sort_custom(func(a: Node3D,b: Node3D):
		var h := float(config.get("height",3.35))
		var da := a.global_position.distance_squared_to(center+Vector3.UP*1.2)
		var db := b.global_position.distance_squared_to(center+Vector3.UP*1.2)
		if floori(a.position.y/h)!=current_floor: da += 12.0
		if floori(b.position.y/h)!=current_floor: db += 12.0
		return da<db)
	for i in range(lights.size()):
		lights[i].visible = legacy_lighting or i<dynamic_light_budget
	player.avatar.update_lighting($NightAtmosphere.environment,$SoftMoonlight,lights.slice(0,mini(2,mini(lights.size(),dynamic_light_budget))))

func read_data(file: String) -> Variant:
	return JSON.parse_string(FileAccess.get_file_as_string(ROOT+file))

func prepare_map() -> void:
	map_id = "block12"
	map_spawn = Vector3(-10.35,0.08,0.1)
	spawn_yaw = -PI/2
	config = read_data("map.json")
	levels = [read_data("floor0.json"),read_data("floor1.json")]
	cube.size = Vector3.ONE
	noise.seed = 7012
	noise.frequency = 0.09
	geometry.name = "Architecture"
	collisions.name = "Collisions"
	door_root.name = "Doors"
	add_child(geometry)
	add_child(collisions)
	add_child(door_root)
	add_child(city_occluders)
	for level in levels:
		build_level(level)
	build_stairs(levels[0].stair)
	for key in batches:
		var entry: Dictionary = batches[key]
		var instance := MeshInstance3D.new()
		instance.mesh = entry.tool.commit()
		instance.material_override = entry.material
		geometry.add_child(instance)
	batches.clear()
	for template in templates.values(): template.free()
	templates.clear()
	# Stable spawn locations spread over the two levels. Same server and clients.
	var spawns: Array = [[],[]]
	for level in levels:
		var y: float = level.floor*config.height
		for p in level.rooms:
			# Clear named points from the approved map, not arbitrary outdoor cells.
			var t := 0 if p.x < 0 else 1
			if p.name == "Central corridor" or p.name.begins_with("Stair ") or p.name.contains("Living"): continue
			spawns[t].append(Vector3(p.x,y,p.z))
	var s: Dictionary = config.stair
	var height: float = config.height
	var lower: float = (s.a0+s.a1)/2
	var upper: float = (s.b0+s.b1)/2
	var turn_z: float = s.turn-0.55
	var chain := [Vector3(lower,0,s.south+0.65),Vector3(lower,0,s.south),Vector3(lower,height/2,s.turn),Vector3(lower,height/2,turn_z),Vector3(upper,height/2,turn_z),Vector3(upper,height/2,s.turn),Vector3(upper,height,s.south),Vector3(upper,height,s.south+0.65)]
	var hole := Rect2(s.west,s.north,s.shaftEast-s.west,s.south-s.north)
	navigation.configure_layers(self,levels,Rect2(-11.6,-7.4,23.2,14.8),height,[[hole],[hole]],[chain],spawns)

func finish(key: String) -> StandardMaterial3D:
	if finishes.has(key): return finishes[key]
	var material := StandardMaterial3D.new()
	var color := Color.html(PALETTE.get(key,"65645e"))
	material.albedo_color = color
	material.roughness = 0.87
	if key in ["frame","steel","brass","door","glass"]:
		material.metallic = 0.45
		material.roughness = 0.45
	if key in ["cyan","red","amber","warm"]:
		material.emission_enabled = true
		material.emission = color
		material.emission_energy_multiplier = 1.6
	elif key in ["plaster","concrete","wood","tile","smalltile","tilewall","door","hazard","wainscot","ceiling","rug"]:
		var img := Image.create(128,128,false,Image.FORMAT_RGB8)
		for y in range(128):
			for x in range(128):
				var n := 0.78+noise.get_noise_2d(x,y)*0.28+noise.get_noise_2d(x*4,y*4)*0.14
				if key in ["tile","smalltile","tilewall"]:
					var cell := 32 if key == "smalltile" else 64
					if x%cell<2 or y%cell<2: n *= 0.34
					elif (int(x/cell)+int(y/cell))%2 == 0: n *= 0.82
				if key=="wood" and y%16<2: n *= 0.48
				if key=="hazard" and (x+y)%48<23: n *= 0.16
				img.set_pixel(x,y,Color(n,n,n))
		img.generate_mipmaps()
		material.albedo_texture = ImageTexture.create_from_image(img)
		# Soft texture-linked fill keeps unlit rooms readable on mobile.
		material.emission_enabled = true
		material.emission = color
		material.emission_energy_multiplier = 0.10
		material.uv1_triplanar = true
		material.uv1_world_triplanar = true
		material.uv1_scale = Vector3.ONE*0.7
	finishes[key] = material
	return material

func append_mesh(mesh: Mesh, transform: Transform3D, material: Material, surface: int = 0) -> void:
	if mesh == null or material == null: return
	var p := transform.origin
	# Spatially bounded batches allow frustum culling without hundreds of tiny draws.
	var key := "%s:%d:%d:%d" % [material.get_instance_id(),floori(p.x/5),floori(p.y/config.height),floori(p.z/4)]
	if not batches.has(key):
		var tool := SurfaceTool.new()
		tool.begin(Mesh.PRIMITIVE_TRIANGLES)
		batches[key] = {"tool":tool,"material":material}
	batches[key].tool.append_from(mesh,surface,transform)

func position_of(b: Dictionary, offset: float) -> Vector3:
	return Vector3(b.x,b.y+offset,b.z)

func box(b: Dictionary, offset: float) -> void:
	var transform := Transform3D(Basis(Vector3.UP,float(b.get("rot",0))).scaled_local(Vector3(b.w,b.h,b.d)),position_of(b,offset))
	append_mesh(cube,transform,finish(b.m))

func collider(body: StaticBody3D, pos: Vector3, size: Vector3, basis := Basis.IDENTITY) -> void:
	var shape := BoxShape3D.new()
	shape.size = size
	var part := CollisionShape3D.new()
	part.shape = shape
	part.transform = Transform3D(basis,pos)
	body.add_child(part)

func static_body(label: String, material: String = "concrete") -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = label
	body.set_meta("surface_sound",material)
	collisions.add_child(body)
	return body

func pipe(p: Dictionary, offset: float, body: StaticBody3D = null, rail := false) -> void:
	var a := Vector3(p.a[0],p.a[1]+offset,p.a[2])
	var b := Vector3(p.c[0],p.c[1]+offset,p.c[2])
	var delta := b-a
	if delta.length()<0.001: return
	var basis := Basis(Quaternion(Vector3.UP,delta.normalized()))
	var mesh := CylinderMesh.new()
	mesh.top_radius = p.r
	mesh.bottom_radius = p.r
	mesh.height = delta.length()
	mesh.radial_segments = 6
	mesh.rings = 0
	append_mesh(mesh,Transform3D(basis,(a+b)/2),finish(p.m))
	if rail and body != null:
		# Round guard collisions preserve full stair width and stop edge crossings.
		var shape := CapsuleShape3D.new()
		shape.radius = maxf(p.r,0.035)
		shape.height = delta.length()+2*shape.radius
		var part := CollisionShape3D.new()
		part.shape = shape
		part.transform = Transform3D(basis,(a+b)/2)
		body.add_child(part)

func build_level(level: Dictionary) -> void:
	var f := int(level.floor)
	var offset: float = f*config.height
	var body := static_body("Structure_%s"%f)
	var floor_bodies := {}
	for b in level.boxes:
		box(b,offset)
		if b.get("surface",false) and b.y < 0:
			var sound_key := "wood" if b.m=="wood" else "concrete"
			if not floor_bodies.has(sound_key): floor_bodies[sound_key]=static_body("Floor_%s_%s"%[f,sound_key],sound_key)
			collider(floor_bodies[sound_key],position_of(b,offset),Vector3(b.w,b.h,b.d))
	for stain in level.stains:
		if not stain.get("light",false): grime(stain,offset)
	for b in level.ceiling:
		box(b,offset)
		collider(body,position_of(b,offset),Vector3(b.w,b.h,b.d))
	for b in level.colliders:
		collider(body,position_of(b,offset),Vector3(b.w,b.h,b.d),Basis(Vector3.UP,float(b.rot)))
	for p in level.pipes: pipe(p,offset)
	for cable in level.cables:
		for i in range(cable.points.size()-1):
			pipe({"m":cable.m,"a":cable.points[i],"c":cable.points[i+1],"r":cable.r},offset)
	for p in level.props:
		var asset := str(int(p.id))
		if not templates.has(asset):
			var scene := load(ROOT+"models/"+asset+"_"+str(config.models[asset])+".glb") as PackedScene
			templates[asset] = scene.instantiate()
		var transform := Transform3D(Basis(Vector3.UP,float(p.rot)).scaled_local(Vector3.ONE*float(p.scale)),Vector3(p.x,p.y+offset,p.z))
		collect_prop(templates[asset],transform)
	for i in range(level.doors.size()):
		var d: Dictionary = level.doors[i]
		var id := "%d_%02d"%[f,i]
		var door := Door.new()
		door.name = "Door_"+id
		door.setup(Vector3(d.x,offset,d.z),d.width,d.closed,finish("door"),finish("steel"))
		door.preferred_open_angle = d.opened
		door.set_meta("door_id",id)
		door.apply_state(true,d.opened,true)
		door_root.add_child(door)
		doors[id] = door
	for l in level.lights:
		var light := OmniLight3D.new()
		light.position = position_of(l,offset)
		light.light_color = Color.html(PALETTE[l.color])
		light.light_energy = float(l.intensity)*0.13
		light.omni_range = l.range
		light.omni_attenuation = 1.7
		$DistrictLights.add_child(light)
	for s in level.signs:
		var label := Label3D.new()
		label.text = s.text
		label.font_size = 44
		label.pixel_size = minf(s.h/54,s.w/maxf(1,s.text.length()*24))
		label.modulate = Color.html(PALETTE[s.kind])
		label.outline_size = 4
		label.position = position_of(s,offset)
		label.rotation.y = s.rot
		label.double_sided = false
		label.no_depth_test = false
		geometry.add_child(label)

func grime(stain: Dictionary, offset: float) -> void:
	# Source preview stains are surface-only, not collision obstacles.
	var key := "stain_"+str(stain.color)
	if not finishes.has(key):
		var mat := StandardMaterial3D.new()
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.albedo_color = Color.html(PALETTE.get(stain.color,"302b27"))
		var img := Image.create(64,64,false,Image.FORMAT_RGBA8)
		for y in range(64):
			for x in range(64):
				var radius := Vector2(x-31.5,y-31.5).length()/31.5
				var alpha := clampf((1.0-radius+noise.get_noise_2d(x*2,y*2)*0.24)*0.65,0.0,0.45)
				if radius>0.94: alpha *= clampf((1.0-radius)/0.06,0,1)
				img.set_pixel(x,y,Color(1,1,1,alpha))
		img.generate_mipmaps()
		mat.albedo_texture = ImageTexture.create_from_image(img)
		finishes[key] = mat
	var plane := PlaneMesh.new()
	plane.size = Vector2.ONE*float(stain.r)*2
	append_mesh(plane,Transform3D(Basis(Vector3.UP,float(stain.get("rot",0))),Vector3(stain.x,offset+0.014,stain.z)),finishes[key])

func collect_prop(node: Node, parent_transform: Transform3D) -> void:
	var transform := parent_transform
	if node is Node3D: transform *= node.transform
	if node is MeshInstance3D and node.mesh != null:
		for surface in range(node.mesh.get_surface_count()):
			var material: Material = node.get_active_material(surface)
			append_mesh(node.mesh,transform,material,surface)
	for child in node.get_children(): collect_prop(child,transform)

func build_stairs(stair: Dictionary) -> void:
	var body := static_body("StairRamps")
	var rails := static_body("StairGuards")
	for b in stair.boxes: box(b,0)
	for p in stair.pipes: pipe(p,0,rails,p.m=="steel" or p.r==0.022)
	for guard in stair.guards:
		for p in guard: pipe(p,0,rails,true)
	var s: Dictionary = config.stair
	var height: float = config.height
	var low: float = (s.a0+s.a1)/2
	var high: float = (s.b0+s.b1)/2
	ramp(body,Vector3(low,0,s.south),Vector3(low,height/2,s.turn),s.a1-s.a0)
	ramp(body,Vector3(high,height/2,s.turn),Vector3(high,height,s.south),s.b1-s.b0)
	collider(body,Vector3((s.west+s.east)/2,height/2-0.105,(s.north+s.turn)/2),Vector3(s.east-s.west,0.21,s.turn-s.north))

func ramp(body: StaticBody3D, a: Vector3, b: Vector3, width: float) -> void:
	var d := b-a
	var basis := Basis(Vector3.RIGHT,atan2(-d.y,d.z))
	# Basis normal must point up even for the descending-Z flight.
	if basis.y.y < 0: basis = Basis(Vector3.RIGHT,atan2(d.y,-d.z))
	collider(body,(a+b)/2-basis.y*0.06,Vector3(width,0.12,d.length()),basis)
