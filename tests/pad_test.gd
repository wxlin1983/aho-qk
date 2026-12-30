extends SceneTree
## Headless gamepad/split-screen tests use PadInput.fake rather than hardware.
##   Cover deadzones/curves, analog movement/look, jumping, weapon selection, and aim assist.
##   Cover 2P spawn, pad-only input, damage/kills/respawn, pickups, and reserved capacity.
##   godot --headless -s tests/pad_test.gd

const PadInput := preload("res://core/pad_input.gd")
const PORT := 27984
var fails := 0


func _initialize() -> void:
	_run.call_deferred()


func check(name: String, ok: bool, detail: String) -> void:
	print("%s  %s  (%s)" % ["PASS" if ok else "FAIL", name, detail])
	if not ok:
		fails += 1


func frames(n: int) -> void:
	for i in n:
		await physics_frame


func seconds(t: float) -> void:
	await create_timer(t).timeout


func hspeed(p: Node) -> float:
	return Vector2(p.velocity.x, p.velocity.z).length() * 32.0


func _run() -> void:
	Settings.load_all()
	var old_assist := Settings.aim_assist
	var old_speed := Settings.pad_speed
	Settings.aim_assist = true
	Settings.pad_speed = 200.0
	_unit()
	await _single()
	await _split()
	Settings.aim_assist = old_assist                # No disk writes; restore in-memory settings after the test.
	Settings.pad_speed = old_speed
	print("ALL PASS (0 failed)" if fails == 0 else "FAILURES (%d failed)" % fails)
	quit(1 if fails else 0)


# ---------------------------------------------------------------- PadInput unit checks

func _unit() -> void:
	check("Deadzone yields zero", PadInput._deadzone(Vector2(0.15, 0), 0.2, 1.0) == Vector2.ZERO, "")
	check("Full deflection yields one", is_equal_approx(PadInput._deadzone(Vector2(0, -1), 0.2, 1.8).length(), 1.0), "")
	var half := PadInput._deadzone(Vector2(0.6, 0), 0.2, 1.0).x
	check("Remap magnitude outside deadzone", is_equal_approx(half, 0.5), "0.6 → %.2f" % half)
	var curved := PadInput._deadzone(Vector2(0.6, 0), 0.2, 1.8).x
	check("Look curve slows small deflections", curved < 0.35, "0.6 → %.2f" % curved)
	var pad := PadInput.new()
	pad.fake = {"rt": 1.0, JOY_BUTTON_A: true}
	pad.update()
	check("Triggers and buttons", pad.held("fire") and pad.just("jump"), "")
	pad.update()
	check("Held input is not a new press", pad.held("jump") and not pad.just("jump"), "")
	pad.fake = {"ly": 0.0}
	pad.update()
	check("Release edge", pad.released("jump") and not pad.held("fire"), "")
	var none := PadInput.new(PadInput.NONE)
	check("NONE ignores gamepads", not none.connected() and none.move() == Vector2.ZERO, "")


# ---------------------------------------------------------------- Single-player Arena with mixed input

func _single() -> void:
	var scene: Node = load("res://maps/arena.tscn").instantiate()
	root.add_child(scene)
	current_scene = scene
	await frames(10)
	var p: Node = scene.get_node("Player")
	check("Single-player gamepad input", p.pad != null and p.keyboard and p.seat == 0, "")
	p.global_position = Vector3(0, 0.1, 30)
	p.head.rotation.y = 0.0
	p.pad.fake = {"ly": -1.0}
	await seconds(1.0)
	var full := hspeed(p)
	check("Full left stick reaches full speed", absf(full - 320.0) < 15.0, "%.0f ups" % full)
	p.pad.fake = {"ly": -0.6}
	await seconds(1.0)
	var part := hspeed(p)
	check("Half stick gives half speed (PM_CmdScale)", absf(part - 160.0) < 20.0, "%.0f ups" % part)
	p.pad.fake = {"ly": 0.0}
	await seconds(0.6)

	# Before acceleration, full-stick angular speed should match pad_speed.
	var y0: float = p.head.rotation.y
	p.pad.fake = {"rx": 1.0}
	await seconds(0.2)
	p.pad.fake = {"rx": 0.0}
	var turned := rad_to_deg(absf(wrapf(p.head.rotation.y - y0, -PI, PI)))
	check("Right stick rotates view", turned > 25.0 and turned < 60.0, "0.2 s: %.1f degrees (200 degrees/s)" % turned)
	y0 = p.head.rotation.y
	p.pad.fake = {"rx": 1.0}
	var fast := 0.0                     # Accumulate each frame because rotations wrap beyond 180 degrees.
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 1000:
		await process_frame
		fast += rad_to_deg(absf(wrapf(p.head.rotation.y - y0, -PI, PI)))
		y0 = p.head.rotation.y
	p.pad.fake = {}
	check("Full deflection accelerates over time", fast > 260.0, "1 s: %.0f degrees" % fast)

	# Jump.
	await seconds(0.3)
	p.pad.fake = {JOY_BUTTON_A: true}
	await frames(6)
	p.pad.fake = {"ly": 0.0}
	check("A jumps", not p.grounded and p.velocity.y > 0.0, "vy %.1f" % p.velocity.y)
	await seconds(1.0)

	# RB selects the next weapon.
	var w: Node = p.get_node("Weapons")
	var before: int = w.current
	p.pad.fake = {JOY_BUTTON_RIGHT_SHOULDER: true}
	await frames(2)
	p.pad.fake = {"ly": 0.0}
	await seconds(0.8)
	check("RB selects next weapon", w.current == (before + 1) % WeaponDefs.LIST.size(), "%d → %d" % [before, w.current])
	p.pad.fake = {JOY_BUTTON_DPAD_UP: true}
	await frames(2)
	p.pad.fake = {"ly": 0.0}
	await seconds(0.8)
	check("D-pad up selects rockets", WeaponDefs.LIST[w.current].id == "rl", WeaponDefs.LIST[w.current].id)

	# Aim assist slows turning over a dummy.
	var dummy: Node3D = scene.get_node("Dummy1")
	p.global_position = dummy.global_position + Vector3(0, 0.1, 12)
	p.velocity = Vector3.ZERO
	await frames(4)
	p.head.rotation.y = 0.0
	p.camera.rotation.x = 0.0
	var eye: Vector3 = p.camera.global_position
	var to: Vector3 = dummy.get_damage_origin() + Vector3.UP * 0.3 - eye
	p.head.rotation.y = atan2(-to.x, -to.z)
	p.camera.rotation.x = atan2(to.y, Vector2(to.x, to.z).length())
	await frames(2)
	check("Aim assist over dummy", p.enemy_under_crosshair(), "")
	p.head.rotation.y += PI * 0.5
	await frames(2)
	check("Aim assist ends when looking away", not p.enemy_under_crosshair(), "")
	p._open_menu()
	check("Single-player ANY pad can open pause", p.pause_menu.visible, "")
	p._open_menu()
	check("Single-player ANY pad can resume", not p.pause_menu.visible, "")
	p.pad.device = 41
	p.pad.fake = {"ly": 0.0}
	p._open_menu()
	var resume := InputEventJoypadButton.new()
	resume.device = 41
	resume.button_index = JOY_BUTTON_START
	resume.pressed = true
	p.pad.fake = {JOY_BUTTON_START: true}
	root.push_input(resume, true)
	await frames(3)
	check("Offline Start resumes without immediately reopening pause", not p.pause_menu.visible and not paused, "")
	resume = resume.duplicate()
	resume.pressed = false
	root.push_input(resume, true)
	p.pad.fake = {"ly": 0.0}
	await frames(2)
	scene.queue_free()
	await frames(3)


# ---------------------------------------------------------------- Split-screen logic without rendering

func _split() -> void:
	root.size = Vector2i(1920, 1080)
	var game: Node = load("res://game.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	var rules := {"map": "arena", "fraglimit": 0, "timelimit": 0, "bots": 7, "split": true,
			"guest_name": "二號", "pads": [PadInput.NONE, PadInput.NONE]}
	check("Split-screen host starts", game.host(PORT, true, "一號", rules) == OK, "port %d" % PORT)
	await seconds(1.0)
	var p1: Node = game.get_local_player()
	var p2: Node = game.player_node(game.GUEST_ID)
	check("1P and 2P both spawned", p1 != null and p2 != null, "")
	if p1 == null or p2 == null:
		game.leave()
		return
	check("2P uses gamepad and server simulation", p2.seat == 2 and not p2.keyboard and p2.get_multiplayer_authority() == 1
			and p2.is_local() and not p2.is_bot, "seat %d" % p2.seat)
	check("1P uses seat one", p1.seat == 1 and p1.keyboard, "")
	check("Both humans are local", get_nodes_in_group("local_player").size() == 2, "")
	check("Reserve one slot from bots", game.bots.count() == 6 and game.roster.size() == 8,
			"bots=%d total_players=%d" % [game.bots.count(), game.roster.size()])
	check("2P roster entry", game.roster[game.GUEST_ID].name == "二號" and not game.roster[game.GUEST_ID].bot, "")
	game.bots.remove_all()
	await frames(4)

	# NetGame deliberately skips presentation headless; build it explicitly for this regression.
	var split_node: Node = preload("res://ui/split_view.gd").new()
	split_node.game = game
	game.add_child(split_node)
	game.split_view = split_node
	split_node.setup([p1, p2])
	var pixels: Vector2i = split_node._vps[0].size
	var logical: Vector2i = split_node._vps[0].size_2d_override
	Settings.ui_large = true
	Settings.notify_interface()
	await frames(3)
	check("Large split HUD preserves native 3D size", split_node._vps[0].size == pixels, str(split_node._vps[0].size))
	check("Large split HUD gets a smaller logical canvas", split_node._vps[0].size_2d_override.y < logical.y, str(split_node._vps[0].size_2d_override))
	Settings.ui_large = false
	Settings.notify_interface()
	await frames(3)

	# Opening the shared settings from 2P must update both global camera settings.
	var old_fov: float = Settings.fov
	p2._open_menu()
	var pause: Node = p1.pause_menu
	check("2P opens the shared pause menu as its opener", pause.visible and pause._opener == p2, "")
	check("Shared settings scope includes both local players", pause._scope.text == Lang.t("Settings apply to both local players."), pause._scope.text)
	var fov_slider: HSlider
	for slider in pause.find_children("*", "HSlider", true, false):
		if slider.max_value == Settings.FOV_MAX:
			fov_slider = slider
	fov_slider.value = old_fov - 5 if old_fov > Settings.FOV_MIN else old_fov + 5
	check("Global FOV updates both local cameras", is_equal_approx(p1.camera.fov, Settings.vertical_fov())
			and is_equal_approx(p2.camera.fov, Settings.vertical_fov()), "1P %.2f / 2P %.2f" % [p1.camera.fov, p2.camera.fov])
	# Changing the language rebuilds the menu; the selection must stay on that row.
	var old_language := Settings.language
	var pages: Node = pause.find_child("SettingsPages", true, false)
	pages._category.selected = 3
	pages._category.item_selected.emit(3)
	var columns: Array = pages._sections[3].get_children().filter(func(row: Node) -> bool: return row is HBoxContainer) + [pages._category.get_parent()]
	check("Category and settings share one label column", columns.all(func(row: Node) -> bool:
			return row.get_child(0).custom_minimum_size.x == columns[0].get_child(0).custom_minimum_size.x), "")
	pause.find_child("Language", true, false).grab_focus()
	for i in 2:
		var before := Settings.language
		root.gui_get_focus_owner().step(1)
		await frames(3)
		check("Language row keeps the selection after change %d" % (i + 1), root.gui_get_focus_owner().name == "Language"
				and Settings.language != before, str(root.gui_get_focus_owner()))
	Settings.language = old_language
	Settings.save_all()
	Lang.apply("zh_TW")
	await frames(3)
	check("No takeover hint without a second controller", not get_first_node_in_group("pad_navigation")._owner_hint.visible, "")
	# A takeover Start is not also a request to resume the match.
	var nav := get_first_node_in_group("pad_navigation")
	p1.pad.device = 41
	p2.pad.device = 42
	nav.claim(42)
	var start := InputEventJoypadButton.new()
	start.device = 41
	start.button_index = JOY_BUTTON_START
	start.pressed = true
	root.push_input(start, true)
	p1._open_menu()
	check("Other seat takes over without closing shared pause", nav.menu_device == 41 and pause.visible, "")
	start = start.duplicate()
	start.pressed = false
	root.push_input(start, true)
	nav.claim(42)
	pause._show_help()
	check("2P can reach controls help without a keyboard", pause._help_panel.visible and not pause._settings.visible, "")
	pause.close()
	check("B returns from help to settings", pause.visible and pause._settings.visible, "")
	pause.close()
	Settings.fov = old_fov
	Settings.save_all()
	pause._apply_settings()
	var pad_event := InputEventJoypadButton.new()
	pad_event.pressed = true
	pad_event.button_index = JOY_BUTTON_A
	p1.pad.device = PadInput.ANY
	p1.game_hud._input(pad_event)
	check("1P active controller gets controller help prompt", p1.game_hud.startup_hint() == Lang.t("[%s] Menu / Controls help") % "Start", p1.game_hud.startup_hint())
	p1.game_hud._input(InputEventKey.new())
	check("Keyboard restores keyboard help prompt", p1.game_hud.startup_hint().contains("Esc"), p1.game_hud.startup_hint())
	p1.pad.device = PadInput.NONE
	p2.pad.device = PadInput.NONE

	# Move 2P with the gamepad.
	p2.global_position = Vector3(0, 0.1, 30)
	p2.pad.fake = {"ly": -1.0}
	await seconds(0.8)
	p2.pad.fake = {"ly": 0.0}
	check("2P moves with gamepad", hspeed(p2) > 250.0, "%.0f ups" % hspeed(p2))
	check("2P gamepad does not control 1P", hspeed(p1) < 5.0, "%.0f ups" % hspeed(p1))

	# 1P damages 2P directly on the server without an RPC roundtrip.
	var h0: float = p2.health
	game.report_damage(p2, 30.0, Vector3.FORWARD, "mg", p1)
	await frames(3)
	check("2P receives damage", is_equal_approx(p2.health, h0 - 30.0), "%.0f → %.0f" % [h0, p2.health])
	game.report_damage(p2, 200.0, Vector3.FORWARD, "rl", p1)
	await frames(3)
	check("2P dies", p2.dead and game.roster[game.GUEST_ID].dead, "")
	check("2P death cause", game.death_text(game.GUEST_ID).contains("一號"), game.death_text(game.GUEST_ID))
	check("1P death cause unaffected", game.death_text(1) == "", "'%s'" % game.death_text(1))
	game.request_respawn(game.GUEST_ID)
	await frames(3)
	check("Reject early respawn", p2.dead, "")
	await seconds(game.RESPAWN_MIN + 0.1)
	game.request_respawn(game.GUEST_ID)
	await frames(3)
	check("2P fire requests respawn", not p2.dead and is_equal_approx(p2.health, game.SPAWN_HEALTH), "hp %.0f" % p2.health)

	# 2P killing 1P must credit 2P.
	game.report_damage(p1, 300.0, Vector3.FORWARD, "rg", p2)
	await frames(3)
	check("2P kills 1P", p1.dead and game.death_text(1).contains("二號"), game.death_text(1))
	game.request_respawn(1)
	await seconds(game.RESPAWN_MIN + 0.1)
	game.request_respawn(1)
	await frames(3)
	check("1P respawns", not p1.dead, "")

	# 2P pickups are handled directly on the server.
	var idx: int = game.item_sync.index_of("weapon_rl")
	var item: Node3D = game.item_sync.items[idx]
	var w2: Node = p2.get_node("Weapons")
	var rl := WeaponDefs.index_of("rl")
	w2.owned[rl] = false
	p2.velocity = Vector3.ZERO
	p2.global_position = item.global_position + Vector3(0, 0.1, 0)
	await frames(6)
	check("2P collects rockets", w2.owned[rl] and not game.item_sync.is_available(idx), "")
	game.set_process(false)
	Settings.ui_large = true
	Settings.notify_interface()
	for player in [p1, p2]:
		for weapon in ["mg", "sg", "rl", "lg"]:
			player.get_node("Weapons").stats[weapon] = {"shots": 20, "hits": 10, "kills": 1}
	game.match_flow.phase = game.Phase.INTERMISSION
	game.match_flow.phase_end = game.now() + 60.0
	for i in 14:                               # Too long for the view with any system font.
		game.scores.append({"id": 1000100 + i, "name": "Row%d" % i, "color": i, "dead": false,
				"frags": 0, "deaths": 0, "ping": 0, "bot": true})
	for i in 4:                                # Drawn frames: the scroll hint wraps one frame after it appears.
		await process_frame
	var hud1: Node = split_node._vps[0].get_children().filter(func(node: Node) -> bool: return node.get_script() == preload("res://ui/net_hud.gd"))[0]
	var hud2: Node = split_node._vps[1].get_children().filter(func(node: Node) -> bool: return node.get_script() == preload("res://ui/net_hud.gd"))[0]
	check("Large results remain inside each viewport", hud1.board.panel.get_global_rect().end.y <= split_node._vps[0].get_visible_rect().size.y,
			str(hud1.board.panel.get_global_rect()))
	check("Long results use the available viewport height", hud1.board.panel.get_global_rect().end.y > split_node._vps[0].get_visible_rect().size.y - 48.0,
			str(hud1.board.panel.get_global_rect()))
	p2.pad.fake = {"ly": 1.0}
	await frames(8)
	p2.pad.fake = {"ly": 0.0}
	check("2P can scroll long results independently", hud2.board._scroll.scroll_vertical > 0 and hud1.board._scroll.scroll_vertical == 0,
			"1P %d / 2P %d" % [hud1.board._scroll.scroll_vertical, hud2.board._scroll.scroll_vertical])
	Lang.apply("en")
	await frames(3)
	check("Open results update the scroll hint after a language change", hud1.board._scroll_hint.text == "Left stick or movement keys: scroll results"
			and hud2.board._scroll_hint.text == hud1.board._scroll_hint.text, hud1.board._scroll_hint.text)
	Lang.apply("zh_TW")
	Settings.ui_large = false
	Settings.notify_interface()
	game.leave()
	await frames(3)
