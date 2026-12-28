extends SceneTree
## Capture first-person weapons plus floor rocket/rail pickups into art/weapons/shots/.
##   godot --disable-vsync -s tools/weapon_shots.gd captures all weapons.
##   godot --disable-vsync -s tools/weapon_shots.gd -- rl rg captures selected IDs.
## Requires a window; locked-screen capture is slow but possible.
func _initialize(): _run.call_deferred()
func _run():
	var dir := ProjectSettings.globalize_path("res://art/weapons/shots/")
	DirAccess.make_dir_recursive_absolute(dir)
	var m = load("res://maps/arena.tscn").instantiate(); root.add_child(m); current_scene = m
	var p = m.get_node("Player"); var w = p.get_node("Weapons")
	for i in 10: await process_frame
	p.global_position = Vector3(0, 0.1, 10)
	p.head.rotation.y = 0.0; p.camera.rotation.x = -0.05
	p.reset_physics_interpolation()
	var only := OS.get_cmdline_user_args()
	for i in WeaponDefs.LIST.size():
		if not only.is_empty() and not WeaponDefs.LIST[i].id in only: continue
		w.select(i)
		for k in 12: await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(dir + "vm_%s.png" % WeaponDefs.LIST[i].id)
	# Locate floor railgun and rocket pickups.
	for id in ([] if not only.is_empty() else ["weapon_rl", "weapon_rg"]):
		for it in m.get_node("Items").get_children():
			if it.item_id == id:
				var at: Vector3 = it.global_position
				p.global_position = at + Vector3(0, 0.3, 2.6)
				p.head.rotation.y = 0.0; p.camera.rotation.x = -0.3
				p.reset_physics_interpolation()
				for k in 6: await process_frame
				await RenderingServer.frame_post_draw
				root.get_texture().get_image().save_png(dir + "pick_%s.png" % id)
				break
	print("Screenshot: " + dir)
	quit()
