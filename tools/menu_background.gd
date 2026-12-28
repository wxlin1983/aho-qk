extends SceneTree
## Capture the main menu backdrop still (ui/menu_background.jpg) with the camera of ui/menu_background.gd.
##   godot --disable-vsync --resolution 2560x1440 -s tools/menu_background.gd     (needs a window)
## Pickups are left out so nothing competes with the character. Rerun after rebuilding or rebaking dock2,
## or changing its sky.

const Background := preload("res://ui/menu_background.gd")
const SIZE := Vector2i(2560, 1440)


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var map: Node3D = load("res://maps/dock2.tscn").instantiate()
	map.highlight_items = false
	map.get_node("Items").free()
	if map.has_node("PlanetLightning"):
		map.get_node("PlanetLightning").free()        # A flash caught in a still looks like a smudge.
	root.add_child(map)
	for c in map.find_children("*", "CanvasLayer", true, false):
		c.visible = false
	var cam := Camera3D.new()
	cam.fov = Background.CAMERA_FOV
	cam.far = 900
	map.add_child(cam)
	cam.look_at_from_position(Background.CAMERA_POS, Background.CAMERA_TARGET)
	cam.current = true
	for i in 4:
		await physics_frame
	# The live character must stand on this floor; see STAND.
	var from: Vector3 = Background.STAND + Vector3.UP
	var hit := map.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * 4))
	print("Floor under the character: %s (STAND.y = %.3f)" % [hit.get("position", "none"), Background.STAND.y])
	for i in 8:
		await process_frame
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	if img.get_size() != SIZE:
		img.resize(SIZE.x, SIZE.y, Image.INTERPOLATE_LANCZOS)
	var err := img.save_jpg(ProjectSettings.globalize_path(Background.STILL), 0.9)
	print("Saved %s (%s)" % [Background.STILL, error_string(err)])
	quit(err)
