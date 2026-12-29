extends SceneTree
## Every script compiles without leftovers: unused variables, unused private members and redundant awaits. Godot shows
## these warnings only in its editor. Shadowed names and integer division are common here on purpose and not checked.
##   godot --headless -s tests/warnings_test.gd

const CHECKED := ["unused_variable", "unused_private_class_variable", "redundant_await"]
const SAMPLES := {
	"an unused variable": "extends Node\nfunc f() -> void:\n\tvar left := 3\n",
	"an unused private member": "extends Node\nvar _left := 3\n",
	"a redundant await": "extends Node\nfunc f() -> void:\n\tawait g()\nfunc g() -> void:\n\tpass\n",
}
var fails := 0


func _initialize() -> void:
	_run.call_deferred()


func check(label: String, ok: bool, detail := "") -> void:
	print("%s  %s  (%s)" % ["PASS" if ok else "FAIL", label, detail])
	if not ok:
		fails += 1


func _run() -> void:
	for w: String in CHECKED:
		ProjectSettings.set_setting("debug/gdscript/warnings/" + w, 2)      # 2 = error, so that loading fails.
	for i in 3:                              # The parser reads changed settings on a later frame.
		await process_frame
	# Settings that stop having an effect would let everything pass, so first try scripts that must fail.
	Engine.print_error_messages = false
	for what: String in SAMPLES:
		check("The check notices %s" % what, not _source_compiles(SAMPLES[what]))
	Engine.print_error_messages = true
	var files := _scripts("res://")
	# Compiling this file again would replace the code that is running, so check a copy of it.
	var own: String = get_script().resource_path
	var bad := files.filter(func(path: String) -> bool:
		return not (_source_compiles(FileAccess.get_file_as_string(path)) if path == own else _compiles(path)))
	check("Scripts without leftovers", files.size() > 100 and bad.is_empty(), "scripts=%d bad=%s" % [files.size(), bad])
	print("ALL PASS" if fails == 0 else "FAILURES (%d failed)" % fails)
	quit(1 if fails else 0)


func _compiles(path: String) -> bool:
	var script: GDScript = ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE)
	return script != null and script.can_instantiate()


func _source_compiles(source: String) -> bool:
	var path := "user://warning_sample.gd"
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(source)
	f.close()
	var ok := _compiles(path)
	DirAccess.remove_absolute(path)
	return ok


func _scripts(dir: String) -> Array[String]:
	var out: Array[String] = []
	for file in DirAccess.get_files_at(dir):
		if file.ends_with(".gd"):
			out.append(dir.path_join(file))
	for sub in DirAccess.get_directories_at(dir):
		if not sub.begins_with("."):
			out.append_array(_scripts(dir.path_join(sub)))
	return out
