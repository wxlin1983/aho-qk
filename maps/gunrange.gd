extends "res://maps/map_base.gd"
## Weapon range (docs/PRACTICE_LEVELS.md): spawns the targets, returns pickups quickly and fills the statistics board.
## Shooting the button on the counter clears the statistics.

const RangeDummy := preload("res://player/range_dummy.gd")
const PICKUP_RESPAWN := 3.0            # Seconds; players come here to try things again and again.
const DPS_WINDOW := 3.0                # Damage per second is averaged over the last three seconds.
const COL_DIM := Color(0.62, 0.64, 0.66)

@export var layout := {}

var targets: Array[Node] = []
var last_hit := 0.0
var _hits: Array = []                  # [time, damage] within DPS_WINDOW.
var _best_dps := 0.0
var _seen := 0.0                       # Total damage over all targets at the last check.
var _values := {}                      # Row name -> Label3D.

@onready var player: CharacterBody3D = $Player


func _ready() -> void:
	super._ready()
	for spec: Array in layout.TARGETS:
		var d := RangeDummy.new()
		d.setup(spec)
		add_child(d)
		targets.append(d)
	for it in $Items.get_children():
		it.def = it.def.duplicate()
		it.def.respawn = PICKUP_RESPAWN
	_build_board()
	_build_button()


func _physics_process(_delta: float) -> void:
	var now := Time.get_ticks_msec() / 1000.0
	var total := 0.0
	for t in targets:
		total += t.total_damage
	if total > _seen:
		last_hit = total - _seen
		_hits.append([now, last_hit])
	_seen = total
	_hits = _hits.filter(func(h: Array) -> bool: return now - h[0] < DPS_WINDOW)
	_best_dps = maxf(_best_dps, dps())


## Average over the window, or over the burst so far while it is shorter (at least one second).
func dps() -> float:
	if _hits.is_empty():
		return 0.0
	var sum := 0.0
	for h: Array in _hits:
		sum += h[1]
	return sum / clampf(Time.get_ticks_msec() / 1000.0 - float(_hits[0][0]), 1.0, DPS_WINDOW)


func reset_stats() -> void:
	last_hit = 0.0
	_hits.clear()
	_best_dps = 0.0
	player.get_node("Weapons").stats.clear()
	Sfx.play("beep_alert", -6.0)


func _process(_delta: float) -> void:
	var w: Node = player.get_node("Weapons")
	var d: Dictionary = w.def()
	var s: Dictionary = w.stat(d.id)
	_show_value("武器", Lang.t(d.name))
	_show_value("這一擊", "%d" % roundi(last_hit))
	_show_value("每秒傷害", "%d" % roundi(dps()))
	_show_value("最高每秒", "%d" % roundi(_best_dps))
	_show_value("命中率", "%d%%  (%d / %d)" % [roundi(100.0 * s.hits / s.shots), s.hits, s.shots] if s.shots > 0 else "—")


func _show_value(row: String, text: String) -> void:
	var l: Label3D = _values[row]
	if l.text != text:                 # Changing the text rebuilds the label mesh.
		l.text = text


func _build_board() -> void:
	var y: float = layout.BOARD_Y[1] - 0.55
	for row in ["武器", "這一擊", "每秒傷害", "最高每秒", "命中率"]:
		_board_label(row, Vector3(-5.6, y, layout.BOARD_Z + 0.04), COL_DIM)
		_values[row] = _board_label("", Vector3(-0.6, y, layout.BOARD_Z + 0.04), Color.WHITE)
		y -= 0.62


func _board_label(text: String, pos: Vector3, color: Color) -> Label3D:
	var l := Label3D.new()
	l.font = preload("res://fonts/ui_font.tres")
	l.text = text
	l.font_size = 96
	l.pixel_size = 0.0062
	l.outline_size = 0
	l.modulate = color
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	l.position = pos
	add_child(l)
	return l


## A square button on the counter; any hit resets the statistics.
func _build_button() -> void:
	var b := ResetButton.new()
	b.range_map = self
	b.position = Vector3(layout.RESET[0], layout.RESET[1], layout.RESET[2])
	add_child(b)


class ResetButton extends StaticBody3D:
	var range_map: Node

	func _ready() -> void:
		var box := BoxShape3D.new()
		box.size = Vector3(0.7, 0.45, 0.25)
		var cs := CollisionShape3D.new()
		cs.shape = box
		cs.position.y = 0.225
		add_child(cs)
		var mesh := BoxMesh.new()
		mesh.size = box.size
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.position.y = 0.225
		mi.material_override = Fx.glow_material(Color(0.75, 0.2, 0.12), 0.35)
		add_child(mi)
		var l := Label3D.new()
		l.font = preload("res://fonts/ui_font.tres")
		l.text = "射擊重設"
		l.font_size = 64
		l.pixel_size = 0.0024
		l.outline_size = 0
		l.position = Vector3(0, 0.225, 0.13)
		add_child(l)

	func take_damage(_amount: float, _attacker: Node, _dir: Vector3, _weapon := "", _splash := false) -> void:
		range_map.reset_stats()
