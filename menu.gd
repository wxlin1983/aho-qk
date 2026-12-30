extends Control
## Step-based main menu; Back or Esc returns from every page.
##   Practice: choose an arena and start immediately.
##   Bots: quick start with saved options, or map -> character -> rules/bots confirmation -> start.
##   Split: map -> character -> rules/bots/2P confirmation -> start with two local players.
##   Host: map -> character -> rules/bots/port confirmation -> host.
##   Join: LAN list or manual IP, with an optional character picker.
##
## Dedicated server: godot --headless -- --server [--port 27960] [--fraglimit 20] [--timelimit 10] [--name NAME]
##   [--bots 3] [--botskill 1-5] [--map ID from maps/map_list.gd] [--mode tdm] [--friendly-fire]
##   timelimit is in minutes; both limits zero select free play without match phases.

const MenuValues := preload("res://ui/menu_values.gd")
const MenuBackground := preload("res://ui/menu_background.gd")
const CharacterPreview := preload("res://ui/character_preview.gd")
const PadInput := preload("res://core/pad_input.gd")
const MatchFlow := preload("res://net/match_flow.gd")
const W := preload("res://ui/menu_widgets.gd")
const Stepper := preload("res://ui/stepper.gd")
const NumberField := preload("res://ui/number_field.gd")
const RoomList := preload("res://ui/room_list.gd")
const MatchLauncher := preload("res://ui/match_launcher.gd")

const MODES := [
	{"id": "bot", "name": "Play vs bots", "desc": "Choose the map, character, match rules and bot skill"},
	{"id": "split", "name": "Split screen", "desc": "Two players on this computer; needs at least one controller"},
	{"id": "host", "name": "Host a room", "desc": "Open a LAN room for friends; bots can fill the empty slots"},
	{"id": "join", "name": "Join a room", "desc": "Search for LAN rooms or enter an IP"},
	{"id": "practice", "name": "Practice", "desc": "Practice movement in the training level or weapons at the range"},
]
## Page sequence for each mode.
const FLOWS := {
	"practice": ["practice"],
	"bot": ["map", "character", "confirm"],
	"split": ["map", "character", "confirm"],
	"host": ["map", "character", "confirm"],
	"join": ["rooms", "character"],
}
const STEP_NAMES := {"practice": "Choose practice", "map": "Choose map", "character": "Choose character",
		"confirm": "Confirm", "rooms": "Choose room"}

const C_DIM := W.C_DIM
const C_ACCENT := W.C_ACCENT
const C_PANEL := W.C_PANEL
const C_SELECTED := W.C_SELECTED
const C_WARNING := W.C_WARNING

const HOME_WIDTH := 440

var _v := {}                       # Selected values persisted in settings.
var _mode := ""                    # "" is home; "settings" and "setup" (first start) are single pages.
var _step := 0
var _background: MenuBackground
var _page: VBoxContainer           # Current page contents.
var _header: Label
var _back_btn: Button
var _next_btn: Button
var _status: Label
var _split_pads: Array[int]         # The same assignment drives the footer and the match.
var _discovery: LanDiscovery       # Kept while in join mode, also across the optional character page.
var _pad_hint_panel: PanelContainer
var _pad_hints: Label
var _focus_by_page := {}
var _shown_page := ""
var _shown_lang := ""
var _join_retry := {}
var _validation_field := ""


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if "--server" in args:
		_start_dedicated.call_deferred(_arg_port(args), _arg_rules(args))   # Defer scene changes until root initialization finishes.
		return
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	Settings.load_all()
	Settings.apply_display()
	Settings.ensure_input()
	_load_values()
	if get_tree().has_meta("menu_join_retry"):
		_join_retry = get_tree().get_meta("menu_join_retry")
		get_tree().remove_meta("menu_join_retry")
		_v.ip = _join_retry.ip
		_v.port = str(_join_retry.port)
		_mode = "join"
	if Settings.needs_setup():
		_mode = "setup"
		Settings.fullscreen = true             # Suggested; nothing changes until the player confirms.
		Settings.resolution = DisplayServer.screen_get_size()
	_build_frame()
	Input.joy_connection_changed.connect(_on_pad_changed)
	get_tree().root.get_node("App").interface_changed.connect(_interface_changed)
	get_tree().root.size_changed.connect(_interface_changed)
	get_tree().get_first_node_in_group("pad_navigation").device_changed.connect(_update_pad_hints)
	_show()
	if get_tree().has_meta("menu_message"):
		_status.text = get_tree().get_meta("menu_message")
		get_tree().remove_meta("menu_message")


## Rebuild after the page's own language list finishes handling the click that changed the language.
func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and _shown_lang != "" and _shown_lang != Lang.current:
		_status.text = ""
		_show.call_deferred()


func _arg_port(args: PackedStringArray) -> int:
	var i := args.find("--port")
	if i >= 0 and i + 1 < args.size():
		return int(args[i + 1])
	return 27960


## Match options: --cpm, --fraglimit N, --timelimit minutes; tests also use --countdown/--intermission seconds.
func _arg_rules(args: PackedStringArray) -> Dictionary:
	var rules := {}
	for key in ["fraglimit", "timelimit", "countdown", "intermission", "bots", "botskill"]:
		var i := args.find("--" + key)
		if i >= 0 and i + 1 < args.size():
			rules[key] = float(args[i + 1]) * (60.0 if key == "timelimit" else 1.0)
	for key in ["name", "map", "mode"]:
		var n := args.find("--" + key)
		if n >= 0 and n + 1 < args.size():
			rules[key] = args[n + 1]
	rules["cpm"] = args.has("--cpm")
	rules["friendly_fire"] = args.has("--friendly-fire")
	return rules


# ---------------------------------------------------------------- Navigation

## Current page name; "" means home.
func page() -> String:
	if _mode in ["", "settings", "setup"]:
		return _mode
	return FLOWS[_mode][_step]


func choose_mode(mode: String) -> void:
	Log.info("menu", "Mode selected: mode=%s" % mode)
	_mode = mode
	_step = 0
	_status.text = ""
	_show()


func back() -> void:
	if _mode in ["", "setup"]:                # The first-start page only ends with its button.
		return
	_save()
	if _mode == "settings" or _step == 0:
		_mode = ""
	else:
		_step -= 1
	_status.text = ""
	_show()


## Advance, or launch from confirmation; save selections on each page change.
func next() -> void:
	if _mode == "setup":
		_finish_setup()
		return
	if _mode == "join" and page() == "character":
		back()
		return
	if page() == "confirm":
		if _next_btn.disabled:                # Start on a gamepad also comes through here.
			return
		_save()
		if _mode == "host":
			_host()
		else:
			_local_match()
		return
	if _mode in FLOWS and _step + 1 < FLOWS[_mode].size():
		_status.text = ""
		_save()
		_step += 1
		_show()


func _input(event: InputEvent) -> void:
	if not preload("res://ui/pad_nav.gd").accepts(self, event):
		get_viewport().set_input_as_handled()
		return
	if event is InputEventJoypadButton and event.pressed and event.button_index == JOY_BUTTON_A:
		var field := get_viewport().gui_get_focus_owner() as LineEdit
		if field and field.editable and _page.is_ancestor_of(field):
			get_viewport().set_input_as_handled()
			var keyboard := preload("res://ui/pad_text_entry.gd").new(field)
			add_child(keyboard)
			keyboard.open()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") and not event.is_echo():
		back()
		get_viewport().set_input_as_handled()
		return
	if event is InputEventJoypadButton and event.pressed and event.button_index == JOY_BUTTON_START \
			and _next_btn.visible:
		var focused := get_viewport().gui_get_focus_owner()
		if page() == "map" and focused and str(focused.name).begins_with("Card_"):
			_pick("map", str(focused.name).trim_prefix("Card_"))
		next()                               # Gamepad Start advances or launches.
		get_viewport().set_input_as_handled()
		return
	if (event is InputEventJoypadButton or event is InputEventJoypadMotion) and get_viewport().gui_get_focus_owner() == null:
		_focus_for_pad()                     # Assign focus before handling pad navigation so the D-pad has a target.


## Restore the previous control, then prefer the selected option or the first editable control.
func _focus_for_pad() -> void:
	if not is_inside_tree():
		return
	if get_viewport().gui_get_focus_owner():
		return
	var first: Control = null
	var selected: Control = null
	for control: Control in _page.find_children("*", "Control", true, false):
		if not control.is_visible_in_tree() or control.focus_mode == Control.FOCUS_NONE:
			continue
		if control is BaseButton and control.disabled:
			continue
		if not (control is BaseButton or control is LineEdit or control is Slider or control is TabBar):
			continue
		if control.name == _focus_by_page.get(_shown_page, &""):
			control.grab_focus()
			return
		if control.get_meta("selected", false):
			selected = control
		if first == null:
			first = control
	var target := selected if selected else first
	if target:
		target.grab_focus()
	elif _back_btn.visible:
		_back_btn.grab_focus()


# ---------------------------------------------------------------- Launching

func _practice(scene: String) -> void:
	_save()
	MatchLauncher.practice(self, scene)


func _rules() -> Dictionary:
	var r := {"map": _v.map, "fraglimit": maxi(int(_v.fraglimit), 0),
			"timelimit": maxf(float(_v.timelimit), 0.0) * 60.0, "botskill": int(_v.bot_skill),
			"cpm": bool(_v.cpm), "mode": _v.get("match_mode", "ffa"),
			"friendly_fire": bool(_v.get("friendly_fire", false))}
	if _wants_split():
		r["split"] = true
		r["guest_name"] = str(_v.name2).strip_edges() if not str(_v.name2).strip_edges().is_empty() else Lang.t("Player 2")
		r["guest_character"] = _v.character2
		r["pads"] = _split_pads
	return r


func _host() -> void:
	if not _validate_match_options():
		return
	var rules := _rules()
	rules["bots"] = mini(int(_v.host_bots), 6 if _wants_split() else 7)
	_launcher().host(_port(), _v.name, rules)


func _quick_match() -> void:
	_mode = "bot"
	_save()
	_local_match()


## Bot and split-screen matches host locally and remain joinable over LAN.
func _local_match() -> void:
	if not _validate_match_options():
		return
	var rules := _rules()
	rules["bots"] = int(_v.split_bots if _mode == "split" else _v.bot_count)
	rules["name"] = (Lang.t("%s's split-screen match") if _mode == "split" else Lang.t("%s's bot match")) % str(_v.name).strip_edges()
	Log.info("menu", "Local match requested: mode=%s bots=%d skill=%d map=%s" % [_mode, rules.bots, rules.botskill, _v.map])
	_launcher().local_match(_port(), _v.name, rules)


func _join(ip: String, port: int) -> void:
	if _wants_split() and PadInput.assign_split()[1] == PadInput.NONE:
		_refresh_split(PadInput.assign_split())
		return
	_v.ip = ip
	_v.port = str(port)
	_save()
	_launcher().join(ip, port, _v.name, _rules())


## A deferred call keeps no reference to a RefCounted launcher, so the menu creates it when the call runs.
func _start_dedicated(port: int, rules: Dictionary) -> void:
	MatchLauncher.new(self).dedicated(port, rules)


## Launcher for this menu's selection; it frees the menu when the game starts.
func _launcher() -> MatchLauncher:
	return MatchLauncher.new(self, str(_v.get("character", "")), "mode=%s map=%s port=%d" % [_mode, _v.get("map", ""), _port()])


func _port() -> int:
	var p := int(_v.port)
	return p if p > 0 and p < 65536 else 27960


## Reject invalid menu input before numeric conversion can silently select free play.
func _validate_match_options() -> bool:
	var errors := {}
	var frags := str(_v.fraglimit).strip_edges()
	var minutes := str(_v.timelimit).strip_edges()
	if not frags.is_valid_int() or int(frags) < 0 or int(frags) > 9999:
		errors.fraglimit = Lang.t("Frag limit must be an integer from 0 to 9999")
	if not minutes.is_valid_float() or not is_finite(float(minutes)) or float(minutes) < 0.0 or float(minutes) > 1440.0:
		errors.timelimit = Lang.t("Time limit must be a number from 0 to 1440 minutes")
	var port := str(_v.port).strip_edges()
	if _mode == "host" and (not port.is_valid_int() or int(port) < 1 or int(port) > 65535):
		errors.port = Lang.t("The port must be a whole number from 1 to 65535")
	if errors.is_empty():
		return true
	if page() != "confirm":
		_step = FLOWS[_mode].find("confirm")
		_show()
	for key in errors:
		var field := _page.find_child("Edit_" + key, true, false) as LineEdit
		field.add_theme_color_override("font_color", C_WARNING)
		field.tooltip_text = errors[key]
	_status.text = errors.values()[0]
	_validation_field = str(errors.keys()[0])
	_status.add_theme_color_override("font_color", C_WARNING)
	_page.find_child("Edit_" + str(errors.keys()[0]), true, false).grab_focus()
	return false


# ---------------------------------------------------------------- Persistence

func _load_values() -> void:
	_v = MenuValues.load_values()


func _save() -> void:
	MenuValues.save_values(_v)


# ---------------------------------------------------------------- Page frame

## Shared title/progress header, content area, and Back/status/Next footer.
func _build_frame() -> void:
	_background = MenuBackground.new()
	add_child(_background)
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right"]:
		margin.add_theme_constant_override("margin_" + side, 80)
	for side in ["top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 40)
	add_child(margin)
	var outer := VBoxContainer.new()
	outer.add_theme_constant_override("separation", 20)
	margin.add_child(outer)

	_header = Label.new()
	_header.add_theme_font_size_override("font_size", 30)
	outer.add_child(_header)

	_page = VBoxContainer.new()
	_page.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_page.add_theme_constant_override("separation", 14)
	outer.add_child(_page)

	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", 16)
	outer.add_child(foot)
	_back_btn = W.button(Lang.t("Back"), back, Vector2(160, 46))
	foot.add_child(_back_btn)
	_status = Label.new()
	_status.add_theme_color_override("font_color", C_WARNING)
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	foot.add_child(_status)
	_next_btn = W.primary_button(Lang.t("Next"), next, Vector2(200, 46))
	foot.add_child(_next_btn)
	_pad_hint_panel = PanelContainer.new()
	_pad_hint_panel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var hint_style := W.panel_style(Color(0.06, 0.08, 0.11, 0.94), Color.TRANSPARENT)
	hint_style.set_content_margin_all(6)
	_pad_hint_panel.add_theme_stylebox_override("panel", hint_style)
	outer.add_child(_pad_hint_panel)
	_pad_hints = Label.new()
	_pad_hints.add_theme_font_size_override("font_size", 20)
	_pad_hints.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_pad_hint_panel.add_child(_pad_hints)


## Rebuild the current page.
func _show() -> void:
	var nav := get_tree().get_first_node_in_group("pad_navigation")
	if nav:
		nav.reset_navigation()
	_validation_field = ""
	var previous := get_viewport().gui_get_focus_owner()
	if previous and _page.is_ancestor_of(previous) and not str(previous.name).begins_with("@"):
		_focus_by_page[_shown_page] = previous.name
	elif previous and not _page.is_ancestor_of(previous):
		previous.release_focus()
	for c in _page.get_children():
		_page.remove_child(c)
		c.queue_free()
	if _discovery and _mode != "join":
		remove_child(_discovery)
		_discovery.queue_free()
		_discovery = null
	var p := page()
	_shown_page = _mode + "/" + p
	_back_btn.visible = p not in ["", "setup"]
	_next_btn.visible = p in ["map", "character", "confirm", "setup"]
	_next_btn.disabled = false
	_next_btn.focus_neighbor_top = NodePath()
	_next_btn.text = Lang.t("Back to room list") if _mode == "join" else Lang.t("Next")
	_header.visible = p != ""
	_shown_lang = Lang.current
	_back_btn.text = Lang.t("Back")
	_background.show_page(p == "", _v.character)
	_header.text = ""
	_status.add_theme_color_override("font_color", C_WARNING)
	if p == "settings":
		_header.text = Lang.t("Settings")
	elif p == "setup":
		_header.text = Lang.t("Welcome to aho qk")
		_next_btn.text = Lang.t("Start ▶")
	elif p != "":
		var flow: Array = FLOWS[_mode]
		var mode_name := Lang.t(MODES.filter(func(m): return m.id == _mode)[0].name)
		_header.text = "%s　›　%s" % [mode_name, Lang.t(STEP_NAMES[p])] + \
				("　(%d/%d)" % [_step + 1, flow.size()] if flow.size() > 1 and _mode != "join" else "")
	match p:
		"": _page_main()
		"settings": _page_settings()
		"setup": _page_setup()
		"practice": _page_practice()
		"map": _page_map()
		"character": _page_character()
		"confirm": _page_confirm()
		"rooms": _page_rooms()
	if _wants_split():
		_refresh_split(PadInput.assign_split())
	_update_pad_hints()
	if not Input.get_connected_joypads().is_empty():
		_focus_for_pad.call_deferred()


# ---------------------------------------------------------------- Pages

## Home: one column on the left, so the character in the background stays clear.
func _page_main() -> void:
	var row := HBoxContainer.new()
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_page.add_child(row)
	var column := VBoxContainer.new()
	column.custom_minimum_size = Vector2(HOME_WIDTH, 0)
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_theme_constant_override("separation", 9)
	column.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var scroll := ScrollContainer.new()
	scroll.name = "HomeScroll"
	scroll.custom_minimum_size.x = HOME_WIDTH + 16
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	row.add_child(scroll)
	scroll.add_child(column)
	var title := Label.new()
	title.text = "aho qk"
	title.add_theme_font_size_override("font_size", 64)
	column.add_child(title)
	column.add_child(W.section(Lang.t("LAN deathmatch")))
	column.add_child(W.spacer(12))
	var play := W.primary_button(Lang.t("Quick play ▶"), _quick_match, Vector2(0, 66))
	play.name = "QuickPlay"
	play.tooltip_text = Lang.t("Play against bots with the current options; friends on the LAN can join too")
	column.add_child(play)
	var rules := _rules()
	var summary := W.dim(Lang.t("%s · Bots: %d · Skill %d · %s") % [MapList.name_of(_v.map), _v.bot_count, rules.botskill,
			MatchFlow.format_rules(rules.fraglimit, rules.timelimit, rules.cpm, rules.mode, rules.friendly_fire)])
	summary.name = "QuickSummary"
	column.add_child(summary)
	column.add_child(W.spacer(8))
	for m in MODES:
		var b := W.button(Lang.t(m.name), choose_mode.bind(m.id), Vector2(0, 54))
		b.name = "Mode_" + m.id
		b.tooltip_text = Lang.t(m.desc)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.add_theme_font_size_override("font_size", 22)
		W.style_button(b, false)
		column.add_child(b)
	column.add_child(W.spacer(8))
	var settings := W.button(Lang.t("Settings"), choose_mode.bind("settings"), Vector2(0, 48))
	settings.name = "Mode_settings"
	var quit := W.button(Lang.t("Quit"), get_tree().quit, Vector2(0, 48))
	quit.name = "Quit"
	for button in [settings, quit]:
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.add_theme_font_size_override("font_size", 22)
		W.style_button(button, false)
		column.add_child(button)
	# Who is standing in the background.
	var who := VBoxContainer.new()
	who.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	who.alignment = BoxContainer.ALIGNMENT_END
	row.add_child(who)
	for l: Label in [W.title(_v.name, false), W.section(CharacterModel.name_of(_v.character))]:
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		who.add_child(l)


func _page_setup() -> void:
	var center := CenterContainer.new()
	center.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_page.add_child(center)
	var box := VBoxContainer.new()
	box.custom_minimum_size.x = 640
	box.add_theme_constant_override("separation", 14)
	center.add_child(box)
	box.add_child(W.section(Lang.t("Language")))
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 14)
	grid.add_theme_constant_override("v_separation", 14)
	box.add_child(grid)
	for id: String in Lang.LIST:                # Each under its own name, so nobody has to read another language first.
		var b := W.button(Lang.LIST[id], _pick_language.bind(id), Vector2(313, 60))
		b.name = "Lang_" + id
		b.add_theme_font_size_override("font_size", 22)
		W.mark_choice(b, Lang.LIST[id], id == Lang.current)
		grid.add_child(b)
	box.add_child(W.spacer(10))
	box.add_child(W.section(Lang.t("Display")))
	SettingsUI.resolution_row(box, func() -> void: pass)
	var full := W.check_box(Lang.t("Fullscreen"), Settings.fullscreen)
	full.name = "Fullscreen"
	full.toggled.connect(func(on: bool) -> void: Settings.fullscreen = on)
	box.add_child(full)
	full.custom_minimum_size.y = 42
	box.add_child(W.dim(Lang.t("You can change all of this later in Settings")))


func _pick_language(id: String) -> void:
	Settings.language = id
	if id != Lang.current:
		Lang.apply(id)                        # The menu rebuilds itself (_notification).


func _finish_setup() -> void:
	Settings.language = Lang.current           # Also when the suggested language was simply left as it is.
	Settings.setup_done = true
	Settings.save_all()
	Settings.apply_display()
	Log.info("menu", "First start: language=%s resolution=%s fullscreen=%s" % [Settings.language, Settings.resolution, Settings.fullscreen])
	_mode = ""
	_show()


func _page_settings() -> void:
	var row := HBoxContainer.new()
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	row.add_theme_constant_override("separation", 28)
	_page.add_child(row)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size.x = 620
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	row.add_child(scroll)
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", 14)
	scroll.add_child(box)
	_name_field(box)
	var pages := SettingsUI.build(box)
	pages.align_with(box)
	pages.tip.visible = get_viewport_rect().size.x < 1400
	for control: Control in box.find_children("*", "Control", true, false):
		if control is BaseButton or control is LineEdit or control is Slider:
			control.custom_minimum_size.y = 42
	var panel := PanelContainer.new()
	panel.name = "SettingsDetails"
	panel.visible = get_viewport_rect().size.x >= 1400
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	panel.add_theme_stylebox_override("panel", W.panel_style(C_PANEL, Color.TRANSPARENT))
	row.add_child(panel)
	var details := VBoxContainer.new()
	details.add_theme_constant_override("separation", 12)
	panel.add_child(details)
	details.add_child(W.section(Lang.t("How to adjust")))
	var instructions := W.dim(Settings.pad_hint(Lang.t("Up and down choose a setting, left and right change it. {accept} flips a switch or edits text.")))
	instructions.name = "AdjustInstructions"
	details.add_child(instructions)
	var tip := W.dim("")
	details.add_child(tip)
	for control: Control in box.find_children("*", "Control", true, false):
		if not control.tooltip_text.is_empty():
			control.focus_entered.connect(func() -> void: tip.text = control.tooltip_text)
			control.focus_exited.connect(func() -> void: tip.text = "")


func _page_practice() -> void:
	var list := VBoxContainer.new()
	list.custom_minimum_size.x = HOME_WIDTH
	list.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	list.add_theme_constant_override("separation", 12)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	_page.add_child(scroll)
	scroll.add_child(list)
	for p in MapList.PRACTICE:
		var button := W.big_button(Lang.t(p.name), Lang.t(p.desc), _practice.bind(p.scene))
		button.name = "Card_" + p.id
		var introduction := W.introduction(Lang.t(p.intro))
		introduction.name = "LevelIntro"
		# Same order as on the map page: title, story, then what it is for.
		button.get_child(0).add_child(introduction)
		button.get_child(0).move_child(introduction, 1)
		var gap := W.spacer(6)
		button.get_child(0).add_child(gap)
		button.get_child(0).move_child(gap, 2)
		W.ignore_mouse(button.get_child(0))
		list.add_child(button)


func _page_map() -> void:
	var row := HBoxContainer.new()
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	row.add_theme_constant_override("separation", 28)
	_page.add_child(row)
	var scroll := ScrollContainer.new()
	scroll.name = "MapScroll"
	scroll.custom_minimum_size.x = HOME_WIDTH
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	row.add_child(scroll)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 8)
	scroll.add_child(list)

	var panel := PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.add_theme_stylebox_override("panel", W.panel_style(C_PANEL, Color.TRANSPARENT))
	row.add_child(panel)
	var preview := VBoxContainer.new()
	preview.add_theme_constant_override("separation", 14)
	panel.add_child(preview)
	var shot := W.map_thumb("", Vector2.ZERO)
	shot.name = "MapPreview"
	shot.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	shot.size_flags_vertical = Control.SIZE_EXPAND_FILL
	preview.add_child(shot)
	var title := W.title("", false)
	preview.add_child(title)
	var introduction := W.introduction("")
	introduction.name = "MapIntro"
	preview.add_child(introduction)
	var description := W.dim("")
	description.name = "MapSummary"
	preview.add_child(description)
	var players := W.section("")
	preview.add_child(players)
	var show_map := func(m: Dictionary) -> void:
		shot.texture = load(W.THUMB % m.id) if ResourceLoader.exists(W.THUMB % m.id) else null
		title.text = Lang.t(m.name)
		introduction.text = Lang.t(m.intro)
		description.text = Lang.t(m.desc)
		players.text = Lang.t("Suggested players: %s") % m.get("players", "")
		panel.set_meta("map_id", m.id)

	var buttons: Array[Button] = []
	for m in MapList.LIST:
		var button := W.button(Lang.t(m.name), _pick.bind("map", m.id), Vector2(0, 54))
		button.name = "Card_" + m.id
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.add_theme_font_size_override("font_size", 22)
		button.set_meta("map_name", Lang.t(m.name))
		W.mark_choice(button, str(button.get_meta("map_name")), m.id == _v.map)
		button.pressed.connect(show_map.bind(m))
		button.focus_entered.connect(func() -> void:
			show_map.call(m)
			_next_btn.focus_neighbor_top = _next_btn.get_path_to(button))
		button.mouse_entered.connect(show_map.bind(m))
		button.gui_input.connect(_card_input)
		list.add_child(button)
		buttons.append(button)
		if m.id == _v.map:
			show_map.call(m)
			scroll.ensure_control_visible.call_deferred(button)
	panel.name = "MapDetails"
	for i in buttons.size():
		var button := buttons[i]
		button.focus_neighbor_top = button.get_path_to(buttons[maxi(i - 1, 0)])
		button.focus_neighbor_bottom = button.get_path_to(buttons[i + 1] if i + 1 < buttons.size() else _next_btn)
		button.focus_neighbor_right = button.get_path_to(_next_btn)


## Character page: name and choices on the left, rotating preview on the right.
func _page_character() -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 30)
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_page.add_child(row)
	var left := VBoxContainer.new()
	left.custom_minimum_size = Vector2(440, 0)
	left.add_theme_constant_override("separation", 12)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size.x = 456
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	row.add_child(scroll)
	scroll.add_child(left)
	_name_field(left)
	left.add_child(W.spacer(8))
	for c in CharacterModel.LIST:
		var b := W.big_button(Lang.t(c.name), Lang.t(c.desc), _pick.bind("character", c.id), c.id == _v.character)
		b.name = "Char_" + c.id
		b.custom_minimum_size.x = 440
		left.add_child(b)
	left.add_child(W.dim(Lang.t("Team colors are assigned automatically in team deathmatch") if _mode != "join" and _v.get("match_mode", "ffa") == "tdm" else Lang.t("The room assigns your character color")))
	row.add_child(CharacterPreview.new(_v.character))


## Confirmation: editable rules on the left, selected map and players on the right.
## Fields update _v immediately and persist on launch.
func _page_confirm() -> void:
	_next_btn.text = Lang.t("Open room ▶") if _mode == "host" else Lang.t("Start ▶")
	var scroll := ScrollContainer.new()
	scroll.name = "ConfirmScroll"
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	_page.add_child(scroll)
	var center := CenterContainer.new()
	center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	center.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.add_child(center)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 60)
	center.add_child(row)
	# Selected options are displayed beside the editable rules.
	var left := VBoxContainer.new()
	left.add_theme_constant_override("separation", 10)
	row.add_child(left)
	left.add_child(W.map_thumb(_v.map, Vector2(420, 236)))
	left.add_child(W.key_value(Lang.t("Map"), MapList.name_of(_v.map)))
	left.add_child(W.key_value(Lang.t("1P character") if _wants_split() else Lang.t("Character"), CharacterModel.name_of(_v.character)))
	left.add_child(W.key_value(Lang.t("1P name") if _wants_split() else Lang.t("Name"), _v.name))
	# Match rules.
	var right := VBoxContainer.new()
	right.add_theme_constant_override("separation", 12)
	right.custom_minimum_size = Vector2(440, 0)
	row.add_child(right)
	row.move_child(right, 0)
	if _mode == "host":
		_split_toggle(right)
	if _wants_split():
		_second_player_rows(right)
	right.add_child(W.section(Lang.t("Match rules")))
	_team_rules_row(right)
	_edit_row(right, Lang.t("Frag limit"), "fraglimit", 5.0)
	_edit_row(right, Lang.t("Time limit (min)"), "timelimit", 5.0)
	right.add_child(W.dim(Lang.t("Set both to 0 for free play (no warmup or match phases)")))
	_movement_row(right)
	right.add_child(W.section(Lang.t("Computer players")))
	if _mode == "bot":
		_spin_row(right, Lang.t("Number of bots"), "bot_count", 1, 7)
	elif _mode == "split":
		_spin_row(right, Lang.t("Number of bots"), "split_bots", 0, 6)     # Two of the eight slots are the local players.
	else:
		_spin_row(right, Lang.t("Number of bots"), "host_bots", 0, 6 if _wants_split() else 7)
		right.add_child(W.dim(Lang.t("Bots leave when people join")))
	_spin_row(right, Lang.t("Skill (1-5)"), "bot_skill", 1, 5)
	if _mode == "host":
		right.add_child(W.section(Lang.t("Connection")))
		_edit_row(right, "Port", "port", 1.0)
		right.add_child(W.dim(Lang.t("Others on the LAN see this room under \"Join a room\"")))
	W.align_labels(left)
	W.align_labels(right)
	for control: Control in right.find_children("*", "Control", true, false):
		if control is BaseButton or control is LineEdit:
			control.custom_minimum_size.y = 38


## Movement mode for everyone in the room; F1 only switches it in practice.
func _movement_row(box: VBoxContainer) -> void:
	var row := HBoxContainer.new()
	var l := Label.new()
	l.text = Lang.t("Movement mode")
	l.custom_minimum_size = Vector2(160, 0)
	row.add_child(l)
	var opt := Stepper.new()
	opt.name = "MoveMode"
	opt.add_item(Lang.t("VQ3 (original)"))
	opt.add_item(Lang.t("CPM (air control)"))
	opt.selected = 1 if bool(_v.cpm) else 0
	opt.item_selected.connect(func(i: int) -> void: _v.cpm = i == 1)
	row.add_child(opt)
	box.add_child(row)


## The dedicated local split mode remains; LAN host/join can opt into the same two seats.
func _wants_split() -> bool:
	return _mode == "split" or (_mode in ["host", "join"] and bool(_v.get("lan_split", false)))


func _split_toggle(box: VBoxContainer) -> void:
	var toggle := W.check_box(Lang.t("Two players here"), bool(_v.get("lan_split", false)))
	toggle.name = "LanSplit"
	toggle.toggled.connect(func(enabled: bool) -> void:
		_v.lan_split = enabled
		_status.text = ""
		_show())
	box.add_child(toggle)


## Split-screen 2P name and character.
func _second_player_rows(box: VBoxContainer) -> void:
	box.add_child(W.section(Lang.t("Player 2")))
	_edit_row(box, Lang.t("2P name"), "name2")
	var row := HBoxContainer.new()
	var l := Label.new()
	l.text = Lang.t("2P character")
	l.custom_minimum_size = Vector2(160, 0)
	row.add_child(l)
	var opt := Stepper.new()
	opt.name = "Character2"
	var pick := 0
	for i in CharacterModel.LIST.size():
		opt.add_item(Lang.t(CharacterModel.LIST[i].name))
		if CharacterModel.LIST[i].id == _v.character2:
			pick = i
		elif _v.character2 == "" and CharacterModel.LIST[i].id != _v.character and pick == 0:
			pick = i                     # Choose a different character from 1P if unset.
	opt.selected = pick
	_v.character2 = CharacterModel.LIST[pick].id
	opt.item_selected.connect(func(i: int) -> void: _v.character2 = CharacterModel.LIST[i].id)
	row.add_child(opt)
	box.add_child(row)


func _on_pad_changed(_device: int, connected: bool) -> void:
	_update_pad_hints()
	if connected:
		_focus_for_pad.call_deferred()
	if _wants_split():
		_refresh_split(PadInput.assign_split())


func _interface_changed() -> void:
	_update_pad_hints()
	var details := find_child("SettingsDetails", true, false) as Control
	if details:
		details.visible = get_viewport_rect().size.x >= 1400
		var pages := find_child("SettingsPages", true, false) as SettingsUI
		if pages:
			pages.tip.visible = not details.visible
		var instructions := details.find_child("AdjustInstructions", true, false) as Label
		instructions.text = Settings.pad_hint(Lang.t("Up and down choose a setting, left and right change it. {accept} flips a switch or edits text."))


func _update_pad_hints() -> void:
	if not is_instance_valid(_pad_hint_panel):
		return
	_pad_hint_panel.visible = not Input.get_connected_joypads().is_empty()
	var labels := [Lang.t("D-pad: Select"), Settings.pad_hint(Lang.t("{accept}: OK"))]
	if page() in ["settings", "setup", "confirm"]:
		labels.insert(1, Lang.t("Left/Right: Change"))
	if _back_btn.visible:
		labels.append(Settings.pad_hint(Lang.t("{cancel}: Back")))
	if _next_btn.visible:
		labels.append(Settings.pad_label_of(Settings.PAD_FIXED) + " " + _next_btn.text)
	_pad_hints.text = "     ".join(labels)


## Show device ownership from the first step. Only launching needs a controller for 2P.
func _refresh_split(pads: Array[int]) -> void:
	_split_pads = pads
	var ready_to_play := pads[1] != PadInput.NONE
	_next_btn.disabled = page() == "confirm" and not ready_to_play
	_status.add_theme_color_override("font_color", C_ACCENT if ready_to_play else C_WARNING)
	if not ready_to_play:
		_status.text = Lang.t("Connect at least one controller to start. 1P can use keyboard and mouse, 2P uses the controller.")
	elif pads[0] == PadInput.NONE:
		_status.text = Lang.t("1P: keyboard and mouse      2P: %s") % PadInput.pad_name(pads[1]).left(24)
	else:
		_status.text = Lang.t("1P: first controller (%s)      2P: second controller (%s)") % [
				PadInput.pad_name(pads[0]).left(24), PadInput.pad_name(pads[1]).left(24)]


## Keep discovery active while the optional character picker is open.
func _page_rooms() -> void:
	_split_toggle(_page)
	if _wants_split():
		_second_player_rows(_page)
	if not _discovery:
		_discovery = LanDiscovery.listener()
		add_child(_discovery)
	var rooms := RoomList.new()
	rooms.setup(_v, _discovery)
	rooms.join_requested.connect(_join)
	rooms.identity_requested.connect(next)
	rooms.problem.connect(func(message: String) -> void: _status.text = message)
	W.align_labels(_page)
	_page.add_child(rooms)
	if not _join_retry.is_empty():
		var retry := W.button(Lang.t("Retry connection: %s:%s") % [_join_retry.ip, _join_retry.port],
				_join.bind(str(_join_retry.ip), int(_join_retry.port)))
		retry.name = "RetryJoin"
		retry.clip_text = true
		retry.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		_page.add_child(retry)


## Select and redraw cards; a double click also advances.
func _pick(key: String, id: String) -> void:
	_v[key] = id
	if key == "map":
		var list := _page.find_child("MapScroll", true, false)
		for button: Button in list.find_children("Card_*", "Button", true, false):
			W.mark_choice(button, str(button.get_meta("map_name")), button.name == "Card_" + id)
		return
	_show()


# ---------------------------------------------------------------- Fields


func _card_input(ev: InputEvent) -> void:
	if ev is InputEventMouseButton and ev.button_index == MOUSE_BUTTON_LEFT and ev.double_click and _next_btn.visible:
		next.call_deferred()


## Name edits update _v; persist on navigation or launch.
func _name_field(box: VBoxContainer) -> void:
	var row := HBoxContainer.new()
	var l := Label.new()
	l.text = Lang.t("Name")
	l.custom_minimum_size = Vector2(100, 0)
	row.add_child(l)
	var e := LineEdit.new()
	e.name = "NameEdit"
	W.style_field(e)
	e.custom_minimum_size.y = 40
	e.text = _v.name
	e.max_length = 16
	e.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	e.text_changed.connect(func(t: String) -> void: _v.name = t)
	row.add_child(e)
	box.add_child(row)


## Label/text field row updating _v[key]. increment: gives a number arrows that change it by this much.
func _edit_row(box: VBoxContainer, label: String, key: String, increment := 0.0) -> void:
	var row := HBoxContainer.new()
	var l := Label.new()
	l.text = label
	l.custom_minimum_size = Vector2(160, 0)
	row.add_child(l)
	var e: LineEdit = NumberField.new() if increment > 0.0 else LineEdit.new()
	e.name = "Edit_" + key
	if increment > 0.0:
		e.increment = increment
	else:
		W.style_field(e)
		e.max_length = 16
		e.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	e.text = str(_v[key])
	e.text_changed.connect(func(t: String) -> void:
		_v[key] = t
		if _validation_field == key:
			_status.text = ""
			_validation_field = ""
		e.remove_theme_color_override("font_color")
		e.tooltip_text = "")
	row.add_child(e)
	box.add_child(row)


## Label/number row from lo to hi, updating _v[key].
func _spin_row(box: VBoxContainer, label: String, key: String, lo: int, hi: int) -> void:
	var row := HBoxContainer.new()
	var l := Label.new()
	l.text = label
	l.custom_minimum_size = Vector2(160, 0)
	row.add_child(l)
	var opt := Stepper.new()
	opt.name = "Step_" + key
	opt.wrap = false
	for i in range(lo, hi + 1):
		opt.add_item(str(i))
	_v[key] = clampi(int(_v[key]), lo, hi)
	opt.selected = _v[key] - lo
	opt.item_selected.connect(func(i: int) -> void: _v[key] = lo + i)
	row.add_child(opt)
	box.add_child(row)


## Select the scoring mode independently of local/LAN transport and split-screen seats.
func _team_rules_row(box: VBoxContainer) -> void:
	var row := HBoxContainer.new()
	var l := Label.new()
	l.text = Lang.t("Game mode")
	l.custom_minimum_size = Vector2(160, 0)
	row.add_child(l)
	var opt := Stepper.new()
	opt.name = "MatchMode"
	opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	opt.add_item(Lang.t("Deathmatch"))
	opt.add_item(Lang.t("Team deathmatch"))
	opt.selected = 1 if _v.get("match_mode", "ffa") == "tdm" else 0
	row.add_child(opt)
	box.add_child(row)
	var friendly := W.check_box(Lang.t("Friendly fire"), bool(_v.get("friendly_fire", false)))
	friendly.name = "FriendlyFire"
	friendly.visible = opt.selected == 1
	friendly.toggled.connect(func(enabled: bool) -> void: _v.friendly_fire = enabled)
	box.add_child(friendly)
	var hint := W.dim(Lang.t("Teams are assigned automatically. Team kills and suicides cost one team point."))
	hint.visible = opt.selected == 1
	opt.tooltip_text = hint.text
	friendly.tooltip_text = hint.text
	hint.free()
	opt.item_selected.connect(func(i: int) -> void:
		_v.match_mode = "tdm" if i == 1 else "ffa"
		friendly.visible = i == 1)
