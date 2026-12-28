extends Control
## Step-based main menu; Back or Esc returns from every page.
##   Practice: choose an arena and start immediately.
##   Bots: quick start with saved options, or map -> character -> rules/bots confirmation -> start.
##   Split: map -> character -> rules/bots/2P confirmation -> start with two local players.
##   Host: map -> character -> rules/bots/port confirmation -> host.
##   Join: LAN list or manual IP, with an optional character picker.
##
## Dedicated server: godot --headless -- --server [--port 27960] [--fraglimit 20] [--timelimit 10] [--name NAME]
##   [--bots 3] [--botskill 1-5] [--map ID from maps/map_list.gd]
##   timelimit is in minutes; both limits zero select free play without match phases.

const THUMB := "res://ui/thumbs/%s.png"

const MenuValues := preload("res://ui/menu_values.gd")
const MenuBackground := preload("res://ui/menu_background.gd")
const CharacterPreview := preload("res://ui/character_preview.gd")
const PadInput := preload("res://core/pad_input.gd")
const MatchFlow := preload("res://net/match_flow.gd")
const W := preload("res://ui/menu_widgets.gd")
const RoomList := preload("res://ui/room_list.gd")
const MatchLauncher := preload("res://ui/match_launcher.gd")

const MODES := [
	{"id": "bot", "name": "和 Bot 對戰", "desc": "自訂關卡、角色、比賽規則和 Bot 難度"},
	{"id": "split", "name": "雙人分割畫面", "desc": "在這台電腦一起玩，至少需要一支手把"},
	{"id": "host", "name": "開房間", "desc": "開區網房間給朋友加入，可用 Bot 補人數"},
	{"id": "join", "name": "加入房間", "desc": "搜尋區網房間，或手動輸入 IP"},
	{"id": "practice", "name": "練習", "desc": "到訓練場練移動，或到靶場試武器"},
]
## Page sequence for each mode.
const FLOWS := {
	"practice": ["practice"],
	"bot": ["map", "character", "confirm"],
	"split": ["map", "character", "confirm"],
	"host": ["map", "character", "confirm"],
	"join": ["rooms", "character"],
}
const STEP_NAMES := {"practice": "選擇練習", "map": "選擇關卡", "character": "選擇角色",
		"confirm": "確認", "rooms": "選擇房間"}

const C_DIM := W.C_DIM
const C_ACCENT := W.C_ACCENT
const C_PANEL := W.C_PANEL
const C_SELECTED := W.C_SELECTED
const C_WARNING := W.C_WARNING

const HOME_WIDTH := 440

var _v := {}                       # Selected values persisted in settings.
var _mode := ""                    # "" is home; "settings" is the settings page.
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
	_build_frame()
	Input.joy_connection_changed.connect(_on_pad_changed)
	_show()
	if get_tree().has_meta("menu_message"):
		_status.text = get_tree().get_meta("menu_message")
		get_tree().remove_meta("menu_message")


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
	for key in ["name", "map"]:
		var n := args.find("--" + key)
		if n >= 0 and n + 1 < args.size():
			rules[key] = args[n + 1]
	rules["cpm"] = args.has("--cpm")
	return rules


# ---------------------------------------------------------------- Navigation

## Current page name; "" means home.
func page() -> String:
	if _mode == "" or _mode == "settings":
		return _mode
	return FLOWS[_mode][_step]


func choose_mode(mode: String) -> void:
	Log.info("menu", "Mode selected: mode=%s" % mode)
	_mode = mode
	_step = 0
	_status.text = ""
	_show()


func back() -> void:
	if _mode == "":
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
	var first: Control
	var selected: Control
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
			"cpm": bool(_v.cpm)}
	if _wants_split():
		r["split"] = true
		r["guest_name"] = str(_v.name2).strip_edges() if not str(_v.name2).strip_edges().is_empty() else "玩家 2"
		r["guest_character"] = _v.character2
		r["pads"] = _split_pads
	return r


func _host() -> void:
	var rules := _rules()
	rules["bots"] = mini(int(_v.host_bots), 6 if _wants_split() else 7)
	_launcher().host(_port(), _v.name, rules)


func _quick_match() -> void:
	_mode = "bot"
	_save()
	_local_match()


## Bot and split-screen matches host locally and remain joinable over LAN.
func _local_match() -> void:
	var rules := _rules()
	rules["bots"] = int(_v.split_bots if _mode == "split" else _v.bot_count)
	rules["name"] = ("%s 的雙人對戰" if _mode == "split" else "%s 的 Bot 對戰") % str(_v.name).strip_edges()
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
	_back_btn = _button("返回", back, Vector2(160, 46))
	foot.add_child(_back_btn)
	_status = Label.new()
	_status.add_theme_color_override("font_color", C_WARNING)
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	foot.add_child(_status)
	_next_btn = _primary_button("下一步", next, Vector2(200, 46))
	foot.add_child(_next_btn)
	_pad_hint_panel = PanelContainer.new()
	_pad_hint_panel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var hint_style := _panel_style(Color(0.06, 0.08, 0.11, 0.94), Color.TRANSPARENT)
	hint_style.set_content_margin_all(6)
	_pad_hint_panel.add_theme_stylebox_override("panel", hint_style)
	outer.add_child(_pad_hint_panel)
	_pad_hints = Label.new()
	_pad_hints.add_theme_font_size_override("font_size", 20)
	_pad_hints.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_pad_hint_panel.add_child(_pad_hints)


## Rebuild the current page.
func _show() -> void:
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
	_back_btn.visible = p != ""
	_next_btn.visible = p in ["map", "character", "confirm"]
	_next_btn.disabled = false
	_next_btn.focus_neighbor_top = NodePath()
	_next_btn.focus_neighbor_left = NodePath()
	_next_btn.text = "回到房間清單" if _mode == "join" else "下一步"
	_header.visible = p != ""
	_background.show_page(p == "", _v.character)
	_header.text = ""
	_status.add_theme_color_override("font_color", C_WARNING)
	if p == "settings":
		_header.text = "設定"
	elif p != "":
		var flow: Array = FLOWS[_mode]
		var mode_name: String = MODES.filter(func(m): return m.id == _mode)[0].name
		_header.text = "%s　›　%s" % [mode_name, STEP_NAMES[p]] + \
				("　(%d/%d)" % [_step + 1, flow.size()] if flow.size() > 1 and _mode != "join" else "")
	match p:
		"": _page_main()
		"settings": _page_settings()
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
	row.add_child(column)
	var title := Label.new()
	title.text = "aho qk"
	title.add_theme_font_size_override("font_size", 76)
	column.add_child(title)
	column.add_child(_section("區網個人死鬥"))
	column.add_child(_spacer(12))
	var play := _primary_button("快速開打 ▶", _quick_match, Vector2(0, 66))
	play.name = "QuickPlay"
	play.tooltip_text = "用目前的設定和 Bot 對戰，區網上的朋友也能加入"
	column.add_child(play)
	var rules := _rules()
	var summary := _dim("%s · %d 名 Bot · 難度 %d · %s" % [MapList.name_of(_v.map), _v.bot_count, rules.botskill,
			MatchFlow.format_rules(rules.fraglimit, rules.timelimit, rules.cpm)])
	summary.name = "QuickSummary"
	column.add_child(summary)
	column.add_child(_spacer(8))
	for m in MODES:
		var b := _button(m.name, choose_mode.bind(m.id), Vector2(0, 54))
		b.name = "Mode_" + m.id
		b.tooltip_text = m.desc
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.add_theme_font_size_override("font_size", 22)
		_style_button(b, false)
		column.add_child(b)
	column.add_child(_spacer(8))
	var settings := _button("設定", choose_mode.bind("settings"), Vector2(0, 48))
	settings.name = "Mode_settings"
	var quit := _button("離開", get_tree().quit, Vector2(0, 48))
	quit.name = "Quit"
	for button in [settings, quit]:
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.add_theme_font_size_override("font_size", 22)
		_style_button(button, false)
		column.add_child(button)
	# Who is standing in the background.
	var who := VBoxContainer.new()
	who.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	who.alignment = BoxContainer.ALIGNMENT_END
	row.add_child(who)
	for l: Label in [_title(_v.name, false), _section(CharacterModel.name_of(_v.character))]:
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		who.add_child(l)


func _page_settings() -> void:
	var row := HBoxContainer.new()
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	row.add_theme_constant_override("separation", 28)
	_page.add_child(row)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size.x = 620
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	row.add_child(scroll)
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", 14)
	scroll.add_child(box)
	_name_field(box)
	SettingsUI.build(box)
	for control: Control in box.find_children("*", "Control", true, false):
		if control is BaseButton or control is LineEdit or control is Slider:
			control.custom_minimum_size.y = 42
	var panel := PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	panel.add_theme_stylebox_override("panel", _panel_style(C_PANEL, Color.TRANSPARENT))
	row.add_child(panel)
	var details := VBoxContainer.new()
	details.add_theme_constant_override("separation", 12)
	panel.add_child(details)
	details.add_child(_section("調整方式"))
	details.add_child(_dim("上下選擇設定，左右調整滑桿。按 A 開啟清單、切換開關或輸入文字。"))
	var tip := _dim("")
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
	_page.add_child(list)
	for p in MapList.PRACTICE:
		var button := _big_button(p.name, p.desc, _practice.bind(p.scene))
		button.name = "Card_" + p.id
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
	panel.add_theme_stylebox_override("panel", _panel_style(C_PANEL, Color.TRANSPARENT))
	row.add_child(panel)
	var preview := VBoxContainer.new()
	preview.add_theme_constant_override("separation", 14)
	panel.add_child(preview)
	var shot := _thumb("", Vector2.ZERO)
	shot.name = "MapPreview"
	shot.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	shot.size_flags_vertical = Control.SIZE_EXPAND_FILL
	preview.add_child(shot)
	var title := _title("", false)
	preview.add_child(title)
	var description := _dim("")
	preview.add_child(description)
	var players := _section("")
	preview.add_child(players)
	var show_map := func(m: Dictionary) -> void:
		shot.texture = load(THUMB % m.id) if ResourceLoader.exists(THUMB % m.id) else null
		title.text = m.name
		description.text = m.desc
		players.text = "建議玩家數  " + str(m.get("players", ""))
		panel.set_meta("map_id", m.id)

	var buttons: Array[Button] = []
	for m in MapList.LIST:
		var button := _button(m.name, _pick.bind("map", m.id), Vector2(0, 54))
		button.name = "Card_" + m.id
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.add_theme_font_size_override("font_size", 22)
		button.set_meta("map_name", m.name)
		_mark_map(button, m.id == _v.map)
		button.pressed.connect(show_map.bind(m))
		button.focus_entered.connect(func() -> void:
			show_map.call(m)
			_next_btn.focus_neighbor_top = _next_btn.get_path_to(button)
			_next_btn.focus_neighbor_left = _next_btn.get_path_to(button))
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
	row.add_child(left)
	_name_field(left)
	left.add_child(_spacer(8))
	for c in CharacterModel.LIST:
		var b := _big_button(c.name, c.desc, _pick.bind("character", c.id), c.id == _v.character)
		b.name = "Char_" + c.id
		b.custom_minimum_size = Vector2(440, 76)
		left.add_child(b)
	left.add_child(_dim("遊戲裡的顏色由房間分配 (每個玩家不同)"))
	row.add_child(CharacterPreview.new(_v.character))


## Confirmation: editable rules on the left, selected map and players on the right.
## Fields update _v immediately and persist on launch.
func _page_confirm() -> void:
	_next_btn.text = "開房 ▶" if _mode == "host" else "開始 ▶"
	var center := CenterContainer.new()
	center.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_page.add_child(center)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 60)
	center.add_child(row)
	# Selected options are displayed beside the editable rules.
	var left := VBoxContainer.new()
	left.add_theme_constant_override("separation", 10)
	row.add_child(left)
	left.add_child(_thumb(_v.map, Vector2(420, 236)))
	left.add_child(_kv("關卡", MapList.name_of(_v.map)))
	left.add_child(_kv("1P 角色" if _wants_split() else "角色", CharacterModel.name_of(_v.character)))
	left.add_child(_kv("1P 名字" if _wants_split() else "名字", _v.name))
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
	right.add_child(_section("比賽規則"))
	_edit_row(right, "殺數上限", "fraglimit")
	_edit_row(right, "時間（分鐘）", "timelimit")
	right.add_child(_dim("兩個都填 0 = 自由模式（沒有熱身和比賽流程）"))
	_movement_row(right)
	right.add_child(_section("電腦玩家"))
	if _mode == "bot":
		_spin_row(right, "Bot 數量", "bot_count", 1, 7)
	elif _mode == "split":
		_spin_row(right, "Bot 數量", "split_bots", 0, 6)     # Two of the eight slots are the local players.
	else:
		_spin_row(right, "Bot 數量", "host_bots", 0, 6 if _wants_split() else 7)
		right.add_child(_dim("真人加入時 bot 會讓位"))
	_spin_row(right, "難度 (1~5)", "bot_skill", 1, 5)
	if _mode == "host":
		right.add_child(_section("連線"))
		_edit_row(right, "Port", "port")
		right.add_child(_dim("房間會出現在區網上別人的「加入房間」清單"))


## Movement mode for everyone in the room; F1 only switches it in practice.
func _movement_row(box: VBoxContainer) -> void:
	var row := HBoxContainer.new()
	var l := Label.new()
	l.text = "移動模式"
	l.custom_minimum_size = Vector2(160, 0)
	row.add_child(l)
	var opt := OptionButton.new()
	opt.name = "MoveMode"
	opt.custom_minimum_size = Vector2(200, 0)
	opt.add_item("VQ3（原版）")
	opt.add_item("CPM（空中可轉向）")
	opt.selected = 1 if bool(_v.cpm) else 0
	opt.item_selected.connect(func(i: int) -> void: _v.cpm = i == 1)
	row.add_child(opt)
	box.add_child(row)


## The dedicated local split mode remains; LAN host/join can opt into the same two seats.
func _wants_split() -> bool:
	return _mode == "split" or (_mode in ["host", "join"] and bool(_v.get("lan_split", false)))


func _split_toggle(box: VBoxContainer) -> void:
	var toggle := CheckButton.new()
	toggle.name = "LanSplit"
	toggle.text = "這台兩人"
	toggle.button_pressed = bool(_v.get("lan_split", false))
	toggle.toggled.connect(func(enabled: bool) -> void:
		_v.lan_split = enabled
		_status.text = ""
		_show())
	box.add_child(toggle)


## Split-screen 2P name and character.
func _second_player_rows(box: VBoxContainer) -> void:
	box.add_child(_section("玩家 2"))
	_edit_row(box, "2P 名字", "name2")
	var row := HBoxContainer.new()
	var l := Label.new()
	l.text = "2P 角色"
	l.custom_minimum_size = Vector2(160, 0)
	row.add_child(l)
	var opt := OptionButton.new()
	opt.name = "Character2"
	opt.custom_minimum_size = Vector2(200, 0)
	var pick := 0
	for i in CharacterModel.LIST.size():
		opt.add_item(CharacterModel.LIST[i].name)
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


func _update_pad_hints() -> void:
	_pad_hint_panel.visible = not Input.get_connected_joypads().is_empty()
	var labels := ["方向鍵 選擇", "A 確定"]
	if _back_btn.visible:
		labels.append("B 返回")
	if _next_btn.visible:
		labels.append("Start " + _next_btn.text)
	_pad_hints.text = "     ".join(labels)


## Show device ownership from the first step. Only launching needs a controller for 2P.
func _refresh_split(pads: Array[int]) -> void:
	_split_pads = pads
	var ready_to_play := pads[1] != PadInput.NONE
	_next_btn.disabled = page() == "confirm" and not ready_to_play
	_status.add_theme_color_override("font_color", C_ACCENT if ready_to_play else C_WARNING)
	if not ready_to_play:
		_status.text = "請接上至少一支手把才能開始。1P 可用鍵盤滑鼠，2P 用手把。"
	elif pads[0] == PadInput.NONE:
		_status.text = "1P　鍵盤滑鼠　　　2P　%s" % PadInput.pad_name(pads[1]).left(24)
	else:
		_status.text = "1P　第一支手把（%s）　　　2P　第二支手把（%s）" % [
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
	_page.add_child(rooms)


## Select and redraw cards; a double click also advances.
func _pick(key: String, id: String) -> void:
	_v[key] = id
	if key == "map":
		var list := _page.find_child("MapScroll", true, false)
		for button: Button in list.find_children("Card_*", "Button", true, false):
			_mark_map(button, button.name == "Card_" + id)
		return
	_show()


# ---------------------------------------------------------------- Widgets

## Keep the confirmed map legible even while another row is focused for preview.
func _mark_map(button: Button, selected: bool) -> void:
	button.text = str(button.get_meta("map_name")) + ("   已選" if selected else "")
	_style_button(button, selected)


func _card_input(ev: InputEvent) -> void:
	if ev is InputEventMouseButton and ev.button_index == MOUSE_BUTTON_LEFT and ev.double_click and _next_btn.visible:
		next.call_deferred()


## Large title/description button; selected characters get an orange border and check mark.
func _big_button(title: String, desc: String, cb: Callable, selected := false) -> Button:
	var b := Button.new()
	b.custom_minimum_size = Vector2(560, 76)
	_style_button(b, selected)
	b.pressed.connect(cb)
	var box := VBoxContainer.new()
	box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	box.offset_left = 20
	box.offset_right = -20
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation", 2)
	b.add_child(box)
	box.add_child(_title(title, selected))
	box.add_child(_dim(desc))
	_ignore_mouse(box)
	return b


func _style_button(b: Button, selected: bool) -> void:
	W.style_button(b, selected)


func _title(text: String, selected: bool) -> Label:
	return W.title(text, selected)


func _ignore_mouse(n: Node) -> void:
	W.ignore_mouse(n)


func _thumb(id: String, size: Vector2) -> TextureRect:
	var tr := TextureRect.new()
	tr.custom_minimum_size = size
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	if ResourceLoader.exists(THUMB % id):
		tr.texture = load(THUMB % id)
	return tr


func _panel_style(bg: Color, border: Color) -> StyleBoxFlat:
	return W.panel_style(bg, border)


## Name edits update _v; persist on navigation or launch.
func _name_field(box: VBoxContainer) -> void:
	var row := HBoxContainer.new()
	var l := Label.new()
	l.text = "名字"
	l.custom_minimum_size = Vector2(100, 0)
	row.add_child(l)
	var e := LineEdit.new()
	e.name = "NameEdit"
	e.text = _v.name
	e.max_length = 16
	e.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	e.text_changed.connect(func(t: String) -> void: _v.name = t)
	row.add_child(e)
	box.add_child(row)


## Label/text field row updating _v[key].
func _edit_row(box: VBoxContainer, label: String, key: String) -> void:
	var row := HBoxContainer.new()
	var l := Label.new()
	l.text = label
	l.custom_minimum_size = Vector2(160, 0)
	row.add_child(l)
	var e := LineEdit.new()
	e.name = "Edit_" + key
	if key == "name2":
		e.max_length = 16
		e.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	e.text = str(_v[key])
	e.custom_minimum_size = Vector2(120, 0)
	e.text_changed.connect(func(t: String) -> void: _v[key] = t)
	row.add_child(e)
	box.add_child(row)


## Label/numeric field row bounded by lo/hi and updating _v[key].
func _spin_row(box: VBoxContainer, label: String, key: String, lo: int, hi: int) -> void:
	var row := HBoxContainer.new()
	var l := Label.new()
	l.text = label
	l.custom_minimum_size = Vector2(160, 0)
	row.add_child(l)
	var sp := SpinBox.new()
	sp.name = "Spin_" + key
	sp.min_value = lo
	sp.max_value = hi
	sp.value = clampi(int(_v[key]), lo, hi)
	_v[key] = int(sp.value)
	sp.custom_minimum_size = Vector2(120, 0)
	sp.value_changed.connect(func(v: float) -> void: _v[key] = int(v))
	row.add_child(sp)
	box.add_child(row)


func _kv(k: String, v: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	var a := _dim(k)
	a.custom_minimum_size = Vector2(80, 0)
	row.add_child(a)
	var b := Label.new()
	b.text = v
	b.add_theme_font_size_override("font_size", 20)
	row.add_child(b)
	return row


func _section(text: String) -> Label:
	return W.section(text)


func _dim(text: String) -> Label:
	return W.dim(text)


func _spacer(h: float) -> Control:
	return W.spacer(h)


func _button(text: String, cb: Callable, size := Vector2(0, 40)) -> Button:
	return W.button(text, cb, size)


func _primary_button(text: String, cb: Callable, size: Vector2) -> Button:
	return W.primary_button(text, cb, size)
