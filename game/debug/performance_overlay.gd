extends PanelContainer

var stats := Label.new()
var graph := Control.new()
var samples: Array[float] = []
var elapsed := 0.0
var previous_tick := 0
var sample_duration := 0.0

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	position = Vector2(8,8)
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.025,0.055,0.075,0.83)
	style.set_content_margin_all(9)
	style.set_corner_radius_all(6)
	add_theme_stylebox_override("panel",style)
	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(column)
	stats.add_theme_font_size_override("font_size", 13)
	stats.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(stats)
	graph.custom_minimum_size = Vector2(260,40)
	graph.mouse_filter = Control.MOUSE_FILTER_IGNORE
	graph.draw.connect(draw_graph)
	column.add_child(graph)
	set_active(false)

func set_active(enabled: bool) -> void:
	visible = enabled
	set_process(enabled)
	samples.clear()
	elapsed = 0.0
	previous_tick = 0
	sample_duration = 0.0
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(),enabled)

func _process(_delta: float) -> void:
	if get_tree().paused: return
	var now := Time.get_ticks_usec()
	if previous_tick == 0:
		previous_tick = now
		return
	var ms := float(now-previous_tick)/1000.0
	previous_tick = now
	samples.append(ms)
	sample_duration += ms
	while samples.size() > 1 and (sample_duration > 5000.0 or samples.size() > 600):
		sample_duration -= samples.pop_front()
	elapsed += ms/1000.0
	if elapsed < 0.25: return
	elapsed = 0.0
	var avg := 0.0
	for sample in samples: avg += sample
	avg /= maxf(1.0,samples.size())
	var slow := samples.duplicate()
	slow.sort()
	var tail_count := maxi(1,ceili(slow.size()*0.01))
	var tail := 0.0
	for i in range(tail_count): tail += slow[slow.size()-1-i]
	var vp := get_viewport()
	var rid := vp.get_viewport_rid()
	var cpu := RenderingServer.viewport_get_measured_render_time_cpu(rid)
	var gpu := RenderingServer.viewport_get_measured_render_time_gpu(rid)
	var render_size := Vector2i(Vector2(vp.get_texture().get_size())*vp.scaling_3d_scale)
	stats.text = "%d FPS  |  %.1f ms\nAvg %.1f FPS  |  1%% low %s\nCPU render %s  |  GPU render %s\nDraw calls %d  |  Primitives %d\nVideo mem %.1f MiB | Static %.1f MiB\n%s @ %d%%  |  MSAA %s\n%s / %s\nAPI %s" % [
		Engine.get_frames_per_second(), samples.back(),1000.0/maxf(avg,0.001),
		("%.1f"% (1000.0*tail_count/maxf(tail,0.001))) if samples.size()>=100 else "warming up",
		("%.2f ms"%cpu) if cpu>0.0 else "N/A",
		("%.2f ms"%gpu) if gpu>0.0 else "N/A",
		int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)),
		int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)),
		Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED)/1048576.0,
		Performance.get_monitor(Performance.MEMORY_STATIC)/1048576.0,
		str(render_size),roundi(vp.scaling_3d_scale*100),["Off","2x","4x","8x"][vp.msaa_3d],
		RenderingServer.get_current_rendering_method(),RenderingServer.get_video_adapter_name(),RenderingServer.get_video_adapter_api_version()]
	graph.queue_redraw()

func draw_graph() -> void:
	if samples.size()<2: return
	var points := PackedVector2Array()
	var scale_ms := maxf(50.0, ceilf(samples.max() / 25.0) * 25.0)
	for i in range(samples.size()):
		points.append(Vector2(float(i)/maxf(1,samples.size()-1)*graph.size.x,graph.size.y*(1.0-clampf(samples[i]/scale_ms,0,1))))
	graph.draw_line(Vector2(0,graph.size.y*(1.0-16.667/scale_ms)),Vector2(graph.size.x,graph.size.y*(1.0-16.667/scale_ms)),Color(1,1,1,.2))
	graph.draw_polyline(points,Color("#67e8a5"),1.0,true)
