extends SceneTree
## Run with a real OpenGL display (Xvfb + Mesa in CI), not --headless.
const Flow = preload("res://game/ui/game_flow.gd")

func _initialize() -> void:
	call_deferred("verify")

func verify() -> void:
	assert(RenderingServer.get_current_rendering_method()=="gl_compatibility")
	assert(DisplayServer.get_name()!="headless")
	for map in Flow.MAPS:
		assert(Flow.launch(self,"offline",map.id,"",Flow.DEFAULT_PORT,120,0)==OK)
		await scene_changed
		# Draw several complete frames so lazily compiled map shaders execute.
		for i in range(4): await RenderingServer.frame_post_draw
		print("PASS: Compatibility rendered ",map.id)
	print("PASS: all three maps rendered with Compatibility")
	quit()
