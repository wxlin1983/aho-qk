extends SceneTree
## Respawn point selection: godot --headless -s tests/spawn_test.gd.
## net/spawn_picker.gd against stand-in players in a bare room, then a full match start on the real server path.

const Picker := preload("res://net/spawn_picker.gd")
const PORT := 27986
const TRIES := 200


## Stand-in for a living player: only what the picker reads.
class Body extends CharacterBody3D:
	var camera := Node3D.new()

	func _init() -> void:
		var shape := CollisionShape3D.new()
		shape.shape = BoxShape3D.new()
		shape.shape.size = Vector3(0.94, 1.75, 0.94)
		shape.position.y = 0.875
		add_child(shape)
		add_child(camera)
		camera.position.y = 1.6


var fails := 0
var room: Node3D


func _initialize() -> void:
	_run.call_deferred()


func check(name: String, ok: bool, detail := "") -> void:
	print("%s  %s  (%s)" % ["PASS" if ok else "FAIL", name, detail])
	if not ok: fails += 1


func spots(at: Array) -> Array[Node3D]:
	var out: Array[Node3D] = []
	for p: Vector3 in at:
		var m := Marker3D.new()
		room.add_child(m)
		m.global_position = p
		out.append(m)
	return out


func body(at: Vector3) -> Body:
	var b := Body.new()
	room.add_child(b)
	b.global_position = at
	return b


func wall(at: Vector3, size: Vector3) -> void:
	var w := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = size
	w.add_child(shape)
	room.add_child(w)
	w.global_position = at


## Spot index -> times picked.
func tally(points: Array[Node3D], others: Array, taken: Array = []) -> Dictionary:
	var out := {}
	for i in TRIES:
		var k := points.find(Picker.pick(points, others, taken, room.get_world_3d().direct_space_state))
		out[k] = out.get(k, 0) + 1
	return out


func _run() -> void:
	seed(11)
	room = Node3D.new()
	root.add_child(room)
	wall(Vector3(-10, 2, 0), Vector3(0.5, 6, 30))          # Hides everything west of x = -10 from the origin.
	var enemy := body(Vector3.ZERO)
	await physics_frame
	await physics_frame
	var space := room.get_world_3d().direct_space_state
	check("open spot is seen", Picker.seen(Vector3(20, 0, 0), [enemy], space))
	check("spot behind the wall is hidden", not Picker.seen(Vector3(-20, 0, 0), [enemy], space))
	var shield := body(Vector3(10, 0, 0))
	await physics_frame
	check("another player does not hide a spot", Picker.seen(Vector3(20, 0, 0), [enemy, shield], space))
	shield.free()

	var t := tally(spots([Vector3(25, 0, 0), Vector3(-20, 0, 0)]), [enemy])
	check("hidden spot beats a farther one in view", t.keys() == [1], str(t))
	t = tally(spots([Vector3(40, 0, 0), Vector3(-12, 0, 0)]), [enemy])
	check("a hidden spot close to the enemy does not win", t.keys() == [0], str(t))
	t = tally(spots([Vector3(-20, 0, 0), Vector3(-21, 0, 3), Vector3(-19, 0, -3), Vector3(-18, 0, 5)]), [enemy])
	check("random among the best three", t.size() == 3 and not t.has(3) and t.values().min() > TRIES / 6, str(t))
	t = tally(spots([Vector3(-30, 0, 0), Vector3(-15, 0, 0)]), [enemy])
	check("clearly worse spots stay out of the pool", t.keys() == [0], str(t))
	var pair := spots([Vector3(-20, 0, 0), Vector3(-20, 0, 8)])
	t = tally(pair, [enemy], [pair[0].global_position])
	check("a position assigned this round is avoided", t.keys() == [1], str(t))
	t = tally(pair, [])
	check("alone: first spot", t.keys() == [0], str(t))
	room.free()

	var game: Node = load("res://game.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	game.host(PORT, false, "", {"map": "dock2", "fraglimit": 0, "timelimit": 0, "bots": 8, "botskill": 1})
	while game.players.get_child_count() < 8 or game.bots.nav == null or not game.bots.nav.baked:
		await physics_frame
	var closest := INF
	for round_i in 20:                                     # What net/match_flow.gd does at match start.
		var taken := []
		for id in game.roster:
			taken.append(game.respawn_player(id, taken))
		for i in taken.size():
			for j in i:
				closest = minf(closest, taken[i].distance_to(taken[j]))
	check("eight players start on eight different spots", closest > 2.0, "closest=%.1f m" % closest)
	game.leave()
	print("ALL PASS" if fails == 0 else "FAILURES: %d" % fails)
	quit(1 if fails else 0)
