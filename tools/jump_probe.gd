extends SceneTree
## Scripted-input jump probe on a real map: run (or arrive at a set speed) along a heading, jump at a set
## distance before an edge, and report whether the player lands on the target top. Sweeps start offsets,
## takeoff points, speeds and heading errors ("knocked off line") to show how much margin a jump has.
## Uses real player/player.tscn physics, like tools/level_metrics.gd.
##   godot --headless --fixed-fps 120 -s tools/jump_probe.gd -- dock2

const PLAYER := preload("res://player/player.tscn")
const U := 32.0

## Per map: cases of {name, start (x, y, z), dir (unit x, z), edge (distance along dir from start where the
## takeoff edge is), target [x0, x1, z0, z1, top]}. Speeds/offsets/angles are swept for every case.
const CASES := {
	"dock2": [
		{"name": "runway -> Mega island", "start": Vector3(0, 0.05, -2.0), "dir": Vector2(0, 1), "edge": 7.5,
				"target": [-2.5, 2.5, 9.0, 11.5, 1.4]},
		{"name": "Mega island -> runway", "start": Vector3(0, 1.45, 11.2), "dir": Vector2(0, -1), "edge": 2.2,
				"target": [-30.0, 22.0, -13.0, 5.5, 0.0]},   # Runway and the floor north of it.
		{"name": "runway -> south bank (8 m chasm)", "start": Vector3(-8, 0.05, -4.0), "dir": Vector2(0, 1),
				"edge": 9.5, "target": [-22.0, 22.0, 13.5, 18.0, 0.5]},
	],
	"descent": [
		{"name": "S1: upper platform -> lower platform", "start": Vector3(-10, 6.05, 17.0), "dir": Vector2(1, 0), "edge": 8.5,
				"target": [9.0, 26.0, 12.0, 22.0, 3.0]},
	],
}
const OFFSETS := [-1.5, 0.0, 1.5]          # Start offset across the heading (m).
const TAKEOFF := [0.2, 0.6, 1.0]           # Jump this far before the edge (player center, m).
const SPEEDS := [0.0, 400.0, 500.0, 600.0] # 0 = plain run (320 ups); else the horizontal takeoff speed (ups).
const ANGLES := [0.0, 10.0, 20.0]          # Heading error (degrees), applied to both sides.

var m: Node3D
var p: CharacterBody3D


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var ids := OS.get_cmdline_user_args()
	if ids.is_empty():
		ids = CASES.keys()
	for id in ids:
		var info: Dictionary = MapList.find(id)
		if info.is_empty() or not CASES.has(id):
			print("skip %s (no cases)" % id)
			continue
		m = load(info.scene).instantiate()
		for n in m.get_children():
			if n.name == "Player" or n.get_script() == preload("res://player/target_dummy.gd"):
				m.remove_child(n)
				n.free()
		root.add_child(m)
		p = PLAYER.instantiate()
		m.add_child(p)
		for c in p.find_children("*", "CanvasLayer", true, false):
			c.visible = false
		await _frames(5)
		print("== %s" % id)
		for c in CASES[id]:
			await _case(c)
		m.queue_free()
		await process_frame
	quit()


func _case(c: Dictionary) -> void:
	print("-- %s" % c.name)
	for v in SPEEDS:
		var line := "  %-9s" % ("run" if v == 0.0 else "%d ups" % v)
		var total := 0
		var ok := 0
		for a in ANGLES:
			var cell := 0
			var n := 0
			for s in ([1.0] if a == 0.0 else [1.0, -1.0]):
				for off in OFFSETS:
					for t in TAKEOFF:
						n += 1
						if await _try(c, off, t, v, a * s):
							cell += 1
			line += "  %2d°: %2d/%-2d" % [a, cell, n]
			total += n
			ok += cell
		print(line + "  (%d%%)" % roundi(100.0 * ok / total))


## One attempt: true if the player stands on the target top afterwards.
func _try(c: Dictionary, off: float, takeoff: float, v: float, ang: float) -> bool:
	var d: Vector2 = c.dir
	var side := Vector2(-d.y, d.x)
	var st: Vector3 = c.start + Vector3(side.x, 0, side.y) * off
	var h := d.rotated(deg_to_rad(ang))
	_release()
	p.health = 100.0
	p.armor = 0.0
	p.global_position = st
	p.velocity = Vector3.ZERO
	p.head.rotation = Vector3(0, atan2(-h.x, -h.y), 0)     # Forward is -basis.z.
	p.camera.rotation = Vector3.ZERO
	await _frames(10)
	Input.action_press("move_forward")
	var dir3 := Vector3(d.x, 0, d.y)
	var jumped := false
	var tg: Array = c.target
	for i in 120 * 4:
		await physics_frame
		var along: float = (p.global_position - c.start).dot(dir3)
		if not jumped and along >= c.edge - takeoff:
			if v > 0.0:                   # Arrive from a strafe-jump chain: set the takeoff speed.
				p.velocity = Vector3(h.x, p.velocity.y, h.y) * Vector3(v / U, 1, v / U)
			Input.action_press("jump")
			jumped = true
		elif jumped:
			Input.action_release("jump")
			var q := p.global_position
			if p.is_on_floor() and along > c.edge:
				_release()
				return q.x >= tg[0] and q.x <= tg[1] and q.z >= tg[2] and q.z <= tg[3] and absf(q.y - tg[4]) < 0.1
		if p.global_position.y < -3.0 or p.health <= 0.0:
			break
	_release()
	return false


func _frames(n: int) -> void:
	for i in n:
		await physics_frame


func _release() -> void:
	for a in ["move_forward", "move_back", "move_left", "move_right", "jump", "crouch", "fire"]:
		Input.action_release(a)
