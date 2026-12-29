extends Node
## Bot decisions run before player physics and populate player.bot_cmd.
## Movement and weapons share player/player.gd / weapon_manager.gd with human players,
## so bots obey the same Q3 physics and can strafe jump.
##
## Decision priorities:
##   Goals: pursue visible enemies when strong, score useful items, otherwise roam.
##   Movement: follow navmesh paths and use trainer-derived strafe angles on long straights.
##   Air: flights over a void and jump-pad flights are steered to their landing; gap links are jumped at a run.
##   Combat: reaction delay, tracking lag, limited turning, aim error, and distance-based weapon selection.
##   Skills 1-5 vary reaction, tracking lag, turning, accuracy, strafing, dodging, and item timing.

const U := 32.0
const StrafeHud := preload("res://ui/strafe_hud.gd")
const EYE := 0.85                      # Player origin to eye height, approximately 26u.

#                       1      2      3      4      5
const REACTION :=     [0.55,  0.42,  0.30,  0.20,  0.12]   # Seconds between spotting an enemy and firing.
const TURN_RATE :=    [220.0, 330.0, 480.0, 700.0, 1000.0] # Degrees per second.
const AIM_ERROR :=    [6.5,   5.0,   3.8,   3.0,   2.3]    # Degrees.
# Seconds of perception delay: aim uses the enemy's position and velocity from this long ago, extrapolated.
# Steady movement is still tracked; dodges and direction changes are missed, as with human tracking.
const TRACK_LAG :=    [0.40,  0.33,  0.26,  0.21,  0.17]
const VIEW_RANGE := 75.0               # Meters.
const GOAL_STICKINESS := 1.25         # Score bonus for the item already being collected.
const PATH_CANDIDATES := 3             # Items rescored by path length on each goal decision.
const READY_RANGE := 15.0              # Meters: distance assumed when choosing a weapon with no enemy in sight.
const INVIS_NOTICE := 4.0              # Meters at which bots notice an invisible player.
const AIR_STEP := 0.05                 # Seconds per traced segment of a predicted flight.
const AIR_SPAN := 2.5                  # Longest flight predicted (s).
const AIR_SLACK := 0.2                 # Landing error (m) not worth steering for.
const AIR_SHORT := -0.9                # Coming down this far (m) short of a navmesh point still catches the floor:
                                       # the navmesh is inset 0.5 m and half a body is 0.47 m.
const PAD_SPREAD := 3.0                # Meters from a pad's landing where a launch from the trigger's rim may come down.
const MAX_LEDGE_DRIFT := 1.5           # Sideways m/s allowed at a ledge jump; it lasts about 0.6 s.
const EDGE_DROP := 1.0                 # Meters: floor further down than this lies beyond an edge.
const ROUTE_AHEAD := 6.0               # Meters of path looked at to tell how far down it leads.
const BRAKING := 130.0                 # m/s^2 of friction plus pressing back, at about run speed.
const GAP_TIME := 2.0                  # Seconds for the run-up to a gap jump before starting over.

var player: CharacterBody3D
var skill := 3
var forced_goal := Vector3.INF         # Test hook: override the destination.

var _goal := Vector3.INF
var _goal_item: Node
var _intent := ""                     # Current intent; log only when it changes.
var _avoid := {}                       # Item index -> exclusion deadline after a failed route.
var _candidates: Array = []            # Items [rough score, item, value] whose path is still to be scored.
var _best_item: Node                   # Best candidate scored so far.
var _best_score := 0.0
var _path := PackedVector3Array()
var _path_i := 0
var _repath := 0.0
var _rethink := 0.0
var _enemy: Node3D
var _seen_time := 0.0
var _enemy_prev := Vector3.ZERO
var _enemy_vel := Vector3.ZERO
var _err := Vector2.ZERO               # Aim error as yaw/pitch in radians.
var _clock := 0.0                      # Seconds of bot thinking time, for the tracking history.
var _hist: Array = []                  # [time, enemy position, smoothed velocity], oldest first.
var _err_timer := 0.0
var _dodge := 1.0
var _dodge_timer := 0.0
var _right := true                     # Current strafe-jump side.
var _stuck := 0.0
var _exact_end := 0.0                  # Until then waypoints are followed exactly, to get off a corner.
var _waiting := 0.0                    # Seconds at the end of the path beside an item that was not collected.
var _here := Vector3.INF               # Where the bot last was 2 m away from ...
var _here_t := 0.0                     # ... and for how long it has travelled without getting further.
var _last_pos := Vector3.INF
var _weapon_timer := 0.0
var strafe_jumping := false            # Test hook.
var _void_t := 0.0                     # Next time to recheck _void_beside.
var _void_side := false                # Cached: a void or hazard lies beside the straight ahead.
var _near_t := 0.0                     # Next time to recheck _void_near.
var _near_void := false                # Cached: a void or hazard lies within 2.5 m.
var _hazards: Array[AABB] = []         # The map's hazard volumes (maps/hazard.gd).
var _rise := PackedVector3Array()      # [takeoff, waypoint] for a validated ledge jump.
var _rise_end := 0.0
var _squaring := false                 # Shedding sideways speed before a ledge jump.
var _air_hold := false                 # Steer this flight to _air_to instead of along the path.
var _air_to := Vector3.INF             # Where to come down; INF when no floor is within reach.
var _pad := PackedVector3Array()       # [pad, landing] while flying from a jump pad to its landing.
var _air_t := 0.0                      # Next time to check the flight.
var _air_vy := 0.0                     # Vertical velocity at the last step.
var _gap := PackedVector3Array()       # [start, end] of the gap link during the run-up.
var _gap_end := 0.0                    # Deadline of the run-up.


func _ready() -> void:
	process_physics_priority = -1      # Choose inputs before the player moves.
	_dodge_timer = randf()
	for h in get_tree().get_nodes_in_group("hazards"):
		_hazards.append(h.world_box().grow(0.05))


## Select from a five-skill table (REACTION, TURN_RATE, AIM_ERROR).
func _s(table: Array) -> float:
	return table[clampi(skill, 1, 5) - 1]


func _physics_process(delta: float) -> void:
	var cmd: Dictionary = player.bot_cmd
	cmd.forward = 0.0
	cmd.side = 0.0
	cmd.jump = false
	cmd.crouch = false
	cmd.fire = false
	strafe_jumping = false
	_squaring = false
	var game: Node = player.online_game()
	if player.dead or game == null or game.bots.nav == null or not game.bots.nav.baked:
		_path = PackedVector3Array()
		_candidates.clear()
		_enemy = null
		_air_hold = false
		_rise.clear()
		_pad.clear()
		_gap.clear()
		return
	if player.is_frozen():
		return
	var pos := player.global_position
	if _last_pos != Vector3.INF and pos.distance_to(_last_pos) > 4.0:
		_path = PackedVector3Array()      # Respawn or teleport.
		_candidates.clear()
		_rethink = 0.0
		_gap.clear()
		_rise.clear()
	var nav: Node = game.bots.nav

	_update_enemy(game, delta)
	_check_flight(nav, pos)
	_rethink -= delta
	if _rethink <= 0.0 and (_candidates.is_empty() or forced_goal != Vector3.INF):
		_rethink = 0.5
		_choose_goal(game, nav)
	_repath -= delta
	if _goal != Vector3.INF and not _air_hold and _gap.is_empty() and _rise.is_empty() and (_repath <= 0.0 or _path_i >= _path.size()):
		_repath = 0.35
		_path = nav.path(pos, _goal)
		_path_i = 1 if _path.size() > 1 else 0

	var move := _air_heading(pos) if _air_hold else _follow_path(nav, pos)
	# The navmesh radius equals the box half-width, so a path that cuts a corner can catch a box corner on a door
	# jamb. While pressed against a wall without moving, steer away from it to slide off the corner.
	if move != Vector3.ZERO and _stuck > 0.15 and player.is_on_wall():
		var n := player.get_wall_normal()
		n.y = 0.0
		if n.length() > 0.1:
			move = (move + n.normalized() * 0.8).normalized()
	if _enemy:
		_combat(delta, move)
	else:
		# Out of combat, keep the best mid-range weapon ready so a fresh pickup is in hand at the next fight.
		_weapon_timer -= delta
		if _weapon_timer <= 0.0:
			_weapon_timer = 0.6
			_pick_weapon(player.get_node("Weapons"), READY_RANGE)
		_travel(delta, move)
	if _air_hold:
		_steer_flight(pos)
	elif _gap.is_empty() or not _run_gap(nav, pos):
		_edge_guard(pos)
	_stuck_check(delta, move)
	_last_pos = pos


# ---------------------------------------------------------------- Goals

## Reconsider the goal every 0.5 seconds, in priority order:
##   1. Pursue a visible enemy when _strength >= 1.
##   2. Maximize item value / (path length + 8), balancing nearby small pickups against distant major items;
##      the best few by straight-line distance are rescored by path; the current item keeps a bonus.
##      The paths are queried one per physics step for all bots (bot_nav.gd), so this decision ends some steps later.
##   3. Approach the nearest enemy when strength >= 0.7, approximating sound awareness.
##   4. Roam to a random navmesh point.
## Exclude items marked unreachable by _stuck_check for 15 seconds.
func _choose_goal(game: Node, nav: Node) -> void:
	_candidates.clear()
	if forced_goal != Vector3.INF:
		_goal = forced_goal
		_goal_item = null
		return
	var pos := player.global_position
	# Pursue visible enemies when strong enough.
	if _enemy and _strength() >= 1.0:
		_goal = _enemy.global_position
		_set_intent("pursue target=%s" % _enemy.display_name)
		return
	var now := Time.get_ticks_msec() / 1000.0
	# Rank with a portal-aware distance estimate, then rescore the top few and current goal by actual travel:
	# a straight line can pass right over an item that is a long walk away, and goals then flip back and
	# forth (round-3 map_stats: a foundry bot dithered between Mega and the lightning gun for a minute).
	var cands: Array = []                  # [score, item, value]
	for it: Node in game.item_sync.all_items():
		if _avoid.get(it.index, 0.0) > now or not it.get("resting") and it.index >= game.item_sync.DROP_BASE:
			continue
		var d: float = nav.estimate_distance(pos, it.global_position)
		var ok: bool = it.available
		if not ok and skill >= 4 and not game.item_sync.is_available(it.index):
			# Higher skills anticipate item respawns and travel in time to collect them.
			ok = game.item_sync.respawn_left(it.index) < d / (320.0 / U) + 1.0
		if not ok:
			continue
		var v := _item_value(it.def)
		if v > 0.0:
			cands.append([v / (d + 8.0), it, v])
	cands.sort_custom(func(a, b): return a[0] > b[0])
	_candidates = cands.slice(0, PATH_CANDIDATES) \
			+ cands.slice(PATH_CANDIDATES).filter(func(c): return c[1] == _goal_item)
	_best_item = null
	_best_score = 0.0
	if _candidates.is_empty():
		_finish_goal(game, nav)
	else:
		nav.queue_goal_scoring(self)


## Whether a goal decision still waits for path queries.
func is_scoring() -> bool:
	return not _candidates.is_empty()


## Score the next candidate by its path length; the last one completes the decision.
func score_next_candidate(nav: Node) -> void:
	var c: Array = _candidates.pop_front()
	if is_instance_valid(c[1]):                # A dropped item may be gone by now.
		var route: PackedVector3Array = nav.path(player.global_position, c[1].global_position)
		if route.size() >= 2:                  # Otherwise unreachable from here.
			var score: float = c[2] / (nav.travel_distance(route) + 8.0)
			if c[1] == _goal_item:
				score *= GOAL_STICKINESS       # Switch only for a clearly better item.
			if score > _best_score:
				_best_score = score
				_best_item = c[1]
	if _candidates.is_empty():
		_finish_goal(player.online_game(), nav)


## Take the best scored item, or fall back to an enemy or roaming.
func _finish_goal(game: Node, nav: Node) -> void:
	var pos := player.global_position
	var best: Node = _best_item if is_instance_valid(_best_item) else null
	if best:
		_set_intent("collect item=%s" % best.item_id)
		if best != _goal_item or _goal != best.global_position:     # A pursuit since then moved the goal.
			_goal_item = best
			_goal = best.global_position
			_path = PackedVector3Array()
		return
	_goal_item = null
	# With no useful pickups, approach the nearest enemy as if hearing shots or footsteps.
	if _strength() >= 0.7:
		var near: Node3D = null
		var nd := INF
		for p in game.players.get_children():
			if p != player and p is CharacterBody3D and not p.dead:
				var d := pos.distance_to(p.global_position)
				if d < nd:
					nd = d
					near = p
		if near:
			_goal = near.global_position
			_set_intent("seek target=%s" % near.display_name)
			return
	_set_intent("roam")
	if _goal == Vector3.INF or pos.distance_to(_goal) < 2.0:
		_goal = nav.random_point()
		_path = PackedVector3Array()


func _set_intent(text: String) -> void:
	if text != _intent:
		_intent = text
		if Log.enabled(Log.Level.DEBUG):
			Log.debug("bot", "Intent changed: player=%s intent=%s health=%d armor=%d" % [player.display_name, text, player.health, player.armor])


## Hand-tuned item utility; zero means no interest.
##   Quad 100, other powerups 50-75, Mega 80, strong weapons 55-70, red armor 60, yellow armor 40; health depends on need, minor items are opportunistic.
func _item_value(d: Dictionary) -> float:
	if not player.can_pick_up(d):
		return 0.0
	var w: Node = player.get_node("Weapons")
	match d.type:
		"powerup":
			return {"quad": 100.0, "haste": 75.0, "regen": 75.0, "battlesuit": 65.0}.get(d.id, 50.0)
		"health":
			if d.id == "health_mega":
				return 80.0
			if d.id == "health_small":
				return 4.0
			return (100.0 - player.health) * 0.9 + 4.0
		"armor":
			if d.id == "armor_shard":
				return 5.0
			return 60.0 if d.id == "armor_body" else 40.0
		"weapon":
			var i := WeaponDefs.index_of(d.weapon)
			if not w.owned[i]:
				return {"rl": 70.0, "rg": 60.0, "lg": 55.0, "pg": 40.0, "sg": 25.0, "gl": 15.0}.get(d.weapon, 10.0)
			return 8.0 if w.ammo[i] < int(d.amount) else 2.0
		"ammo":
			var j := WeaponDefs.index_of(d.weapon)
			return 10.0 if w.owned[j] and w.ammo[j] < int(d.amount) * 2 else 0.0
	return 0.0


## Strength >= 1.0 permits pursuit.
func _strength() -> float:
	var w: Node = player.get_node("Weapons")
	var good := 0
	for id in ["rl", "rg", "lg", "pg"]:
		var i := WeaponDefs.index_of(id)
		if w.owned[i] and w.has_ammo(i):
			good += 1
	return (player.health + player.armor) / 125.0 * (1.0 if good > 0 else 0.6)


# ---------------------------------------------------------------- Path following

## Return the desired horizontal travel direction, or zero without a goal.
func _follow_path(nav: Node, pos: Vector3) -> Vector3:
	if not _rise.is_empty():
		return _flat(_rise[1] - pos).normalized()
	if _path.is_empty():
		if _goal == Vector3.INF:
			return Vector3.ZERO
		var d := _goal - pos
		d.y = 0.0
		return d.normalized() if d.length() > 0.5 else Vector3.ZERO
	# Normally a waypoint counts from a stride away, which cuts corners. With the body caught on one (foundry2's
	# casting-room gate post) that kept steering into the post for good, so go right up to the waypoint for a while.
	if _stuck > 0.15 and player.is_on_wall():
		_exact_end = _clock + 1.0
	var reached := 0.2 if _clock < _exact_end else 0.7
	while _path_i < _path.size():
		var p := _path[_path_i]
		var flat := Vector2(p.x - pos.x, p.z - pos.z).length()
		# The navmesh sits 0.2 m above the floor; a higher point is not reached from underneath.
		if flat < reached and absf(p.y - pos.y) < 1.6 and p.y - pos.y < 0.4:
			_path_i += 1
		else:
			break
	if _path_i >= _path.size():
		if is_instance_valid(_goal_item) and pos.distance_to(_goal) < 1.5 and not _goal_item.available:
			_rethink = 0.0
		return Vector3.ZERO
	var next := _path[_path_i]
	if _path_i > 0 and _gap.is_empty() and player.is_on_floor() and nav.gap(_path[_path_i - 1], next):
		_gap = PackedVector3Array([_path[_path_i - 1], next])
		_gap_end = _clock + GAP_TIME
	var dir := next - pos
	var up := dir.y
	dir.y = 0.0
	var flat_d := dir.length()
	# Jump for an ascending link; jump pads launch automatically.
	# For gap links, wait until reaching the edge before jumping.
	if up > 0.45 and player.is_on_floor() and (flat_d < 3.2 or (flat_d < 6.0 and _edge_ahead(pos, dir / maxf(flat_d, 0.01)))) \
			and (_stuck > 0.1 or not _walkable_rise(pos, next) \
			and not _lands_below_route(pos, _trace_flight(pos, _jump_velocity()).landing)) \
			and not _deadly_below(pos + player.velocity * 0.4):
		# Not when the jump at the current velocity would come down over a void: a bot turning onto a narrow
		# railless ramp (dock2's Mega bridge) took the rays' miss beside it for a ledge and jumped off.
		var ledge := _solid_ascent(pos, next)
		if ledge and _stuck <= 0.7:
			# The air hardly bends a flight: arriving fast from the side, the jump sails past the ledge. Brake first.
			var heading := dir / maxf(flat_d, 0.01)
			var drift := _flat(player.velocity) - heading * _flat(player.velocity).dot(heading)
			if drift.length() > MAX_LEDGE_DRIFT:
				_squaring = true
				return (heading * MAX_LEDGE_DRIFT - drift).normalized()
		player.bot_cmd.jump = true
		if ledge:
			_rise = PackedVector3Array([pos, next])
			_rise_end = _clock + 1.0
	# Crouch under low ceilings.
	if _low_ceiling(pos, dir.normalized() if flat_d > 0.01 else Vector3.ZERO, up <= 0.45):
		player.bot_cmd.crouch = true
	return dir / flat_d if flat_d > 0.01 else Vector3.ZERO


## No floor 0.75 m ahead indicates a takeoff edge for a gap jump.
func _edge_ahead(pos: Vector3, dir: Vector3) -> bool:
	var space := player.get_world_3d().direct_space_state
	var from := pos + dir * 0.75 + Vector3.UP * 0.3
	var q := PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * 0.8, Damage.HIT_MASK)
	q.exclude = [player.get_rid()]
	return space.intersect_ray(q).is_empty()


## True when the floor between pos and to follows the straight line within 0.25 m (stairs or a ramp), so the
## rise can be walked. Jumping there was harmful: airborne bots cannot turn, so a jump at a stair foot
## overshot the doorway beside it (round-3 map_stats stuck spots in radiator2's tunnels). Once the bot has
## stalled (a stair riser it cannot step over while scraping a rail) it jumps as before.
func _walkable_rise(pos: Vector3, to: Vector3) -> bool:
	var space := player.get_world_3d().direct_space_state
	for f in [0.25, 0.5, 0.75]:
		var p := pos.lerp(to, f)
		var q := PhysicsRayQueryParameters3D.create(p + Vector3.UP * 1.0, p + Vector3.DOWN * 1.0, Damage.HIT_MASK)
		q.exclude = [player.get_rid()]
		var hit := space.intersect_ray(q)
		if hit.is_empty() or absf(hit.position.y - p.y) > 0.25:
			return false
	return true


## Validate an ordinary ledge jump over safe floor before bypassing conservative air steering.
## A shallow recess beside a crate is safe; a void, hazard or deep drop is not.
## Gap jumps, excessive rises, sideward knockback and jump-pad launches keep their existing flight handling.
func _solid_ascent(pos: Vector3, waypoint: Vector3) -> bool:
	var rise := waypoint.y - pos.y
	var max_rise: float = player.jump_speed * player.jump_speed / (2.0 * player.gravity * U) + player.step_size / U
	var distance := _flat(waypoint - pos).length()
	if rise <= 0.45 or rise > max_rise or distance > 3.2:
		return false
	var steps := maxi(1, ceili(distance / 0.25))
	for i in range(steps + 1):
		var sample := pos.lerp(waypoint, float(i) / steps)
		var hit := _map_ray(Vector3(sample.x, waypoint.y + 0.5, sample.z), sample + Vector3.DOWN * 12.0)
		if hit.is_empty() or hit.normal.y < 0.7 or _in_hazard(hit.position) \
				or hit.position.y < pos.y - max_rise or hit.position.y > waypoint.y + 0.1:
			return false
	return true


## Crouch if standing height is obstructed overhead or 1.2 m ahead.
## An ascending link tests overhead only: its destination slab is a floor, not a low ceiling.
func _low_ceiling(pos: Vector3, dir: Vector3, check_ahead := true) -> bool:
	var space := player.get_world_3d().direct_space_state
	for ahead in ([0.0, 1.2] if check_ahead else [0.0]):
		var base: Vector3 = pos + dir * ahead + Vector3.UP * 0.3
		var q := PhysicsRayQueryParameters3D.create(base, base + Vector3.UP * 1.55, Damage.HIT_MASK)
		q.exclude = [player.get_rid()]
		if not space.intersect_ray(q).is_empty():
			return true
	return false


## Measure a straight run across successive aligned path segments.
func _straight_ahead(pos: Vector3, dir: Vector3) -> float:
	var dist := 0.0
	var prev := pos
	for i in range(_path_i, _path.size()):
		var seg := _path[i] - prev
		seg.y = 0.0
		if seg.length() > 0.01 and seg.normalized().dot(dir) < 0.94:
			break
		if absf(_path[i].y - prev.y) > 0.4:
			break
		dist += seg.length()
		prev = _path[i]
	return dist


# ---------------------------------------------------------------- Movement

## Travel without a visible enemy.
##   Strafe jump at skill >= 3 with >12 m of straight path and speed >250 ups:
##     hold forward, strafe, and jump at the optimal StrafeHud.zones angle to velocity.
##     Switch _right to bend toward the goal, producing connected arcs.
##   Otherwise face the path and run; travel turning is twice combat turning speed.
func _travel(delta: float, move: Vector3) -> void:
	var cmd: Dictionary = player.bot_cmd
	_turn_pitch_to(0.0, delta)
	if move == Vector3.ZERO:
		return
	var pos := player.global_position
	var vel := player.velocity * U
	var hv := Vector2(vel.x, vel.z)
	var speed := hv.length()
	var target_yaw := atan2(-move.x, -move.z)
	if _air_hold or not _gap.is_empty():
		_turn_yaw_to(target_yaw, delta, 2.0)
		return
	# Strafe jump requires skill >= 3, a sufficiently long straight and no void beside it: the arcs swing
	# up to a few meters off the path line (dock2 chasm, round-3 map_stats: 40% of deaths were falls).
	var straight := _straight_ahead(pos, move)
	var safe_line := straight <= 12.0 or not _void_beside(pos, move)
	if skill >= 3 and not cmd.crouch and straight > 12.0 and speed > 250.0 and safe_line:
		var vy := atan2(-vel.x, -vel.z)
		var diff := wrapf(target_yaw - vy, -PI, PI)
		if absf(diff) < deg_to_rad(40.0):
			if absf(diff) > 0.04:
				_right = diff < 0.0                 # A goal to the right of velocity requires a rightward turn.
			var z: Dictionary = StrafeHud.zones(maxf(speed, player.run_speed() + 1.0), player.run_speed(),
					player.air_accel * player.run_speed() / Engine.physics_ticks_per_second)
			var aim: float = z.target
			player.head.rotation.y = (vy - aim + PI / 4.0) if _right else (vy + aim - PI / 4.0)
			cmd.forward = 1.0
			cmd.side = 1.0 if _right else -1.0
			cmd.jump = true
			strafe_jumping = true
			return
	# Ordinary travel: face the path and run; jump during acceleration too.
	_turn_yaw_to(target_yaw, delta, 2.0)
	if _squaring or not _rise.is_empty():
		# Push along the move itself: "forward" still points elsewhere until the turn is done.
		_steer(move)
		return
	cmd.forward = 1.0
	if skill >= 3 and straight > 12.0 and safe_line and absf(wrapf(target_yaw - player.head.rotation.y, -PI, PI)) < 0.2:
		cmd.jump = true


## True when the ground under p is missing within 12 m or lies inside a hazard (maps/hazard.gd): a fall there
## kills. A grate or bridge above a hazard box is safe ground. Other characters are not ground: the ray
## skips them, so a bot standing or falling below does not make the void look safe.
func _deadly_below(p: Vector3) -> bool:
	var hit := _map_ray(p + Vector3.UP * 0.5, p + Vector3.DOWN * 12.0)
	return hit.is_empty() or _in_hazard(hit.position)


## First surface of the map between two points, or {}.
func _map_ray(from: Vector3, to: Vector3) -> Dictionary:
	var space := player.get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(from, to, Damage.HIT_MASK)
	q.exclude = [player.get_rid()]
	var hit := space.intersect_ray(q)
	for i in 3:
		if hit.is_empty() or not hit.collider is CharacterBody3D:
			return hit
		q.exclude = q.exclude + [hit.rid]
		hit = space.intersect_ray(q)
	return {} if hit.is_empty() or hit.collider is CharacterBody3D else hit


func _in_hazard(p: Vector3) -> bool:
	return _hazards.any(func(box: AABB) -> bool: return box.has_point(p))


## Sample eight directions 2.5 m around pos; rechecked every 0.25 s.
func _void_near(pos: Vector3) -> bool:
	if _clock < _near_t:
		return _near_void
	_near_t = _clock + 0.25
	_near_void = false
	for i in 8:
		var a := TAU * i / 8.0
		if _deadly_below(pos + Vector3(cos(a), 0.0, sin(a)) * 2.5):
			_near_void = true
			break
	return _near_void


## Sample 3 m to both sides of the straight ahead (every 3 m up to 15 m); rechecked every 0.25 s.
func _void_beside(pos: Vector3, dir: Vector3) -> bool:
	if _clock < _void_t:
		return _void_side
	_void_t = _clock + 0.25
	var side := Vector3(-dir.z, 0.0, dir.x)
	_void_side = false
	for i in range(1, 6):
		var c := pos + dir * (3.0 * i)
		if _deadly_below(c + side * 3.0) or _deadly_below(c - side * 3.0):
			_void_side = true
			break
	return _void_side


## A rising waypoint may put the next floor above the usual downward ray's origin.
## Only accept that floor when it is within jumping/stepping height and lies along the active path.
## Unrelated overhead platforms and sideward dodges must still count as a dangerous drop.
func _deadly_ahead(pos: Vector3, ahead: Vector3) -> bool:
	if not _deadly_below(ahead):
		return false
	if _path_i >= _path.size():
		return true
	var waypoint := _path[_path_i]
	var rise := waypoint.y - pos.y
	var max_rise: float = player.jump_speed * player.jump_speed / (2.0 * player.gravity * U) + player.step_size / U
	var toward := _flat(waypoint - pos)
	var sample := _flat(ahead - pos)
	if rise <= 0.45 or rise > max_rise or toward.normalized().dot(sample.normalized()) < 0.9:
		return true
	var top := Vector3(ahead.x, waypoint.y + 0.5, ahead.z)
	var hit := _map_ray(top, ahead + Vector3.DOWN * 12.0)
	return hit.is_empty() or hit.normal.y < 0.7 or _in_hazard(hit.position) \
			or hit.position.y > waypoint.y + 0.1 or hit.position.y < pos.y - 0.5


## On the ground, cancel input that would carry the bot off an edge into a void or hazard: check 1.2 m ahead in
## the pressed direction and 0.25 s ahead at the current velocity (brake against it, unless the next waypoint
## is right there in the direction of travel, on safe ground). Q3 bots get the same
## from their AAS reachability; ours steer straight at waypoints and dodge without looking down.
func _edge_guard(pos: Vector3) -> void:
	if not player.is_on_floor():
		return
	var cmd: Dictionary = player.bot_cmd
	# No hops next to a void: airborne bots can hardly turn or brake, and hopping bots cut the corner round the
	# end of dock2's chasm (round-3 map_stats). A dodging hop covers 7 m, so further away look where it would
	# come down. Jumping free when stuck still works.
	if cmd.jump and _rise.is_empty() and _stuck <= 0.7 and (_void_near(pos) or _bad_hop(pos)):
		cmd.jump = false
	var fwd: Vector3 = -player.head.global_basis.z
	var right: Vector3 = player.head.global_basis.x
	fwd.y = 0.0
	right.y = 0.0
	fwd = fwd.normalized()
	right = right.normalized()
	var wish: Vector3 = fwd * cmd.forward + right * cmd.side
	if wish.length() > 0.1 and _deadly_ahead(pos, pos + wish.normalized() * 1.2):
		var keep_f: Vector3 = fwd * cmd.forward
		var keep_s: Vector3 = right * cmd.side
		if cmd.side != 0.0 and not _deadly_ahead(pos, pos + keep_f.normalized() * 1.2 if cmd.forward != 0.0 else pos):
			cmd.side = 0.0
		elif cmd.forward != 0.0 and not _deadly_ahead(pos, pos + keep_s.normalized() * 1.2 if cmd.side != 0.0 else pos):
			cmd.forward = 0.0
		else:
			cmd.forward = 0.0
			cmd.side = 0.0
		cmd.jump = false
	var hv := Vector3(player.velocity.x, 0.0, player.velocity.z)
	# A path waypoint just ahead on safe ground (a jump pad by the edge) is where the bot means to go. One a storey
	# below is not: the bot flies over it at run speed.
	var wp_near := false
	if _path_i < _path.size():
		var wp := _path[_path_i]
		var to_wp := Vector3(wp.x - pos.x, 0.0, wp.z - pos.z)
		wp_near = to_wp.length() < hv.length() * 0.25 + 0.5 and to_wp.normalized().dot(hv.normalized()) > 0.9 \
				and wp.y > pos.y - EDGE_DROP and not _deadly_below(wp)
	if hv.length() > 2.0 and not wp_near and (_deadly_ahead(pos, pos + hv * 0.25) or _runs_off(pos, pos + hv * 0.25, hv)):
		var back := -hv.normalized()                # Brake: press against the velocity.
		cmd.forward = signf(fwd.dot(back)) if absf(fwd.dot(back)) > 0.38 else 0.0
		cmd.side = signf(right.dot(back)) if absf(right.dot(back)) > 0.38 else 0.0
		cmd.jump = false


## A lower floor beyond an edge is no help to a bot too fast to land on it: at run speed the 4 m drop from mooring's
## deck carries it clean over the 4 m wide gallery below. p: where the bot will be, at the height it stands now.
func _overshoots(p: Vector3, hv: Vector3) -> bool:
	return _map_ray(p + Vector3.UP * 0.5, p + Vector3.DOWN * EDGE_DROP).is_empty() \
			and _trace_flight(p, hv).landing == Vector3.INF


## Travelling, a fall onto the floor below costs the whole climb again. Bots that turned a corner of a catwalk at full
## speed (the Mega on radiator2 and mineshaft2) went over its edge time after time, and so did those that ran off
## tower2's fourth floor over the narrow third-floor lip they were to drop onto.
## True when a flight comes down lower than anywhere the next stretch of the path leads.
func _lands_below_route(pos: Vector3, landing: Vector3) -> bool:
	if _enemy or _path_i >= _path.size() or landing == Vector3.INF:
		return false
	# Falling short of a waypoint further up is no reason to stay: steering in the air makes up for it (arena's crates).
	var next := _flat(_path[_path_i] - pos)
	var flight := _flat(landing - pos)
	if _path[_path_i].y - pos.y > 0.45 and flight.length() < next.length() + 0.5 \
			and flight.normalized().dot(next.normalized()) > 0.7:
		return false
	var low := pos.y
	var length := 0.0
	for i in range(_path_i, _path.size()):
		low = minf(low, _path[i].y)
		length += pos.distance_to(_path[i]) if i == _path_i else _path[i].distance_to(_path[i - 1])
		if length > ROUTE_AHEAD:
			break
	return landing.y < low - EDGE_DROP


## Whether running on from p, a spot just ahead, ends in a void or below the route. The second ray starts higher, to
## find the floor of a ramp or stairs leading up.
func _runs_off(pos: Vector3, p: Vector3, hv: Vector3) -> bool:
	if not _map_ray(p + Vector3.UP * 0.5, p + Vector3.DOWN * EDGE_DROP).is_empty():
		return false
	var landing: Vector3 = _trace_flight(p, hv).landing
	return landing == Vector3.INF or (_map_ray(p + Vector3.UP * 1.6, p + Vector3.DOWN * EDGE_DROP).is_empty() \
			and _lands_below_route(pos, landing))


## Whether a jump from here ends in a void, slides into one after landing, or comes down below the route.
func _bad_hop(pos: Vector3) -> bool:
	var v := _jump_velocity()
	var landing: Vector3 = _trace_flight(pos, v).landing
	return not _stops_safely(landing, v) or _lands_below_route(pos, landing)


## Whether a flight that started at v comes down on safe floor (landing, from _trace_flight), and the bot can also stop
## there or fall onto a safe one after that.
func _stops_safely(landing: Vector3, v: Vector3) -> bool:
	if landing == Vector3.INF:
		return false
	var hv := _flat(v)
	return not _overshoots(landing + hv.normalized() * (hv.length_squared() / (2.0 * BRAKING) + hv.length() * 0.02), hv)


# ---------------------------------------------------------------- Air control

## Decide whether this flight needs steering and where it should come down; checked every 0.1 s, and at once
## when something throws the bot upward (a pad, an explosion).
## Path steering and dodging know nothing of the landing: a path queried from mid-air starts at the nearest
## floor, often the one just left, and following it braked the flight into the void. So flights that could
## end in a void, and every jump-pad flight, hold the landing they are heading for (BotFinishTravel_JumpPad,
## be_ai_move.c); knocked off course, the bot picks a floor it can still reach.
func _check_flight(nav: Node, pos: Vector3) -> void:
	var v := player.velocity
	if player.is_on_floor():
		_rise.clear()
		if _air_hold:
			_repath = 0.0                       # The old path led from where the flight began.
		_air_hold = false
		_pad.clear()
		_air_t = 0.0
		_air_vy = 0.0                           # A pad sets the speed while the body still counts as on the floor.
		return
	if v.y > _air_vy + 1.0:
		_air_t = 0.0
		_hold_pad_flight(nav, pos, v)
	_air_vy = v.y
	if not _rise.is_empty():
		var on_line := Geometry3D.get_closest_point_to_segment(_flat(pos), _flat(_rise[0]), _flat(_rise[1]))
		if _pad.is_empty() and _clock < _rise_end and pos.y >= _rise[0].y - 0.2 and _flat(pos).distance_to(on_line) < 1.0:
			_air_hold = false                 # Keep approaching the riser instead of steering back to takeoff.
			return
		_rise.clear()
	if _clock < _air_t:
		return
	_air_t = _clock + 0.1
	if _air_hold and _air_to != Vector3.INF and _air_spare(_air_to, pos, v) > -0.5:
		return                                  # On course, or able to get back on it.
	var flight := _trace_flight(pos, v)
	if not _pad.is_empty() and _pad[0].distance_to(flight.landing) < 2.5:
		# It bumped the floor overhead and is falling back onto the pad. Straight down would repeat that for ever:
		# move to the pad's far side, where the next launch has the most room.
		_air_to = _pad[0] + _flat(_pad[0] - _pad[1]).normalized()
		return
	_pad.clear()
	_air_hold = _air_hold or _risky(flight)
	if _air_hold:
		_air_to = _landing(nav, pos, v, flight)


## A pad launch holds the pad's own landing, whatever is in the way of the flight as it stands: every launch
## aims at the apex from wherever the trigger was touched, so one from the far rim can scrape a wall and one
## from the near rim passes under the floor it should reach.
func _hold_pad_flight(nav: Node, pos: Vector3, v: Vector3) -> void:
	if v.y * U < player.jump_speed * 1.1:
		return                                  # A jump, not a launch.
	var link: PackedVector3Array = nav.pad_link(pos)
	if link.is_empty():
		return                                  # An explosion elsewhere; an earlier pad's landing stays the aim.
	_pad = link
	var end := _pad[1]
	var there := pos + v * maxf(_fall_time(end.y, pos, v), 0.0)
	there = nav.closest(Vector3(there.x, end.y, there.z))
	_air_to = there if there.distance_to(end) < PAD_SPREAD else end
	_air_hold = true


## Velocity right after a jump from here.
func _jump_velocity() -> Vector3:
	return Vector3(player.velocity.x, player.jump_speed / U, player.velocity.z)


## Follow a flight without steering by sweeping the body: "points" (the feet) every AIR_STEP, "bump" when
## something overhead stops it, and the "landing", INF when it ends in a void or a hazard, or not within span
## seconds.
func _trace_flight(pos: Vector3, v: Vector3, span := AIR_SPAN) -> Dictionary:
	var g: float = player.gravity / U
	var at := Transform3D(player.global_basis, pos + Vector3.UP * 0.05)
	var points := PackedVector3Array([at.origin])
	var bump := false
	var hit := KinematicCollision3D.new()
	for i in ceili(span / AIR_STEP):
		var motion := v * AIR_STEP + Vector3.DOWN * (0.5 * g * AIR_STEP * AIR_STEP)
		v.y -= g * AIR_STEP
		if player.test_move(at, motion, hit) and not hit.get_collider() is CharacterBody3D:
			var normal := hit.get_normal()
			motion = hit.get_travel()
			if normal.y > 0.7:
				at.origin += motion
				return {"points": points, "bump": bump,
						"landing": Vector3.INF if _in_hazard(at.origin) else at.origin}
			bump = bump or normal.y < -0.1      # The edge of a slab touches with a slanted normal.
			v = v.slide(normal)                 # Blocked by a wall or a ceiling: carry on along it.
		at.origin += motion
		if _in_hazard(at.origin):
			break
		points.append(at.origin)
	return {"points": points, "bump": bump, "landing": Vector3.INF}


## True when a flight ends in a void, crosses one, or comes down within 2.5 m of one.
func _risky(flight: Dictionary) -> bool:
	if flight.landing == Vector3.INF:
		return true
	for i in 8:
		var a := TAU * i / 8.0
		if _deadly_below(flight.landing + Vector3(cos(a), 0.0, sin(a)) * 2.5):
			return true
	for i in range(0, flight.points.size(), 2):
		if _deadly_below(flight.points[i]):
			return true
	return false


## Where a flight should come down: where it is heading when that is safe, else the navmesh point it can reach
## with the most steering to spare. INF when there is none.
func _landing(nav: Node, pos: Vector3, v: Vector3, flight: Dictionary) -> Vector3:
	if flight.landing != Vector3.INF:
		var on_mesh: Vector3 = nav.closest(flight.landing)     # Pulls a landing on the rim half a meter inside.
		var near := on_mesh.distance_to(flight.landing) < 1.0 and _air_spare(on_mesh, pos, v) > 0.0
		return on_mesh if near else flight.landing
	var best := Vector3.INF
	var most := AIR_SHORT
	for i in range(0, flight.points.size(), 3):
		var c: Vector3 = nav.closest(flight.points[i])
		var t := _fall_time(c.y, pos, v)
		if t < 0.0:
			continue
		var there := pos + v * t                               # Where the flight passes that floor's height ...
		c = nav.closest(Vector3(there.x, c.y, there.z))        # ... and the floor nearest to that.
		var spare := _air_spare(c, pos, v)
		if spare > most:
			most = spare
			best = c
	return best


## Seconds until a flight comes down through height y; -1 when it never does.
func _fall_time(y: float, pos: Vector3, v: Vector3) -> float:
	var g: float = player.gravity / U
	var room := v.y * v.y + 2.0 * g * (pos.y - y)
	return (v.y + sqrt(room)) / g if room >= 0.0 else -1.0


## How far (m) steering can still move the landing beyond what coming down at to takes; negative when to is
## out of reach. PM_AirAccelerate adds speed along the pressed direction only up to run speed.
func _air_spare(to: Vector3, pos: Vector3, v: Vector3) -> float:
	var t := _fall_time(to.y, pos, v)
	if t < 0.0:
		return -INF
	var miss := _flat(to - pos - v * t)
	var top: float = player.run_speed() / U
	var accel: float = player.air_accel * top
	var gaining := clampf((top - v.dot(miss.normalized())) / accel, 0.0, t)
	return accel * gaining * (t - gaining * 0.5) * 0.9 - miss.length()


func _flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z)


## Direction to look and count as travel during a held flight.
func _air_heading(pos: Vector3) -> Vector3:
	return _flat(_air_to - pos if _air_to != Vector3.INF else player.velocity).normalized()


## Press toward the difference between the wanted landing and the predicted one (BotAirControl, be_ai_move.c).
## Below the floor a pad leads up to, back away from it first until the head clears its edge.
func _steer_flight(pos: Vector3) -> void:
	var cmd: Dictionary = player.bot_cmd
	cmd.forward = 0.0
	cmd.side = 0.0
	cmd.jump = false
	if _air_to == Vector3.INF:
		return
	var v := player.velocity
	if not _pad.is_empty() and v.y > 0.0 and pos.y < _air_to.y and _trace_flight(pos, v, v.y * U / player.gravity).bump:
		_steer(_flat(pos - _air_to).normalized())
		return
	var t := maxf(_fall_time(_air_to.y, pos, v), 0.0)
	var miss := _flat(_air_to - pos - v * t)
	if miss.length() > AIR_SLACK:
		_steer(miss.normalized())


## Press exactly toward a world direction, like an analog stick.
func _steer(dir: Vector3) -> void:
	player.bot_cmd.forward = (-player.head.global_basis.z).dot(dir)
	player.bot_cmd.side = player.head.global_basis.x.dot(dir)


## Run straight at the far side of a gap link and jump at the edge (BotTravel_Jump, be_ai_move.c) if that
## flight comes down over there. Returns false when the bot gives up: knocked off the line, too slow at the
## edge or out of time; the edge guard then stops it and the path leads back to the start.
func _run_gap(nav: Node, pos: Vector3) -> bool:
	var dir := _flat(_gap[1] - pos).normalized()
	var on_line := dir.dot(_flat(_gap[1] - _gap[0]).normalized()) > 0.9 and _clock < _gap_end
	var at_edge := _deadly_below(pos + dir * 0.25)
	if on_line and not at_edge:
		_steer(dir)
		player.bot_cmd.jump = false
		return true
	var jump := false
	if on_line and player.is_on_floor():
		var v := _jump_velocity()
		var to := _landing(nav, pos, v, _trace_flight(pos, v))
		jump = to != Vector3.INF and to.distance_to(_gap[1]) < to.distance_to(_gap[0])
	_gap.clear()
	_repath = 0.0
	if jump:
		_steer(dir)
		player.bot_cmd.jump = true
	return jump


# ---------------------------------------------------------------- Getting stuck

## If trying to move below 60 ups, jump after 0.7 s and abandon the goal after 2.5 s; also abandon it after travelling
## for 3 s within 2 m.
## Also give up an item that is there but was not collected 1 s after the path ended: it lies out of reach, for example
## a dropped weapon behind the wall that the nearest navmesh point touches.
func _stuck_check(delta: float, move: Vector3) -> void:
	# Measure the distance actually moved: velocity stays high while pushing into a wall.
	var moved := player.global_position - _last_pos if _last_pos != Vector3.INF else Vector3.ZERO
	var speed := Vector2(moved.x, moved.z).length() / maxf(delta, 1e-4) * U
	if move != Vector3.ZERO and speed < 60.0:
		_stuck += delta
	else:
		_stuck = maxf(_stuck - delta * 2.0, 0.0)
	if _stuck > 0.7:
		player.bot_cmd.jump = true
	var at_item: bool = move == Vector3.ZERO and is_instance_valid(_goal_item) and _goal_item.available \
			and _goal == _goal_item.global_position
	_waiting = _waiting + delta if at_item else 0.0
	if _waiting > 1.0:
		_waiting = 0.0
		Log.debug("bot", "Item out of reach: player=%s item=%s" % [player.display_name, _goal_item.item_id])
		_avoid[_goal_item.index] = Time.get_ticks_msec() / 1000.0 + 15.0
		_goal_item = null
		_goal = Vector3.INF
		_candidates.clear()
		_rethink = 0.0
	# Circling a waypoint it cannot settle on, a bot is fast enough but gets nowhere.
	if move == Vector3.ZERO or _enemy or _here.distance_to(player.global_position) > 2.0:
		_here = player.global_position
		_here_t = 0.0
	_here_t += delta
	if _stuck > 2.5 or _here_t > 3.0:
		_stuck = 0.0
		_here_t = 0.0
		Log.debug("bot", "Bot stuck; selecting another goal: player=%s intent=%s" % [player.display_name, _intent])
		if is_instance_valid(_goal_item):
			_avoid[_goal_item.index] = Time.get_ticks_msec() / 1000.0 + 15.0
		_goal_item = null
		_goal = player.online_game().bots.nav.random_point()
		_path = PackedVector3Array()


## Turn toward yaw at TURN_RATE and return the remaining angular error in radians.
func _turn_yaw_to(yaw: float, delta: float, speed_mul := 1.0) -> float:
	var cur: float = player.head.rotation.y
	var diff := wrapf(yaw - cur, -PI, PI)
	var step := deg_to_rad(_s(TURN_RATE) * speed_mul) * delta
	player.head.rotation.y = cur + clampf(diff, -step, step)
	return absf(diff)


## Pitch equivalent, clamped to +/-85 degrees.
func _turn_pitch_to(pitch: float, delta: float) -> float:
	var cur: float = player.camera.rotation.x
	var diff := pitch - cur
	var step := deg_to_rad(_s(TURN_RATE)) * delta
	player.camera.rotation.x = clampf(cur + clampf(diff, -step, step), deg_to_rad(-85.0), deg_to_rad(85.0))
	return absf(diff)


# ---------------------------------------------------------------- Enemy selection

func _eye() -> Vector3:
	return player.camera.global_position


## Choose the nearest visible enemy within VIEW_RANGE using an unobstructed ray.
## Reset reaction time on target changes; smooth target velocity for projectile leading.
func _update_enemy(game: Node, delta: float) -> void:
	var best: Node3D = null
	var best_d := VIEW_RANGE
	for p in game.players.get_children():
		if p == player or not p is CharacterBody3D or p.dead:
			continue
		var target: Vector3 = p.global_position + Vector3.UP * EYE * 0.8
		var d := _eye().distance_to(target)
		if d < best_d and not _hidden(p, d) and _can_see(p, target):
			best_d = d
			best = p
	_clock += delta
	if best != _enemy:
		_enemy = best
		_seen_time = 0.0
		_hist.clear()
		if best:
			_enemy_prev = best.global_position
			_enemy_vel = Vector3.ZERO
			_hist.append([_clock, best.global_position, Vector3.ZERO])
	elif _enemy:
		_seen_time += delta
		var v := (_enemy.global_position - _enemy_prev) / maxf(delta, 1e-4)
		if v.length() < 60.0:                 # Ignore respawn teleports when estimating velocity.
			_enemy_vel = _enemy_vel.lerp(v, 0.2)
		else:
			_hist.clear()
		_enemy_prev = _enemy.global_position
		_hist.append([_clock, _enemy.global_position, _enemy_vel])
		while _hist.size() > 2 and _hist[1][0] <= _clock - TRACK_LAG[0] - 0.1:
			_hist.pop_front()


## Where the bot believes the enemy is: [position, velocity] seen TRACK_LAG ago, extrapolated to now.
func _perceived() -> Array:
	var lag := _s(TRACK_LAG)
	var e: Array = _hist[0] if not _hist.is_empty() else [_clock, _enemy.global_position, _enemy_vel]
	for h in _hist:
		if h[0] > _clock - lag:
			break
		e = h
	var v: Vector3 = e[2]
	return [e[1] + Vector3(v.x, 0.0, v.z) * (_clock - e[0]), v]


## BotFindEnemy skips an invisible player who is not shooting; up close the shimmer gives them away.
func _hidden(p: Node, dist: float) -> bool:
	return dist > INVIS_NOTICE and p.has_powerup("invis") \
			and Time.get_ticks_msec() - int(p.get_node("Weapons").last_fire) > 1000


## Visibility ray from the eye to target; hitting the target itself counts as visible.
func _can_see(p: Node3D, target: Vector3) -> bool:
	var space := player.get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(_eye(), target, Damage.HIT_MASK)
	q.exclude = [player.get_rid()]
	var hit := space.intersect_ray(q)
	return hit.is_empty() or hit.collider == p


# ---------------------------------------------------------------- Combat

## Select a weapon, aim, fire, and dodge while an enemy is visible.
##   Aim at the chest and lead projectiles by velocity * flight time; aim rockets/grenades at feet for splash.
##   Refresh AIM_ERROR every 0.25-0.6 s to simulate drift without per-frame jitter.
##   Fire after the reaction delay when aim error and weapon range allow; tolerate larger angles up close.
##   Follow the path while dodging at skill >= 2 and occasionally jumping at skill >= 3.
func _combat(delta: float, move: Vector3) -> void:
	var cmd: Dictionary = player.bot_cmd
	var w: Node = player.get_node("Weapons")
	var eye := _eye()
	var dist := eye.distance_to(_enemy.global_position)
	_weapon_timer -= delta
	if _weapon_timer <= 0.0:
		_weapon_timer = 0.6
		_pick_weapon(w, dist)
	var d: Dictionary = WeaponDefs.LIST[w.current]

	# Chest aim at the perceived position with projectile leading; rockets and grenades target feet.
	var seen := _perceived()
	var seen_pos: Vector3 = seen[0]
	var seen_vel: Vector3 = seen[1]
	var aim: Vector3 = seen_pos + Vector3.UP * 0.9
	if d.type == "projectile":
		var t: float = dist / (float(d.speed) / U)
		aim += Vector3(seen_vel.x, 0.0, seen_vel.z) * t
		if d.proj == "rocket" or d.proj == "grenade":
			aim = Vector3(aim.x, seen_pos.y + 0.15, aim.z)
	_err_timer -= delta
	if _err_timer <= 0.0:
		_err_timer = randf_range(0.25, 0.6)
		var e := deg_to_rad(_s(AIM_ERROR))
		_err = Vector2(randf_range(-e, e), randf_range(-e, e) * 0.6)
	var to := aim - eye
	var yaw := atan2(-to.x, -to.z) + _err.x
	var pitch := atan2(to.y, Vector2(to.x, to.z).length()) + _err.y
	var off_yaw := _turn_yaw_to(yaw, delta)
	var off_pitch := _turn_pitch_to(pitch, delta)

	# Fire after the reaction delay when aim is close enough.
	var tol := atan2(1.2 if d.type == "projectile" else (0.35 if d.type == "rail" else 0.6), maxf(dist, 1.0))
	tol = maxf(tol, deg_to_rad(_s(AIM_ERROR)) * 1.2)
	var in_range: bool = not d.has("range") or dist * U <= float(d.range) * 1.05
	if _seen_time >= _s(REACTION) and off_yaw < tol + absf(_err.x) and off_pitch < tol * 2.0 + absf(_err.y) and in_range:
		cmd.fire = true

	# Approach and dodge using inputs relative to the view direction.
	var desired := move
	if skill >= 2:
		_dodge_timer -= delta
		if _dodge_timer <= 0.0:
			_dodge_timer = randf_range(0.35, 1.0)
			_dodge = -_dodge if randf() < 0.75 else _dodge
		var right: Vector3 = player.head.global_basis.x
		right.y = 0.0
		desired = (desired + right.normalized() * _dodge * 0.9)
		if skill >= 3 and player.is_on_floor() and randf() < 0.02:
			cmd.jump = true
	if desired.length() > 0.1:
		_press_toward(desired.normalized())


## Convert a world direction to the nearest of eight forward/back and left/right input combinations.
func _press_toward(dir: Vector3) -> void:
	var fwd: Vector3 = -player.head.global_basis.z
	var right: Vector3 = player.head.global_basis.x
	var f := fwd.dot(dir)
	var s := right.dot(dir)
	player.bot_cmd.forward = signf(f) if absf(f) > 0.38 else 0.0
	player.bot_cmd.side = signf(s) if absf(s) > 0.38 else 0.0


## Prefer shotgun within 5 m, lightning/rockets within 20 m, and rail at long range.
## Check available weapons and ammo every 0.6 s; fall back to the gauntlet.
func _pick_weapon(w: Node, dist: float) -> void:
	var prefs: Array
	if dist < 5.0:
		prefs = ["sg", "lg", "pg", "rl", "mg", "gl", "rg"]
	elif dist < 20.0:
		prefs = ["lg", "rl", "pg", "rg", "sg", "mg", "gl"]
	else:
		prefs = ["rg", "mg", "pg", "rl", "lg"]
	for id in prefs:
		var i := WeaponDefs.index_of(id)
		if w.owned[i] and w.has_ammo(i):
			if w.current != i:
				w.select(i)
			return
	w.select(WeaponDefs.index_of("gauntlet"))
