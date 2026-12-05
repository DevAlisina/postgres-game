extends RefCounted
# Arena balance, in rounds, seconds, points and viewport pixels.
const ITEMS := [
	["R03",30,0.10,12,2.4,2],["Switchback",24,0.085,10,2.0,4],["Meridian",18,0.19,22,2.2,1],
	["Copperline",36,0.12,14,2.7,3],["Night Rail",12,0.29,33,2.1,1],
	["Foundry",6,0.78,8,2.6,25],["Twin Arc",2,0.26,11,1.6,31],["Breaker",8,0.48,7,3.0,21],
	["Kiln",4,0.91,12,2.4,18],["Ferry",5,0.57,9,2.1,29],
	["Courier",14,0.21,15,1.45,4],["Ember",8,0.37,26,1.6,3],["Finch",20,0.15,10,1.35,6],
	["Signal",10,0.26,19,1.7,2],["Anchor",6,0.49,35,1.9,3]]
const COLORS := ["#384858","#78523d","#4c6867","#625679","#506044"]
static func pellets(id: int) -> int:
	return 5 if id >= 5 and id < 10 else 1
static func part(root: Node3D, size: Vector3, at: Vector3, color: Color) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.73
	box.material = material
	node.mesh = box
	node.position = at
	root.add_child(node)
	return node
