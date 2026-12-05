extends Node3D
## Restore Pages foliage into renderer-owned buffers on the actual rendering device.
func _ready() -> void:
	for child in get_children():
		if not child is MultiMeshInstance3D: continue
		var values: PackedFloat32Array = child.get_meta("pages_placements")
		var count := values.size()/13
		assert(values.size()%13 == 0 and count>0)
		var mm: MultiMesh = child.multimesh.duplicate()
		mm.instance_count = count
		var bounds := AABB()
		var has_bounds := false
		for i in range(count):
			var j := i*13
			var basis := Basis(Quaternion(values[j+3],values[j+4],values[j+5],values[j+6]).normalized()).scaled_local(Vector3(values[j+7],values[j+8],values[j+9]))
			var pose := Transform3D(basis,Vector3(values[j],values[j+1],values[j+2]))
			mm.set_instance_transform(i,pose)
			mm.set_instance_color(i,Color(values[j+10],values[j+11],values[j+12]))
			var box := pose * mm.mesh.get_aabb()
			bounds = bounds.merge(box) if has_bounds else box
			has_bounds = true
		mm.custom_aabb = bounds
		child.multimesh = mm
