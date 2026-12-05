extends Node3D
## Shared quality preferences, map-specific art direction.
const SkyShader = preload("res://game/tank/dust_sky.gdshader")
const WaterShader = preload("res://game/tank/dust_water.gdshader")
var env := Environment.new()
var sun := DirectionalLight3D.new()
var water := ShaderMaterial.new()
var local_lights: Array[OmniLight3D] = []
var landscape: Node3D
var shadow_mode := 0
var light_budget := 4
func _ready() -> void:
	var sky := Sky.new()
	var material := ShaderMaterial.new()
	material.shader = SkyShader
	sky.sky_material = material
	sky.process_mode = Sky.PROCESS_MODE_QUALITY
	sky.radiance_size = Sky.RADIANCE_SIZE_128
	env.sky = sky
	env.background_mode = Environment.BG_SKY
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("#8eabc9")
	env.ambient_light_energy = .55
	env.fog_enabled = true
	env.fog_sky_affect = 0.0
	env.fog_light_color = Color("#b1a0a6")
	env.fog_density = .0012
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.12
	env.adjustment_saturation = 1.05
	var atmosphere := WorldEnvironment.new()
	atmosphere.environment = env
	add_child(atmosphere)
	sun.rotation_degrees = Vector3(-22,-52,0)
	sun.light_color = Color("#ffc58b")
	sun.light_energy = 1.5
	sun.shadow_enabled = false
	sun.directional_shadow_max_distance = 32
	add_child(sun)
	var lake: MeshInstance3D = landscape.get_node("land_21")
	water.shader = WaterShader
	water.set_shader_parameter("ripple_texture",lake.mesh.surface_get_material(0).albedo_texture)
	lake.set_surface_override_material(0,water)
	# Small art-directed pools of light near existing streets, not a second lighting system.
	for x in [-112,-94,-72,-52,-32,-12,96,114]:
		var light := OmniLight3D.new()
		light.position = Vector3(x,preload("res://game/tank/terrain.gd").height(x,5.2)+5.2,5.2)
		light.light_color = Color("#69c9da") if x%3==0 else Color("#ffc085")
		light.light_energy = .65
		light.omni_range = 12
		light.shadow_enabled = false
		add_child(light)
		local_lights.append(light)
func apply(values: Dictionary) -> void:
	# The shared sliders are relative to the city baseline, not absolute city fog.
	env.fog_enabled = values.fog
	env.fog_density = minf(.006,values.fog_density*.07)
	env.ambient_light_energy = values.ambient
	env.glow_enabled = values.glow
	env.glow_intensity = values.glow_intensity
	sun.shadow_enabled = values.shadows!=0
	sun.directional_shadow_max_distance = values.shadow_distance
	shadow_mode = values.shadows
	light_budget = values.dynamic_lights
	water.set_shader_parameter("detail",1.0 if values.normal_detail else 0.0)
	water.set_shader_parameter("reflect_strength",float(values.reflection_quality)/3.0)
	for n in landscape.get_children():
		if n is GeometryInstance3D:
			n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if values.shadows>0 and n.name not in [&"land_00", &"land_21"] and (n is MeshInstance3D or values.shadows==2) else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			n.lod_bias = 1.0/maxf(.5,values.lod_threshold)
	update_lights(Vector3.ZERO)
func update_lights(center: Vector3) -> void:
	local_lights.sort_custom(func(a,b): return a.global_position.distance_squared_to(center)<b.global_position.distance_squared_to(center))
	for i in range(local_lights.size()):
		local_lights[i].visible = i<light_budget
		local_lights[i].shadow_enabled = shadow_mode==2 and i<mini(light_budget,2)
