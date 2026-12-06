extends RefCounted
## Android activity owns the saved preference and reads it before Godot starts.

const METHODS := ["auto", "mobile", "gl_compatibility"]

static func activity() -> Variant:
	if not OS.has_feature("android"): return null
	var runtime = Engine.get_singleton("AndroidRuntime")
	return runtime.getActivity() if runtime != null else null

static func build_controls(parent: VBoxContainer) -> void:
	var host = activity()
	if host == null: return
	var selector := OptionButton.new()
	selector.add_item("Auto (recommended)")
	selector.add_item("Mobile (Vulkan)")
	selector.add_item("Compatibility (OpenGL ES)")
	var available: bool = host.canUseMobileRenderer()
	selector.set_item_disabled(1, not available)
	selector.select(maxi(0, METHODS.find(str(host.getRendererPreference()))))
	var status := Label.new()
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var active := RenderingServer.get_current_rendering_method()
	status.text = "Active: %s. Restart the app to apply changes." % active
	if not available:
		status.text += "\nMobile requires Android 10+ and Vulkan 1.1."
	selector.item_selected.connect(func(index: int):
		if host.setRendererPreference(METHODS[index]):
			status.text = "Active: %s. Saved. Fully quit and reopen the app to apply." % active
		else:
			selector.select(maxi(0, METHODS.find(str(host.getRendererPreference()))))
			status.text = "Renderer unavailable or preference could not be saved."
	)
	parent.add_child(selector)
	parent.add_child(status)
