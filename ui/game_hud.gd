extends Control
## Quake Live-style HUD: prioritize numbers, state colors, and important information near lower center.
##   Lower center: large health, armor, and ammo values with threshold colors.
##   Bottom: eight weapon slots; outline current, red for empty, dim for unowned.
##   Center: hit-confirming crosshair, damage direction, and speed below the trainer bar.
##   Lower left: pickups; above vitals: mode hints; H opens control help.
##   Red screen edges indicate low health and flash on damage.

const W := preload("res://ui/menu_widgets.gd")
const COL_WHITE := Color(1, 1, 1)
const COL_RED := W.C_DANGER
const COL_YELLOW := W.C_HIGHLIGHT
const COL_STACKED := W.C_STACKED
const COL_DIM := W.C_DIM
const SLOT := Vector2(58, 56)
const ItemModels := preload("res://items/item_models.gd")
const WEAPON_ICONS := preload("res://ui/weapon_icons.png")
const ICON_SIZE := Vector2(48, 20)
const HELP_FONT_SIZE := 19

var player: CharacterBody3D
var weapons: Node
var _using_pad := false
var _last_pad_device := -1

var show_help := false
var _font: Font
var _bold: FontVariation
var _pickups: Array = []           # [text, color, remaining seconds].
var _toast := ""
var _toast_time := 0.0
var _hint_time := 6.0              # Show the H help hint at startup.
var _damage_dirs: Array = []       # [world direction toward the attacker, remaining seconds].
var _pain := 0.0
var _last_health := -1.0
var _vignette: ColorRect
var _powerup_secs := {}            # Powerup ID -> last whole second shown, for the running-out sound.


func _ready() -> void:
	_using_pad = not player.keyboard
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_font = get_theme_default_font()
	_bold = FontVariation.new()
	_bold.base_font = _font
	_bold.variation_embolden = 0.9

	_vignette = ColorRect.new()
	_vignette.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sh := Shader.new()
	sh.code = """
shader_type canvas_item;
uniform float strength = 0.0;
void fragment() {
	vec2 uv = (UV - 0.5) * vec2(1.0, 0.8);
	float d = length(uv);
	COLOR = vec4(0.75, 0.04, 0.03, smoothstep(0.28, 0.72, d) * strength);
}
"""
	var mat := ShaderMaterial.new()
	mat.shader = sh
	_vignette.material = mat
	add_child(_vignette)


## Track each seat's active input without accepting another seat's controller events.
func _input(event: InputEvent) -> void:
	if event is InputEventJoypadButton or event is InputEventJoypadMotion:
		if player.pad == null or (player.pad.device != -1 and player.pad.device != event.device):
			return
		if (event is InputEventJoypadButton and event.pressed) or (event is InputEventJoypadMotion and absf(event.axis_value) > 0.5):
			_using_pad = true
			_last_pad_device = event.device
	elif player.keyboard and (event is InputEventKey or event is InputEventMouseButton or
			(event is InputEventMouseMotion and event.relative.length_squared() > 0.0)):
		_using_pad = false


## Share the binding labels with help, using compact text only where the weapon slot is narrow.
func weapon_binding_hint(index: int) -> String:
	var action := "weapon_%d" % (index + 1)
	var codes := Settings.pad_binding_of(action) if _using_pad else Settings.binding_of(action)
	if codes.is_empty():
		return "—"
	var label := Settings.pad_label_of(codes[0], _last_pad_device if _last_pad_device >= 0 else player.pad.device) if _using_pad else Settings.label_of(codes[0])
	if not _using_pad:
		match codes[0]:
			"m:1": return Lang.t("Mouse L")
			"m:2": return Lang.t("Mouse R")
			"m:3": return Lang.t("Mouse M")
			"m:8": return Lang.t("Side 1")
			"m:9": return Lang.t("Side 2")
	return label


# ---------------------------------------------------------------- Public feedback API

## Show up to four pickup lines at lower left, expiring after 2.5 s.
func pickup(text: String, color: Color) -> void:
	_pickups.append([text, color, 2.5])
	while _pickups.size() > 4:
		_pickups.pop_front()


## Brief centered notification, e.g. a display-mode change.
func toast(text: String) -> void:
	_toast = text
	_toast_time = 1.6


## Damage direction points from the attacker toward this player.
func damage_from(dir: Vector3) -> void:
	if dir.length_squared() > 1e-6:
		_damage_dirs.append([-dir.normalized(), 1.0])


# ---------------------------------------------------------------- Per-frame updates

func _process(delta: float) -> void:
	_hint_time = maxf(_hint_time - delta, 0.0)
	_toast_time = maxf(_toast_time - delta, 0.0)
	for p in _pickups:
		p[2] -= delta
	_pickups = _pickups.filter(func(p): return p[2] > 0.0)
	for d in _damage_dirs:
		d[1] -= delta
	_damage_dirs = _damage_dirs.filter(func(d): return d[1] > 0.0)

	# Flash red on damage and pulse continuously at low health.
	var hp: float = player.health
	if _last_health >= 0.0 and hp < _last_health - 0.5 and not player.dead:
		_pain = clampf(_pain + (_last_health - hp) / 60.0, 0.0, 0.8)
	_last_health = hp
	_pain = maxf(_pain - delta * 1.5, 0.0)
	var low := 0.0
	if hp <= 30.0 and not player.dead:
		low = 0.45 + 0.15 * sin(Time.get_ticks_msec() / 1000.0 * 5.0)
	(_vignette.material as ShaderMaterial).set_shader_parameter("strength", maxf(low, _pain))
	_powerup_sounds()
	queue_redraw()


func _draw() -> void:
	var size_px := get_viewport_rect().size
	var cx := size_px.x * 0.5
	var cy := size_px.y * 0.5
	_draw_crosshair(Vector2(cx, cy))
	_draw_damage_dirs(Vector2(cx, cy))
	_draw_speed(cx, cy)
	if not player.dead:
		_draw_vitals(cx, size_px.y)
		_draw_weapon_bar(cx, size_px.y)
		_draw_powerups(size_px)
	_draw_pickups(size_px.y)
	if _toast_time > 0.0:
		var a := clampf(_toast_time * 2.0, 0.0, 1.0)
		_text_c(_toast, Vector2(cx, size_px.y - 160.0), Color(1, 1, 1, a), 22, _bold)
	if show_help:
		_draw_help(size_px)
	elif _hint_time > 0.0:
		var hint := startup_hint()
		_text(hint, Vector2(24, size_px.y - 24.0 - 150.0 - 110.0), Color(1, 1, 1, clampf(_hint_time, 0.0, 1.0) * 0.8), 16)


## The same device choice drives weapon hints and the help/menu prompt.
func startup_hint() -> String:
	if _using_pad:
		return Lang.t("[%s] Menu / Controls help") % Settings.pad_label_of(Settings.PAD_FIXED, _last_pad_device if _last_pad_device >= 0 else player.pad.device)
	var keys := Settings.binding_of("toggle_help")
	return Lang.t("[%s] Controls help   [Esc] Settings") % (Settings.label_of(keys[0]) if not keys.is_empty() else "—")


# ---------------------------------------------------------------- HUD regions

func _draw_crosshair(c: Vector2) -> void:
	var col := COL_RED if weapons and weapons.hit_flash() > 0.0 else COL_WHITE
	var shadow := Color(0, 0, 0, 0.6)
	for s in [[shadow, 4.0], [col, 2.0]]:
		draw_line(c + Vector2(0, -12), c + Vector2(0, -5), s[0], s[1])
		draw_line(c + Vector2(0, 5), c + Vector2(0, 12), s[0], s[1])
		draw_line(c + Vector2(-12, 0), c + Vector2(-5, 0), s[0], s[1])
		draw_line(c + Vector2(5, 0), c + Vector2(12, 0), s[0], s[1])


## Red arcs around the crosshair indicate the attacker; top means forward.
func _draw_damage_dirs(c: Vector2) -> void:
	var cam: Camera3D = player.camera
	for d in _damage_dirs:
		var local: Vector3 = cam.global_basis.inverse() * (d[0] as Vector3)
		var ang := atan2(local.x, -local.z)            # Zero means forward.
		var a := ang - PI / 2.0                        # Screen coordinates: -PI/2 points upward.
		var col := Color(1.0, 0.2, 0.15, clampf(d[1], 0.0, 1.0) * 0.9)
		draw_arc(c, 110.0, a - 0.35, a + 0.35, 16, col, 9.0, true)


func _draw_speed(cx: float, cy: float) -> void:
	var ups := Vector2(player.velocity.x, player.velocity.z).length() * 32.0
	var hud: Node = player.strafe_hud
	var full: bool = hud.visible and hud.mode == hud.Mode.FULL
	var y := cy + (168.0 if full else 72.0)      # Below the full trainer's turn-rate line.
	var num := "%d" % roundi(ups)
	var w := _bold.get_string_size(num, HORIZONTAL_ALIGNMENT_LEFT, -1, 22).x
	var unit_w := _font.get_string_size(" ups", HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x
	var x := cx - (w + unit_w) * 0.5
	_text(num, Vector2(x, y), COL_WHITE, 22, _bold)
	_text(" ups", Vector2(x + w, y), Color(0.87, 0.89, 0.92), 14)


## Quake Live colors: <=30 red, <=80 yellow, >100 pale blue, otherwise white.
func _health_color(v: float) -> Color:
	if v <= 30.0:
		return COL_RED
	if v <= 80.0:
		return COL_YELLOW
	if v > 100.0:
		return COL_STACKED
	return COL_WHITE


## Health, armor, ammo: three groups of icons and 56 px values.
func _draw_vitals(cx: float, h: float) -> void:
	var base_y := h - 82.0
	var groups := []
	var hp := maxi(ceili(player.health), 0)
	groups.append(["health", str(hp), _health_color(hp)])
	var ar := ceili(player.armor)
	groups.append(["armor", str(ar), COL_DIM if ar == 0 else (COL_STACKED if ar > 100 else COL_WHITE)])
	if weapons:
		var a: int = weapons.ammo[weapons.current]
		var wcol: Color = WeaponDefs.LIST[weapons.current].color
		if a >= 0:
			groups.append(["ammo", str(a), COL_RED if a == 0 else (COL_YELLOW if a <= 5 else COL_WHITE), wcol])
		else:
			groups.append(["ammo", "∞", COL_WHITE, wcol])
	var widths := []
	var total := 0.0
	for g in groups:
		var w: float = 40.0 + _bold.get_string_size(g[1], HORIZONTAL_ALIGNMENT_LEFT, -1, 56).x
		widths.append(w)
		total += w
	total += 56.0 * (groups.size() - 1)
	var x := cx - total * 0.5
	for i in groups.size():
		var g: Array = groups[i]
		var icon_c := Vector2(x + 15.0, base_y - 20.0)
		match g[0]:
			"health": _icon_cross(icon_c, g[2])
			"armor": _icon_shield(icon_c, g[2])
			"ammo":
				_icon_weapon(weapons.current, icon_c + Vector2(0, 2), Color(0, 0, 0, 0.7))
				_icon_weapon(weapons.current, icon_c, g[3])
		_text(g[1], Vector2(x + 40.0, base_y), g[2], 56, _bold)
		x += widths[i] + 56.0


func _icon_cross(c: Vector2, col: Color) -> void:
	draw_rect(Rect2(c - Vector2(5, 14), Vector2(10, 28)), col)
	draw_rect(Rect2(c - Vector2(14, 5), Vector2(28, 10)), col)


func _icon_shield(c: Vector2, col: Color) -> void:
	var pts := PackedVector2Array([c + Vector2(0, -15), c + Vector2(13, -10), c + Vector2(13, 0),
			c + Vector2(0, 15), c + Vector2(-13, 0), c + Vector2(-13, -10)])
	draw_colored_polygon(pts, col)


## One two-times-resolution atlas, ordered like WeaponDefs.LIST and tinted at draw time.
func _icon_weapon(index: int, center: Vector2, color: Color) -> void:
	var tile := ICON_SIZE * 2.0
	var source := Rect2(Vector2(index * tile.x, 0), tile)
	draw_texture_rect_region(WEAPON_ICONS, Rect2(center - ICON_SIZE * 0.5, ICON_SIZE), source, color)


## Keep weapon selection, binding hints, and ammo on separate rows.
func _draw_weapon_bar(cx: float, h: float) -> void:
	if weapons == null or weapons.owned.is_empty():
		return
	var n := WeaponDefs.LIST.size()
	var gap := 4.0
	var x0 := cx - (SLOT.x * n + gap * (n - 1)) * 0.5
	var y0 := h - 18.0 - SLOT.y
	var showing: int = weapons.selected_weapon()
	for i in n:
		var r := Rect2(Vector2(x0 + i * (SLOT.x + gap), y0), SLOT)
		var owned: bool = weapons.owned[i]
		var sel := i == showing
		var bg := Color(0.22, 0.16, 0.09, 0.92) if sel else Color(0.08, 0.09, 0.11, 0.78 if owned else 0.46)
		draw_rect(r, bg)
		if sel:
			draw_rect(r, Color(0.96, 0.65, 0.29), false, 2.0)
		var col: Color = WeaponDefs.LIST[i].color
		if not owned:
			col.a = 0.32
		_icon_weapon(i, r.position + Vector2(SLOT.x * 0.5, 13), col)
		var hint := weapon_binding_hint(i)
		var hint_size := 12
		while hint_size > 10 and _font.get_string_size(hint, HORIZONTAL_ALIGNMENT_LEFT, -1, hint_size).x > SLOT.x - 4:
			hint_size -= 1
		while hint.length() > 1 and _font.get_string_size(hint, HORIZONTAL_ALIGNMENT_LEFT, -1, hint_size).x > SLOT.x - 4:
			hint = hint.left(hint.length() - 2) + "…"
		_text_c(hint, Vector2(r.get_center().x, r.position.y + 33), Color(0.79, 0.81, 0.85, 1.0 if owned else 0.45), hint_size)
		if owned:
			var a: int = weapons.ammo[i]
			var t := "∞" if a < 0 else str(a)
			_text_c(t, Vector2(r.get_center().x, r.end.y - 6.0), COL_RED if a == 0 else COL_WHITE, 15, _bold)


func _draw_pickups(h: float) -> void:
	var y := h - 150.0
	for i in range(_pickups.size() - 1, -1, -1):
		var p: Array = _pickups[i]
		var col: Color = p[1]
		col.a = clampf(p[2], 0.0, 1.0)
		_text("＋ " + str(p[0]), Vector2(24, y), col, 20, _bold)
		y -= 28.0


## CG_PowerupTimerSounds: a tick at each of the last five seconds.
func _powerup_sounds() -> void:
	for id in player.powerups:
		var left := ceili(player.powerup_left(id))
		if left <= 5 and int(_powerup_secs.get(id, 0)) > left and not player.dead:
			Sfx.play("powerup_wearoff", -6.0)
		_powerup_secs[id] = left


## CG_DrawPowerups: active powerups on the right edge, the longest at the top, blinking for the last five seconds.
func _draw_powerups(size_px: Vector2) -> void:
	var active := []
	for id in player.powerups:
		var left: float = player.powerup_left(id)
		if left > 0.0:
			active.append([left, id])
	active.sort_custom(func(a, b): return a[0] < b[0])
	var y := size_px.y * 0.62
	for a in active:
		var col: Color = ItemDefs.find(a[1]).color.lightened(0.25)
		if a[0] <= 5.0 and fmod(a[0], 0.5) < 0.25:
			col.a = 0.35
		var num := str(ceili(a[0]))
		var w := _bold.get_string_size(num, HORIZONTAL_ALIGNMENT_LEFT, -1, 44).x
		_text(num, Vector2(size_px.x - 28.0 - w, y), Color(1, 1, 1, col.a), 44, _bold)
		var c := Vector2(size_px.x - 122.0, y - 16.0)
		for shape: Array in ItemModels.POWERUPS[a[1]]:
			var pts := PackedVector2Array()
			for i in range(0, shape.size(), 2):
				pts.append(c + Vector2(shape[i], -shape[i + 1]) * 44.0)
			draw_colored_polygon(pts, col)
		var text := ItemDefs.display_name(ItemDefs.find(a[1]))
		_text(text, Vector2(size_px.x - 28.0 - _font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x, y + 20.0), col, 16)
		y -= 76.0


func _draw_help(size_px: Vector2) -> void:
	var w := minf(980.0, size_px.x - 40.0)
	var lines := _help_lines(w - 56.0)
	var height := 34.0 * lines.size() + 40.0
	var top := minf(size_px.y * 0.22, size_px.y - height - 150.0)
	var r := Rect2(Vector2((size_px.x - w) * 0.5, maxf(20.0, top)), Vector2(w, height))
	draw_rect(r, Color(0.05, 0.06, 0.08, 0.9))
	var y := r.position.y + 42.0
	for l in lines:
		_text(l, Vector2(r.position.x + 28.0, y), COL_WHITE, HELP_FONT_SIZE)
		y += 34.0


## Wrap between actions, keeping the keys for each action together even in a split viewport.
func _help_lines(width: float) -> Array[String]:
	var k := func(action: String) -> String:       # Use current binding labels, including remapped keys.
		var list := Settings.binding_of(action)
		return " / ".join(Array(list).map(func(c): return Settings.label_of(c))) if not list.is_empty() else "—"
	var groups := []
	if player.pad and (player.pad.connected() or not player.keyboard):
		var pl: Array = player.PadInput.help(_last_pad_device if _last_pad_device >= 0 else player.pad.device).map(func(h): return "%s %s" % [h[0], h[1]])
		pl[0] = Lang.t("Controller: ") + pl[0]
		groups.append(pl)
	if player.keyboard:
		groups.append_array(_key_help(k))
	var lines: Array[String] = []
	for group in groups:
		var line := ""
		for action: String in group:
			var candidate := action if line.is_empty() else line + "　　" + action
			if not line.is_empty() and _font.get_string_size(candidate, HORIZONTAL_ALIGNMENT_LEFT, -1, HELP_FONT_SIZE).x > width:
				lines.append(line)
				line = action
			else:
				line = candidate
		lines.append(line)
	lines.append_array([
		"",
		Lang.t("Now: %s · Auto-hop %s · Self-damage %s · Top speed %d ups") % [
			"CPM" if player.cpm else "VQ3", Lang.t("on") if player.auto_bhop else Lang.t("off"),
			Lang.t("on") if player.self_damage or player.online_game() else Lang.t("off"), roundi(player.top_speed)],
	])
	return lines


static func _pair(a: String, b: String) -> String:
	return a + "  " + b


func _key_help(k: Callable) -> Array:
	return [
		["%s  %s %s %s %s" % [Lang.t("Move"), k.call("move_forward"), k.call("move_left"), k.call("move_back"), k.call("move_right")],
				_pair(Lang.t("Jump"), k.call("jump")), _pair(Lang.t("Crouch"), k.call("crouch")),
				_pair(Lang.t("Fire"), k.call("fire"))],
		["%s  %s–%s" % [Lang.t("Weapons"), k.call("weapon_1"), k.call("weapon_8")], _pair(Lang.t("Last weapon"), k.call("weapon_last")),
				Lang.t("Scoreboard  %s (online)") % k.call("scoreboard"), _pair(Lang.t("Menu"), "Esc / " + k.call("leave_game"))],
		["%s  VQ3 / CPM" % k.call("toggle_cpm"), _pair(k.call("toggle_autohop"), Lang.t("Auto-hop")),
				_pair(k.call("toggle_strafe_hud"), Lang.t("Trainer display"))],
		[_pair(k.call("toggle_self_damage"), Lang.t("Self-damage (practice)")), _pair(k.call("reset"), Lang.t("Respawn (practice)")),
				_pair(k.call("toggle_help"), Lang.t("Close help"))],
	]


# ---------------------------------------------------------------- Text helpers

func _text(t: String, pos: Vector2, col: Color, size: int, font: Font = null) -> void:
	var f := font if font else _font
	draw_string_outline(f, pos, t, HORIZONTAL_ALIGNMENT_LEFT, -1, size, 6, Color(0, 0, 0, col.a * 0.7))
	draw_string(f, pos, t, HORIZONTAL_ALIGNMENT_LEFT, -1, size, col)


func _text_c(t: String, pos: Vector2, col: Color, size: int, font: Font = null) -> void:
	var f := font if font else _font
	var w := f.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	_text(t, Vector2(pos.x - w * 0.5, pos.y), col, size, f)
