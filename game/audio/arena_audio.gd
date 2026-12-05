extends RefCounted
## Shared local sound rendering. Network messages carry event IDs/positions, never PCM.
const WORLD_BUS := "ArenaWorld"
const OCCLUDED_BUS := "ArenaOccluded"
const GEAR_DIR := "res://game/audio/gear/"
const FOOTSTEPS := {
	"asphalt": preload("res://game/audio/asphalt.wav"),
	"concrete": preload("res://game/audio/concrete.wav"),
	"grass": preload("res://game/audio/grass.wav"),
	"metal": preload("res://game/audio/metal.wav"),
}
static var streams: Dictionary = {}

static func ensure_buses() -> void:
	if AudioServer.get_bus_index(WORLD_BUS) < 0:
		AudioServer.add_bus()
		var idx := AudioServer.bus_count-1
		AudioServer.set_bus_name(idx,WORLD_BUS)
		var filter := AudioEffectLowPassFilter.new()
		filter.cutoff_hz = 18000
		AudioServer.add_bus_effect(idx,filter)
	if AudioServer.get_bus_index(OCCLUDED_BUS) < 0:
		AudioServer.add_bus()
		var idx := AudioServer.bus_count-1
		AudioServer.set_bus_name(idx,OCCLUDED_BUS)
		AudioServer.set_bus_send(idx,WORLD_BUS)
		var filter := AudioEffectLowPassFilter.new()
		filter.cutoff_hz = 1200
		AudioServer.add_bus_effect(idx,filter)
		AudioServer.set_bus_volume_db(idx,-9)

static func impairment(strength: float) -> void:
	ensure_buses()
	var idx := AudioServer.get_bus_index(WORLD_BUS)
	AudioServer.set_bus_volume_db(idx, lerpf(0,-26,clampf(strength,0,1)))
	var filter := AudioServer.get_bus_effect(idx,0) as AudioEffectLowPassFilter
	filter.cutoff_hz = lerpf(18000,650,clampf(strength,0,1))

static func stream(name: String) -> AudioStream:
	if not streams.has(name):
		streams[name] = load(GEAR_DIR+name+".wav")
	return streams[name]

static func shot(weapon: int) -> AudioStream:
	var id := clampi(weapon, 0, 14)
	var group := id / 5
	var family: String = ["rifle", "scatter", "sidearm"][group]
	var takes: int = [5, 1, 3][group]
	var key := "%s_%d" % [family, (id % 5 + randi_range(0, mini(takes - 1, 1))) % takes]
	if not streams.has(key):
		streams[key] = load("res://game/audio/recorded/" + key + ".wav")
	return streams[key]

static func gear_phase(weapon: int, phase: int) -> AudioStream:
	return stream("%s_%02d" % ["clip" if phase == 1 else "action",clampi(weapon,0,14)])

## Return 1/2 once for each animation stage, and 0 once reload ends.
## The caller stores the returned phase; only an increased phase produces audio.
static func reload_phase(left: float, duration: float, previous: int) -> int:
	if left <= 0: return 0
	var progress := 1.0-left/maxf(duration,0.001)
	return maxi(previous, 2 if progress >= .70 else 1)

static func spatial_bus(where: Node3D, at: Vector3) -> String:
	var camera := where.get_viewport().get_camera_3d()
	if camera == null or camera.global_position.distance_squared_to(at) < .09:
		return WORLD_BUS
	var query := PhysicsRayQueryParameters3D.create(camera.global_position,at,1)
	return OCCLUDED_BUS if not where.get_world_3d().direct_space_state.intersect_ray(query).is_empty() else WORLD_BUS

static func play_at(where: Node3D, at: Vector3, clip: AudioStream, gain: float, reach: float, pitch := 1.0) -> void:
	if DisplayServer.get_name() == "headless" or clip == null: return
	var camera := where.get_viewport().get_camera_3d()
	if camera != null and camera.global_position.distance_squared_to(at) > reach*reach: return
	if where.get_tree().get_node_count_in_group("arena_spatial_voice") >= 48: return
	ensure_buses()
	var voice := AudioStreamPlayer3D.new()
	voice.stream = clip
	voice.max_distance = reach
	voice.volume_db = gain
	voice.pitch_scale = pitch
	voice.bus = spatial_bus(where,at)
	voice.top_level = true
	where.add_child(voice)
	voice.add_to_group("arena_spatial_voice")
	voice.global_position = at
	voice.finished.connect(voice.queue_free)
	voice.play()

static func footstep(where: Node3D, at: Vector3) -> void:
	if DisplayServer.get_name() == "headless": return
	var camera := where.get_viewport().get_camera_3d()
	if camera != null and camera.global_position.distance_squared_to(at) > 18.0*18.0: return
	var ray := PhysicsRayQueryParameters3D.create(at+Vector3.UP*.25,at-Vector3.UP*.5,1)
	var hit := where.get_world_3d().direct_space_state.intersect_ray(ray)
	var surface := str(hit.collider.get_meta("surface_sound","concrete")) if not hit.is_empty() else "concrete"
	play_at(where,at,FOOTSTEPS.get(surface,FOOTSTEPS.concrete),-18,18,randf_range(.9,1.1))
