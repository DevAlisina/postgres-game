extends Node
## Debug-only, controlled GPU comparisons. Never persist benchmark settings.

const Export = preload("res://game/debug/benchmark_export.gd")
const Settings = preload("res://game/debug/render_settings.gd")
const WARMUP_SECONDS := 4.0
const SAMPLE_SECONDS := 8.0
const LEGACY_STAGES := [
	["baseline", "Reference"],
	["lights_off", "Local lights off"],
	["shadows_off", "Shadows off"],
	["probes_off", "Reflection probes off"],
	["wet_simple", "Wet shader without procedural noise"],
	["normal_off", "Normal maps off"],
	["specular_off", "Specular and metallic off"],
	["baked_simple", "Baked shader without baked spill/extra maps"],
	["backface", "Backface culling"],
	["occlusion", "Experimental building occlusion"],
	["simple_lit", "Simple textured lit materials"],
	["unshaded", "Simple textured unshaded materials"],
	["combined", "Combined diagnostic reductions"],
	["baseline_repeat", "Reference repeat"],
]

const OPTIMIZED_STAGES := [
	["legacy_reference", "Previous real-time lighting (native)"],
	["baseline", "Optimized Medium (native)"],
	["highlights_only", "Baked light + highlights only"],
	["reflections_off", "Baked light without highlights/reflections"],
	["normal_off", "Baked light without normal maps"],
	["dynamic_off", "Baked light without dynamic object lamps"],
	["profile_potato", "Potato preset (50%)"],
	["profile_low", "Low preset (75%)"],
	["profile_high", "High preset (native)"],
	["profile_ultra", "Ultra preset (native)"],
	["baseline_repeat", "Optimized Medium repeat (native)"],
]

const GEOMETRY_STAGES := [
	["previous_geometry", "Previous geometry settings (native)"],
	["baseline", "New Medium (native)"],
	["occlusion_off", "Occlusion culling off"],
	["lod_previous", "Previous LOD threshold (1 px)"],
	["backface_off", "Selective backface culling off"],
	["lod_aggressive", "Aggressive LOD (4 px)"],
	["msaa_off", "3D MSAA off"],
	["msaa4", "4x MSAA only"],
	["msaa8", "8x MSAA only"],
	["shadows_selected", "Selected dynamic shadows only"],
	["shadows_all", "All currently budgeted dynamic shadows"],
	["baseline_repeat", "New Medium repeat (native)"],
]

signal progress(message: String)
signal completed(result: Dictionary)

var district: Node
var settings: RefCounted
var active := false
var warmup_seconds := WARMUP_SECONDS
var sample_seconds := SAMPLE_SECONDS
var cancel_requested := false
var saved_settings: Dictionary
var surfaces: Array[Dictionary] = []
var saved_visibility: Dictionary = {}
var variants: Dictionary = {}
var shader_variants: Dictionary = {}
var camera: Camera3D
var occluders: Node3D
var viewport: Viewport

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS

func _notification(what: int) -> void:
	if active and what == NOTIFICATION_APPLICATION_PAUSED:
		cancel_requested = true

func capture() -> void:
	viewport = district.get_viewport()
	saved_settings = settings.values.duplicate(true)
	surfaces.clear()
	variants.clear()
	shader_variants.clear()
	saved_visibility.clear()
	for surface in district.city_surfaces:
		surfaces.append(surface)
	for node in district.get_node("DistrictLights").get_children():
		saved_visibility[node] = node.visible
	for node in district.find_children("*", "ReflectionProbe", true, false):
		saved_visibility[node] = node.visible

func variant(original: ShaderMaterial, stage: String) -> Material:
	var key := "%s:%s" % [original.get_instance_id(), stage]
	if variants.has(key):
		return variants[key]
	var wet := "wetness" in original.shader.code
	var code := original.shader.code
	if stage in ["simple_lit", "unshaded"]:
		var simple := StandardMaterial3D.new()
		simple.albedo_texture = original.get_shader_parameter("albedo_texture")
		if not wet:
			simple.albedo_color = original.get_shader_parameter("albedo_color")
		simple.cull_mode = BaseMaterial3D.CULL_DISABLED
		simple.roughness = 1.0
		if stage == "unshaded":
			simple.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		variants[key] = simple
		return simple
	if stage in ["wet_simple", "combined"] and wet:
		code = code.replace("noise(world_position.xz * 1.7) * 0.72 + noise(world_position.xz * 5.4) * 0.28", "0.46")
	if stage in ["normal_off", "combined"]:
		code = code.replace("NORMAL_MAP = texture(normal_texture, UV).rgb;", "")
		code = code.replace("NORMAL_MAP_DEPTH = normal_strength;", "")
		code = code.replace("NORMAL_MAP_DEPTH = mix(0.68, 0.19, wet);", "")
	if stage in ["specular_off", "combined"]:
		code = code.replace("specular_schlick_ggx", "specular_disabled")
		code = code.replace("SPECULAR = mix(0.35, 0.72, wet);", "SPECULAR = 0.0;")
		if not wet:
			code = code.replace("ALBEDO = base;", "ALBEDO = base; SPECULAR = 0.0;")
		code = code.replace("metallic_factor * (has_metallic_texture ? texture(metallic_texture, UV).b : 1.0)", "0.0")
	if stage in ["baked_simple", "combined"] and not wet:
		code = code.replace("roughness_factor * (has_roughness_texture ? texture(roughness_texture, UV).g : 1.0)", "roughness_factor")
		code = code.replace("base * (COLOR.rgb + emissive_spill * emissive_spill_strength) * (1.0 - METALLIC) + ", "")
		code = code.replace("AO = COLOR.a;", "")
	if stage in ["backface", "combined"]:
		code = code.replace("cull_disabled", "cull_back")
	if code == original.shader.code:
		return original
	var copy := original.duplicate() as ShaderMaterial
	var shader_key := "%s:%s" % [original.shader.get_instance_id(), stage]
	if not shader_variants.has(shader_key):
		var generated := Shader.new()
		generated.code = code
		shader_variants[shader_key] = generated
	var shader: Shader = shader_variants[shader_key]
	copy.shader = shader
	# Explicitly copy parameters because replacing a shader can reset them.
	for uniform in shader.get_shader_uniform_list():
		var value = original.get_shader_parameter(uniform.name)
		if value != null:
			copy.set_shader_parameter(uniform.name, value)
	variants[key] = copy
	return copy

func apply_stage(stage: String, legacy_suite: bool = false, geometry_suite: bool = false) -> void:
	if not legacy_suite and stage != "legacy_reference":
		district.set_legacy_lighting(false)
		settings.values = Settings.DEFAULTS.duplicate()
		if stage.begins_with("profile_"):
			settings.select_profile(stage.trim_prefix("profile_"))
		if stage == "highlights_only": settings.values.reflection_quality = 1
		if stage == "reflections_off": settings.values.reflection_quality = 0
		if stage == "normal_off": settings.values.normal_detail = false
		if stage == "dynamic_off": settings.values.dynamic_lights = 0
		if not geometry_suite or stage == "previous_geometry":
			settings.values.occlusion = false
			settings.values.lod_threshold = 1.0
			settings.values.backface = false
		if geometry_suite:
			match stage:
				"occlusion_off": settings.values.occlusion = false
				"lod_previous": settings.values.lod_threshold = 1.0
				"backface_off": settings.values.backface = false
				"lod_aggressive": settings.values.lod_threshold = 4.0
				"msaa_off": settings.values.msaa = 0
				"msaa4": settings.values.msaa = 2
				"msaa8": settings.values.msaa = 3
				"shadows_selected": settings.values.shadows = 1
				"shadows_all": settings.values.shadows = 2
		settings.values.vsync = false
		settings.values.fps = 0
		settings.apply(district)
		district.update_dynamic_lights(camera.global_position)
		return
	district.set_legacy_lighting(true)
	settings.values = Settings.DEFAULTS.duplicate()
	settings.values.vsync = false
	settings.values.fps = 0
	settings.values.shadows = 1
	settings.values.occlusion = stage in ["occlusion", "combined"]
	settings.values.lod_threshold = 1.0
	settings.values.backface = false
	if stage in ["shadows_off", "combined"]:
		settings.values.shadows = 0
	settings.apply(district)
	for node in saved_visibility:
		node.visible = true
		if node is Light3D and stage in ["lights_off", "combined"]:
			node.visible = false
		if node is ReflectionProbe and stage in ["probes_off", "combined"]:
			node.visible = false
	for entry in surfaces:
		var mat: Material = entry.material
		if stage in ["wet_simple", "normal_off", "specular_off", "baked_simple", "backface", "simple_lit", "unshaded", "combined"]:
			mat = variant(mat, stage)
		entry.mesh.set_surface_override_material(entry.index, mat)

func restore() -> void:
	district.set_legacy_lighting(false)
	district.player.camera.make_current()
	camera.queue_free()
	settings.values = saved_settings
	settings.apply(district)
	RenderingServer.viewport_set_measure_render_time(viewport.get_viewport_rid(), false)
	variants.clear()
	shader_variants.clear()
	surfaces.clear()
	saved_visibility.clear()

func summarize(samples: Array[float]) -> Dictionary:
	if samples.is_empty():
		return {"count": 0}
	var sorted := samples.duplicate()
	sorted.sort()
	var total := 0.0
	for sample in sorted:
		total += sample
	return {"count": sorted.size(), "mean": total / sorted.size(),
		"min": sorted.front(), "max": sorted.back(),
		"p50": sorted[ceili(sorted.size() * 0.5) - 1],
		"p95": sorted[ceili(sorted.size() * 0.95) - 1],
		"p99": sorted[ceili(sorted.size() * 0.99) - 1]}

func measure() -> Dictionary:
	var rid := viewport.get_viewport_rid()
	var frames: Array[float] = []
	var cpu: Array[float] = []
	var gpu: Array[float] = []
	var draws: Array[float] = []
	var primitives: Array[float] = []
	var memory: Array[float] = []
	var start := Time.get_ticks_usec()
	while not cancel_requested and Time.get_ticks_usec() - start < warmup_seconds * 1000000:
		await get_tree().process_frame
	start = Time.get_ticks_usec()
	var previous := start
	while not cancel_requested and Time.get_ticks_usec() - start < sample_seconds * 1000000:
		await get_tree().process_frame
		var now := Time.get_ticks_usec()
		frames.append(float(now - previous) / 1000.0)
		previous = now
		var c := RenderingServer.viewport_get_measured_render_time_cpu(rid)
		var g := RenderingServer.viewport_get_measured_render_time_gpu(rid)
		if c > 0: cpu.append(c)
		if g > 0: gpu.append(g)
		draws.append(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
		primitives.append(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
		memory.append(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0)
	var frame_stats := summarize(frames)
	var fps: float = 1000.0 / frame_stats.mean if frame_stats.has("mean") and frame_stats.mean > 0 else 0.0
	return {"duration_seconds": float(previous - start) / 1000000.0, "fps": fps,
		"frame_ms": frame_stats, "cpu_render_ms": summarize(cpu), "gpu_render_ms": summarize(gpu),
		"draw_calls": summarize(draws), "primitives": summarize(primitives), "video_memory_mib": summarize(memory)}

func run(legacy_suite: bool = false, geometry_suite: bool = true) -> void:
	if active: return
	active = true
	cancel_requested = false
	capture()
	occluders = district.city_occluders
	camera = Camera3D.new()
	district.add_child(camera)
	camera.near = district.player.camera.near
	camera.far = district.player.camera.far
	camera.keep_aspect = district.player.camera.keep_aspect
	camera.fov = district.player.camera.fov
	var current: Transform3D = district.player.camera.global_transform
	camera.make_current()
	var views := [
		{"id": "player_view", "transform": current},
		{"id": "central_avenue", "transform": Transform3D(Basis.from_euler(Vector3(deg_to_rad(5.0), deg_to_rad(-9.0), 0)), Vector3(-2.4, 1.75, 9.0))},
	]
	var stages := LEGACY_STAGES if legacy_suite else (GEOMETRY_STAGES if geometry_suite else OPTIMIZED_STAGES)
	var report := {"schema": 3, "suite": "legacy" if legacy_suite else ("geometry" if geometry_suite else "optimized"), "textures": "native_albedo_astc_normal_rough_v1", "lighting": "vertex_direct_baked_v1", "started": Time.get_datetime_string_from_system(true),
		"engine": Engine.get_version_info(), "os": OS.get_name(), "os_version": OS.get_version(),
		"device": OS.get_model_name(), "processor": OS.get_processor_name(), "renderer": RenderingServer.get_current_rendering_method(),
		"gpu": RenderingServer.get_video_adapter_name(), "api": RenderingServer.get_video_adapter_api_version(),
		"adapter_vendor": RenderingServer.get_video_adapter_vendor(),
		"resolution": str(viewport.get_texture().get_size()), "original_settings": saved_settings,
		"occluder_count": occluders.get_child_count(), "surface_count": surfaces.size(), "baseline_settings": Settings.DEFAULTS.duplicate(),
		"benchmark_overrides": {"vsync": false, "fps": 0}, "warmup_seconds": warmup_seconds,
		"sample_seconds": sample_seconds, "results": []}
	RenderingServer.viewport_set_measure_render_time(viewport.get_viewport_rid(), true)
	var step := 0
	for view in views:
		camera.global_transform = view.transform
		for stage in stages:
			if cancel_requested: break
			step += 1
			progress.emit("Benchmark running  %d/%d\n%s / %s" % [step, stages.size()*views.size(), view.id, stage[1]])
			apply_stage(stage[0], legacy_suite, geometry_suite)
			var result := await measure()
			result["stage"] = stage[0]
			result["settings"] = settings.values.duplicate()
			result["resolution"] = str(Vector2i(Vector2(viewport.get_texture().get_size()) * viewport.scaling_3d_scale))
			result["legacy_lighting"] = district.legacy_lighting
			result["view"] = view.id
			result["camera_position"] = str(camera.global_position)
			result["camera_basis"] = str(camera.global_basis)
			result["camera_fov"] = camera.fov
			result["camera_fov_axis"] = "horizontal" if camera.keep_aspect == Camera3D.KEEP_WIDTH else "vertical"
			result["complete"] = not cancel_requested
			report.results.append(result)
		if cancel_requested: break
	report["cancelled"] = cancel_requested
	report["finished"] = Time.get_datetime_string_from_system(true)
	restore()
	var output := Export.save(report)
	output["cancelled"] = cancel_requested
	output["stages"] = report.results.size()
	active = false
	completed.emit(output)
