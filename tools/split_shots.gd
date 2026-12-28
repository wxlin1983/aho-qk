extends SceneTree
## Windowed split-screen/bot capture with 1P/2P facing each other to verify mutual visibility.
##   godot -s tools/split_shots.gd [-- <map_id>].
## Write ignored screenshots to art/split_shots/*.png.

const PadInput := preload("res://core/pad_input.gd")
const OUT := "res://art/split_shots/"


func _initialize() -> void:
	_run.call_deferred()


func _shot(name: String, n := 6) -> void:
	for i in n:
		await process_frame
	var img := root.get_texture().get_image()
	img.save_png(OUT + name + ".png")
	print("Screenshot: ", OUT + name + ".png")


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	var args := OS.get_cmdline_user_args()
	var map_id: String = args[0] if not args.is_empty() else "foundry2"
	root.size = Vector2i(1600, 900)
	var game: Node = load("res://game.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	game.host(27983, true, "一號", {"map": map_id, "fraglimit": 0, "timelimit": 0, "bots": 2, "botskill": 1,
			"split": true, "guest_name": "二號", "pads": [PadInput.NONE, PadInput.NONE]})
	await create_timer(1.5).timeout
	var p1: Node = game.get_local_player()
	var p2: Node = game.player_node(game.GUEST_ID)
	# Face each other across 6 m.
	var sp: Vector3 = game._spawn_points[0].global_position
	for b in get_nodes_in_group("bots"):
		b.global_position = sp + Vector3(40, 0, 40)      # Move aside first.
	p1.global_position = sp
	p2.global_position = sp + Vector3(0, 0, -6)
	p1.head.rotation.y = 0.0                 # Face -z.
	p2.head.rotation.y = PI
	p1.camera.rotation.x = deg_to_rad(-4)
	p2.camera.rotation.x = deg_to_rad(-4)
	await create_timer(1.0).timeout
	await _shot("split_face")
	# Give 2P rockets and 1P rail to check first-person weapon isolation.
	p1.get_node("Weapons").select(WeaponDefs.index_of("rg"))
	p2.get_node("Weapons").select(WeaponDefs.index_of("rl"))
	p2.game_hud.show_help = true
	await create_timer(1.5).timeout
	await _shot("split_weapons")
	p2.game_hud.show_help = false
	game.report_damage(p2, 300.0, Vector3.FORWARD, "rg", p1)
	await _shot("split_dead", 2)                 # Locked screens may run at 1 fps; capture before the five-second auto-respawn.
	quit()
