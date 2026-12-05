extends SceneTree

const Export = preload("res://game/debug/benchmark_export.gd")

func _initialize() -> void:
	call_deferred("verify")

func verify() -> void:
	# Run with an isolated XDG_DATA_HOME so existing user reports are untouched.
	var report := {"results":[{"stage":"baseline","fps":18.5}], "note":"آزمایش"}
	var payload := JSON.stringify(report, "\t")
	var legacy := "user://dust-basin-benchmark.json"
	assert(Export.write_payload(legacy, payload) == OK)
	assert(Export.latest_saved().filename == legacy.get_file())
	assert(JSON.parse_string(Export.latest_saved().payload) == report)
	assert(DirAccess.remove_absolute(legacy) == OK)
	for prefix in ["benchmark", "dust-basin-benchmark"]:
		var output := Export.save(report, prefix)
		assert(output.private_ok and not output.ok)
		assert(output.filename.begins_with(prefix + "-"))
		assert(FileAccess.get_file_as_string(output.private_path) == output.payload)
		assert(JSON.parse_string(output.payload) == report)
		assert(Export.latest_saved().filename == output.filename)
		assert(DirAccess.remove_absolute(output.private_path) == OK)
	assert(Export.write_payload("user://missing-test-dir/report.json", payload) != OK)
	assert(Export.latest_saved().is_empty())
	print("Benchmark export smoke passed")
	quit()
