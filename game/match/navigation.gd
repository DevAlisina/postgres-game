extends RefCounted
## Shared walkable grid for the existing 50m district. No per-agent navmesh baking.
const HALF := 24
const CLEARANCE := 0.65
var grid := AStarGrid2D.new()
var walkable: Array[Vector2i] = []

func build(solids: Array) -> void:
	grid.region = Rect2i(-HALF, -HALF, HALF * 2 + 1, HALF * 2 + 1)
	grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	grid.update()
	walkable.clear()
	for x in range(-HALF, HALF + 1):
		for z in range(-HALF, HALF + 1):
			var cell := Vector2i(x, z)
			var blocked := false
			for box in solids:
				if x >= box[0] - CLEARANCE and x <= box[1] + CLEARANCE and z >= box[2] - CLEARANCE and z <= box[3] + CLEARANCE:
					blocked = true
					break
			grid.set_point_solid(cell, blocked)
			if not blocked:
				walkable.append(cell)

func nearest(point: Vector3) -> Vector2i:
	var cell := Vector2i(clampi(roundi(point.x), -HALF, HALF), clampi(roundi(point.z), -HALF, HALF))
	if not grid.is_point_solid(cell):
		return cell
	var best := cell
	var distance := INF
	for candidate in walkable:
		var d := Vector2(candidate - cell).length_squared()
		if d < distance:
			distance = d
			best = candidate
	return best

func route(from: Vector3, to: Vector3) -> PackedVector3Array:
	var result := PackedVector3Array()
	var cells := grid.get_id_path(nearest(from), nearest(to), true)
	for i in range(1, cells.size()):
		result.append(Vector3(cells[i].x, 0, cells[i].y))
	return result

func safe_point(point: Vector3) -> Vector3:
	var cell := nearest(point)
	return Vector3(cell.x, 0.25, cell.y)


func can_walk(point: Vector3) -> bool:
	var cell := Vector2i(roundi(point.x), roundi(point.z))
	return grid.region.has_point(cell) and not grid.is_point_solid(cell)
