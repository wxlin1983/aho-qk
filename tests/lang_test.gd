extends SceneTree
## Interface language tests (core/lang.gd, i18n/*.po).
##   Every text the code shows has a translation with the same placeholders, and no translation is left over.
##   Interface code holds no Chinese literals. System locales map to the closest language.
##   Menu, settings, pause and key pages fit the window in every language.

const MatchFlow := preload("res://net/match_flow.gd")
const NetGame := preload("res://net_game.gd")
const NetHud := preload("res://ui/net_hud.gd")
const StrafeHud := preload("res://ui/strafe_hud.gd")
const Menu := preload("res://menu.gd")
const Training := preload("res://maps/training.gd")
const KeybindPanel := preload("res://ui/keybind_panel.gd")
const PauseMenu := preload("res://ui/pause_menu.gd")

## Text that stays as authored: signs and boards inside the maps, bot names, and each language's own name.
const AUTHORED := ["res://maps/training.gd", "res://maps/gunrange.gd", "res://net/bot_manager.gd", "res://core/lang.gd"]
const SKIPPED_DIRS := ["res://tests", "res://tools", "res://art", "res://.godot"]

var failed := 0


func check(what: String, ok: bool, detail := "") -> void:
	print("%s  %s%s" % ["PASS" if ok else "FAIL", what, "" if ok or detail == "" else "  (%s)" % detail])
	if not ok:
		failed += 1


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	check("Tests start in Traditional Chinese", Lang.current == "zh_TW" and Lang.t("Settings") == "設定", Lang.current)
	_locales()
	_catalogs()
	_switching()
	await _pages()
	await _large_pages()
	print("ALL PASS" if failed == 0 else "%d FAILURES" % failed)
	quit(failed)


func _locales() -> void:
	var cases := {"zh_TW": "zh_TW", "zh_HK": "zh_TW", "zh_Hant_HK": "zh_TW", "zh": "zh_TW", "zh_CN": "zh_CN", "zh_Hans_SG": "zh_CN",
			"zh_SG": "zh_CN", "zh-Hans-CN": "zh_CN", "ja_JP": "ja", "ja": "ja", "en_US": "en", "fr_FR": "en", "": "en"}
	for locale: String in cases:
		check("System locale '%s'" % locale, Lang.match_locale(locale) == cases[locale], Lang.match_locale(locale))


# ---------------------------------------------------------------- Catalogs

func _catalogs() -> void:
	check("Every playable level has a world introduction", (MapList.LIST + MapList.PRACTICE).all(
			func(map: Dictionary) -> bool: return not str(map.get("intro", "")).is_empty()))
	var source := _source_texts()
	for id: String in Lang.LIST:
		if id == Lang.SOURCE:
			continue
		var po: Translation = load(Lang.DIR % id)
		var missing := []
		var wrong := []
		for text: String in source:
			var translated := String(po.get_message(text)) if source[text] == "" else String(po.get_plural_message(text, source[text], 2))
			if translated == "":
				missing.append(text)
			elif _placeholders(translated) != _placeholders(text):
				wrong.append(text)
		var extra := Array(po.get_message_list()).filter(func(key: String) -> bool: return key != "" and not source.has(key))
		check("%s translates every text" % id, missing.is_empty(), str(missing))
		check("%s keeps the placeholders in order" % id, wrong.is_empty(), str(wrong))
		check("%s has no unused text" % id, extra.is_empty(), str(extra))


## Text -> plural form, or "" without one: literals in Lang.t / Lang.n calls plus the tables passed to Lang.t.
func _source_texts() -> Dictionary:
	var texts := {}
	var chinese := []
	var call := RegEx.create_from_string('Lang\\.t\\("((?:[^"\\\\]|\\\\.)*)"')
	var plural := RegEx.create_from_string('Lang\\.n\\("([^"]*)", "([^"]*)"')
	var literal := RegEx.create_from_string('"(?:[^"\\\\\\n]|\\\\.)*[\\x{4e00}-\\x{9fff}\\x{3040}-\\x{30ff}]')
	for path in _scripts("res://"):
		var code := ""
		for line in FileAccess.get_file_as_string(path).split("\n"):
			code += ("" if line.strip_edges().begins_with("#") else line) + "\n"
		for m in call.search_all(code):
			texts[m.get_string(1).c_unescape()] = ""
		for m in plural.search_all(code):
			texts[m.get_string(1)] = m.get_string(2)
		if not path in AUTHORED and literal.search(code):
			chinese.append(path)
	check("Interface code has no Chinese or Japanese literals", chinese.is_empty(), str(chinese))
	check("The source scan finds the calls", texts.size() > 150, str(texts.size()))
	for list: Array in [Menu.MODES, WeaponDefs.LIST, ItemDefs.LIST, CharacterModel.LIST, MapList.LIST + MapList.PRACTICE + MapList.TEST_MAPS]:
		for entry: Dictionary in list:
			for key in ["name", "desc", "intro"]:
				if entry.get(key, "") != "":
					texts[entry[key]] = ""
	for table: Dictionary in [Menu.STEP_NAMES, Settings.PAD_BUTTON_NAMES, MatchFlow.PHASE_NAMES, MatchFlow.ANNOUNCEMENTS, NetGame.ENV_NAMES,
			NetGame.DEATH_TEXT, NetHud.ENV_FEED, Training.GOAL_NAMES]:
		for key in table:
			texts[table[key]] = ""
	for action: Array in Settings.ACTIONS + Settings.PAD_ACTIONS:
		texts[action[1]] = ""
	for text: String in StrafeHud.TEXTS + Settings.FPS_NAMES + [NetGame.VERSION_MESSAGE, "You killed yourself"]:
		texts[text] = ""
	for same in ["VQ3 / CPM", "120 fps"]:        # Names that read the same in every language.
		texts.erase(same)
	return texts


func _scripts(dir: String) -> Array[String]:
	var out: Array[String] = []
	for file in DirAccess.get_files_at(dir):
		if file.ends_with(".gd"):
			out.append(dir.path_join(file))
	for sub in DirAccess.get_directories_at(dir):
		if not dir.path_join(sub) in SKIPPED_DIRS:
			out.append_array(_scripts(dir.path_join(sub)))
	return out


func _placeholders(text: String) -> Array:
	var re := RegEx.create_from_string("%[-+0]*\\d*(?:\\.\\d+)?[dfsx%]|\\{[a-z_]+\\}")
	return re.search_all(text).map(func(m: RegExMatch) -> String: return m.get_string())


# ---------------------------------------------------------------- Switching

func _switching() -> void:
	Lang.apply("en")
	check("English uses the keys", Lang.t("Settings") == "Settings")
	check("English plurals", Lang.n("%d player", "%d players", 1) == "%d player" and Lang.n("%d player", "%d players", 3) == "%d players")
	Lang.apply("ja")
	check("The font follows the language", Lang.ui_font.font_names[0] == Lang.FONTS.ja[0] and ThemeDB.get_project_theme() == null
			and root.get_theme_default_font().get_rid() == Lang.ui_font.get_rid() if root.has_method("get_theme_default_font") else true)
	Lang.apply("zh_CN")
	check("Simplified Chinese", Lang.t("Settings") == "设置")
	Lang.apply("zh_TW")
	check("Traditional Chinese never borrows Simplified text", Lang.t("Settings") == "設定" and Lang.t("No such text") == "No such text")
	check("An unknown saved language follows the system", _applied("xx") == "zh_TW")
	check("Announcements are translated on arrival", MatchFlow.announcement_text("match_started", 0) == "開打！"
			and MatchFlow.announcement_text("frags_remaining", 1) == "剩 1 殺")
	var label := Label.new()
	label.text = "Settings"                    # A player could choose this name.
	root.add_child(label)
	check("Plain text such as a player name is not translated", label.atr(label.text) == "Settings")
	label.free()


func _applied(setting: String) -> String:
	Lang.apply(setting)
	return Lang.current


# ---------------------------------------------------------------- Layout

func _pages() -> void:
	root.size = Vector2i(1600, 900)
	var menu: Control = load("res://menu.tscn").instantiate()
	root.add_child(menu)
	await _frames()
	for id: String in Lang.LIST:
		for mode in ["", "settings", "practice", "bot", "split", "host", "join"]:
			menu.choose_mode(mode)
			await _frames()
			while true:
				_fits("%s menu %s/%s" % [id, mode, menu.page()], menu)
				if menu.page() == "map":
					var details: Node = menu.find_child("MapDetails", true, false)
					var map: Dictionary = MapList.find(str(details.get_meta("map_id")))
					var intro: Label = menu.find_child("MapIntro", true, false)
					check("%s %s: story follows the preview language" % [id, mode], intro.text == Lang.t(map.intro))
					check("%s %s: story stays below the preview image" % [id, mode], intro.get_global_rect().position.y >= menu.find_child("MapPreview", true, false).get_global_rect().end.y)
				elif menu.page() == "practice":
					for level: Dictionary in MapList.PRACTICE:
						var card: Node = menu.find_child("Card_" + level.id, true, false)
						var intro: Label = card.find_child("LevelIntro", true, false)
						check("%s: %s practice story is translated" % [id, level.id], intro.text == Lang.t(level.intro))
				if not menu._next_btn.visible or menu.page() == "confirm" or mode == "join":
					break
				menu.next()
				await _frames()
		menu.choose_mode("settings")
		var saved: Dictionary = menu._v.duplicate(true)
		menu.choose_mode("host")
		menu.next()
		menu.next()
		menu._v.fraglimit = "abc"
		menu._show()
		await _frames()
		check("%s invalid rules use the active language" % id, not menu._validate_match_options()
				and menu._status.text == Lang.t("Frag limit must be an integer from 0 to 9999"))
		await _frames()
		_fits("%s invalid host rules" % id, menu)
		var field := menu.find_child("Edit_fraglimit", true, false) as LineEdit
		field.text = "20"
		field.text_changed.emit("20")
		check("%s editing the invalid field clears its error" % id, menu._status.text.is_empty())
		menu._v = saved
		menu.choose_mode("settings")
		var list: Button = menu.find_child("Language", true, false)
		# Choose the next language through the list, as a player does.
		var next: int = (Lang.LIST.keys().find(id) + 1) % Lang.LIST.size()
		await _frames()
		var keys := KeybindPanel.new()
		root.add_child(keys)
		await _frames()
		for pad in [false, true]:
			keys._show_page(pad)
			await _frames()
			_fits("%s key bindings %s" % [id, "pad" if pad else "keyboard"], keys)
		keys.free()
		list.item_selected.emit(next + 1)
		await _frames()
		check("The open page switches to %s" % Lang.LIST.keys()[next], Lang.current == Lang.LIST.keys()[next]
				and menu._header.text == Lang.t("Settings") and menu._back_btn.text == Lang.t("Back"), menu._header.text)
	Settings.language = ""
	menu.free()
	var player := FakePlayer.new()
	var pause := PauseMenu.new()
	pause.player = player
	root.add_child(pause)
	pause.visible = true
	for id: String in Lang.LIST:
		Lang.apply(id)
		await _frames()
		check("%s pause menu is rebuilt" % id, pause._resume.text == Lang.t("Resume"), pause._resume.text)
		_fits("%s pause menu" % id, pause)
		pause._request_leave()
		await _frames()
		check("%s leave confirmation is translated" % id, pause._keep_playing.text == Lang.t("Cancel, stay in game"))
		_fits("%s leave confirmation" % id, pause)
		var next_locale: String = Lang.LIST.keys()[(Lang.LIST.keys().find(id) + 1) % Lang.LIST.size()]
		Lang.apply(next_locale)
		await _frames()
		check("%s confirmation survives a language change" % id, pause._confirming and pause._confirmation.visible
				and pause._keep_playing.text == Lang.t("Cancel, stay in game")
				and pause._leave_message.text == Lang.t("End this practice session and return to the main menu. Settings will be kept."))
		pause.close()
	pause.free()
	player.free()
	for id: String in Lang.LIST:
		Lang.apply(id)
		var connection := FakeConnection.new()
		root.add_child(connection)
		var progress = load("res://ui/connection_status.gd").new()
		progress.game = connection
		progress.address = "127.0.0.1:27960"
		root.add_child(progress)
		await _frames()
		check("%s connection page is translated" % id, progress._status.text == Lang.t("Connecting...")
				and progress.cancel_button.text == Lang.t("Cancel connection"))
		_fits("%s connection page" % id, progress)
		progress.free()
		connection.free()
	Lang.apply("zh_TW")


class FakeConnection extends Node:
	signal status_changed(text: String)

	func get_local_player() -> Node:
		return null

	func cancel_join() -> void:
		pass


class FakePlayer extends Node:
	func online_game() -> Node:
		return null


func _frames() -> void:
	for i in 3:
		await process_frame


## No visible control may leave the window sideways, nor below it unless it scrolls; button text must not be cut.
func _fits(what: String, top: Node) -> void:
	var bad := []
	var window := Rect2(Vector2.ZERO, root.get_visible_rect().size).grow(1.0)
	for c: Control in top.find_children("*", "Control", true, false):
		if not c.is_visible_in_tree() or c.size == Vector2.ZERO:
			continue
		var r := c.get_global_rect()
		var scrolls := false
		var p := c.get_parent()
		while p != null and p != top:
			scrolls = scrolls or p is ScrollContainer
			p = p.get_parent()
		if r.position.x < window.position.x or r.end.x > window.end.x or (not scrolls and (r.position.y < window.position.y or r.end.y > window.end.y)):
			bad.append("%s %s" % [c.get("text") if c.get("text") != null else c.get_class(), r])
		elif c is Label and c.get_parent() is Container and c.get_parent().get_parent() is Button \
				and r.end.y > c.get_parent().get_parent().get_global_rect().end.y + 1.0:
			bad.append("outside its button: %s" % c.text)
	check(what + " fits", bad.is_empty(), "; ".join(bad.slice(0, 3)))


## Large-interface mode must remain navigable in every language, including dialogs and every settings category.
func _large_pages() -> void:
	const Pages := preload("res://ui/settings_ui.gd")
	Settings.ui_large = true
	Settings.apply_interface()
	await _frames()
	var menu: Control = load("res://menu.tscn").instantiate()
	root.add_child(menu)
	for id: String in Lang.LIST:
		Lang.apply(id)
		await _frames()
		for mode in ["", "settings", "practice", "bot", "host", "join"]:
			menu.choose_mode(mode)
			await _frames()
			if mode == "settings":
				var pages: Node = menu.find_child("SettingsPages", true, false)
				for index in 4:
					pages._category.selected = index
					pages._category.item_selected.emit(index)
					await _frames()
					_fits("%s large settings %d" % [id, index], menu)
			else:
				while true:
					_fits("%s large menu %s/%s" % [id, mode, menu.page()], menu)
					if not menu._next_btn.visible or menu.page() == "confirm" or mode == "join":
						break
					menu.next()
					await _frames()
		var panel := KeybindPanel.new()
		root.add_child(panel)
		await _frames()
		for pad in [true, false]:
			panel._show_page(pad)
			await _frames()
			_fits("%s large bindings %s" % [id, pad], panel)
		panel._request_reset()
		await _frames()
		check("%s reset dialog fits the logical canvas" % id, panel._reset.size.x <= root.get_visible_rect().size.x
				and panel._reset.size.y <= root.get_visible_rect().size.y)
		panel.free()
	menu.free()
	Settings.ui_large = false
	Settings.pad_scheme = 0
	Pages.last_category = 0
	Settings.save_all()
	Settings.apply_interface()
	Lang.apply("zh_TW")
