extends RefCounted
## Central runtime settings; no renderer restart or asset baking.

const PATH := "user://debug_settings.cfg"
const DEFAULTS := {
	"overlay": false, "auto_open_doors": false, "reduced_flash": false, "scale": 1.0, "msaa": 1, "post_aa": 0,
	"fps": 0, "vsync": true, "shadows": 0, "atlas": 1024,
	"shadow_distance": 32.0, "glow": true, "glow_intensity": 0.72,
	"fog": true, "fog_density": 0.017, "ambient": 0.55,
	"wetness": 0.78, "emissive_spill": 1.0,
	"reflection_quality": 2, "normal_detail": true, "dynamic_lights": 4,
	"occlusion": true, "lod_threshold": 1.5, "backface": true, "character_quality": 1, "character_fast_lighting": true,
}

const PROFILES := {
	"potato": {"character_fast_lighting":true,"character_quality":0,"occlusion":true,"lod_threshold":4.0,"backface":true,"scale":0.5,"msaa":0,"post_aa":0,"shadows":0,"glow":false,"normal_detail":false,"reflection_quality":0,"dynamic_lights":0},
	"low": {"character_fast_lighting":true,"character_quality":0,"occlusion":true,"lod_threshold":2.5,"backface":true,"scale":0.75,"msaa":0,"post_aa":0,"shadows":0,"glow":true,"normal_detail":false,"reflection_quality":1,"dynamic_lights":2},
	"medium": {"character_fast_lighting":true,"character_quality":1,"occlusion":true,"lod_threshold":1.5,"backface":true,"scale":1.0,"msaa":1,"post_aa":0,"shadows":0,"glow":true,"normal_detail":true,"reflection_quality":2,"dynamic_lights":4},
	"high": {"character_fast_lighting":true,"character_quality":2,"occlusion":true,"lod_threshold":1.0,"backface":true,"scale":1.0,"msaa":2,"post_aa":0,"shadows":1,"glow":true,"normal_detail":true,"reflection_quality":3,"dynamic_lights":8},
	"ultra": {"character_fast_lighting":true,"character_quality":2,"occlusion":true,"lod_threshold":0.5,"backface":true,"scale":1.0,"msaa":3,"post_aa":0,"shadows":2,"glow":true,"normal_detail":true,"reflection_quality":3,"dynamic_lights":16},
}
# Same named presets and saved preferences; the wide outdoor map uses
# different raster budgets. Store canonical preset values for portability.
const TANK_OVERRIDES := {
	"potato": {"scale":0.5,"lod_threshold":4.0},
	"low": {"scale":0.67,"lod_threshold":2.5,"glow":false},
	"medium": {"scale":0.85,"msaa":1,"lod_threshold":2.5,"dynamic_lights":2},
	"high": {"scale":1.0,"msaa":1,"lod_threshold":1.5,"dynamic_lights":4},
	"ultra": {"scale":1.0,"msaa":2,"lod_threshold":0.5,"dynamic_lights":8},
}
var tank_mode := false
var values := DEFAULTS.duplicate()

func profile_values(profile: String) -> Dictionary:
	var result: Dictionary = PROFILES[profile].duplicate()
	if tank_mode: result.merge(TANK_OVERRIDES[profile],true)
	return result

func reset_defaults() -> void:
	values = DEFAULTS.duplicate()
	if tank_mode: select_profile("medium")

func matches_profile(profile: Dictionary) -> bool:
	for key in profile:
		if values[key] != profile[key]: return false
	return true

func select_profile(profile: String) -> void:
	if not PROFILES.has(profile):
		return
	# A preset controls graphics, not debug overlay, VSync or FPS preferences.
	var preset := profile_values(profile)
	for key in preset:
		values[key] = preset[key]

func current_profile() -> String:
	for profile in PROFILES:
		if matches_profile(profile_values(profile)):
			return profile
	return "custom"
var config_path := "user://debug_settings-test.cfg" if DisplayServer.get_name() == "headless" else PATH

func load_saved() -> void:
	var file := ConfigFile.new()
	if file.load(config_path) == OK:
		for key in DEFAULTS:
			if key == "shadows" and not file.has_section_key("render", "reflection_quality"): continue
			var value: Variant = file.get_value("render", key, DEFAULTS[key])
			if typeof(value) == typeof(DEFAULTS[key]):
				values[key] = value
		# Preserve a previously selected preset from before the avatar setting existed.
		if not file.has_section_key("render", "character_quality"):
			for profile in PROFILES.values():
				var match_previous := true
				for setting in profile:
					if setting != "character_quality" and values[setting] != profile[setting]:
						match_previous = false
						break
				if match_previous:
					values.character_quality = profile.character_quality
					break
	for key in ["overlay", "auto_open_doors", "reduced_flash", "vsync", "fog", "glow", "normal_detail", "occlusion", "backface", "character_fast_lighting"]:
		values[key] = bool(values[key])
	for key in ["scale", "shadow_distance", "glow_intensity", "fog_density", "ambient", "wetness", "emissive_spill", "lod_threshold"]:
		var limits: Array = {"scale":[0.5,1.0],"shadow_distance":[10.0,65.0],"glow_intensity":[0.0,2.0],"fog_density":[0.0,0.06],"ambient":[0.0,1.5],"wetness":[0.0,1.0],"emissive_spill":[0.0,2.0],"lod_threshold":[0.0,4.0]}[key]
		values[key] = clampf(values[key], limits[0], limits[1])
	for key in ["msaa","post_aa","fps","shadows","atlas","reflection_quality","dynamic_lights","character_quality"]:
		var allowed: Array = {"msaa":[0,1,2,3],"post_aa":[0,1,2],"fps":[0,30,60,90],"shadows":[0,1,2],"atlas":[512,1024,2048,4096],"reflection_quality":[0,1,2,3],"dynamic_lights":[0,2,4,8,16],"character_quality":[0,1,2]}[key]
		if not values[key] in allowed:
			values[key] = DEFAULTS[key]

	# Migrate old shared presets automatically, but keep custom values intact.
	if tank_mode:
		var stored_profile: String = str(file.get_value("render", "preset", ""))
		if PROFILES.has(stored_profile) and matches_profile(PROFILES[stored_profile]):
			select_profile(stored_profile)
		else:
			for profile in PROFILES:
				if matches_profile(PROFILES[profile]):
					select_profile(profile)
					break

func save() -> void:
	var file := ConfigFile.new()
	var saved := values.duplicate()
	var preset := current_profile()
	if tank_mode and PROFILES.has(preset):
		saved.merge(PROFILES[preset],true)
	for key in saved:
		file.set_value("render", key, saved[key])
	file.set_value("render","preset",preset)
	if file.save(config_path) != OK:
		push_warning("Debug settings could not be saved")

func apply(district: Node, key: String = "") -> void:
	var vp := district.get_viewport() as Viewport
	if district.has_method("apply_tank_graphics"):
		apply_viewport(vp,key)
		district.apply_tank_graphics(values)
		return
	var env: Environment = district.get_node("NightAtmosphere").environment
	var moon := district.get_node("SoftMoonlight") as DirectionalLight3D
	if key in ["", "auto_open_doors"]: district.player.auto_open_doors = values.auto_open_doors
	if key in ["", "reduced_flash"]: district.player.reduced_flash = values.reduced_flash
	apply_viewport(vp,key)
	if key in ["", "shadow_distance"]: moon.directional_shadow_max_distance = values.shadow_distance
	if key in ["", "shadows"]:
		moon.shadow_enabled = values.shadows != 0
		for light in district.get_node("DistrictLights").get_children():
			light.shadow_enabled = values.shadows == 2 or (values.shadows == 1 and light.name in [&"StreetLight_01", &"StreetLight_02"])
	if key in ["", "glow"]: env.glow_enabled = values.glow
	if key in ["", "glow_intensity"]: env.glow_intensity = values.glow_intensity
	if key in ["", "fog"]: env.fog_enabled = values.fog
	if key in ["", "fog_density"]: env.fog_density = values.fog_density
	if key in ["", "ambient"]: env.ambient_light_energy = values.ambient
	if key in ["", "wetness"]:
		for mat in district.wet_materials.values():
			mat.set_shader_parameter("wetness", values.wetness)
	if key in ["", "emissive_spill"]:
		for mat in district.wet_materials.values() + district.baked_materials.values():
			mat.set_shader_parameter("emissive_spill_strength", values.emissive_spill)

	if key in ["", "ambient", "wetness", "emissive_spill", "normal_detail", "reflection_quality"]:
		for mat in district.optimized_materials.values() + district.culled_materials.values():
			mat.set_shader_parameter("ambient_energy", values.ambient)
			mat.set_shader_parameter("emissive_spill_strength", values.emissive_spill)
			mat.set_shader_parameter("wetness", values.wetness)
			mat.set_shader_parameter("normal_detail", values.normal_detail)
			mat.set_shader_parameter("reflection_quality", values.reflection_quality)
	if key in ["", "dynamic_lights", "shadows", "ambient"]:
		district.dynamic_light_budget = values.dynamic_lights
		district.update_dynamic_lights(district.player.position if not district.player.is_inside_tree() else district.player.global_position)
	if key in ["", "occlusion", "lod_threshold", "backface"]:
		district.apply_geometry_settings(values.occlusion, values.lod_threshold, values.backface)

	if key in ["", "character_quality"]:
		district.player.set_character_quality(values.character_quality)

	if key in ["", "character_fast_lighting"]:
		district.player.avatar.set_fast_lighting(values.character_fast_lighting)

func apply_viewport(vp: Viewport,key: String) -> void:
	if key in ["", "scale"]: vp.scaling_3d_scale = values.scale
	if key in ["", "msaa"]: vp.msaa_3d = values.msaa
	if key in ["", "post_aa"]: vp.screen_space_aa = values.post_aa
	if key in ["", "fps"]: Engine.max_fps = values.fps
	if key in ["", "vsync"]:
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if values.vsync else DisplayServer.VSYNC_DISABLED)
	if key in ["", "atlas"]: vp.positional_shadow_atlas_size = values.atlas
