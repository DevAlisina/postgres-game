extends Node3D

const LIFETIME := 0.85
var age := 0.0
var light := OmniLight3D.new()
var dust: Array[MeshInstance3D] = []
var endpoints := PackedVector3Array()
var material := StandardMaterial3D.new()
var power := 1.0

func setup(radius: float, flash: bool, reduced: bool) -> void:
	power = (0.35 if reduced else 0.85) if flash else 2.7
	light.light_color = Color("#fff4cf") if flash else Color("#ffc071")
	light.light_energy = power
	light.omni_range = radius
	light.position.y = 0.16
	add_child(light)
	if flash: return
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var mesh := QuadMesh.new()
	mesh.material = material
	material.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	material.albedo_texture = preload("res://game/effects/smoke_volume.gd").texture()
	for i in range(20):
		var angle := TAU * i / 20.0
		var offset := Vector3(cos(angle), 0, sin(angle)) * radius
		var from := global_position + Vector3.UP * 0.2
		var ray := PhysicsRayQueryParameters3D.create(from, from + offset, 1)
		var hit := get_world_3d().direct_space_state.intersect_ray(ray)
		if not hit.is_empty():
			offset *= clampf((from.distance_to(hit.position) - 0.15) / radius, 0, 1)
		endpoints.append(offset)
		var particle := MeshInstance3D.new()
		particle.mesh = mesh
		particle.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(particle)
		dust.append(particle)

func _process(delta: float) -> void:
	age += delta
	if age >= LIFETIME:
		queue_free()
		return
	light.light_energy = power * (1.0 - smoothstep(0.02, 0.2, age))
	var travel := 1.0 - pow(1.0 - clampf(age / 0.52, 0, 1), 3)
	material.albedo_color = Color(0.52, 0.43, 0.34, 0.72 * (1.0 - smoothstep(0.13, LIFETIME, age)))
	for i in range(dust.size()):
		dust[i].position = endpoints[i] * travel + Vector3.UP * (0.18 + age * (0.34 + (i % 4) * 0.11))
		dust[i].scale = Vector3.ONE * (0.43 + age * 1.4)
