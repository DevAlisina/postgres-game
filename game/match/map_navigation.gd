extends RefCounted
## Navigation is supplied by the map; the arena never knows its geometry.
## Sector 07 retains the original grid. Indoor maps can supply stacked surfaces
## connected by explicit paths (stairs, ramps and future elevator links).
var district: Node3D
var grid := AStarGrid2D.new()
var graph := AStar3D.new()
var layered := false
var spawn_sets: Array = []
const STEP := 0.2
const CLEARANCE := 0.35

func configure_city(world: Node3D, solids: Array) -> void:
	district = world
	grid.region = Rect2i(-24, -24, 49, 49)
	grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	grid.update()
	for x in range(-24, 25):
		for z in range(-24, 25):
			for box in solids:
				if x >= box[0] - 0.55 and x <= box[1] + 0.55 and z >= box[2] - 0.55 and z <= box[3] + 0.55:
					grid.set_point_solid(Vector2i(x, z))
					break

func nearest_cell(pos: Vector3) -> Vector2i:
	var center := Vector2i(roundi(pos.x), roundi(pos.z)).clamp(Vector2i(-24,-24), Vector2i(24,24))
	if not grid.is_point_solid(center): return center
	for radius in range(1, 6):
		for x in range(-radius, radius + 1):
			for z in range(-radius, radius + 1):
				var p := center + Vector2i(x,z)
				if grid.is_in_boundsv(p) and not grid.is_point_solid(p): return p
	return Vector2i.ZERO

func configure_layers(world: Node3D, levels: Array, bounds: Rect2, height: float, exclusions: Array, links: Array, spawns: Array) -> void:
	district = world
	layered = true
	spawn_sets = spawns
	var points := {}
	# Cache blocked cells by rasterizing each wall instead of checking all boxes
	# for every possible point (the same clearance is used on both stories).
	for level in levels:
		var f := int(level.floor)
		var blocked := {}
		for w in level.walls:
			var x0 := floori((w.x - w.w / 2.0 - CLEARANCE) / STEP)
			var x1 := ceili((w.x + w.w / 2.0 + CLEARANCE) / STEP)
			var z0 := floori((w.z - w.d / 2.0 - CLEARANCE) / STEP)
			var z1 := ceili((w.z + w.d / 2.0 + CLEARANCE) / STEP)
			for i in range(x0,x1+1):
				for j in range(z0,z1+1):
					if absf(i*STEP-w.x)<w.w/2.0+CLEARANCE and absf(j*STEP-w.z)<w.d/2.0+CLEARANCE:
						blocked[Vector2i(i,j)] = true
		for i in range(ceili(bounds.position.x/STEP),floori(bounds.end.x/STEP)+1):
			for j in range(ceili(bounds.position.y/STEP),floori(bounds.end.y/STEP)+1):
				var x := i*STEP
				var z := j*STEP
				if blocked.has(Vector2i(i,j)): continue
				var excluded := false
				for hole in exclusions[f]:
					if hole.grow(CLEARANCE).has_point(Vector2(x,z)):
						excluded = true
						break
				if excluded: continue
				var id := graph.get_available_point_id()
				graph.add_point(id, Vector3(x,f*height,z))
				var key := Vector3i(i,f,j)
				points[key] = id
				for offset in [Vector3i(-1,0,0), Vector3i(0,0,-1)]:
					if points.has(key+offset): graph.connect_points(id,points[key+offset])
	# Any map can provide one or more polyline links between floor surfaces.
	for chain in links:
		connect_link(chain)

func connect_link(chain: Array) -> void:
	var first := graph.get_closest_point(chain[0])
	var last := graph.get_closest_point(chain[-1])
	var previous := first
	for i in range(chain.size()-1):
		var a: Vector3 = chain[i]
		var b: Vector3 = chain[i+1]
		var count := ceili(a.distance_to(b)/STEP)
		for j in range(count):
			var id := graph.get_available_point_id()
			graph.add_point(id,a.lerp(b,float(j)/count))
			graph.connect_points(previous,id)
			previous = id
	graph.connect_points(previous,last)

func route(from: Vector3, goal: Vector3) -> PackedVector3Array:
	if layered:
		var a := graph.get_closest_point(from)
		var b := graph.get_closest_point(goal)
		return graph.get_point_path(a,b) if a >= 0 and b >= 0 else PackedVector3Array()
	var result := PackedVector3Array()
	for p in grid.get_point_path(nearest_cell(from),nearest_cell(goal)):
		result.append(Vector3(p.x,district.ground_height(p.x,p.y),p.y))
	return result

func spawn_position(team: int, index: int) -> Vector3:
	if layered:
		var spots: Array = spawn_sets[team]
		return spots[posmod(index,spots.size())] + Vector3.UP*0.08
	var desired := Vector3(float((index % 5) - 2) * 1.5, 0, (20.0 - float(index / 5) * 2.0) * (1.0 if team == 0 else -1.0))
	var cell := nearest_cell(desired)
	return Vector3(cell.x,district.ground_height(cell.x,cell.y)+0.08,cell.y)
