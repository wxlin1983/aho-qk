extends SceneTree
## Draw the gas giant's clouds for each map into maps/planets/<id>.webp (tools/planet_surface.gdshader).
## Run it through tools/bake_planets.sh, which passes the planets of tools/make_maps.py as a JSON file. Needs a window.

const DIR := "res://maps/planets/"
const SUPERSAMPLE := 2       # Drawn larger and scaled down, or the thin bands flicker near the edge.
# Import settings for a new picture: BC7 (BC1 shows steps in the soft bands) with mipmaps. Godot adds the other lines.
const IMPORT := "[remap]\n\nimporter=\"texture\"\n\n[params]\n\ncompress/mode=2\ncompress/high_quality=true\nmipmaps/generate=true\ndetect_3d/compress_to=0\n"


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var planets: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(OS.get_cmdline_user_args()[0]))
	var failed := false
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DIR))
	for id: String in planets:
		var planet: Dictionary = planets[id]
		var size: int = planet.pixels
		var mat := ShaderMaterial.new()
		mat.shader = load("res://tools/planet_surface.gdshader")
		for key: String in planet.surface:
			var v = planet.surface[key]      # Number, or [latitude, longitude].
			mat.set_shader_parameter(key, Vector2(v[0], v[1]) if v is Array else v)
		var view := SubViewport.new()
		view.size = Vector2i.ONE * size * SUPERSAMPLE
		view.disable_3d = true
		view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		var rect := ColorRect.new()
		rect.size = view.size
		rect.material = mat
		view.add_child(rect)
		root.add_child(view)
		for i in 3:
			await process_frame
		await RenderingServer.frame_post_draw
		var img := view.get_texture().get_image()
		img.convert(Image.FORMAT_RGB8)
		img.resize(size, size, Image.INTERPOLATE_LANCZOS)
		var path := DIR + id + ".webp"
		var err := img.save_webp(path, true, 0.92)
		if not FileAccess.file_exists(path + ".import"):
			FileAccess.open(path + ".import", FileAccess.WRITE).store_string(IMPORT)
		print("Planet: %s %d px%s" % [path, size, "" if err == OK else " ERROR %s" % error_string(err)])
		failed = failed or err != OK
		view.queue_free()
		await process_frame
	quit(1 if failed else 0)
