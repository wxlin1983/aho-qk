extends SceneTree
## Capture localized team setup, scores and split HUDs using real game scenes.
## Run with tests/with_test_data.sh and a window; software rendering is suitable for visual checks only.

const OUT := "res://art/team_shots/"
const MenuValues := preload("res://ui/menu_values.gd")
var game: Node
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func frames(n := 4) -> void:
	for i in n: await process_frame


func shot(file: String) -> void:
	await frames()
	await RenderingServer.frame_post_draw
	var result := root.get_texture().get_image().save_png(OUT + file + ".png")
	if result != OK: failures += 1
	print("Screenshot: ", file, " result=", result)


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	var saved := MenuValues.load_values()
	for locale in ["zh_TW", "zh_CN", "en", "ja"]:
		for small in [false, true]:
			root.size = Vector2i(1280, 720) if small else Vector2i(1920, 1080)
			for mode in ["bot", "host"]:
				var menu: Node = load("res://menu.tscn").instantiate()
				root.add_child(menu)
				current_scene = menu
				Lang.apply(locale)
				menu._v.match_mode = "tdm"
				menu._v.friendly_fire = not small
				menu._v.lan_split = mode == "host"
				menu._mode = mode
				menu._step = 2
				menu._show()
				await frames()
				if not root.get_visible_rect().encloses(menu._next_btn.get_global_rect()):
					failures += 1
				await shot("%s_%s_%s" % [locale, mode, "720" if small else "1080"])
				menu.free()
				await frames(2)
	if "--menus-only" in OS.get_cmdline_user_args():
		MenuValues.save_values(saved)
		print("ALL PASS TEAM_SHOTS" if failures == 0 else "FAILURES TEAM_SHOTS %d" % failures)
		quit(1 if failures else 0)
		return
	root.size = Vector2i(1920, 1080)
	for split in [false, true]:
		game = load("res://game.tscn").instantiate()
		root.add_child(game)
		current_scene = game
		if game.host(27983, true, "Player One", {"map": "foundry2", "mode": "tdm", "fraglimit": 20, "timelimit": 600,
			"split": split, "guest_name": "Player Two", "pads": [-2, -2], "bots": 3, "botskill": 1}) != OK:
			failures += 1
			break
		await frames(12)
		game.set_process(false)
		for p in game.players.get_children():
			if p.is_bot:
				p.get_node("Brain").set_physics_process(false)
				p.bot_cmd.fire = false
		game.match_flow.team_scores = [8, 6]
		var points := 5
		for entry: Dictionary in game.roster.values():      # So that the scoreboard has something to rank.
			entry.frags = points
			entry.deaths = 3
			points -= 1
		game.match_flow.set_phase(game.Phase.PLAYING, 180)
		game.broadcast_scores()
		var h: Node = game.hud
		var seat: Node = game.get_local_player()
		for locale in ["zh_TW", "zh_CN", "en", "ja"]:
			Lang.apply(locale)
			await shot("%s_%s_hud" % [locale, "split" if split else "single"])
			game.match_flow._end_match(0)
			await shot("%s_%s_results" % [locale, "split" if split else "single"])
			if split:
				var other_hud: Node = game.huds.filter(func(view): return view.me_id == game.GUEST_ID)[0]
				if h._big_label.text != other_hud._big_label.text or game.won_match(game.GUEST_ID) or not game.won_match(game.id_of(seat)):
					failures += 1
			game.match_flow.winner_team = -1
			game.match_flow.set_phase(game.Phase.PLAYING, 180)
		game.multiplayer.multiplayer_peer.close()
		game.multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
		game.free()
		await frames(4)
	MenuValues.save_values(saved)
	print("ALL PASS TEAM_SHOTS" if failures == 0 else "FAILURES TEAM_SHOTS %d" % failures)
	quit(1 if failures else 0)
