extends Node3D
## Lightweight muzzle flash, bullet tracer and impact sparks.
## Pre-allocated meshes, no dynamic lights or per-shot node allocation.

enum Mode { MUZZLE, SPARKS }

var mode := Mode.MUZZLE
var remaining := 0.0
var lifetime := 0.045
var display_size := 0.14
var tint := Color(1.0, 0.76, 0.34)

var muzzle_root := Node3D.new()
var muzzle_material := StandardMaterial3D.new()
var core_material := StandardMaterial3D.new()
var tracer_pivot := Node3D.new()
var tracer_mesh := MeshInstance3D.new()
var tracer_material := StandardMaterial3D.new()

var spark_nodes: Array[MeshInstance3D] = []
var spark_velocities: Array[Vector3] = []
var spark_material := StandardMaterial3D.new()

func _ready() -> void:
	setup_muzzle()
	setup_sparks()
	visible = false

func setup_muzzle() -> void:
	muzzle_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	muzzle_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	muzzle_material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	muzzle_material.cull_mode = BaseMaterial3D.CULL_DISABLED

	core_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	core_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	core_material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD

	add_child(muzzle_root)
	# Crossed radial vanes + forward plume create a non-spherical muzzle star.
	var vane_mesh := BoxMesh.new()
	vane_mesh.size = Vector3(1.0, 0.22, 0.02)
	for angle in [0.0, 60.0, 120.0]:
		var vane := MeshInstance3D.new()
		vane.mesh = vane_mesh
		vane.rotation_degrees.z = angle
		vane.material_override = muzzle_material
		vane.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		muzzle_root.add_child(vane)

	var plume_mesh := BoxMesh.new()
	plume_mesh.size = Vector3(0.18, 0.18, 1.35)
	var plume := MeshInstance3D.new()
	plume.mesh = plume_mesh
	plume.position = Vector3(0, 0, -0.55)
	plume.material_override = muzzle_material
	plume.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	muzzle_root.add_child(plume)

	var core_mesh := BoxMesh.new()
	core_mesh.size = Vector3(0.24, 0.24, 0.34)
	var core := MeshInstance3D.new()
	core.mesh = core_mesh
	core.material_override = core_material
	core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	muzzle_root.add_child(core)

	tracer_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	tracer_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	tracer_material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	var streak := BoxMesh.new()
	streak.size = Vector3(0.012, 0.012, 1.0)
	tracer_mesh.mesh = streak
	tracer_mesh.position = Vector3(0, 0, -0.5)
	tracer_mesh.material_override = tracer_material
	tracer_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	tracer_pivot.add_child(tracer_mesh)
	add_child(tracer_pivot)
	tracer_pivot.visible = false

func setup_sparks() -> void:
	spark_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	spark_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	spark_material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	var spark_mesh := BoxMesh.new()
	spark_mesh.size = Vector3(0.014, 0.014, 0.16)
	for i in range(7):
		var spark := MeshInstance3D.new()
		spark.mesh = spark_mesh
		spark.material_override = spark_material
		spark.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		spark.visible = false
		add_child(spark)
		spark_nodes.append(spark)
		spark_velocities.append(Vector3.ZERO)

func show_pulse(point: Vector3, color: Color, size: float, duration: float,
		pulse_mode: int = Mode.MUZZLE, direction: Vector3 = Vector3.FORWARD, tracer_length: float = 0.0) -> void:
	mode = pulse_mode
	global_position = point
	tint = color
	display_size = size
	lifetime = maxf(duration, 0.001)
	remaining = lifetime
	visible = true

	var dir := direction.normalized()
	if dir.is_zero_approx():
		dir = Vector3.FORWARD
	var up_ref := Vector3.UP if absf(dir.y) < 0.96 else Vector3.RIGHT
	global_basis = Basis.looking_at(dir, up_ref)

	muzzle_root.visible = mode == Mode.MUZZLE
	tracer_pivot.visible = mode == Mode.MUZZLE and tracer_length > 0.25
	if mode == Mode.MUZZLE:
		muzzle_root.rotation.z = randf() * TAU
		muzzle_root.scale = Vector3.ONE * display_size * randf_range(0.85, 1.25)
		tracer_pivot.scale = Vector3(1.0, 1.0, tracer_length)
	for i in range(spark_nodes.size()):
		var spark := spark_nodes[i]
		spark.visible = mode == Mode.SPARKS
		if mode == Mode.SPARKS:
			spark.position = Vector3.ZERO
			var spread := Vector3(randf_range(-0.9, 0.9), randf_range(-0.9, 0.9), randf_range(-1.4, -0.35)).normalized()
			var speed := randf_range(3.2, 7.8) * maxf(display_size * 10.0, 0.6)
			spark_velocities[i] = spread * speed
			spark.look_at(spark.global_position + global_basis * spark_velocities[i], Vector3.UP)
	advance(0.0)

func advance(delta: float) -> void:
	remaining = maxf(0.0, remaining - delta)
	visible = remaining > 0.0
	if not visible:
		return
	var phase := 1.0 - remaining / lifetime
	if mode == Mode.MUZZLE:
		var fade := (1.0 - phase) * (1.0 - phase)
		muzzle_material.albedo_color = Color(tint.r, tint.g, tint.b, 0.9 * fade)
		core_material.albedo_color = Color(1.0, 0.96, 0.85, fade)
		tracer_material.albedo_color = Color(1.0, 0.84, 0.48, 0.55 * fade)
	else:
		var local_gravity := global_basis.inverse() * Vector3(0.0, -9.8, 0.0)
		var cool := tint.lerp(Color(0.95, 0.28, 0.04), phase)
		spark_material.albedo_color = Color(cool.r, cool.g, cool.b, 1.0 - phase)
		for i in range(spark_nodes.size()):
			var spark := spark_nodes[i]
			if delta > 0.0:
				spark_velocities[i] += local_gravity * delta
				spark.position += spark_velocities[i] * delta
			var v := spark_velocities[i]
			if not v.is_zero_approx():
				spark.basis = Basis.looking_at(v.normalized(), Vector3.UP if absf(v.normalized().y) < 0.95 else Vector3.RIGHT)
			spark.scale = Vector3(1.0, 1.0, maxf(0.35, 1.1 - phase * 0.75))

func clear() -> void:
	remaining = 0.0
	visible = false