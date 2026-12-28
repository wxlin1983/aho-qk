extends SceneTree
## Capture three character variants standing, running, aiming upward, and gibbing into art/characters/shots/.
##   godot --disable-vsync -s tools/character_shots.gd
## Requires a window; locked-screen capture is slow but still works.
func _initialize(): _run.call_deferred()
func _run():
	var dir := ProjectSettings.globalize_path("res://art/characters/shots/")
	DirAccess.make_dir_recursive_absolute(dir)
	var game = load("res://game.tscn").instantiate(); root.add_child(game); current_scene = game
	game.host(27994, true, "我", {"map": "arena", "fraglimit": 0, "timelimit": 0, "bots": 0})
	await create_timer(0.5).timeout
	for i in 3: game.bots.add_bot(3)
	await create_timer(1.0).timeout
	var me = game.get_local_player()
	var bots: Array = game.players.get_children().filter(func(n): return n is CharacterBody3D and n.is_bot)
	var wids := ["rl", "rg", "sg"]
	for k in bots.size():
		var b = bots[k]
		b.get_node("Brain").set_physics_process(false)
		b.bot_cmd = {"forward": 0.0, "side": 0.0, "jump": false, "crouch": false, "fire": false}
		b.global_position = Vector3(-1.6 + k * 1.6, 0.05, 5)
		b.velocity = Vector3.ZERO
		b.head.rotation.y = deg_to_rad(200 + k * 20)
		b.camera.rotation.x = 0.0
		var w = b.get_node("Weapons")
		var wi := WeaponDefs.index_of(wids[k])
		w.owned[wi] = true
		w.ammo[wi] = 10
		w.select(wi)
	me.global_position = Vector3(0, 0.05, 9)
	me.head.rotation.y = 0.0; me.camera.rotation.x = -0.1
	me.reset_physics_interpolation()
	await create_timer(0.6).timeout
	for i in 10: await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(dir + "chr_idle.png")
	# Side running view; move positions manually to drive animation.
	me.global_position = Vector3(5, 0.05, 5); me.head.rotation.y = deg_to_rad(90); me.reset_physics_interpolation()
	for k in bots.size():
		bots[k].head.rotation.y = 0.0
	for i in 12:
		for k in bots.size():
			bots[k].global_position += Vector3(0, 0, -0.06)
			bots[k].camera.rotation.x = 0.4 if k == 1 else 0.0
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(dir + "chr_run.png")
	# Death gibs.
	me.global_position = Vector3(0, 0.05, 9); me.head.rotation.y = 0.0; me.reset_physics_interpolation()
	for i in 3: await process_frame
	bots[1].get_node("Net").set_dead(true)
	for i in 4: await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(dir + "chr_gib.png")
	print("Screenshot: " + dir)
	quit()
