extends RefCounted
## Android 10+: publish a new app-owned Downloads item via scoped storage.
## Always retain a private copy, even if the Android provider fails.

static func save(report: Dictionary) -> Dictionary:
	var filename := "benchmark-%s-%d.json" % [Time.get_datetime_string_from_system().replace(":", "-"), Time.get_ticks_msec()]
	var payload := JSON.stringify(report, "\t")
	var path := "user://" + filename
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file != null:
		file.store_string(payload)
		file.close()
	else:
		path = ""
	if OS.has_feature("android") and publish_android(filename, payload):
		return {"ok": true, "location": "Download/PostgresGame/" + filename}
	if not OS.has_feature("android") and DisplayServer.get_name() != "headless":
		var folder := OS.get_system_dir(OS.SYSTEM_DIR_DOWNLOADS).path_join("PostgresGame")
		if DirAccess.make_dir_recursive_absolute(folder) == OK:
			var target := folder.path_join(filename)
			var output := FileAccess.open(target, FileAccess.WRITE)
			if output != null:
				output.store_string(payload)
				output.close()
				return {"ok": true, "location": target}
	return {"ok": false, "location": ProjectSettings.globalize_path(path) if not path.is_empty() else "", "filename": filename}

static func publish_android(filename: String, payload: String) -> bool:
	var runtime = Engine.get_singleton("AndroidRuntime")
	if runtime == null:
		return false
	var activity = runtime.getActivity()
	if activity == null:
		return false
	var resolver = activity.getContentResolver()
	var downloads = JavaClassWrapper.wrap("android.provider.MediaStore$Downloads")
	var content_values = JavaClassWrapper.wrap("android.content.ContentValues")
	var writer_class = JavaClassWrapper.wrap("java.io.OutputStreamWriter")
	if resolver == null or downloads == null or content_values == null or writer_class == null:
		return false
	var values = content_values.ContentValues()
	values.put("_display_name", filename)
	values.put("mime_type", "application/json")
	values.put("relative_path", "Download/PostgresGame/")
	values.put("is_pending", "1")
	var uri = resolver.insert(downloads.getContentUri("external_primary"), values)
	if uri == null:
		return false
	var stream = resolver.openOutputStream(uri, "w")
	if stream == null:
		resolver.delete(uri, "", PackedStringArray())
		return false
	var writer = writer_class.OutputStreamWriter(stream, "UTF-8")
	if writer == null:
		stream.close()
		resolver.delete(uri, "", PackedStringArray())
		return false
	writer.write(payload)
	writer.close()
	var descriptor = resolver.openFileDescriptor(uri, "r")
	if descriptor == null:
		resolver.delete(uri, "", PackedStringArray())
		return false
	var length = descriptor.getStatSize()
	descriptor.close()
	if length == null or int(length) != payload.to_utf8_buffer().size():
		resolver.delete(uri, "", PackedStringArray())
		return false
	var ready = content_values.ContentValues()
	ready.put("is_pending", "0")
	var updated = resolver.update(uri, ready, "", PackedStringArray())
	if updated == null or int(updated) != 1:
		resolver.delete(uri, "", PackedStringArray())
		return false
	return true
