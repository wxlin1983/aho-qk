extends SceneTree
## Draw the gas giant's clouds for each map into maps/planets/<id>.webp (tools/planet_surface.gdshader), or the whole sky
## of a map inside its atmosphere (tools/storm_surface.gdshader).
## Run it through tools/bake_planets.sh, which passes the planets of tools/make_maps.py as a JSON file. Needs a window.

const DIR := "res://maps/planets/"
const STORM_TILES := Vector2i(8, 4)      # The storm is slow to draw; in one piece the graphics driver gives up.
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
		var storm: bool = planet.get("storm_sky", false)
		var size := Vector2i(planet.pixels, planet.pixels / 2) if storm else Vector2i.ONE * int(planet.pixels)
		var tiles := STORM_TILES if storm else Vector2i.ONE
		var mat := ShaderMaterial.new()
		mat.shader = load("res://tools/storm_surface.gdshader" if storm else "res://tools/planet_surface.gdshader")
		for key: String in planet.surface:
			var v = planet.surface[key]      # Number, [latitude, longitude] or [x, y, z].
			if v is Array:
				v = Vector2(v[0], v[1]) if v.size() == 2 else Vector3(v[0], v[1], v[2])
			mat.set_shader_parameter(key, v)
		var view := SubViewport.new()
		view.size = size / tiles * (1 if storm else SUPERSAMPLE)
		view.disable_3d = true
		view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		var rect := ColorRect.new()
		rect.size = view.size
		rect.material = mat
		view.add_child(rect)
		root.add_child(view)
		var img: Image
		for y in tiles.y:
			for x in tiles.x:
				if storm:
					mat.set_shader_parameter("tile", Vector4(float(x) / tiles.x, float(y) / tiles.y, 1.0 / tiles.x, 1.0 / tiles.y))
				for i in 3:
					await process_frame
				await RenderingServer.frame_post_draw
				var part := view.get_texture().get_image()
				part.convert(Image.FORMAT_RGB8)
				if not img:
					img = Image.create_empty(view.size.x * tiles.x, view.size.y * tiles.y, false, Image.FORMAT_RGB8)
				img.blit_rect(part, Rect2i(Vector2i.ZERO, view.size), Vector2i(x, y) * view.size)
		if img.get_size() != size:
			img.resize(size.x, size.y, Image.INTERPOLATE_LANCZOS)
		var path := DIR + id + ".webp"
		var err := img.save_webp(path, true, 0.92)
		if not FileAccess.file_exists(path + ".import"):
			FileAccess.open(path + ".import", FileAccess.WRITE).store_string(IMPORT)
		print("Planet: %s %d px%s" % [path, size.x, "" if err == OK else " ERROR %s" % error_string(err)])
		failed = failed or err != OK
		view.queue_free()
		await process_frame
	quit(1 if failed else 0)
