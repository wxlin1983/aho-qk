extends "res://maps/map_base.gd"
## Training level (docs/PRACTICE_LEVELS.md): checks the exercises, lights the progress board and runs the endless tube.
##
## Progress lasts for this session only. Each goal is a dictionary:
##   station (0-4), text, lamp (position of its light), and test: Callable -> bool, evaluated every physics step.
## The tube consists of identical bays: past LAP meters the runner moves back by LAP with speed and view unchanged,
## while distance labels keep counting.

const STATIONS := ["1  strafe 跳遠", "2  火箭跳", "3  基本動作", "4  跳台", "5  無限直道"]
## Interface names of the goals; the board on the wall keeps its own text in every language.
const GOAL_NAMES := {"樓梯": "Stairs", "蹲走": "Crouch walk", "繞柱": "Slalom", "大平台": "Large platform", "小平台": "Small platform"}
const TUBE_GOALS := [500.0, 700.0]     # ups
const SLALOM_TIME := 4.0               # Seconds from the first post to the last.
const COL_OPEN := Color(0.62, 0.64, 0.66)
const COL_DONE := Color(0.45, 1.0, 0.55)
const TUBE_FOG := 0.007

@export var layout := {}

var goals: Array[Dictionary] = []
var laps := 0
var in_tube := false
var _from := Vector3.ZERO              # Where the player last stood.
var _landed := false                   # Touched the ground this step after being airborne.
var _airborne := false
var _slalom_next := 0
var _slalom_start := 0.0
var _speed_label: Label3D
var _marks: Array = []                 # Tube distance labels: [Label3D, bay start z].
var _fog := 0.0
var _hud: Label

@onready var player: CharacterBody3D = $Player


func _ready() -> void:
	super._ready()
	player.strafe_hud.mode = player.strafe_hud.Mode.FULL     # The only level that shows the trainer by default.
	_fog = $WorldEnvironment.environment.fog_density
	_add_goals()
	_build_board()
	_speed_label = _label("", Vector3(0, 6.45, layout.TAKEOFF_Z + 0.02), 1.0, Color.WHITE)
	_build_tube()


# ---------------------------------------------------------------- Exercises

func _add_goals() -> void:
	for g: Array in layout.GAPS:
		var x0: float = g[0]
		var x1: float = g[1]
		var edge: float = layout.TAKEOFF_Z - g[2]
		_goal(0, _meters(g[2]), Vector3((x0 + x1) / 2.0, -0.35, edge + 0.08), func() -> bool:
			var p := player.global_position
			return _landed and _from.z > layout.TAKEOFF_Z - 0.8 and p.y > -0.5 and p.z < edge + 0.5 and p.x > x0 - 0.3 and p.x < x1 + 0.3)
	for t: Array in layout.TOWERS:
		var front: float = t[3] if t[3] < 0.0 else t[2]
		_goal(1, _meters(t[4]), Vector3((t[0] + t[1]) / 2.0, t[4] - 0.4, front + (0.06 if t[3] < 0.0 else -0.06)),
				_on_top.bind(t[0], t[1], t[2], t[3], t[4]))
	var s: Array = layout.STAIR_TOP
	_goal(2, "樓梯", Vector3((s[0] + s[1]) / 2.0, layout.STAIR_H - 0.4, s[3] + 0.06), _on_top.bind(s[0], s[1], s[2], s[3], layout.STAIR_H))
	for i: int in [1, 3]:
		var l: Array = layout.LEDGES[i]
		_goal(2, "1.6 m" if i == 1 else "2.7 m", Vector3((l[0] + l[1]) / 2.0, l[4] - 0.35, l[3] + 0.06), _on_top.bind(l[0], l[1], l[2], l[3], l[4]))
	var d: Array = layout.TUNNEL
	_goal(2, "蹲走", Vector3(d[1] + 0.06, d[4] + 0.25, d[3] + 0.1), func() -> bool:
		var p := player.global_position
		return player.crouching and absf(p.x - (d[0] + d[1]) / 2.0) < 0.6 and p.z > d[2] and p.z < d[3])
	var last: Array = layout.SLALOM[-1]
	_goal(2, "繞柱", Vector3(last[0], 4.35, last[1]), _slalom)
	for i in layout.PLATES.size():
		var q: Array = layout.PLATES[i]
		_goal(3, "大平台" if i == 0 else "小平台", Vector3(q[0], q[3] - 0.25, q[1] - q[2] - 0.06),
				_on_top.bind(q[0] - q[2], q[0] + q[2], q[1] - q[2], q[1] + q[2], q[3]))
	for v: float in TUBE_GOALS:
		_goal(4, "%d ups" % v, Vector3.INF, func() -> bool: return in_tube and _speed() >= v)


## "4 m", "8.5 m".
static func _meters(v: float) -> String:
	return ("%d m" if v == floorf(v) else "%.1f m") % v


func _goal(station: int, text: String, lamp: Vector3, test: Callable) -> void:
	goals.append({"station": station, "text": text, "lamp": lamp, "test": test, "done": false})


func _on_top(x0: float, x1: float, z0: float, z1: float, h: float) -> bool:
	var p := player.global_position
	return player.is_on_floor() and absf(p.y - h) < 0.2 and p.x > x0 - 0.5 and p.x < x1 + 0.5 and p.z > z0 - 0.5 and p.z < z1 + 0.5


## Weave past the posts from east to west: odd posts are passed on the south side, even ones on the north side.
func _slalom() -> bool:
	var posts: Array = layout.SLALOM
	var p := player.global_position
	var now := Time.get_ticks_msec() / 1000.0
	if _slalom_next > 0 and now - _slalom_start > SLALOM_TIME:
		_slalom_next = 0
	var i := posts.size() - 1 - _slalom_next
	var post: Array = posts[i]
	if absf(p.x - post[0]) > 0.5 or absf(p.z - post[1]) > 3.4 or absf(p.z - 8.6) > 4.5:
		return false
	var inside: bool = p.z > post[1] if i % 2 == 0 else p.z < post[1]
	if not inside:
		_slalom_next = 0
		return false
	if _slalom_next == 0:
		_slalom_start = now
	_slalom_next += 1
	if _slalom_next < posts.size():
		return false
	_slalom_next = 0
	return true


func _speed() -> float:
	return Vector2(player.velocity.x, player.velocity.z).length() * 32.0


func _physics_process(_delta: float) -> void:
	# This node runs before its Player child, so it sees the previous step's result.
	var grounded := player.is_on_floor()
	_landed = grounded and _airborne
	for g in goals:
		if not g.done and g.test.call():
			_complete(g)
	_show_takeoff(grounded)
	if grounded:
		_from = player.global_position
	_airborne = not grounded
	_run_tube()


func _complete(g: Dictionary) -> void:
	g.done = true
	g.label.modulate = COL_DONE
	if g.has("light"):
		g.light.material_override = Fx.glow_material(COL_DONE, 2.0)
	var name_en: String = GOAL_NAMES.get(g.text, g.text)
	var left := goals.filter(func(o: Dictionary) -> bool: return not o.done).size()
	player.game_hud.toast(Lang.t("Cleared: %s") % Lang.t(name_en) if left > 0 else Lang.t("All exercises cleared!"))
	Sfx.play("frag" if left > 0 else "win")
	Log.info("item", "Training goal completed: station=%d goal=%s remaining=%d" % [g.station + 1, name_en, left])


## Live speed during the run-up; the take-off speed stays on the display after the jump.
func _show_takeoff(grounded: bool) -> void:
	var p := player.global_position
	if in_tube or absf(p.x) > 13.0:
		return
	var text := "%d ups" % roundi(_speed())
	if not grounded and not _airborne and p.z < layout.TAKEOFF_Z + 6.0 and p.z > layout.TAKEOFF_Z - 1.0:
		text = "起跳 " + text              # First step in the air near the line.
	elif p.z > -13.0 or p.z < layout.TAKEOFF_Z + 0.5 or not grounded:
		return
	if _speed_label.text != text:
		_speed_label.text = text


# ---------------------------------------------------------------- Board

func _build_board() -> void:
	for i in STATIONS.size():
		var y := 8.4 - i * 0.56
		_label(STATIONS[i], Vector3(-5.75, y, -11.76), 0.42, Color.WHITE, HORIZONTAL_ALIGNMENT_LEFT)
		var x := -2.5
		for g in goals:
			if g.station != i:
				continue
			g.label = _label("● " + g.text, Vector3(x, y, -11.76), 0.36, COL_OPEN, HORIZONTAL_ALIGNMENT_LEFT)
			x += g.label.font.get_string_size(g.label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, g.label.font_size).x * g.label.pixel_size + 0.32
	var mesh := BoxMesh.new()
	mesh.size = Vector3(1.1, 0.14, 0.1)
	for g in goals:
		if g.lamp == Vector3.INF:
			continue
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.position = g.lamp
		mi.material_override = Fx.glow_material(Color(0.9, 0.55, 0.2), 0.5)
		add_child(mi)
		g.light = mi


func _label(text: String, pos: Vector3, height: float, color: Color, align := HORIZONTAL_ALIGNMENT_CENTER) -> Label3D:
	var l := Label3D.new()
	l.font = preload("res://fonts/ui_font.tres")
	l.text = text
	l.font_size = 96
	l.pixel_size = height / 96.0
	l.outline_size = 0
	l.modulate = color
	l.horizontal_alignment = align
	l.position = pos
	add_child(l)
	return l


# ---------------------------------------------------------------- Endless tube

func _build_tube() -> void:
	for i in int(layout.BAYS):
		var z: float = layout.TUBE_START - (i + 1) * layout.BAY
		for side: float in [-1.0, 1.0]:
			_marks.append([_label("", Vector3(layout.TUBE_X + side * (layout.TUBE_HALF - 2.2), 2.4, z), 1.4, Color(1.0, 0.89, 0.72)), z])
	_hud = Label.new()
	_hud.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_hud.offset_top = 12.0
	_hud.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_hud.add_theme_font_size_override("font_size", 22)
	_hud.visible = false
	var layer := CanvasLayer.new()
	add_child(layer)
	layer.add_child(_hud)


## Meters run since the tube entrance.
func distance() -> float:
	return maxf(laps * layout.LAP + $Teleporters/Tube.destination.z - player.global_position.z, 0.0)


func _run_tube() -> void:
	var here: bool = player.global_position.x > layout.TUBE_X * 0.5
	if here != in_tube:
		in_tube = here
		laps = 0
		_hud.visible = here
		$WorldEnvironment.environment.fog_density = TUBE_FOG if here else _fog
		_mark_distances()
	if not here:
		return
	if player.global_position.z < layout.TUBE_START - layout.BAY - layout.LAP:
		player.global_position.z += layout.LAP
		player.reset_physics_interpolation()
		laps += 1
		_mark_distances()
	_hud.text = Lang.t("Distance %d m") % roundi(distance())


func _mark_distances() -> void:
	for m: Array in _marks:
		var d: float = laps * layout.LAP + $Teleporters/Tube.destination.z - m[1]
		m[0].text = "%d" % roundi(d)
