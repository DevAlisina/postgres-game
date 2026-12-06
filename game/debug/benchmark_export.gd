extends RefCounted
## Keep a private report and export using Android's scoped storage, not broad
## storage permissions. The native Save As dialog is an independent fallback.

static func write_payload(path: String, payload: String) -> Error:
	if path.is_empty():
		return ERR_INVALID_PARAMETER
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	var written := file.store_string(payload)
	file.flush()
	var error := file.get_error()
	file.close()
	if not written and error == OK:
		return ERR_FILE_CANT_WRITE
	return error

static func save(report: Dictionary, prefix: String = "benchmark") -> Dictionary:
	var filename := "%s-%s-%d.json" % [prefix, Time.get_datetime_string_from_system().replace(":", "-"), Time.get_ticks_msec()]
	var payload := JSON.stringify(report, "\t")
	var path := "user://" + filename
	var private_error := write_payload(path, payload)
	var output := {"ok": false, "private_ok": private_error == OK,
		"private_path": path if private_error == OK else "", "filename": filename,
		"payload": payload, "location": "", "error": ""}
	if OS.has_feature("android"):
		output.error = publish_android(filename, payload)
		if output.error.is_empty():
			output.ok = true
			output.location = "Download/PostgresGame/" + filename
	elif DisplayServer.get_name() != "headless":
		var downloads := OS.get_system_dir(OS.SYSTEM_DIR_DOWNLOADS)
		if not downloads.is_empty():
			var folder := downloads.path_join("PostgresGame")
			var error := DirAccess.make_dir_recursive_absolute(folder)
			if error == OK:
				var target := folder.path_join(filename)
				error = write_payload(target, payload)
				if error == OK:
					output.ok = true
					output.location = target
			if not output.ok:
				output.error = error_string(error)
	else:
		output.error = "Public export unavailable in headless mode"
	if not output.ok and output.error.is_empty():
		output.error = "Downloads directory unavailable"
	return output

static func latest_saved() -> Dictionary:
	var best := ""
	var newest := -1
	for filename in DirAccess.get_files_at("user://"):
		if not filename.ends_with(".json") or not (filename.begins_with("benchmark-") or filename.begins_with("dust-basin-benchmark")):
			continue
		var path := "user://" + filename
		var modified := FileAccess.get_modified_time(path)
		if modified < newest or (modified == newest and filename < best):
			continue
		var payload := FileAccess.get_file_as_string(path)
		var report = JSON.parse_string(payload)
		if not report is Dictionary or not report.has("results"):
			continue
		newest = modified
		best = filename
	if best.is_empty():
		return {}
	var path := "user://" + best
	return {"filename": best, "payload": FileAccess.get_file_as_string(path), "private_ok": true, "private_path": path}

static func open_save_dialog(filename: String, callback: Callable) -> Error:
	if not DisplayServer.has_feature(DisplayServer.FEATURE_NATIVE_DIALOG_FILE):
		return ERR_UNAVAILABLE
	# Android returns a content:// URI. FileAccess supports SAF URIs directly.
	return DisplayServer.file_dialog_show("Save benchmark", OS.get_system_dir(OS.SYSTEM_DIR_DOWNLOADS),
		filename, false, DisplayServer.FILE_DIALOG_MODE_SAVE_FILE,
		PackedStringArray(["*.json;JSON;application/json"]), callback)

static func publish_android(filename: String, payload: String) -> String:
	var runtime = Engine.get_singleton("AndroidRuntime")
	if runtime == null:
		return "AndroidRuntime unavailable"
	var activity = runtime.getActivity()
	if activity == null:
		return "Android activity unavailable"
	var version = JavaClassWrapper.wrap("android.os.Build$VERSION")
	if version == null or int(version.SDK_INT) < 29:
		return "Public Downloads requires Android 10+; use Save As or Copy JSON"
	var resolver = activity.getContentResolver()
	var downloads = JavaClassWrapper.wrap("android.provider.MediaStore$Downloads")
	var content_values = JavaClassWrapper.wrap("android.content.ContentValues")
	if resolver == null or downloads == null or content_values == null:
		return "MediaStore unavailable"
	var values = content_values.ContentValues()
	if values == null:
		return "ContentValues unavailable"
	values.put("_display_name", filename)
	values.put("mime_type", "application/json")
	values.put("relative_path", "Download/PostgresGame/")
	values.put("is_pending", "1")
	var uri = resolver.insert(downloads.getContentUri("external_primary"), values)
	if uri == null or JavaClassWrapper.get_exception() != null:
		return "MediaStore insert failed"
	# Avoid Java stream-wrapper overloads: use Godot's URI-aware FileAccess.
	var error := write_payload(str(uri.toString()), payload)
	if error != OK:
		resolver.delete(uri, "", PackedStringArray())
		return "MediaStore write: " + error_string(error)
	var ready = content_values.ContentValues()
	if ready == null:
		resolver.delete(uri, "", PackedStringArray())
		return "MediaStore finalization unavailable"
	ready.put("is_pending", "0")
	var updated = resolver.update(uri, ready, "", PackedStringArray())
	if JavaClassWrapper.get_exception() != null or updated == null or int(updated) != 1:
		resolver.delete(uri, "", PackedStringArray())
		return "MediaStore publish failed"
	return ""
