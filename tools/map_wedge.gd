extends SceneTree
## Find crevices that hold a player: between a slope too steep to stand on and a wall, or between two such slopes.
##   godot --headless --fixed-fps 120 -s tools/map_wedge.gd [-- <map id> ...]     (default: every deathmatch map)
## Real players (player.gd) are dropped every meter on and around every slope over 30 degrees. After settling, each
## walks in eight directions. WEDGE = it got less than MIN_MOVE away in every direction; exit code 1.
## HANG = it came to rest between two surfaces without standing on either: it cannot jump there and its fall speed keeps
## growing, even if it can walk out. Such pockets can be a few centimeters wider than a player, so slopes nobody can stand on
## are sampled every FINE meters, but only where something keeps a body from sliding down.
## Players here do not collide with each other, so a batch shares one map.

const PLAYER := preload("res://player/player.tscn")
const Exceptions := preload("res://tools/map_exceptions.gd")
const TILTED := 0.87                       # Normals below this (over 30 degrees) are tested; 0.7 is the walkable limit.
const BATCH := 150
const STEP := 1.0                          # Coarse is enough: players slide into the crevices by themselves.
const TOO_STEEP := 0.7                     # Nobody stands on normals below this.
const FINE := 0.125
const HALF := 0.47                         # Half the player's width.
const HANG_TICKS := 10                     # A body that stays in place this long without floor hangs.
const HANG_SPEED := 5.0                    # m/s it has gathered by then without moving.
const NEAR := 0.6                          # Also drop this close to a steep surface.
const SETTLE := 110                        # Ticks after the drop.
const MERGE := 0.4
const WALK := 30                           # Ticks per direction.
const MIN_MOVE := 0.6
const CELL := 1.5                          # Reported places are at least this far apart.


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var ids := OS.get_cmdline_user_args()
	var found := 0
	for info in MapList.LIST:
		if ids.is_empty() or info.id in ids:
			found += await _scan(info)
	print("%s (%d)" % ["CLEAN" if found == 0 else "WEDGES", found])
	quit(1 if found else 0)


func _scan(info: Dictionary) -> int:
	var m: Node3D = load(info.scene).instantiate()
	root.add_child(m)
	for i in 4:
		await physics_frame
	var starts := _starts(m.get_world_3d().direct_space_state)
	print("%s: %d drops" % [info.id, starts.size()])
	var players: Array[CharacterBody3D] = []
	for i in mini(BATCH, starts.size()):
		var p: CharacterBody3D = PLAYER.instantiate()
		m.add_child(p)
		p.collision_layer = 0
		p.set_process(false)
		for c in p.get_children():         # Weapons, HUD and sounds only cost time here.
			if not c is CollisionShape3D and c.name != "Head":
				c.process_mode = Node.PROCESS_MODE_DISABLED
		players.append(p)
	# Where does everybody come to rest? Neighbors that slide to the same spot count once.
	var rest := {}
	var hangs: Array[Vector3] = []
	for from in range(0, starts.size(), BATCH):
		var n := mini(BATCH, starts.size() - from)
		for i in n:
			_put(players[i], starts[from + i])
		for t in SETTLE:
			await physics_frame
		var before := players.map(func(p: CharacterBody3D) -> Vector3: return p.global_position)
		for t in HANG_TICKS:
			await physics_frame
		for i in n:
			var at := players[i].global_position
			if not players[i].is_on_floor() and players[i].velocity.y < -HANG_SPEED and at.distance_to(before[i]) < 0.01 \
					and hangs.all(func(q: Vector3) -> bool: return q.distance_to(at) > CELL):
				hangs.append(at)
			if at.y > -30.0:
				rest[(at / MERGE).round()] = at
	var spots := rest.values()
	var places: Array[Vector3] = []
	for from in range(0, spots.size(), BATCH):
		var n := mini(BATCH, spots.size() - from)
		var moved: Array[float] = []
		moved.resize(n)
		moved.fill(0.0)
		for dir in 8:
			for i in n:
				_put(players[i], spots[from + i], dir * PI / 4.0)
			Input.action_press("move_forward")
			for t in WALK:
				await physics_frame
			Input.action_release("move_forward")
			for i in n:
				moved[i] = maxf(moved[i], players[i].global_position.distance_to(spots[from + i]))
		for i in n:
			var at: Vector3 = spots[from + i]
			if moved[i] < MIN_MOVE and places.all(func(q: Vector3) -> bool: return q.distance_to(at) > CELL):
				places.append(at)
	print("%s: %d drops, %d resting spots, %d places hold a player, %d leave it hanging" % [info.id, starts.size(),
			spots.size(), places.size(), hangs.size()])
	var known := Exceptions.new(info.id, "wedge")
	var open := 0
	for kind: String in ["WEDGE", "HANG"]:
		for q in places if kind == "WEDGE" else hangs:
			var why := known.accepted(kind, q)
			open += 1 if why.is_empty() else 0
			print("  %s at %.1v%s" % [kind if why.is_empty() else "ok", q, "" if why.is_empty() else "  [%s]" % why])
	known.report_unused()
	m.free()
	await process_frame
	return open


func _put(p: CharacterBody3D, at: Vector3, yaw := 0.0) -> void:
	p.global_position = at
	p.velocity = Vector3.ZERO
	p.head.rotation.y = yaw


## Points above slopes and right beside them where a standing body has room, and closer ones above too steep slopes.
func _starts(space: PhysicsDirectSpaceState3D) -> Array[Vector3]:
	var out: Array[Vector3] = []
	var every := roundi(STEP / FINE)
	var reach := roundi(47.0 / FINE)
	for xi in range(-reach, reach + 1):
		for zi in range(-reach, reach + 1):
			var coarse := xi % every == 0 and zi % every == 0
			var top := 16.0
			for layer in 6:
				var from := Vector3(xi * FINE + 0.11, top, zi * FINE + 0.11)
				var hit := _down(space, from)
				if hit.is_empty():
					break
				var at: Vector3 = hit.position
				top = at.y - 0.5
				if coarse and _beside_slope(space, hit):
					for lift: float in [1.0, 2.0, 3.0]:             # Lowest height with room for the body.
						if _fits(space, at + Vector3.UP * lift, 0.98):
							out.append(at + Vector3.UP * lift)
							break
				if hit.normal.y < TOO_STEEP and hit.normal.y > 0.05:
					# Height at which the uphill edge of the body touches the slope, and one step of sliding down it.
					var n: Vector3 = hit.normal
					var on := at + Vector3.UP * (HALF * (absf(n.x) + absf(n.z)) / n.y + 0.02)
					var down := (Vector3.DOWN - n * Vector3.DOWN.dot(n)).normalized() * FINE
					if _fits(space, on, HALF * 2.0) and not _fits(space, on + down, HALF * 2.0):
						out.append(on)
	return out


func _beside_slope(space: PhysicsDirectSpaceState3D, hit: Dictionary) -> bool:
	if hit.normal.y < TILTED and hit.normal.y > 0.05:
		return true
	for d: Vector3 in [Vector3.LEFT, Vector3.RIGHT, Vector3.FORWARD, Vector3.BACK]:
		var side := _down(space, hit.position + d * NEAR + Vector3.UP * 1.5)
		if not side.is_empty() and side.normal.y < TILTED and side.normal.y > 0.05:
			return true
	return false


func _fits(space: PhysicsDirectSpaceState3D, feet: Vector3, width: float) -> bool:
	var body := PhysicsShapeQueryParameters3D.new()
	body.shape = BoxShape3D.new()
	(body.shape as BoxShape3D).size = Vector3(width, 1.7, width)
	body.collision_mask = 1
	body.transform.origin = feet + Vector3.UP * 0.88
	return space.intersect_shape(body, 1).is_empty()


func _down(space: PhysicsDirectSpaceState3D, from: Vector3) -> Dictionary:
	return space.intersect_ray(PhysicsRayQueryParameters3D.create(from, Vector3(from.x, -8.0, from.z), 1))
