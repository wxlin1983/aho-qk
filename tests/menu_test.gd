extends SceneTree
## Menu flow tests: quick start, setup, controller assignment, LAN browsing and Back/Esc navigation.
## Windowed execution also saves art/menu_shots/ screenshots.
##   bash tests/run_all.sh menu checks logic only.
##   bash tests/with_test_data.sh godot -s tests/menu_test.gd also captures screenshots.

const CFG := "user://settings.cfg"
var fails := 0
var menu: Control
const MapList = preload("res://maps/map_list.gd")
const PadInput = preload("res://core/pad_input.gd")
const NO_PADS: Array[int] = [PadInput.NONE, PadInput.NONE]
const ONE_PAD: Array[int] = [PadInput.NONE, 2]
const TWO_PADS: Array[int] = [2, 4]

var shots := DisplayServer.get_name() != "headless"


func _initialize() -> void:
	_run.call_deferred()


func check(name: String, ok: bool, detail := "") -> void:
	print("%s  %s  (%s)" % ["PASS" if ok else "FAIL", name, detail])
	if not ok: fails += 1


func _run() -> void:
	# Back up user settings before persistence tests and restore afterward.
	var backup := FileAccess.get_file_as_bytes(CFG) if FileAccess.file_exists(CFG) else PackedByteArray()
	await _first_start()
	await _pad_navigation()
	await _controller_recovery()
	await _safety_checks()
	await _flows()
	# In windowed runs the last intermission cue can outlive the game scene.
	var audio := root.get_node_or_null("Sfx")
	if audio:
		var deadline := Time.get_ticks_msec() + 3000
		while audio.get_child_count() > 0 and Time.get_ticks_msec() < deadline:
			await process_frame
		check("Final audio finished before exit", audio.get_child_count() == 0)
	if backup.is_empty():
		DirAccess.remove_absolute(ProjectSettings.globalize_path(CFG))
	else:
		var f := FileAccess.open(CFG, FileAccess.WRITE)
		f.store_buffer(backup)
		f.close()
	print("ALL PASS (0 failed)" if fails == 0 else "FAILURES (%d failed)" % fails)
	quit(fails)


## The first start asks for language and display once, and nothing but its button leads past it.
func _first_start() -> void:
	OS.set_environment("AHOQK_SETUP", "ask")
	if FileAccess.file_exists(CFG):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(CFG))
	Settings.load_all(true)
	await _open()
	check("First start opens the setup page", menu.page() == "setup" and menu._next_btn.visible and not menu._back_btn.visible, menu.page())
	menu.back()
	check("Esc does not skip the setup page", menu.page() == "setup", menu.page())
	menu.find_child("Lang_en", true, false).pressed.emit()
	await _frames(3)
	check("Picking a language changes the page at once", Lang.current == "en" and menu.page() == "setup"
			and menu._header.text == "Welcome to aho qk", menu._header.text)
	var sizes: Button = menu.find_child("Resolution", true, false)
	sizes.selected = 0
	sizes.item_selected.emit(0)
	menu.find_child("Fullscreen", true, false).button_pressed = false
	await _shot("0_first_start")
	menu.next()
	check("Confirming leads home", menu.page() == "", menu.page())
	Settings.load_all(true)
	check("Language and display are saved", Settings.language == "en" and Settings.resolution == Vector2i(1280, 720) and not Settings.fullscreen,
			Settings.summary())
	await _open()
	check("The next start goes straight home", menu.page() == "", menu.page())
	OS.set_environment("AHOQK_SETUP", "skip")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(CFG))
	Settings.load_all(true)
	Settings.apply_display()
	Lang.apply("zh_TW")


func _open() -> void:
	if is_instance_valid(menu):
		menu.queue_free()
		await process_frame
	menu = load("res://menu.tscn").instantiate()
	root.add_child(menu)
	await _frames(3)


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _shot(name: String) -> void:
	if not shots:
		return
	await _frames(8)
	await RenderingServer.frame_post_draw
	var dir := ProjectSettings.globalize_path("res://art/menu_shots/")
	DirAccess.make_dir_recursive_absolute(dir)
	root.get_texture().get_image().save_png(dir + name + ".png")
	print("  Screenshot: art/menu_shots/%s.png" % name)


func _find(name: String) -> Node:
	return menu.find_child(name, true, false)


## Check rejected launch input, content-sized cards, and cancellation before the normal flow fixtures.
func _safety_checks() -> void:
	await _open()
	menu.choose_mode("host")
	menu.next()
	menu.next()
	var saved: Dictionary = menu._v.duplicate(true)
	for sample in ["", "abc", "-1", "1.5", "10000"]:
		menu._v.fraglimit = sample
		check("Invalid frag limit rejected: " + sample, not menu._validate_match_options())
	menu._v.fraglimit = "20"
	for sample in ["", "abc", "-1", "nan", "inf", "1441"]:
		menu._v.timelimit = sample
		check("Invalid time limit rejected: " + sample, not menu._validate_match_options())
	menu._v.timelimit = "1.5"
	for sample in ["", "abc", "0", "65536", "1.5"]:
		menu._v.port = sample
		check("Invalid host port rejected: " + sample, not menu._validate_match_options())
	menu._v.port = "65535"
	check("Valid fractional minutes and boundary port accepted", menu._validate_match_options())
	menu._v.fraglimit = "0"
	menu._v.timelimit = "0"
	check("Explicit free play remains available", menu._validate_match_options() and menu._rules().fraglimit == 0)
	menu._v = saved
	menu.choose_mode("practice")
	await _frames(8)
	for id in ["training", "gunrange"]:
		var card := _find("Card_" + id) as Button
		check("Practice card contains all description text: " + id,
				card.get_global_rect().encloses(card.get_child(0).get_global_rect()))
	menu.queue_free()
	await _frames(2)
	var game = load("res://game.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	check("Joining an absent server starts asynchronously", game.join("127.0.0.1", 27837, "UI test") == OK)
	var progress = load("res://ui/connection_status.gd").new()
	progress.game = game
	progress.address = "127.0.0.1:27837"
	game.add_child(progress)
	game._status("測試連線狀態", "UI progress test")
	check("Connection progress receives status", progress._status.text == "測試連線狀態")
	game.multiplayer.multiplayer_peer.close()
	check("Disconnected transport has no local player", game.get_local_player() == null)
	progress._cancel()
	game._on_connected()            # A cancelled connection must ignore a late transport callback.
	check("Cancellation disables the welcome timeout", game._leaving and is_inf(game._welcome_by))
	await _frames(4)
	menu = current_scene
	check("Cancellation returns to rooms with retry and address", menu.page() == "rooms"
			and menu._v.ip == "127.0.0.1" and menu._v.port == "27837" and _find("RetryJoin") != null)
	menu.back()


func _check_footer() -> void:
	var screen := root.get_visible_rect()
	check("%s: navigation fits the viewport" % menu.page(), screen.encloses(menu._back_btn.get_global_rect())
			and screen.encloses(menu._next_btn.get_global_rect())
			and menu._page.get_global_rect().end.y <= menu._next_btn.get_global_rect().position.y,
			str(menu._next_btn.get_global_rect()))


## The list scrolls to the focused map, and browsing previews without changing the selection.
func _map_list() -> void:
	_check_footer()
	var scroll: ScrollContainer = _find("MapScroll")
	var buttons := scroll.find_children("Card_*", "Button", true, false)
	check("One list entry per map", buttons.size() == MapList.LIST.size())
	var first: Button = buttons.front()
	var last_id: String = MapList.LIST.back().id
	var last_name := "Card_" + last_id
	var last := _find(last_name) as Button
	var saved: String = menu._v.map
	for map: Dictionary in MapList.LIST:
		var card: Button = _find("Card_" + map.id)
		card.grab_focus()
		await _frames(2)
		check("Focused map shows its own story and gameplay summary", _find("MapIntro").text == Lang.t(map.intro)
				and _find("MapSummary").text == Lang.t(map.desc) and menu._v.map == saved, map.id)
	var hovered: Dictionary = MapList.LIST[1]
	_find("Card_" + hovered.id).mouse_entered.emit()
	check("Mouse browsing updates the story without changing the selected map", _find("MapIntro").text == Lang.t(hovered.intro)
			and menu._v.map == saved)
	first.grab_focus()
	await _frames(2)
	var seen := []
	var entry := first
	for i in buttons.size():
		seen.append(entry.name)
		check("Focused map row is visible", scroll.get_global_rect().encloses(entry.get_global_rect()), entry.name)
		var following := entry.get_node(entry.focus_neighbor_bottom) as Button
		following.grab_focus()
		await _frames(2)
		entry = following
	check("The vertical focus chain visits every map", seen.size() == buttons.size() and seen.back() == last.name)
	last.grab_focus()
	await _frames(2)
	check("Browsing a map updates the preview only", _find("MapDetails").get_meta("map_id") == last_id
			and menu._v.map == saved)
	var bottom := scroll.scroll_vertical
	last.pressed.emit()
	await _frames(3)
	check("Picking a map keeps the list position", scroll.scroll_vertical == bottom and menu._v.map == last_id)
	await _shot("2b_map_bottom")
	menu._show()
	await _frames(3)
	scroll = _find("MapScroll")
	check("List opens at the selected map", scroll.get_global_rect().encloses(_find(last_name).get_global_rect()))
	var dock := _find("Card_dock2") as Button
	dock.grab_focus()
	var start := InputEventJoypadButton.new()
	start.button_index = JOY_BUTTON_START
	start.pressed = true
	menu._unhandled_input(start)
	await _frames(2)
	check("Start selects the focused map and advances", menu.page() == "character" and menu._v.map == "dock2")
	menu.back()
	await _frames(2)
	menu._focus_for_pad()
	check("Back restores the map row's focus", _find("Card_dock2").has_focus())



func _wheel_down(over: Control) -> void:
	for pressed in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_WHEEL_DOWN
		ev.pressed = pressed
		ev.position = over.get_global_rect().get_center() - Vector2(0, 100)
		ev.global_position = ev.position
		root.push_input(ev, true)
	await _frames(2)


func _press_pad(button: int) -> void:
	for pressed in [true, false]:
		var event := InputEventJoypadButton.new()
		event.button_index = button
		event.pressed = pressed
		root.push_input(event, true)


func _pad_binding_scroll() -> void:
	var saved: Dictionary = Settings.pad_bindings.duplicate(true)
	var panel := preload("res://ui/keybind_panel.gd").new()
	root.add_child(panel)
	panel._show_page(true)
	await _frames(2)
	var first: Button = panel._buttons.values()[0]
	var last: Button = panel._buttons["scoreboard:0"]
	first.grab_focus()
	for i in Settings.PAD_ACTIONS.size() - 1:
		_press_pad(JOY_BUTTON_DPAD_DOWN)
		await _frames(1)
	var scroll := panel._grid.get_parent() as ScrollContainer
	check("Gamepad scroll keeps the last binding visible", last.has_focus()
			and scroll.get_global_rect().encloses(last.get_global_rect()), str(root.gui_get_focus_owner()))
	await _shot("7b_pad_bindings")
	_press_pad(JOY_BUTTON_X)
	check("Gamepad X clears the focused binding", Settings.pad_binding_of("scoreboard").is_empty())
	panel.queue_free()
	await process_frame
	Settings.pad_bindings = saved
	Settings.apply_bindings()
	Settings.save_all()


func _pad_address_entry() -> void:
	var field := _find("Ip") as LineEdit
	field.grab_focus()
	var accept := InputEventJoypadButton.new()
	accept.button_index = JOY_BUTTON_A
	accept.pressed = true
	menu._input(accept)
	await _frames(3)
	var keyboard := _find("PadTextEntry")
	check("Gamepad A on IP opens the on-screen keyboard", keyboard != null and keyboard.visible)
	if keyboard == null:
		return
	await _shot("5b_pad_keyboard")
	keyboard._entry.text = "192.168.0."
	keyboard._first.pressed.emit()
	keyboard._apply()
	await _frames(2)
	check("On-screen keyboard commits address and restores focus", field.text == "192.168.0.1"
			and menu._v.ip == field.text and field.has_focus())

	menu._input(accept)
	await _frames(2)
	keyboard = _find("PadTextEntry")
	if keyboard == null:
		check("IP keyboard can reopen", false)
		return
	keyboard._entry.text = "discard this"
	var cancel := InputEventJoypadButton.new()
	cancel.button_index = JOY_BUTTON_B
	cancel.pressed = true
	keyboard._unhandled_input(cancel)
	await _frames(2)
	check("Gamepad B cancels the edit without leaving the room page",
			menu.page() == "rooms" and field.text == "192.168.0.1" and _find("PadTextEntry") == null)


## Keep discovery deterministic while testing more rooms than fit at once.
func _room_list() -> void:
	var listener: Node = menu._discovery
	check("Join: LAN discovery is listening", listener.error.is_empty(), listener.error)
	if not listener.error.is_empty():
		return
	listener.set_process(false)
	listener.servers.clear()
	for i in 40:
		listener.servers[str(i)] = {"name": "測試房間 %02d" % (i + 1), "map": "foundry2", "players": 8 if i == 0 else 2,
				"max": 8, "bots": 0, "fraglimit": 20, "timelimit": 0, "cpm": false, "phase": "playing", "ip": "192.0.2.10", "port": 28000 + i}
	listener.servers_changed.emit()
	await _frames(3)
	var list: VBoxContainer = _find("RoomList").list
	var last: Button = list.get_child(-1)
	check("Join: full rooms are labelled and disabled", list.get_child(0).disabled and "已滿" in list.get_child(0).text
			and "熔爐" in list.get_child(0).text and "先到 20 殺 · 比賽中" in list.get_child(0).text, list.get_child(0).text)
	last.grab_focus()
	await _frames(3)
	check("Join: focus scrolls to the last room and manual IP stays visible",
			list.get_parent().get_global_rect().encloses(last.get_global_rect())
			and root.get_visible_rect().encloses(_find("Ip").get_global_rect()))
	listener.servers["39"].players += 1
	listener.servers_changed.emit()
	await _frames(3)
	last = list.get_child(-1)
	check("Join: room refresh keeps the focused room in view", last.has_focus()
			and list.get_parent().get_global_rect().encloses(last.get_global_rect()), str(last.get_global_rect()))
	await _shot("5b_room_list")
	var port: LineEdit = _find("Port")
	port.text = "65536"
	port.text_submitted.emit(port.text)
	check("Join: reject invalid port before leaving the menu", port.has_focus() and menu.page() == "rooms"
			and not menu.is_queued_for_deletion() and not menu._status.text.is_empty())


func _flows() -> void:
	await _open()
	check("Home page", menu.page() == "" and _find("Mode_practice") and _find("Mode_bot")
			and _find("Mode_split") and _find("Mode_host") and _find("Mode_join"), "five mode buttons")
	check("Home has no Back button", not menu._back_btn.visible)
	check("Home: quick play names the saved map", _find("QuickPlay") != null
			and MapList.name_of(menu._v.map) in _find("QuickSummary").text, _find("QuickSummary").text)
	check("Home: every entry fits the viewport", menu._page.find_children("*", "Button", true, false).all(
			func(b: Button) -> bool: return root.get_visible_rect().encloses(b.get_global_rect())))
	check("Home: down from quick play reaches Bot", _find("QuickPlay").find_valid_focus_neighbor(SIDE_BOTTOM) == _find("Mode_bot"))
	check("Home: the background shows the saved character", menu._background.character == menu._v.character
			and _find("MenuCharacter") != null, menu._background.character)
	await _shot("1_main")

	# ---- Bot mode: map -> character -> confirmation.
	_find("Mode_bot").pressed.emit()
	await _frames(2)
	check("Bots: choose map first", menu.page() == "map", menu.page())
	check("One card per map", _find("Card_foundry2") != null and _find("Card_crusher2") != null)
	check("Test ground is not offered", _find("Card_arena") == null)
	check("Map selection has a preview thumbnail", (_find("MapPreview") as TextureRect).texture != null)
	_find("Card_dock2").pressed.emit()
	await _frames(2)
	check("Click selects map", menu._v.map == "dock2", menu._v.map)
	await _map_list()
	_find("Card_foundry2").pressed.emit()
	await _frames(2)
	await _shot("2_map")
	menu.next()
	await _frames(2)
	check("Next: choose character", menu.page() == "character", menu.page())
	_find("Char_scout").pressed.emit()
	await _frames(3)
	check("Click selects character", menu._v.character == "scout")
	check("Setup pages stop rendering the background character",
			menu._background._view.render_target_update_mode == SubViewport.UPDATE_DISABLED)
	_check_footer()
	var pv: Node3D = _find("Preview")
	check("3D preview matches selection", pv != null and pv.get_child(0).find_child("WeaponMount", true, false) != null)
	var r0 := pv.rotation.y
	await _frames(5)
	check("Preview rotates", absf(pv.rotation.y - r0) > 0.0)
	await _shot("3_character")
	menu.next()
	await _frames(2)
	check("Next: confirmation", menu.page() == "confirm" and menu._next_btn.text.begins_with("開始"))
	check("Confirmation includes rules and bots", _find("Edit_fraglimit") and _find("Edit_timelimit")
			and _find("Step_bot_count") and _find("Step_bot_skill"))
	check("Movement defaults to VQ3", _find("MoveMode").selected == 0 and menu._rules().cpm == false)
	_find("MoveMode").selected = 1
	_find("MoveMode").item_selected.emit(1)
	check("Movement mode reaches the rules", menu._rules().cpm == true)
	_find("MoveMode").selected = 0
	_find("MoveMode").item_selected.emit(0)
	check("Bot mode has no port field", _find("Edit_port") == null)
	_check_footer()
	await _shot("4_confirm")

	check("Bot mode has no 2P fields and no split rules", _find("Character2") == null and not menu._rules().has("split"))

	# Back/Esc returns through all pages to home.
	menu.back()
	await _frames(1)
	check("Back returns to character", menu.page() == "character")
	var esc := InputEventAction.new()
	esc.action = "ui_cancel"
	esc.pressed = true
	Input.parse_input_event(esc)
	await _frames(3)
	check("Esc returns to map", menu.page() == "map", menu.page())
	menu.back()
	menu.back()
	await _frames(1)
	check("Return to home", menu.page() == "")
	check("Home: the background follows the new character", menu._background.character == "scout"
			and menu._background._view.render_target_update_mode == SubViewport.UPDATE_ALWAYS)
	await _shot("1b_main_scout")

	# ---- Split screen starts from the home page: map -> character -> confirmation with 2P fields.
	_find("Mode_split").pressed.emit()
	await _frames(2)
	check("Split: choose map first", menu.page() == "map", menu.page())
	menu._refresh_split(NO_PADS)
	check("Split: missing controller explained before character selection", "手把" in menu._status.text
			and not menu._next_btn.disabled)
	menu.next()
	menu._refresh_split(NO_PADS)
	check("Split: setup stays accessible while waiting for a controller", not menu._next_btn.disabled)
	menu.next()
	await _frames(2)
	menu._refresh_split(NO_PADS)
	check("Split confirmation: 2P character, pad status and bots", menu.page() == "confirm" and _find("Character2") != null
			and menu._next_btn.disabled and _find("Step_split_bots") != null and menu._next_btn.text.begins_with("開始"))
	_check_footer()
	await _shot("4b_split")
	var start := InputEventJoypadButton.new()
	start.pressed = true
	start.button_index = JOY_BUTTON_START
	menu._unhandled_input(start)
	check("Split: Start cannot launch without a controller", not menu.is_queued_for_deletion())
	menu._refresh_split(TWO_PADS)
	check("Split: show both assignments", menu._rules().pads == TWO_PADS and "第二支" in menu._status.text
			and not menu._next_btn.disabled)
	menu._refresh_split(NO_PADS)
	check("Split: unplugging the last controller blocks launch again", menu._next_btn.disabled)
	menu._refresh_split(ONE_PAD)
	check("Split: one pad goes to 2P", menu._rules().pads == ONE_PAD and "鍵盤滑鼠" in menu._status.text
			and not menu._next_btn.disabled)
	var r: Dictionary = menu._rules()
	check("Rules enable split screen", r.get("split", false) and r.has("guest_character") and r.pads.size() == 2
			and r.guest_character != menu._v.character, str(r))
	await _shot("4c_split_ready")
	menu.back()
	menu.back()
	menu.back()
	await _frames(1)

	# ---- Hosting includes a port field on confirmation.
	menu.choose_mode("host")
	menu.next()
	menu.next()
	await _frames(2)
	check("Host flow: map -> character -> confirmation", menu.page() == "confirm" and menu._next_btn.text.begins_with("開房"))
	check("Host confirmation includes port and fill bots", _find("Edit_port") != null and _find("Step_host_bots") != null)
	check("Hosting has no split rules", _find("Character2") == null and not menu._rules().has("split"))
	check("Split status and launch guard cleared", not menu._next_btn.disabled and menu._status.text.is_empty())

	_find("LanSplit").button_pressed = true
	await _frames(2)
	menu._refresh_split(NO_PADS)
	check("Host LAN split exposes 2P and requires a pad", _find("Character2") != null and menu._next_btn.disabled
			and menu._rules().get("split", false) and _find("Step_host_bots").item_count == 7)
	menu._refresh_split(ONE_PAD)
	check("Host LAN split accepts one pad", not menu._next_btn.disabled and menu._rules().pads == ONE_PAD)
	await _shot("4d_lan_host_split")
	_find("LanSplit").button_pressed = false
	await _frames(1)

	# ---- Join mode: optional character changes keep the listener and manual address.
	menu.choose_mode("join")
	await _frames(3)
	check("Join: choose room first", menu.page() == "rooms" and menu._discovery != null and _find("Ip") != null)
	check("Rooms page has no Next button", not menu._next_btn.visible)
	_find("LanSplit").button_pressed = true
	await _frames(2)
	menu._refresh_split(NO_PADS)
	check("Join LAN split exposes second identity", _find("Character2") != null and menu._rules().get("split", false))
	menu._join("127.0.0.1", 27960)
	check("Join without a controller stays in the menu", is_instance_valid(menu) and menu.page() == "rooms"
			and menu._status.text.contains("手把"))
	menu._refresh_split(ONE_PAD)
	check("Join LAN split passes both identities", menu._rules().guest_name != "" and menu._rules().pads == ONE_PAD)
	await _shot("5b_lan_join_split")
	_find("LanSplit").button_pressed = false
	await _frames(1)
	await _shot("5_rooms")
	await _pad_address_entry()
	await _room_list()
	var listener: Node = menu._discovery
	_find("Ip").text_changed.emit("192.0.2.10")
	_find("Port").text_changed.emit("27991")
	_find("ChangeCharacter").pressed.emit()
	check("Join: optional character and name edit", menu.page() == "character" and _find("NameEdit") != null)
	menu.next()
	await _frames(2)
	check("Join: return to the same room list and address", menu.page() == "rooms" and menu._discovery == listener
			and _find("Ip").text == "192.0.2.10" and _find("Port").text == "27991")
	_find("ChangeCharacter").pressed.emit()
	menu.back()
	check("Join: Back from character returns to rooms", menu.page() == "rooms")
	menu.back()
	check("Join: Back from rooms stops discovery", menu.page() == "" and menu._discovery == null)
	await _frames(1)

	# ---- Practice offers two cards.
	menu.choose_mode("practice")
	await _frames(2)
	check("Practice: training level and weapon range", _find("Card_training") != null and _find("Card_gunrange") != null)
	await _shot("6_practice")
	menu.back()

	# ---- Settings.
	menu.choose_mode("settings")
	await _frames(2)
	check("Settings includes name", _find("NameEdit") != null)
	var old_name: String = menu._v.name
	(_find("NameEdit") as LineEdit).text_changed.emit("測試名")
	await _shot("7_settings")
	await _pad_binding_scroll()
	menu.back()
	var cfg := ConfigFile.new()
	cfg.load(CFG)
	check("Back saves edited name", cfg.get_value("net", "name") == "測試名")
	menu._v.name = old_name
	await _frames(1)

	# ---- Persist selections.
	await _open()
	check("Map and character persist", menu._v.map == "foundry2" and menu._v.character == "scout",
			"%s %s" % [menu._v.map, menu._v.character])

	# ---- Launch the dock with one bot and the scout character.
	menu.choose_mode("bot")
	menu._pick("map", "dock2")
	menu.next()
	menu.next()
	menu._v.port = "27990"
	var limit := _find("Edit_fraglimit") as LineEdit
	limit.grab_focus()
	_press_pad(JOY_BUTTON_A)
	await _frames(2)
	var keyboard := _find("PadTextEntry")
	check("Gamepad A opens the keyboard on a number", keyboard != null)
	if keyboard:
		keyboard._entry.text = "17"
		keyboard._apply()
	await _frames(2)
	check("The keyboard writes the number", menu._v.fraglimit == "17", str(menu._v.fraglimit))
	var count: Button = _find("Step_bot_count")
	count.selected = 1
	count.grab_focus()
	_press_pad(JOY_BUTTON_DPAD_LEFT)
	await _frames(2)
	_press_pad(JOY_BUTTON_DPAD_LEFT)
	await _frames(2)
	check("Numbers stop at the lowest", count.text == "1" and menu._v.bot_count == 1, count.text)
	_press_pad(JOY_BUTTON_START)
	await _frames(20)
	var game := current_scene
	check("Game launches", game != null and game.has_method("host"), str(game))
	if game:
		check("Map and character passed to game", game.map_id == "dock2" and game.local_character == "scout" and game.bots.target == 1,
				"%s %s" % [game.map_id, game.local_character])
		game.leave()
		await _frames(3)

	# ---- Reopen the saved configuration and launch it in one press.
	menu = current_scene
	var rules: Dictionary = menu._rules()
	_find("QuickPlay").pressed.emit()
	await _frames(20)
	game = current_scene
	check("Quick play uses the previewed map, character, limits and bots", game != null and game.map_id == "dock2"
			and game.local_character == "scout" and game.bots.target == 1 and game.bots.skill == rules.botskill
			and game.fraglimit == rules.fraglimit and game.timelimit == rules.timelimit and not game.split)
	if game:
		await _scoreboards(game)
		game.leave()
		await _frames(3)

	# ---- Launch a split-screen match without bots.
	menu = current_scene
	menu.choose_mode("split")
	menu._pick("map", "arena")
	menu.next()
	menu.next()
	menu._v.split_bots = 0
	menu._v.port = "27992"
	menu._refresh_split(ONE_PAD)
	menu.next()
	await _frames(20)
	game = current_scene
	check("Split match launches with two local players", game != null and game.has_method("host") and game.split
			and game.roster.size() == 2 and game.player_node(game.GUEST_ID) != null and game.pads == ONE_PAD, str(game))
	await _shot("8_split_game")
	if game:
		await _scoreboards(game)
		game.leave()
		await _frames(3)


## Freeze the test match and supply a full roster without starting six more peers.
## A headless match skips the viewports, so give its HUDs the same logical dimensions.
func _scoreboards(game: Node) -> void:
	game.process_mode = Node.PROCESS_MODE_DISABLED
	game.match_flow.phase = game.Phase.PLAYING
	game.match_flow.phase_end = game.now() + 600
	var mode := "split" if game.split else "single"
	var names := ["熔爐維修通道的最後一位守門員甲乙", "玩家二號", "鐵柱", "小花", "阿福", "黑熊", "飛鳥", "石頭"]
	game.scores = []
	for i in names.size():
		var id: int = game.GUEST_ID if game.split and i == 1 else i + 1
		game.scores.append({"id": id, "name": names[i], "color": i, "frags": 20 - i * 3,
				"deaths": 3 + i, "dead": i % 3 == 0, "acc": 68, "ping": 12, "bot": i > 1})
	for id in game.local_ids():
		if not shots:
			var vp := SubViewport.new()
			vp.size = Vector2i(798 if game.split else 1600, 900)
			game.add_child(vp)
			vp.add_child(game.make_hud(id))
		var p: Node = game.player_node(id)
		var w: Node = p.get_node("Weapons")
		p.items_taken = {"armor_body": 5, "health_large": 8, "weapon_rl": 2}
		for i in w.owned.size():
			w.owned[i] = true
			w.ammo[i] = [-1, 100, 12, 0, 6, 74, 3, 25][i]
			w.stats[WeaponDefs.LIST[i].id] = {"shots": 100 * i, "hits": 24 * i, "kills": i}
		p.game_hud.queue_redraw()
	for hud in game.huds:
		hud.process_mode = Node.PROCESS_MODE_ALWAYS
	if game.split:
		await _split_help(game)
	for hud in game.huds:
		hud.on_kill(2 if not game.split else game.GUEST_ID, 1, "rg")
	await _frames(3)
	await _shot(mode + "_weapons")
	Input.action_press("scoreboard")
	await _frames(4)
	var board: CanvasLayer = game.hud
	var columns := 4 if game.split else 7
	check(mode + ": full live table fits", board.board.panel.visible and _fits_board(board)
			and board.board.table.get_child_count() == 9 * columns and board.board.stats.visible != game.split,
			str(board.board.panel.get_global_rect()))
	var first: Node = board.board.table.get_child(0)
	await _frames(3)
	check(mode + ": stable scores reuse the table", is_instance_valid(first) and first == board.board.table.get_child(0))
	if game.split:
		check("Split: 1P scoreboard leaves 2P playing", not game.huds[1].board.panel.visible)
	await _shot(mode + "_scores")
	Input.action_release("scoreboard")
	Sfx.history.clear()
	Sfx.record = true
	game.match_flow.phase = game.Phase.INTERMISSION
	game.match_flow.winner_id = 1
	game.match_flow.phase_end = game.now() + 10
	await _frames(4)
	Sfx.record = false
	check(mode + ": only one result sound across the local views", Sfx.history.count("win") == 1
			and not Sfx.history.has("lose"), str(Sfx.history))
	for hud in game.huds:
		check(mode + ": final table, four weapons and items fit", hud.board.panel.visible and _fits_board(hud)
				and hud.board.stats.visible and hud.board.stats.weapons.get_child_count() == 4 and hud.board.stats.items.visible
				and hud._big_sub.get_global_rect().end.y <= hud.board.panel.get_global_rect().position.y,
				str(hud.board.panel.get_global_rect()))
	await _shot(mode + "_final")
	await _board_refresh(game, mode, columns)


## A new score packet can change the ranks and shorten the table while it stays open.
## Check both layouts reuse the same nodes, including after hidden rows return.
func _board_refresh(game: Node, mode: String, columns: int) -> void:
	var hud: CanvasLayer = game.hud
	var cells: Array = hud.board.table.get_children()
	var cards: Array = hud.board.stats.weapons.get_children()
	var scores: Array = game.scores
	var weapons: Node = game.player_node(1).get_node("Weapons")
	var stats: Dictionary = weapons.stats
	weapons.stats = {"mg": {"shots": 10, "hits": 5, "kills": 1}}
	game.scores = [scores[1].duplicate(), scores[0]]
	game.scores[0].frags = 21
	await _frames(3)
	check(mode + ": reranking updates scores and moves the local marker", cells == hud.board.table.get_children()
			and cells[columns + 2].text == "21" and cells[columns].text == "1"
			and "你" in cells[2 * columns].text and cells[columns].get_theme_constant("outline_size") == 0)
	check(mode + ": hide unused rows and reuse the remaining weapon card", cards == hud.board.stats.weapons.get_children()
			and not cells[3 * columns].visible and cards[0].visible and not cards[1].visible
			and cards[0].find_children("*", "Label", true, false).any(func(l): return l.text == "50%"))
	weapons.stats = stats
	game.scores = scores
	await _frames(3)
	check(mode + ": reuse returning rows and cards after a full update", cells == hud.board.table.get_children()
			and cards == hud.board.stats.weapons.get_children() and cells.all(func(l): return l.is_visible_in_tree())
			and cards.all(func(c): return c.is_visible_in_tree()) and _fits_board(hud))


## Check the actual system font with the keyboard and controller layouts side by side.
func _split_help(game: Node) -> void:
	for id in game.local_ids():
		var hud: Control = game.player_node(id).game_hud
		var width := 798.0 - 40.0 - 56.0
		var widest := 0.0
		var lines: Array = hud._help_lines(width)
		for line in lines:
			widest = maxf(widest, hud._font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, hud.HELP_FONT_SIZE).x)
		check("Split: controls fit the help panel", widest <= width, "%.0f / %.0f" % [widest, width])
		hud.show_help = true
		hud.queue_redraw()
	await _shot("split_help")
	for id in game.local_ids():
		var hud: Control = game.player_node(id).game_hud
		hud.show_help = false
		hud.queue_redraw()


func _fits_board(hud: CanvasLayer) -> bool:
	var rect: Rect2 = hud.board.panel.get_global_rect()
	if not hud.get_viewport().get_visible_rect().encloses(rect):
		return false
	var head: Label = hud.board.head
	var font := head.get_theme_font("font")
	if font.get_string_size(head.text, HORIZONTAL_ALIGNMENT_LEFT, -1, head.get_theme_font_size("font_size")).x > head.size.x:
		return false
	for c in hud.board.panel.find_children("*", "Control", true, false):
		if c.is_visible_in_tree() and not rect.encloses(c.get_global_rect()):
			return false
	return true


## Every control of every page can be reached with the D-pad, held directions repeat, and values change in place.
func _pad_navigation() -> void:
	const PadNav := preload("res://ui/pad_nav.gd")
	await _open()
	for spec: Array in [["", 0], ["settings", 0], ["practice", 0], ["bot", 0], ["bot", 1], ["bot", 2], ["host", 2], ["split", 2], ["join", 0]]:
		menu._mode = spec[0]
		menu._step = spec[1]
		menu._show()
		await _frames(4)
		var all: Array = PadNav._controls(menu)
		var seen := [all[0]]
		var at := 0
		while at < seen.size():
			for side in 4:
				var next := PadNav.neighbor(seen[at], side)
				if next and not next in seen:
					seen.append(next)
			at += 1
		var missed := all.filter(func(c: Control) -> bool: return not c in seen)
		check("Controller reaches every control: %s/%d" % spec, missed.is_empty(), str(missed))
	menu._mode = "bot"
	menu._step = 2
	menu._show()
	await _frames(4)
	var limit: LineEdit = menu.find_child("Edit_fraglimit", true, false)
	limit.text = "18"
	limit.grab_focus()
	_press_pad(JOY_BUTTON_DPAD_RIGHT)
	await _frames(2)
	check("Right raises a number to the next step", limit.text == "20" and str(menu._v.fraglimit) == "20", limit.text)
	_press_pad(JOY_BUTTON_DPAD_LEFT)
	await _frames(2)
	check("Left lowers it", limit.text == "15" and root.gui_get_focus_owner() == limit, limit.text)
	for pressed in [true, false]:
		var click := InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		click.pressed = pressed
		click.position = limit.get_global_rect().position + Vector2(limit.size.x - 8.0, limit.size.y * 0.5)
		click.global_position = click.position
		root.push_input(click, true)
	await _frames(2)
	check("Clicking the arrow of a number raises it", limit.text == "20" and str(menu._v.fraglimit) == "20", limit.text)
	var bots: Button = menu.find_child("Step_bot_count", true, false)
	bots.selected = 2
	bots.grab_focus()
	_press_pad(JOY_BUTTON_DPAD_RIGHT)
	await _frames(2)
	check("Right adds a bot", bots.text == "4" and menu._v.bot_count == 4, bots.text)
	var mode: Button = menu.find_child("MoveMode", true, false)
	mode.selected = 0
	mode.grab_focus()
	_press_pad(JOY_BUTTON_DPAD_RIGHT)
	await _frames(2)
	check("Right picks the next choice", mode.selected == 1 and menu._v.cpm, mode.text)
	for case: Array in [[8.0, "left", 0], [mode.size.x - 8.0, "right", 1]]:
		for pressed in [true, false]:
			var click := InputEventMouseButton.new()
			click.button_index = MOUSE_BUTTON_LEFT
			click.pressed = pressed
			click.position = mode.get_global_rect().position + Vector2(case[0], mode.size.y * 0.5)
			click.global_position = click.position
			root.push_input(click, true)
		await _frames(2)
		check("Clicking the %s arrow changes the choice" % case[1], mode.selected == case[2], mode.text)
	mode.grab_focus()
	var arrow := InputEventKey.new()
	arrow.keycode = KEY_LEFT
	arrow.physical_keycode = KEY_LEFT
	arrow.pressed = true
	root.push_input(arrow, true)
	await _frames(2)
	check("The left arrow key changes it too", mode.selected == 0 and root.gui_get_focus_owner() == mode, mode.text)
	mode.selected = 0
	mode.item_selected.emit(0)
	menu._mode = ""
	menu._show()
	await _frames(4)
	_find("QuickPlay").grab_focus()
	var down := InputEventJoypadButton.new()
	down.button_index = JOY_BUTTON_DPAD_DOWN
	down.pressed = true
	Input.parse_input_event(down)
	Input.flush_buffered_events()
	await create_timer(0.75).timeout
	var reached := root.gui_get_focus_owner()
	down = down.duplicate()
	down.pressed = false
	Input.parse_input_event(down)
	Input.flush_buffered_events()
	await create_timer(0.3).timeout
	check("Holding down keeps moving, letting go stops", reached != _find("QuickPlay") and reached != _find("Mode_bot")
			and root.gui_get_focus_owner() == reached, str(reached))


## Two devices cannot accidentally share focus or activate the keyboard; takeover consumes Start.
func _controller_recovery() -> void:
	await _open()
	var nav := get_first_node_in_group("pad_navigation")
	_find("QuickPlay").grab_focus()
	await _frames(2)
	nav.claim(41)
	_device_button(42, JOY_BUTTON_DPAD_DOWN, true)
	_device_button(42, JOY_BUTTON_DPAD_DOWN, false)
	check("Other controller cannot move the menu", root.gui_get_focus_owner() == _find("QuickPlay"))
	_device_button(42, JOY_BUTTON_START, true)
	check("Start takes control without advancing", nav.menu_device == 42 and menu.page() == "" and not nav.can_toggle(42))
	_device_button(42, JOY_BUTTON_START, false)
	check("Takeover Start must be released", nav.can_toggle(42))
	_device_button(42, JOY_BUTTON_DPAD_DOWN, true)
	Input.joy_connection_changed.emit(42, false)
	var stopped := root.gui_get_focus_owner()
	await create_timer(0.65).timeout
	check("Disconnect stops a held direction", root.gui_get_focus_owner() == stopped and nav._held == -1 and nav.menu_device == -1)
	_device_button(42, JOY_BUTTON_DPAD_DOWN, false)
	# A deflected stick must return to neutral after application focus is lost.
	nav.claim(41)
	_find("QuickPlay").grab_focus()
	_device_axis(41, JOY_AXIS_LEFT_Y, 0.9)
	nav.reset_navigation()
	stopped = root.gui_get_focus_owner()
	_device_axis(41, JOY_AXIS_LEFT_Y, 0.8)
	await create_timer(0.5).timeout
	check("Held stick waits for neutral after focus loss", root.gui_get_focus_owner() == stopped and nav._held == -1)
	_device_axis(41, JOY_AXIS_LEFT_Y, 0.0)
	_find("QuickPlay").grab_focus()
	_device_axis(41, JOY_AXIS_LEFT_Y, 0.9)
	check("Neutral stick can navigate again", root.gui_get_focus_owner() != _find("QuickPlay"))
	_device_axis(41, JOY_AXIS_LEFT_Y, 0.0)
	_device_button(41, JOY_BUTTON_DPAD_DOWN, true)
	menu.choose_mode("settings")
	await _frames(3)
	stopped = root.gui_get_focus_owner()
	await create_timer(0.6).timeout
	check("Changing pages cancels held navigation", nav._held == -1 and root.gui_get_focus_owner() == stopped)
	_device_button(41, JOY_BUTTON_DPAD_DOWN, false)
	nav.claim(-1)
	menu.choose_mode("join")
	await _frames(3)
	var port: LineEdit = _find("Port")
	port.grab_focus()
	_device_button(41, JOY_BUTTON_A, true)
	_device_button(41, JOY_BUTTON_A, false)
	await _frames(3)
	var entry := _find("PadTextEntry")
	check("Port uses a ten-digit keypad", entry != null and entry._numeric and entry.find_children("*", "Button", true, false).size() == 14)
	if entry:
		entry._entry.text = "123"
		entry._input(_button_event(41, JOY_BUTTON_X, true))
		check("X deletes one digit", entry._entry.text == "12")
		entry._input(_button_event(41, JOY_BUTTON_Y, true))
		check("Y clears the keypad", entry._entry.text == "")
		entry._append("2")
		entry._input(_button_event(41, JOY_BUTTON_START, true))
		await _frames(2)
		check("Start applies keypad without joining a room", port.text == "2" and menu.page() == "rooms" and port.has_focus())
	nav.claim(-1)


func _button_event(device: int, button: JoyButton, pressed: bool) -> InputEventJoypadButton:
	var event := InputEventJoypadButton.new()
	event.device = device
	event.button_index = button
	event.pressed = pressed
	return event


func _device_button(device: int, button: JoyButton, pressed: bool) -> void:
	root.push_input(_button_event(device, button, pressed), true)


func _device_axis(device: int, axis: JoyAxis, value: float) -> void:
	var event := InputEventJoypadMotion.new()
	event.device = device
	event.axis = axis
	event.axis_value = value
	root.push_input(event, true)
