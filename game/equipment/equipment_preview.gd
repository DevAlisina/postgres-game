extends Node3D

# Display of the exact Equipment Studio art asset; effects are managed separately.
const MODEL = preload("res://game/equipment/r03.glb")
const LOW_MODEL = preload("res://game/equipment/r03_low.glb")
var art: Node3D
var magazine: Node3D
var magazine_rest := Vector3.ZERO
var effect_marker: MeshInstance3D
var carry_anchor: Node3D
var camera: Camera3D
var inspecting := false
var inspection_angle := 0.0
var third_person := false
static var shared_body: ArrayMesh
static var shared_accessory: ArrayMesh
static var shared_effect_position := Vector3.ZERO

func _ready() -> void:
	if third_person:
		prepare_shared_art()
		art = Node3D.new()
		add_child(art)
		art.scale = Vector3.ONE * 0.105
		var body := MeshInstance3D.new()
		body.mesh = shared_body
		body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		art.add_child(body)
		var accessory := MeshInstance3D.new()
		accessory.mesh = shared_accessory
		accessory.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		art.add_child(accessory)
		magazine = accessory
		magazine_rest = magazine.position
		return
	art = MODEL.instantiate() as Node3D
	add_child(art)
	magazine = art.find_child("VisualAccessory", true, false) as Node3D
	if magazine:
		magazine_rest = magazine.position
	art.scale = Vector3.ONE * 0.105
	for mesh in art.find_children("*", "MeshInstance3D", true, false):
		if str(mesh.name).to_lower().replace(" ", "").replace("_", "") == "solidnosecap":
			effect_marker = mesh as MeshInstance3D
			break
	# Imported motion clips are not activated by the passive preview.
	for child in art.find_children("*", "AnimationPlayer", true, false):
		child.stop()
		child.active = false

# Retain the supplied model silhouette at lower detail. Batch its static parts and moving
# accessory separately, so all NPCs share two meshes rather than 50 draw calls.
static func prepare_shared_art() -> void:
	if shared_body != null:
		return
	var source := LOW_MODEL.instantiate() as Node3D
	var moving := source.find_child("VisualAccessory", true, false)
	var body := SurfaceTool.new()
	var accessory := SurfaceTool.new()
	body.begin(Mesh.PRIMITIVE_TRIANGLES)
	accessory.begin(Mesh.PRIMITIVE_TRIANGLES)
	for part in source.find_children("*", "MeshInstance3D", true, false):
		var transform := Transform3D.IDENTITY
		var node: Node3D = part
		while node != source:
			transform = node.transform * transform
			node = node.get_parent()
		var batch := accessory if is_instance_valid(moving) and moving.is_ancestor_of(part) else body
		for index in range(part.mesh.get_surface_count()):
			batch.append_from(part.mesh, index, transform)
		if str(part.name).to_lower().replace(" ", "").replace("_", "") == "solidnosecap":
			var bounds: AABB = part.get_aabb()
			var tip := bounds.get_center()
			tip.x = bounds.end.x
			shared_effect_position = transform * tip
	var ink := StandardMaterial3D.new()
	ink.albedo_color = Color("#343a40")
	ink.roughness = 0.85
	body.set_material(ink)
	accessory.set_material(ink)
	shared_body = body.commit()
	shared_accessory = accessory.commit()
	source.free()

func setup(carry_node: Node3D, view: Camera3D) -> void:
	carry_anchor = carry_node
	camera = view
	apply_mode()

func set_inspecting(value: bool) -> void:
	inspecting = value
	inspection_angle = 0.0
	apply_mode()

func apply_mode() -> void:
	if not is_instance_valid(carry_anchor) or not is_instance_valid(camera):
		return
	var anchor: Node3D = camera if inspecting else carry_anchor
	if get_parent() != anchor:
		reparent(anchor, false)
	if inspecting:
		position = Vector3(0, -0.15, -1.24)
		rotation = Vector3(0, 0.2, 0)
	else:
		position = Vector3.ZERO
		rotation = Vector3.ZERO

func _process(delta: float) -> void:
	if inspecting:
		inspection_angle = fmod(inspection_angle + delta * 0.55, TAU)
		rotation.y = 0.2 + inspection_angle

func visual_effect_position() -> Vector3:
	if alternate: return tip.global_position
	if third_person:
		return art.to_global(shared_effect_position)
	if is_instance_valid(effect_marker):
		var bounds := effect_marker.get_aabb()
		var tip := bounds.get_center()
		tip.x = bounds.end.x
		return effect_marker.to_global(tip)
	return global_position

func pose_magazine(remaining: float, duration: float) -> void:
	if alternate:
		var t := 1.0 - remaining/maxf(duration,0.001) if remaining > 0 else 1.0
		clip.position.y = -0.068 - 0.11 * (smoothstep(0.05,0.32,t)-smoothstep(0.46,0.69,t))
		slide.position.x = -0.18 + ((0.27 if weapon>=10 else 0.57)+(weapon%5)*0.018)*0.69 - 0.035*sin(PI*smoothstep(0.71,0.98,t))
	if magazine:
		var phase := 1.0 - remaining / maxf(duration, 0.001) if remaining > 0 else 1.0
		var travel := smoothstep(0.15,0.42,phase) * (1.0-smoothstep(0.55,0.82,phase))
		magazine.position = magazine_rest + Vector3.DOWN * travel * 0.82
		art.rotation.x = 0.085*sin(PI*smoothstep(0.76,1.0,phase))

var weapon := 0
var alternate: Node3D
var clip: Node3D
var slide: Node3D
var tip: Node3D

func select(id: int) -> void:
	if weapon == id: return
	weapon = id
	if alternate:
		alternate.free()
		alternate = null
	art.visible = id == 0
	if id == 0: return
	var gear = preload("res://game/equipment/gear.gd")
	var style := id % 5
	var compact := id >= 10
	var scatter := id >= 5 and id < 10
	var length := (0.27 if compact else 0.57) + style*0.018
	var tint := Color(gear.COLORS[style])
	alternate = Node3D.new()
	add_child(alternate)
	var rear := -0.18
	gear.part(alternate,Vector3(length*0.65,0.072,0.055),Vector3(rear+length*0.32,0.035,0),tint)
	slide = gear.part(alternate,Vector3(length*0.46,0.042,0.048),Vector3(rear+length*0.69,0.055,0),tint.lightened(0.22))
	var tube := gear.part(alternate,Vector3(length*0.34,0.035,0.04),Vector3(rear+length*0.84,0.035,0),Color("#303339"))
	if scatter:
		gear.part(alternate,Vector3(length*0.42,0.039,0.05),tube.position+Vector3(-0.035,-0.037,0),tint.darkened(0.3))
	gear.part(alternate,Vector3(0.058,0.115,0.046),Vector3(-0.14,-0.044,0),tint.darkened(0.36)).rotation.z = -0.23
	if not compact:
		gear.part(alternate,Vector3(0.16,0.062+style*0.005,0.046),Vector3(-0.245,0.01,0),tint)
	match style:
		0:
			gear.part(alternate,Vector3(0.038,0.032,0.029),Vector3(-0.08,0.083,0),tint.darkened(0.4))
		1:
			gear.part(alternate,Vector3(length*0.39,0.032,0.036),tube.position+Vector3(-0.02,0,0.036),tint)
		2:
			gear.part(alternate,Vector3(0.084,0.025,0.031),Vector3(-0.085,0.105,0),tint)
			for x in [-0.115,-0.055]:
				gear.part(alternate,Vector3(0.016,0.029,0.022),Vector3(x,0.085,0),tint)
		3:
			for i in range(4):
				gear.part(alternate,Vector3(0.012,0.05,0.064),Vector3(-0.07+i*0.028,0.045,0),tint.darkened(0.45))
		4:
			gear.part(alternate,Vector3(0.077,0.062,0.063),tube.position+Vector3(length*0.12,0,0),tint.darkened(0.25))
	clip = gear.part(alternate,Vector3(0.043,0.065+style*0.008,0.038),Vector3(-0.14 if compact else -0.046,-0.068,0),Color("#292e38"))
	tip = Node3D.new()
	alternate.add_child(tip)
	tip.position = Vector3(rear+length,0.035,0)
