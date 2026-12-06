extends CharacterBody3D
## Arcade vehicle with independently articulated visual pivots from Pages.
const Model = preload("res://game/tank/assets/154_sector07_tank.glb")
const Terrain = preload("res://game/tank/terrain.gd")
var model: Node3D
var chassis: Node3D
var turret: Node3D
var tube: Node3D
var tube_rest: Vector3
var marker: Label3D
var contact_shadow: MeshInstance3D
var id := 0
var team := 0
var nickname := ""
var number := ""
var hp := 100
var cooldown := 0.0
var respawn := 0.0
var speed := 0.0
var turn := 0.0
var aim_yaw := 0.0
var aim_pitch := .25
var recoil := 0.0
var move := Vector2.ZERO
var action := false
var input_age := 0.0
var target_pos := Vector3.ZERO
var target_yaw := 0.0
var target_turret := 0.0
var target_tube := 0.0
var path := PackedVector2Array()
var rethink := 0.0
var aim_rethink := 0.0
var blocked_time := 0.0
var recovery_left := 0.0
var recovery_side := 1.0
var tracks: Array = []
var wheels: Array = []
var left_travel := 0.0
var right_travel := 0.0
var stats := Vector3i.ZERO
var animation_interval := 0.0
var animation_elapsed := 0.0
var last_left := 0.0
var last_right := 0.0
var track_updates := 0
static var merged_pivots := {}
static var wheel_mesh_keys := {}

func _ready() -> void:
	collision_layer = 2
	collision_mask = 3
	var shape := BoxShape3D.new()
	shape.size = Vector3(3.75,2.8,5.9)
	var hit := CollisionShape3D.new()
	hit.shape = shape
	hit.position.y = 1.4
	add_child(hit)
	model = Model.instantiate()
	add_child(model)
	chassis = model.find_child("Chassis",true,false)
	turret = model.find_child("TurretYaw",true,false)
	tube = model.find_child("TubeElevation",true,false)
	tube_rest = tube.position
	var animation: AnimationPlayer = model.find_child("AnimationPlayer",true,false)
	if animation: animation.stop()
	batch_tracks()
	for pivot in [chassis,turret,tube]: merge_fixed(pivot)
	# A single soft ground contact decal remains visible even on the Potato preset.
	contact_shadow = MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(5.6,8.0)
	contact_shadow.mesh = plane
	var shadow_material := ShaderMaterial.new()
	shadow_material.shader = preload("res://game/tank/tank_contact.gdshader")
	contact_shadow.material_override = shadow_material
	contact_shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	contact_shadow.position.y = .06
	add_child(contact_shadow)
	marker = Label3D.new()
	marker.text = number
	marker.position.y = 3.8
	marker.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	marker.font_size = 42
	marker.pixel_size = .018
	marker.modulate = Color("#62bfff") if team==0 else Color("#ff7079")
	marker.outline_size = 5
	add_child(marker)

func batch_tracks() -> void:
	var groups := {}
	var wheel_groups := {}
	var wheel_roots := []
	var routes := {"L":{},"R":{}}
	for n in chassis.get_children():
		var bits := str(n.name).split("_")
		if bits.size()!=3 or bits[1] not in ["L","R"]: continue
		if bits[0] in ["Wheel","EndWheel"]:
			wheel_roots.append(n)
			for child in n.get_children():
				if not child is MeshInstance3D: continue
				var key: String = wheel_key(child.mesh)
				if not wheel_groups.has(key): wheel_groups[key]=[]
				wheel_groups[key].append([child,n.transform,bits[1],.65 if bits[0]=="EndWheel" else .52,child.transform])
		elif bits[0] in ["Tread","TreadEdge"] and n is MeshInstance3D:
			var idx := int(bits[2])
			if bits[0]=="Tread": routes[bits[1]][idx]=n.transform
			var key: int = n.mesh.get_instance_id()
			if not groups.has(key): groups[key]=[]
			groups[key].append([n,bits[1],idx,n.transform])
	for entries in wheel_groups.values():
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = entries[0][0].mesh
		mm.instance_count = entries.size()
		var render := MultiMeshInstance3D.new()
		render.multimesh = mm
		render.custom_aabb = AABB(Vector3(-4,-2,-5),Vector3(8,6,10))
		chassis.add_child(render)
		for i in range(entries.size()):
			var e: Array = entries[i]
			mm.set_instance_transform(i,e[1]*e[4])
			wheels.append([mm,i,e[1],e[2],e[3],e[4]])
	for n in wheel_roots:
		chassis.remove_child(n)
		n.queue_free()
	for entries in groups.values():
		var multi := MultiMesh.new()
		multi.transform_format = MultiMesh.TRANSFORM_3D
		multi.mesh = entries[0][0].mesh
		multi.instance_count = entries.size()
		var render := MultiMeshInstance3D.new()
		render.multimesh = multi
		render.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		chassis.add_child(render)
		var links := []
		for i in range(entries.size()):
			var e: Array = entries[i]
			var route: Dictionary = routes[e[1]]
			var poses: Array = []
			for j in range(route.size()): poses.append(route[j])
			var offset: Transform3D = route[e[2]].affine_inverse()*e[3]
			links.append([poses,e[1],e[2],offset])
			multi.set_instance_transform(i,e[3])
			chassis.remove_child(e[0])
			e[0].queue_free()
		tracks.append([multi,links])

func wheel_key(mesh: Mesh) -> String:
	if wheel_mesh_keys.has(mesh): return wheel_mesh_keys[mesh]
	var key := str(mesh.surface_get_material(0).get_instance_id()) + ":" + str(hash(mesh.surface_get_arrays(0)))
	wheel_mesh_keys[mesh]=key
	return key

func merge_fixed(pivot: Node3D) -> void:
	var fixed: Array[MeshInstance3D] = []
	for n in pivot.get_children():
		if n is MeshInstance3D: fixed.append(n)
	if fixed.size()<2: return
	var key := str(pivot.name)
	if not merged_pivots.has(key):
		var surfaces := {}
		for n in fixed:
			for i in range(n.mesh.get_surface_count()):
				var mat := n.mesh.surface_get_material(i)
				if not surfaces.has(mat):
					var st := SurfaceTool.new()
					st.begin(Mesh.PRIMITIVE_TRIANGLES)
					st.set_material(mat)
					surfaces[mat]=st
				surfaces[mat].append_from(n.mesh,i,n.transform)
		var merged := ArrayMesh.new()
		for st in surfaces.values():
			st.index()
			st.commit(merged)
		var importer := ImporterMesh.from_mesh(merged)
		importer.generate_lods(25,60,[])
		merged_pivots[key]=importer.get_mesh()
	var render := MeshInstance3D.new()
	render.mesh=merged_pivots[key]
	pivot.add_child(render)
	for n in fixed:
		pivot.remove_child(n)
		n.queue_free()

func apply_visual_quality(threshold: float, distance: float) -> void:
	# Far-away presentation may update at 10 Hz; accumulated movement is retained.
	animation_interval = 0.1 if threshold>0.0 and distance>45.0/maxf(1.0,threshold) else 0.0

func animate_tracks(distance: float,rotation_delta: float) -> void:
	left_travel += distance-rotation_delta*1.55
	right_travel += distance+rotation_delta*1.55
	animation_elapsed += 1.0/Engine.physics_ticks_per_second
	if absf(left_travel-last_left)<.0001 and absf(right_travel-last_right)<.0001: return
	if animation_elapsed<animation_interval: return
	animation_elapsed=0.0
	last_left=left_travel
	last_right=right_travel
	track_updates+=1
	for wheel in wheels:
		var travel := left_travel if wheel[3]=="L" else right_travel
		var pose: Transform3D = wheel[2]
		pose.basis = pose.basis * Basis(Quaternion(Vector3.RIGHT,-travel/float(wheel[4])))
		wheel[0].set_instance_transform(wheel[1],pose*wheel[5])
	for item in tracks:
		var mm: MultiMesh = item[0]
		for i in range(mm.instance_count):
			var link: Array = item[1][i]
			var route: Array = link[0]
			var travel := left_travel if link[1]=="L" else right_travel
			var f := fposmod(float(link[2])-travel/.15,route.size())
			var a := floori(f)
			var pose: Transform3D = route[a].interpolate_with(route[(a+1)%route.size()],f-a)
			mm.set_instance_transform(i,pose*link[3])

func visual_pose(delta: float) -> void:
	var f := -global_basis.z
	var r := global_basis.x
	var front := position+f*2.5
	var back := position-f*2.5
	var left := position-r*1.65
	var right := position+r*1.65
	model.rotation.x = lerpf(model.rotation.x,clampf(atan2(Terrain.deck(front.x,front.z)-Terrain.deck(back.x,back.z),5),-.35,.35)+recoil*.035,1-exp(-9*delta))
	model.rotation.z = lerpf(model.rotation.z,clampf(atan2(Terrain.deck(right.x,right.z)-Terrain.deck(left.x,left.z),3.3),-.35,.35),1-exp(-9*delta))
	contact_shadow.rotation.x = model.rotation.x-recoil*.035
	contact_shadow.rotation.z = model.rotation.z
	model.position = Vector3(0,0,recoil*.08).rotated(Vector3.UP,turret.rotation.y)
	tube.position = tube_rest+Vector3(0,0,recoil*.28)
	recoil = move_toward(recoil,0,delta*3.5)
	visible = hp > 0
	collision_layer = 2 if hp>0 else 0

func muzzle() -> Vector3:
	return tube.to_global(Vector3(0,0,-3.5))

func aim_direction() -> Vector3:
	return -tube.global_basis.z.normalized()

func reset_at(at: Vector3,yaw: float) -> void:
	position = at
	rotation.y = yaw
	aim_yaw = yaw
	turret.rotation.y = 0
	tube.rotation.x = 0
	speed = 0
	turn = 0
	path.clear()
	rethink = 0
	aim_rethink = 0
	blocked_time = 0
	recovery_left = 0
	hp = 100
	cooldown = 0
	recoil = 0
	visible = true
	collision_layer = 2
	reset_physics_interpolation()
