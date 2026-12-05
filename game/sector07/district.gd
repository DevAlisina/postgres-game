extends Node3D

const Arena = preload("res://game/match/arena.gd")
const Player = preload("res://game/player.gd")
const HUD = preload("res://game/hud.gd")
const DebugMenu = preload("res://game/debug/debug_menu.gd")
const PauseMenu = preload("res://game/ui/pause_menu.gd")
const Flow = preload("res://game/ui/game_flow.gd")
const WetSurface = preload("res://game/sector07/wet_surface.gdshader")
const BakedSurface = preload("res://game/sector07/baked_surface.gdshader")
const OptimizedSurface = preload("res://game/sector07/optimized_surface.gdshader")
const ReflectionSouth = preload("res://game/sector07/reflection_south.png")
const ReflectionNorth = preload("res://game/sector07/reflection_north.png")
const Settings = preload("res://game/debug/render_settings.gd")
const LAYOUT = preload("res://game/sector07/layout.tres")

var player := Player.new()
var arena := Arena.new()
var wet_materials: Dictionary = {}
var baked_materials: Dictionary = {}
var optimized_materials: Dictionary = {}
var city_surfaces: Array[Dictionary] = []
var culled_materials: Dictionary = {}
var culled_shader := Shader.new()
var city_occluders := Node3D.new()
var backface_enabled := true
# Ground and opaque, exterior-facing solid masonry/glazing. Leave open roofs,
# cable/foliage, signage, fans and other two-sided props untouched.
const SAFE_CULL_MATERIALS := ["asphalt_wet", "paving_wet", "brick", "concrete", "glass", "glasslit"]
const CITY_LAYER := 2
const DYNAMIC_LAYER := 1
var dynamic_light_budget := 4
var legacy_lighting := false
var light_refresh := 0.0

func _enter_tree() -> void:
	# Mobile is the production renderer on desktop and Android.
	# Keep device-specific performance limits separate from the visual scene.
	if OS.has_feature("android"):
		apply_android_render_profile()

func apply_android_render_profile() -> void:
	var atmosphere := get_node("NightAtmosphere") as WorldEnvironment
	var environment := atmosphere.environment.duplicate() as Environment
	environment.volumetric_fog_enabled = false
	environment.ssr_enabled = false
	environment.ssao_enabled = false
	environment.ssil_enabled = false
	environment.sdfgi_enabled = false
	environment.glow_enabled = true
	atmosphere.environment = environment
	# Preserve all local lights, but limit expensive cube shadow maps to the spawn area.
	for child in get_node("DistrictLights").get_children():
		if child is Light3D:
			child.shadow_enabled = child.name in [&"StreetLight_01", &"StreetLight_02"]
	var moon := get_node("SoftMoonlight") as DirectionalLight3D
	moon.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	moon.directional_shadow_max_distance = 32.0
	moon.light_angular_distance = 0.0
	var viewport := get_viewport()
	viewport.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
	viewport.scaling_3d_scale = 1.0
	print("Android Mobile profile: ", RenderingServer.get_current_rendering_method(),
		" / ", RenderingServer.get_video_adapter_name(), " / ",
		RenderingServer.get_video_adapter_api_version())

func _ready() -> void:
	get_tree().quit_on_go_back = false
	var launch := Flow.consume()
	culled_shader.code = OptimizedSurface.code.replace("cull_disabled", "cull_back")
	apply_city_materials($Sector07Geometry)
	create_city_occluders()
	Settings.new().apply(self)
	create_collision()
	player.position = LAYOUT.spawn
	player.rotation.y = 0.025
	add_child(player)
	arena.district = self
	arena.player = player
	player.arena = arena
	add_child(arena)
	set_legacy_lighting(false)
	var canvas := CanvasLayer.new()
	add_child(canvas)
	var hud := HUD.new()
	hud.player = player
	hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	canvas.add_child(hud)
	var debug_menu := DebugMenu.new()
	debug_menu.name = "DebugMenu"
	debug_menu.district = self
	add_child(debug_menu)
	var pause_menu := PauseMenu.new()
	pause_menu.name = "PauseMenu"
	pause_menu.district = self
	pause_menu.debug = debug_menu
	debug_menu.navigation = pause_menu
	debug_menu.closed.connect(pause_menu.settings_closed)
	add_child(pause_menu)
	# Scene entry uses the same arena operations as the original debug controls.
	match launch.get("mode", "offline"):
		"host":
			if not arena.host(int(launch.get("port", Flow.DEFAULT_PORT))):
				pause_menu.exit_with_reason.call_deferred(arena.status)
		"join":
			if arena.join(str(launch.get("address", "")), int(launch.get("port", Flow.DEFAULT_PORT))):
				pause_menu.begin_connection()
			else:
				pause_menu.exit_with_reason.call_deferred(arena.status)
		"settings":
			pause_menu.show_front_settings()

	if DisplayServer.get_name() != "headless":
		var ambience := AudioStreamPlayer.new()
		ambience.stream = preload("res://game/audio/hum.wav")
		ambience.volume_db = -25
		ambience.autoplay = true
		ambience.finished.connect(ambience.play)
		add_child(ambience)

func apply_city_materials(node: Node) -> void:
	if node is MeshInstance3D:
		var instance := node as MeshInstance3D
		for index in range(instance.mesh.get_surface_count()):
			var original := instance.mesh.surface_get_material(index) as StandardMaterial3D
			if original == null:
				continue
			if not (instance.mesh.surface_get_format(index) & Mesh.ARRAY_FORMAT_COLOR) or not (instance.mesh.surface_get_format(index) & Mesh.ARRAY_FORMAT_CUSTOM0) or not (instance.mesh.surface_get_format(index) & Mesh.ARRAY_FORMAT_CUSTOM1) or not (instance.mesh.surface_get_format(index) & Mesh.ARRAY_FORMAT_CUSTOM2):
				push_error("City mesh is missing baked vertex lighting: " + str(instance.name))
				continue
			instance.layers = CITY_LAYER
			var material_name := original.resource_name.to_lower()
			if "asphalt_wet" in material_name or "paving_wet" in material_name:
				if not wet_materials.has(material_name):
					var material := ShaderMaterial.new()
					material.resource_name = material_name
					material.shader = WetSurface
					material.set_shader_parameter("albedo_texture", original.albedo_texture)
					material.set_shader_parameter("normal_texture", original.normal_texture)
					wet_materials[material_name] = material
				instance.set_surface_override_material(index, wet_materials[material_name])
			else:
				if not baked_materials.has(original):
					baked_materials[original] = make_baked_material(original)
				instance.set_surface_override_material(index, baked_materials[original])
			var legacy := instance.get_surface_override_material(index) as ShaderMaterial
			if not optimized_materials.has(legacy):
				optimized_materials[legacy] = make_optimized_material(original)
			var optimized: ShaderMaterial = optimized_materials[legacy]
			if material_name.split("_emissive_")[0] in SAFE_CULL_MATERIALS and not culled_materials.has(legacy):
				culled_materials[legacy] = make_optimized_material(original, culled_shader)
			city_surfaces.append({"mesh": instance, "index": index, "material": legacy, "optimized": optimized,
				"culled": culled_materials.get(legacy, optimized)})
			instance.set_surface_override_material(index, optimized)
	for child in node.get_children():
		apply_city_materials(child)

func make_optimized_material(original: StandardMaterial3D, shader: Shader = OptimizedSurface) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.resource_name = original.resource_name + "_optimized"
	material.shader = shader
	var name_lower := original.resource_name.to_lower()
	var wet := "asphalt_wet" in name_lower or "paving_wet" in name_lower
	var glossy := wet or (original.roughness < 0.55 and not original.emission_enabled)
	var parameters := {
		"albedo_texture": original.albedo_texture,
		"albedo_color": original.albedo_color,
		"normal_texture": original.normal_texture,
		"normal_strength": 0.68 if wet else (original.normal_scale if original.normal_enabled else 0.0),
		"roughness_texture": original.roughness_texture,
		"roughness_factor": original.roughness,
		"has_roughness_texture": original.roughness_texture != null,
		"metallic_factor": original.metallic,
		"emission_texture": original.emission_texture,
		"emission_color": original.emission,
		"emission_energy": original.emission_energy_multiplier if original.emission_enabled else 0.0,
		"wet_surface": wet, "glossy_surface": glossy,
		"reflection_south": ReflectionSouth, "reflection_north": ReflectionNorth,
	}
	for parameter in parameters:
		if parameters[parameter] != null:
			material.set_shader_parameter(parameter, parameters[parameter])
	return material

# Only debug benchmark's legacy reference enables the old city light loop.
func set_legacy_lighting(enabled: bool) -> void:
	legacy_lighting = enabled
	refresh_city_surfaces()
	for light in $DistrictLights.get_children():
		light.light_cull_mask = (CITY_LAYER | DYNAMIC_LAYER) if enabled else DYNAMIC_LAYER
		light.visible = true
	$SoftMoonlight.light_cull_mask = (CITY_LAYER | DYNAMIC_LAYER) if enabled else DYNAMIC_LAYER
	$StreetReflectionSouth.visible = enabled
	$StreetReflectionNorth.visible = enabled
	if not enabled:
		update_dynamic_lights(player.global_position if player.is_inside_tree() else LAYOUT.spawn)

# Layout.blocks is generated from the exact solid box used for each building.
# Use strictly inset boxes, never silhouettes or props which can contain holes.
func create_city_occluders() -> void:
	city_occluders.name = "CityOccluders"
	add_child(city_occluders)
	for block in LAYOUT.blocks:
		var height: float = block[4] * 2.85
		if block[2] <= 2.0 or block[3] <= 2.0 or height <= 2.0:
			continue
		var instance := OccluderInstance3D.new()
		var box := BoxOccluder3D.new()
		box.size = Vector3(block[2] - 2.0, height - 2.0, block[3] - 2.0)
		instance.occluder = box
		instance.position = Vector3(block[0], height * 0.5, block[1])
		city_occluders.add_child(instance)

func refresh_city_surfaces() -> void:
	for surface in city_surfaces:
		var material: Material = surface.material if legacy_lighting else (surface.culled if backface_enabled else surface.optimized)
		surface.mesh.set_surface_override_material(surface.index, material)

func apply_geometry_settings(occlusion: bool, lod_threshold: float, backface: bool) -> void:
	get_viewport().use_occlusion_culling = occlusion
	get_viewport().mesh_lod_threshold = lod_threshold
	city_occluders.visible = occlusion
	if backface_enabled != backface:
		backface_enabled = backface
		if not legacy_lighting:
			refresh_city_surfaces()

func update_dynamic_lights(center: Vector3) -> void:
	if legacy_lighting:
		return
	var lights := $DistrictLights.get_children()
	lights.sort_custom(func(a: Node3D, b: Node3D): return a.global_position.distance_squared_to(center) < b.global_position.distance_squared_to(center))
	for i in range(lights.size()):
		lights[i].visible = i < dynamic_light_budget
	var count := mini(2, mini(lights.size(), dynamic_light_budget))
	player.avatar.update_lighting($NightAtmosphere.environment, $SoftMoonlight, lights.slice(0, count))

func _process(delta: float) -> void:
	light_refresh += delta
	if light_refresh >= 0.25:
		light_refresh = 0.0
		update_dynamic_lights(player.global_position)


func make_baked_material(original: StandardMaterial3D) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.resource_name = original.resource_name
	material.shader = BakedSurface
	var parameters := {
		"albedo_texture": original.albedo_texture,
		"albedo_color": original.albedo_color,
		"normal_texture": original.normal_texture,
		"normal_strength": original.normal_scale if original.normal_enabled else 0.0,
		"roughness_texture": original.roughness_texture,
		"roughness_factor": original.roughness,
		"has_roughness_texture": original.roughness_texture != null,
		"metallic_texture": original.metallic_texture,
		"metallic_factor": original.metallic,
		"has_metallic_texture": original.metallic_texture != null,
		"emission_texture": original.emission_texture,
		"emission_color": original.emission,
		"emission_energy": original.emission_energy_multiplier if original.emission_enabled else 0.0,
	}
	for parameter in parameters:
		if parameters[parameter] != null:
			material.set_shader_parameter(parameter, parameters[parameter])
	return material

func add_box_collision(parent: Node3D, label: String, center: Vector3, size: Vector3) -> void:
	var body := StaticBody3D.new()
	body.name = label
	body.position = center
	var shape := BoxShape3D.new()
	shape.size = size
	var collision := CollisionShape3D.new()
	collision.shape = shape
	body.add_child(collision)
	parent.add_child(body)

func ground_height(x: float, z: float) -> float:
	# Smooth collision transition from road to sidewalk; prevent a 12cm curb
	# from stopping the existing first-person controller.
	var distance_to_road := minf(absf(x) - 4.0, absf(z) - 3.0)
	distance_to_road = minf(distance_to_road, absf(absf(x) - 15.0) - 2.0)
	return lerpf(0.01, 0.12, smoothstep(-0.22, 0.22, distance_to_road))

func create_collision() -> void:
	var collision_root := Node3D.new()
	collision_root.name = "DistrictCollisions"
	add_child(collision_root)
	var asphalt_faces := PackedVector3Array()
	var paving_faces := PackedVector3Array()
	for x in range(-25, 25):
		for z in range(-25, 25):
			var a := Vector3(x, ground_height(x, z), z)
			var b := Vector3(x + 1, ground_height(x + 1, z), z)
			var c := Vector3(x + 1, ground_height(x + 1, z + 1), z + 1)
			var d := Vector3(x, ground_height(x, z + 1), z + 1)
			if ground_height(x + 0.5, z + 0.5) < 0.07:
				asphalt_faces.append_array(PackedVector3Array([a, b, c, a, c, d]))
			else:
				paving_faces.append_array(PackedVector3Array([a, b, c, a, c, d]))
	for surface in ["asphalt", "concrete"]:
		var body := StaticBody3D.new()
		body.name = "Walkable_" + surface
		body.set_meta("surface_sound", surface)
		var collision := CollisionShape3D.new()
		var shape := ConcavePolygonShape3D.new()
		shape.backface_collision = true
		shape.set_faces(asphalt_faces if surface == "asphalt" else paving_faces)
		collision.shape = shape
		body.add_child(collision)
		collision_root.add_child(body)
	for i in range(LAYOUT.blocks.size()):
		var block: PackedFloat32Array = LAYOUT.blocks[i]
		var height: float = block[4] * 2.85
		add_box_collision(collision_root, "Building_%02d" % i,
			Vector3(block[0], height * 0.5, block[1]), Vector3(block[2], height, block[3]))
	# The final four AABBs from the web layout are the market, power yard and vehicles.
	for i in range(LAYOUT.blocks.size(), LAYOUT.solids.size()):
		var solid: PackedFloat32Array = LAYOUT.solids[i]
		var height := 3.5 if i < LAYOUT.blocks.size() + 2 else 1.8
		add_box_collision(collision_root, "Obstacle_%02d" % i,
			Vector3((solid[0] + solid[1]) * 0.5, height * 0.5, (solid[2] + solid[3]) * 0.5),
			Vector3(solid[1] - solid[0], height, solid[3] - solid[2]))
	# Prevent walking beyond the 50 m footprint or through the closed terminal.
	for side in [-1.0, 1.0]:
		add_box_collision(collision_root, "BoundaryX", Vector3(side * 25, 2, 0), Vector3(0.3, 4, 50))
		add_box_collision(collision_root, "BoundaryZ", Vector3(0, 2, side * 25), Vector3(50, 4, 0.3))
	add_box_collision(collision_root, "TerminalGate", Vector3(0, 2.4, -24.8), Vector3(6.6, 4.8, 0.24))
