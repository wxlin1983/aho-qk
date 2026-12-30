extends SceneTree
## Capture oblique map and practice-level thumbnails into ui/thumbs/<id>.png for the menu.
##   godot --disable-vsync -s tools/map_thumbs.gd [-- <map id> ...]     (default: every map)
## Add a VIEWS entry for new maps and rerun with a window.

const VIEWS := {
	"foundry2": ["res://maps/foundry2.tscn", Vector3(6, 4, 22), Vector3(-1.5, 7, -8)],
	"mineshaft2": ["res://maps/mineshaft2.tscn", Vector3(-24, 7.7, 10), Vector3(4, 6, -6)],
	"dock2": ["res://maps/dock2.tscn", Vector3(24, 5, -4), Vector3(-1, 3.4, 13)],
	"reactor2": ["res://maps/reactor2.tscn", Vector3(-11.5, 15, 21), Vector3(1, 0.5, -2)],
	"hydro2": ["res://maps/hydro2.tscn", Vector3(-6, 5.2, 27), Vector3(4, 5, -18)],
	"radiator2": ["res://maps/radiator2.tscn", Vector3(-17.5, 8, 31.5), Vector3(3, 1, -12)],
	"tower2": ["res://maps/tower2.tscn", Vector3(-10.5, 5.7, 7.5), Vector3(10, 11, -3)],
	"crusher2": ["res://maps/crusher2.tscn", Vector3(0, 6.2, 24.9), Vector3(0, 7, -20)],
	"mooring": ["res://maps/mooring.tscn", Vector3(9, 11, 40), Vector3(0, 8, -8)],
	"descent": ["res://maps/descent.tscn", Vector3(-27, 11.2, 5), Vector3(20, 9.5, 1)],
	"arena": ["res://maps/arena.tscn", Vector3(10, 26, 30), Vector3(10, 0, -18)],
	"training": ["res://maps/training.tscn", Vector3(-5.5, 2.4, -34), Vector3(4, -1.2, -52)],
	"gunrange": ["res://maps/gunrange.tscn", Vector3(6.5, 2.6, 4.5), Vector3(-6, 1.6, -30)],
}
# The largest use is the 420-unit confirmation picture, 1008 pixels at 4K. Practice levels only use a small card.
const PREVIEW_SIZE := Vector2i(832, 468)
const CARD_SIZE := Vector2i(480, 270)


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var dir := ProjectSettings.globalize_path("res://ui/thumbs/")
	DirAccess.make_dir_recursive_absolute(dir)
	var only := OS.get_cmdline_user_args()
	for id in VIEWS:
		if not only.is_empty() and id not in only:
			continue
		var v: Array = VIEWS[id]
		var m: Node3D = load(v[0]).instantiate()
		# Keep the player required by the practice scripts; hide only its HUD.
		root.add_child(m)
		if m.has_node("PlanetLightning"):
			m.get_node("PlanetLightning").free()      # A flash caught in a still looks like a smudge.
		var p := m.get_node_or_null("Player")
		if p:
			p.set_physics_process(false)
			await process_frame
		for c in m.find_children("*", "CanvasLayer", true, false):
			c.visible = false
		for c in m.find_children("*", "Control", true, false):
			c.visible = false
		var cam := Camera3D.new()
		cam.fov = 60
		cam.far = 600
		m.add_child(cam)
		cam.position = v[1]
		cam.look_at(v[2])
		cam.current = true
		for i in 6:
			await process_frame
		await RenderingServer.frame_post_draw
		var img := root.get_texture().get_image()
		# Crop to 16:9 before resizing.
		var w := img.get_width()
		var h := int(w * 9.0 / 16.0)
		img = img.get_region(Rect2i(0, (img.get_height() - h) / 2, w, h))
		var size := CARD_SIZE if id in ["training", "gunrange"] else PREVIEW_SIZE
		img.resize(size.x, size.y, Image.INTERPOLATE_LANCZOS)
		img.save_png(dir + id + ".png")
		print("Thumbnail: ui/thumbs/%s.png" % id)
		m.queue_free()
		await process_frame
	quit()
