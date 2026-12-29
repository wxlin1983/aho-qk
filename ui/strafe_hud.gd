extends Control
## Strafe trainer: hidden by default, shown by the training level; F3 cycles full, angle-bar-only, and hidden modes.
##
## CGaz-style angle bar centers on current wishdir.
##      Acceleration begins at phi_min=acos(W/v); below this red cliff, gain is zero.
##      Optimal angle: phi_opt=acos((W-A)/v).
##      Acceleration ends at phi_max=acos(-A/(2v)).
##    W=wishspeed, A=accel*dt*W per step, v=horizontal speed.
##
##    At high speed phi_min and phi_opt differ by fractions of a degree; undershooting loses all gain.
##    Overshooting is gentler, with efficiency approximately cos(phi)/cos(phi_opt).
##    The white target therefore selects the wider 90%-efficiency angle rather than phi_opt,
##    putting hand jitter on the gentler side for better average efficiency.
##    Green spans phi_opt through the 80%-efficiency angle.
## Direction hint shows turn side and angular distance to target.
## Efficiency is actual speed gain divided by optimal possible gain this step.
## Compare actual angular velocity with the rate needed to maintain optimal aim.
## Hints cover W-only input, wrong turning, narrow/wide angles, ground delay, and whole-jump speed loss.
## Record each jump and a speed graph.

enum Mode { FULL, BAR_ONLY, OFF }

@export var player: Node
@export var bar_height := 12.0
@export var bar_y_offset := 40.0
@export var font_size := 18

const U := 32.0              # Quake units per meter, matching player/player.gd.
const COL_EDGE := Color(0.9, 0.8, 0.2, 0.55)     # phi_min to phi_opt: cliff-adjacent interval.
const COL_ZONE := Color(0.2, 0.85, 0.3, 0.7)     # phi_opt to 80% efficiency: good interval.
const COL_TAIL := Color(0.4, 0.8, 0.4, 0.25)     # 80% efficiency to phi_max: still accelerating but too wide.
const COL_CLIFF := Color(1.0, 0.25, 0.2, 0.95)
const COL_TARGET := Color(1, 1, 1, 0.95)
const TARGET_EFF := 0.9         # Aim at the wider 90%-efficiency angle.
const GOOD_EFF := 0.8           # Outer boundary of the good interval.

enum Zone { CLIFF, EDGE, GOOD, WIDE, OVER }
const COL_GOOD := Color(0.35, 1.0, 0.35)
const COL_OK := Color(1.0, 0.85, 0.25)
const COL_BAD := Color(1.0, 0.35, 0.3)
const COL_TEXT := Color(0.95, 0.95, 0.95)
const COL_DIM := Color(0.7, 0.7, 0.7)

## Every translated text drawn here. The first frames draw their characters invisibly in the current language,
## so the first jump does not pay for new glyphs; add new texts to TEXTS as well.
const TEXT_HOLD := "Hold a movement key in the air (W + A or W + D)"
const TEXT_W_ONLY := "W alone gains no speed → add A or D and turn the mouse to the same side"
const TEXT_WRONG_D := "Turning the wrong way: with D held, turn the mouse right"
const TEXT_WRONG_A := "Turning the wrong way: with A held, turn the mouse left"
const TEXT_OVER_LEFT := "Turned too far, losing speed → ease the mouse back left / turn slower"
const TEXT_OVER_RIGHT := "Turned too far, losing speed → ease the mouse back right / turn slower"
const TEXT_CLIFF_LEFT := "Angle too small, off the cliff (0%% gain) → turn %.1f° more to the left; too much beats too little"
const TEXT_CLIFF_RIGHT := "Angle too small, off the cliff (0%% gain) → turn %.1f° more to the right; too much beats too little"
const TEXT_GROUND := "On the ground for %d frames (%.0f ms), slowed by friction → jump the moment you land"
const TEXT_LOST := "That jump lost speed (%d → %d)"
const TEXT_GOOD := "● Good angle"
const TEXT_AT_CLIFF := "Cliff!"
const TEXT_NEAR_CLIFF := "Too close to the cliff"
const TEXT_LEFT := "← left %.1f°"
const TEXT_RIGHT := "right %.1f° →"
const TEXT_EFFICIENCY := "Efficiency %d%%"
const TEXT_RATE_LEFT := "Turn rate: left %.0f°/s   target %.0f°/s"
const TEXT_RATE_RIGHT := "Turn rate: right %.0f°/s   target %.0f°/s"
const TEXT_RECENT := "Recent jumps"
const TEXT_JUMP := "eff %3d%%  ground %s"
const TEXTS := [TEXT_HOLD, TEXT_W_ONLY, TEXT_WRONG_D, TEXT_WRONG_A, TEXT_OVER_LEFT, TEXT_OVER_RIGHT, TEXT_CLIFF_LEFT,
		TEXT_CLIFF_RIGHT, TEXT_GROUND, TEXT_LOST, TEXT_GOOD, TEXT_AT_CLIFF, TEXT_NEAR_CLIFF, TEXT_LEFT, TEXT_RIGHT,
		TEXT_EFFICIENCY, TEXT_RATE_LEFT, TEXT_RATE_RIGHT, TEXT_RECENT, TEXT_JUMP]
const WARMUP_BASE := "▶0123456789+-%.#/:()[] WASDfmsupt"
const WARMUP_FRAMES := 3

const HINT_HOLD := 0.8          # Minimum hint display duration in seconds.
const LOG_SIZE := 6
const GRAPH_SECONDS := 4.0
const GRAPH_RATE := 30.0

var mode := Mode.OFF: set = _set_mode

var _font: Font
var _warmup_left := WARMUP_FRAMES
var _eff_smooth := 0.0
var _turn_err_deg := 0.0        # Additional angle to target, positive left.
var _target_rate := 0.0         # Suggested turn rate in degrees/s.
var _actual_rate := 0.0         # Actual turn rate in degrees/s, positive left.
var _zone := Zone.CLIFF
var _wrong_turn_time := 0.0     # Accumulated duration turning the wrong way.
var _switch_grace := 0.0        # Grace period after switching A/D sides.
var _last_smove := 0.0

const WRONG_TURN_MIN := 0.12    # Wrong-turn duration required before showing a hint, in seconds.
const SWITCH_GRACE := 0.15      # Ignore turn direction briefly after switching sides while the view realigns.

var _hint := ""
var _hint_color := COL_TEXT
var _hint_priority := 0
var _hint_timer := 0.0

var _cur := {}                  # Current jump statistics; empty means no active recording.
var _jump_count := 0
var _log: Array[Dictionary] = []
var _ground_time := 0.0

var _speed_hist := PackedFloat32Array()
var _sample_acc := 0.0


func _ready() -> void:
	_font = get_theme_default_font()   # fonts/ui_font.tres; Lang keeps its font names in step with the language.
	if player and not player.is_local():
		visible = false
		set_process(false)
		return
	visible = mode != Mode.OFF
	if player:
		player.jumped.connect(_on_jumped)
		player.air_tick.connect(_on_air_tick)


## Cycle full, compact, and hidden display modes.
func cycle_mode() -> void:
	mode = ((mode + 1) % 3) as Mode


func _set_mode(value: Mode) -> void:
	mode = value
	visible = mode != Mode.OFF


# ---------------------------------------------------------------- Physics-step analysis

## Called each airborne physics step after player updates hud_* telemetry.
##   Accumulate actual/optimal speed gain into the current jump statistics.
##   Classify wishdir-versus-velocity angle as cliff, edge, good, wide, or overshoot.
##   Compute required turn rate and choose the highest-priority corrective hint.
func _on_air_tick() -> void:
	if not player.hud_active:
		if player.hud_fmove == 0.0 and player.hud_smove == 0.0 and _speed() > 50.0:
			_set_hint(Lang.t(TEXT_HOLD), COL_OK, 1)
		return

	var v: float = player.hud_speed
	var w: float = player.hud_wishspeed
	var a: float = player.hud_accel
	var gain: float = player.hud_gain
	var max_gain: float = player.hud_max_gain
	var eff := clampf(gain / max_gain, -1.0, 1.0) if max_gain > 1e-4 else 0.0
	_eff_smooth = lerpf(_eff_smooth, eff, 0.1)

	if not _cur.is_empty():
		_cur.gain += gain
		_cur.max += max_gain
		_cur.v_end = Vector2(player.velocity.x, player.velocity.z).length() * U

	# Angle analysis.
	var phi: float = player.hud_phi
	var side := signf(phi)
	if side == 0.0:
		side = -signf(player.hud_smove) if player.hud_smove != 0.0 else 1.0
	var z := zones(v, w, a)
	var aphi := absf(phi)
	_turn_err_deg = rad_to_deg(side * z.target - phi)
	if aphi < z.min:
		_zone = Zone.CLIFF
	elif aphi < z.opt:
		_zone = Zone.EDGE
	elif aphi <= z.good:
		_zone = Zone.GOOD
	elif aphi <= z.max:
		_zone = Zone.WIDE
	else:
		_zone = Zone.OVER
	var phi_opt: float = z.opt

	# Velocity direction rotates by approximately A*sin(phi)/v per step at the optimal angle.
	var dt: float = player.hud_dt
	_target_rate = rad_to_deg(a * sin(phi_opt) / maxf(v, 1.0) / dt) if dt > 0.0 else 0.0
	_actual_rate = rad_to_deg(player.hud_yaw_rate)

	# Common errors, highest priority first.
	var fm: float = player.hud_fmove
	var sm: float = player.hud_smove
	if signf(sm) != signf(_last_smove):
		_switch_grace = SWITCH_GRACE
	_last_smove = sm
	_switch_grace = maxf(_switch_grace - dt, 0.0)
	# sm>0 means D/right input, requiring decreasing yaw and _actual_rate<0.
	if _switch_grace == 0.0 and sm != 0.0 and sm * -_actual_rate < -60.0:
		_wrong_turn_time += dt
	else:
		_wrong_turn_time = 0.0
	var right := _turn_err_deg < 0.0
	if not player.cpm and fm != 0.0 and sm == 0.0 and v >= w - a:
		_set_hint(Lang.t(TEXT_W_ONLY), COL_BAD, 5)
	elif _wrong_turn_time >= WRONG_TURN_MIN:
		_set_hint(Lang.t(TEXT_WRONG_D if sm > 0.0 else TEXT_WRONG_A), COL_BAD, 4)
	elif _zone == Zone.OVER:
		_set_hint(Lang.t(TEXT_OVER_RIGHT if right else TEXT_OVER_LEFT), COL_BAD, 3)
	elif _zone == Zone.CLIFF:
		_set_hint(Lang.t(TEXT_CLIFF_RIGHT if right else TEXT_CLIFF_LEFT) % absf(_turn_err_deg), COL_BAD, 2)


## Critical angles in radians relative to velocity.
static func zones(v: float, w: float, a: float) -> Dictionary:
	var phi_min := acos(clampf(w / v, -1.0, 1.0))
	var phi_opt := acos(clampf((w - a) / v, -1.0, 1.0))
	var phi_max := acos(clampf(-a / (2.0 * v), -1.0, 1.0))
	var gmax: float = preload("res://player/player.gd").max_air_gain(v, w, a)
	return {
		"min": phi_min, "opt": phi_opt, "max": phi_max,
		"target": maxf(_phi_at_gain(v, a, gmax * TARGET_EFF), phi_opt),
		"good": maxf(_phi_at_gain(v, a, gmax * GOOD_EFF), phi_opt),
	}


## For phi>phi_opt, solve (v+g)^2=v^2+A^2+2vA*cos(phi) for the angle at gain g.
static func _phi_at_gain(v: float, a: float, g: float) -> float:
	if v < 1.0 or a <= 0.0:
		return 0.0
	var c := ((v + g) * (v + g) - v * v - a * a) / (2.0 * v * a)
	return acos(clampf(c, -1.0, 1.0))


func _on_jumped(ground_frames: int) -> void:
	_finish_jump()
	var v := _speed()
	if ground_frames > 1:
		var ms: float = ground_frames * player.hud_dt * 1000.0
		_set_hint(Lang.t(TEXT_GROUND) % [ground_frames, ms], COL_OK, 3)
	_jump_count += 1
	_cur = {"n": _jump_count, "v0": v, "v_end": v, "gain": 0.0, "max": 0.0, "ground": ground_frames}


## On landing, prepend the jump record and warn if the entire jump lost speed.
func _finish_jump() -> void:
	if _cur.is_empty():
		return
	var rec := _cur
	rec.eff = rec.gain / rec.max if rec.max > 1e-3 else 0.0
	_log.push_front(rec)
	if _log.size() > LOG_SIZE:
		_log.resize(LOG_SIZE)
	if rec.v_end < rec.v0 - 5.0:
		_set_hint(Lang.t(TEXT_LOST) % [roundi(rec.v0), roundi(rec.v_end)], COL_BAD, 2)
	_cur = {}


func _set_hint(text: String, col: Color, priority: int) -> void:
	if _hint_timer > 0.0 and priority < _hint_priority:
		return
	_hint = text
	_hint_color = col
	_hint_priority = priority
	_hint_timer = HINT_HOLD


func _speed() -> float:
	return Vector2(player.velocity.x, player.velocity.z).length() * U


# ---------------------------------------------------------------- Render-frame updates

func _process(delta: float) -> void:
	if player == null:
		return
	_hint_timer = maxf(_hint_timer - delta, 0.0)
	if _hint_timer == 0.0:
		_hint_priority = 0

	# End a jump after staying grounded for more than 0.3 s.
	if player.grounded:
		_ground_time += delta
		if _ground_time > 0.3:
			_finish_jump()
			_eff_smooth = lerpf(_eff_smooth, 0.0, 0.1)
	else:
		_ground_time = 0.0

	_sample_acc += delta
	while _sample_acc >= 1.0 / GRAPH_RATE:
		_sample_acc -= 1.0 / GRAPH_RATE
		_speed_hist.append(_speed())
	var max_samples := int(GRAPH_SECONDS * GRAPH_RATE)
	if _speed_hist.size() > max_samples:
		_speed_hist = _speed_hist.slice(_speed_hist.size() - max_samples)

	queue_redraw()


# ---------------------------------------------------------------- Drawing

func _draw() -> void:
	if _warmup_left > 0:
		_warmup_left -= 1
		_draw_warmup()
	if player == null or mode == Mode.OFF:
		return
	var size_px := get_viewport_rect().size
	var cx := size_px.x * 0.5
	var y := size_px.y * 0.5 + bar_y_offset
	var airborne: bool = player.hud_active and not player.grounded

	if airborne:
		_draw_angle_bar(size_px, cx, y)
	if mode == Mode.BAR_ONLY:
		return

	if airborne:
		_draw_direction(cx, y + bar_height + 26.0)
		_draw_efficiency(cx, y + bar_height + 40.0)
		_draw_turn_rate(cx, y + bar_height + 90.0)
	if _hint_timer > 0.0:
		_text_centered(_hint, Vector2(cx, size_px.y * 0.28), _hint_color, font_size + 4)
	# Use the right middle region; reserve upper right for multiplayer scores.
	var top := 230.0
	_draw_log(Vector2(size_px.x - 330.0, top))
	_draw_graph(Rect2(size_px.x - 330.0, top + 26.0 + 22.0 * (LOG_SIZE + 1), 300.0, 90.0))


## CGaz bar centers on wishdir and draws both strafe directions.
## Yellow marks the cliff edge, green the good interval, pale green the wider acceleration interval.
## Red marks phi_min, white the 90% target; FOV projection maps angles to actual screen directions.
func _draw_angle_bar(size_px: Vector2, cx: float, y: float) -> void:
	var v: float = player.hud_speed
	var w: float = player.hud_wishspeed
	var a: float = player.hud_accel
	if v < 1.0 or w <= 0.0:
		return
	var z := zones(v, w, a)
	var cam: Camera3D = player.camera
	var focal := (size_px.y * 0.5) / tan(deg_to_rad(cam.fov) * 0.5)      # Camera3D.fov is vertical.

	for side in [1.0, -1.0]:
		var x_min := _angle_to_x(side * z.min, focal, cx)
		var x_opt := _angle_to_x(side * z.opt, focal, cx)
		var x_good := _angle_to_x(side * z.good, focal, cx)
		var x_tgt := _angle_to_x(side * z.target, focal, cx)
		var x_max := _angle_to_x(side * z.max, focal, cx)
		_band(x_good, x_max, y + bar_height * 0.3, COL_TAIL, bar_height * 0.4)
		_band(x_opt, x_good, y, COL_ZONE)
		_band(x_min, x_opt, y, COL_EDGE)
		# Crossing the cliff boundary toward smaller angles eliminates acceleration.
		draw_rect(Rect2(x_min - 1.5, y - 5.0, 3.0, bar_height + 10.0), COL_CLIFF)
		# Recommended aiming target.
		draw_rect(Rect2(x_tgt - 1.0, y - 8.0, 2.0, bar_height + 16.0), COL_TARGET)

	var marker: Color = [COL_BAD, COL_OK, COL_GOOD, COL_OK, COL_BAD][_zone]
	draw_rect(Rect2(cx - 2.0, y - 4.0, 4.0, bar_height + 8.0), Color.BLACK)
	draw_rect(Rect2(cx - 1.0, y - 3.0, 2.0, bar_height + 6.0), marker)


## Project phi relative to velocity into screen x relative to current wishdir.
func _angle_to_x(phi: float, focal: float, cx: float) -> float:
	var d := wrapf(player.hud_vel_yaw + phi - player.hud_wish_yaw, -PI, PI)
	d = clampf(d, -1.45, 1.45)
	return cx - tan(d) * focal


func _draw_direction(cx: float, y: float) -> void:
	var err := _turn_err_deg
	var text: String
	var col: Color = [COL_BAD, COL_OK, COL_GOOD, COL_OK, COL_BAD][_zone]
	if _zone == Zone.GOOD:
		text = Lang.t(TEXT_GOOD)
	else:
		text = Lang.t(TEXT_LEFT if err > 0.0 else TEXT_RIGHT) % absf(err)
		if _zone == Zone.CLIFF or _zone == Zone.EDGE:
			text = Lang.t(TEXT_AT_CLIFF if _zone == Zone.CLIFF else TEXT_NEAR_CLIFF) + " " + text
	_text_centered(text, Vector2(cx, y), col, font_size)


func _draw_efficiency(cx: float, y: float) -> void:
	var w := 220.0
	var h := 10.0
	var e := clampf(_eff_smooth, 0.0, 1.0)
	var col := COL_GOOD if e >= 0.8 else (COL_OK if e >= 0.5 else COL_BAD)
	draw_rect(Rect2(cx - w * 0.5, y, w, h), Color(0, 0, 0, 0.5))
	draw_rect(Rect2(cx - w * 0.5, y, w * e, h), col)
	draw_rect(Rect2(cx - w * 0.5, y, w, h), Color(1, 1, 1, 0.4), false, 1.0)
	_text_centered(Lang.t(TEXT_EFFICIENCY) % roundi(_eff_smooth * 100.0), Vector2(cx, y + h + 20.0), col, font_size - 2)


func _draw_turn_rate(cx: float, y: float) -> void:
	# Positive means left; display direction and magnitude separately.
	var actual := absf(_actual_rate)
	var ratio := actual / _target_rate if _target_rate > 0.1 else 0.0
	var col := COL_GOOD if ratio > 0.7 and ratio < 1.4 else COL_DIM
	_text_centered(Lang.t(TEXT_RATE_LEFT if _actual_rate > 0.0 else TEXT_RATE_RIGHT) % [actual, _target_rate],
			Vector2(cx, y), col, font_size - 4)


## Recent jumps: takeoff/landing speed, gain, mean efficiency, and grounded frames before takeoff.
func _draw_log(pos: Vector2) -> void:
	_text(pos, Lang.t(TEXT_RECENT), COL_TEXT, font_size - 2)
	var rows: Array[Dictionary] = _log.duplicate()
	if not _cur.is_empty():
		var live: Dictionary = _cur.duplicate()
		live.eff = live.gain / live.max if live.max > 1e-3 else 0.0
		live.live = true
		rows.push_front(live)
	var y := pos.y + 26.0
	for i in mini(rows.size(), LOG_SIZE + 1):
		var r: Dictionary = rows[i]
		var dv: float = r.v_end - r.v0
		var e: float = r.eff
		var col := COL_GOOD if e >= 0.8 else (COL_OK if e >= 0.5 else COL_BAD)
		if dv < -5.0:
			col = COL_BAD
		var ground := "%df" % r.ground
		var line := "#%-3d %4d→%-4d %+4d  " % [r.n, roundi(r.v0), roundi(r.v_end), roundi(dv)] \
				+ Lang.t(TEXT_JUMP) % [roundi(e * 100.0), ground]
		if r.get("live", false):
			line = "▶ " + line
			col = col.lightened(0.2)
		_text(Vector2(pos.x, y), line, col, font_size - 4)
		y += 22.0


## Horizontal speed over GRAPH_SECONDS; dashed 320 ups line marks base running speed.
func _draw_graph(r: Rect2) -> void:
	draw_rect(r, Color(0, 0, 0, 0.45))
	draw_rect(r, Color(1, 1, 1, 0.25), false, 1.0)
	var n := _speed_hist.size()
	if n < 2:
		return
	var top := 400.0
	for s in _speed_hist:
		top = maxf(top, s)
	top = ceilf(top / 100.0) * 100.0
	# 320 ups reference line.
	var y320 := r.end.y - r.size.y * 320.0 / top
	draw_dashed_line(Vector2(r.position.x, y320), Vector2(r.end.x, y320), Color(1, 1, 1, 0.35), 1.0, 6.0)
	_text(Vector2(r.position.x + 4.0, y320 - 4.0), "320", COL_DIM, font_size - 6)
	_text(Vector2(r.position.x + 4.0, r.position.y + 16.0), "%d" % top, COL_DIM, font_size - 6)
	var pts := PackedVector2Array()
	var max_samples := GRAPH_SECONDS * GRAPH_RATE
	for i in n:
		var x := r.position.x + r.size.x * (float(i + int(max_samples) - n) / (max_samples - 1.0))
		pts.append(Vector2(x, r.end.y - r.size.y * clampf(_speed_hist[i] / top, 0.0, 1.0)))
	draw_polyline(pts, COL_GOOD, 2.0, true)


# ---------------------------------------------------------------- helpers

## Each character of the translated texts once.
static func warmup_chars() -> String:
	var seen := {}
	for c in WARMUP_BASE + "".join(TEXTS.map(func(text: String) -> String: return Lang.t(text))):
		seen[c] = true
	return "".join(seen.keys())


## Warm every font size and outline with transparent glyph drawing.
func _draw_warmup() -> void:
	var clear := Color(1, 1, 1, 0)
	var chars := warmup_chars()
	for size in [font_size + 4, font_size, font_size - 2, font_size - 4, font_size - 6]:
		draw_string_outline(_font, Vector2(0, 100), chars, HORIZONTAL_ALIGNMENT_LEFT, -1, size, 4, clear)
		draw_string(_font, Vector2(0, 100), chars, HORIZONTAL_ALIGNMENT_LEFT, -1, size, clear)


func _band(x0: float, x1: float, y: float, col: Color, h := -1.0) -> void:
	var l := minf(x0, x1)
	var r := maxf(x0, x1)
	draw_rect(Rect2(l, y, r - l, bar_height if h < 0.0 else h), col)


func _text(pos: Vector2, text: String, col: Color, size: int) -> void:
	draw_string_outline(_font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, 4, Color(0, 0, 0, 0.8))
	draw_string(_font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, col)


func _text_centered(text: String, pos: Vector2, col: Color, size: int) -> void:
	var w := _font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	_text(Vector2(pos.x - w * 0.5, pos.y), text, col, size)
