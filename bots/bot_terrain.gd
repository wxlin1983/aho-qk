extends RefCounted
## What the map around a bot is like: floors, voids, hazards, low ceilings, rises that can be walked or jumped, and
## where a flight comes down. Only answers questions; what to do about them is up to bot_brain.gd.

const U := 32.0
const EDGE_DROP := 1.0                 # Meters: floor further down than this lies beyond an edge.
const BRAKING := 130.0                 # m/s^2 of friction plus pressing back, at about run speed.
const AIR_STEP := 0.05                 # Seconds per traced segment of a predicted flight.
const AIR_SPAN := 2.5                  # Longest flight predicted (s).
const AIR_SHORT := -0.9                # Coming down this far (m) short of a navmesh point still catches the floor:
                                       # the navmesh is inset 0.5 m and half a body is 0.47 m.

var player: CharacterBody3D
var hazards: Array[AABB] = []          # The map's hazard volumes (maps/hazard.gd).


func _init(p: CharacterBody3D) -> void:
	player = p
	for h in p.get_tree().get_nodes_in_group("hazards"):
		hazards.append(h.world_box().grow(0.05))


# ---------------------------------------------------------------- Floors and voids

## First surface of the map between two points, or {}.
func map_ray(from: Vector3, to: Vector3) -> Dictionary:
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


func in_hazard(p: Vector3) -> bool:
	return hazards.any(func(box: AABB) -> bool: return box.has_point(p))


## True when the ground under p is missing within 12 m or lies inside a hazard (maps/hazard.gd): a fall there
## kills. A grate or bridge above a hazard box is safe ground. Other characters are not ground: the ray
## skips them, so a bot standing or falling below does not make the void look safe.
func deadly_below(p: Vector3) -> bool:
	var hit := map_ray(p + Vector3.UP * 0.5, p + Vector3.DOWN * 12.0)
	return hit.is_empty() or in_hazard(hit.position)


# ---------------------------------------------------------------- Along the path

## No floor 0.75 m ahead indicates a takeoff edge for a gap jump.
func edge_ahead(pos: Vector3, dir: Vector3) -> bool:
	var space := player.get_world_3d().direct_space_state
	var from := pos + dir * 0.75 + Vector3.UP * 0.3
	var q := PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * 0.8, Damage.HIT_MASK)
	q.exclude = [player.get_rid()]
	return space.intersect_ray(q).is_empty()


## Crouch if standing height is obstructed overhead or 1.2 m ahead.
## An ascending link tests overhead only: its destination slab is a floor, not a low ceiling.
func low_ceiling(pos: Vector3, dir: Vector3, check_ahead := true) -> bool:
	var space := player.get_world_3d().direct_space_state
	for ahead in ([0.0, 1.2] if check_ahead else [0.0]):
		var base: Vector3 = pos + dir * ahead + Vector3.UP * 0.3
		var q := PhysicsRayQueryParameters3D.create(base, base + Vector3.UP * 1.55, Damage.HIT_MASK)
		q.exclude = [player.get_rid()]
		if not space.intersect_ray(q).is_empty():
			return true
	return false


## True when the floor between pos and to follows the straight line within 0.25 m (stairs or a ramp), so the
## rise can be walked. Jumping there was harmful: airborne bots cannot turn, so a jump at a stair foot
## overshot the doorway beside it (round-3 map_stats stuck spots in radiator2's tunnels). Once the bot has
## stalled (a stair riser it cannot step over while scraping a rail) it jumps as before.
func walkable_rise(pos: Vector3, to: Vector3) -> bool:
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
func solid_ascent(pos: Vector3, waypoint: Vector3) -> bool:
	var rise := waypoint.y - pos.y
	var max_rise: float = player.jump_speed * player.jump_speed / (2.0 * player.gravity * U) + player.step_size / U
	var distance := flat(waypoint - pos).length()
	if rise <= 0.45 or rise > max_rise or distance > 3.2:
		return false
	var steps := maxi(1, ceili(distance / 0.25))
	for i in range(steps + 1):
		var sample := pos.lerp(waypoint, float(i) / steps)
		var hit := map_ray(Vector3(sample.x, waypoint.y + 0.5, sample.z), sample + Vector3.DOWN * 12.0)
		if hit.is_empty() or hit.normal.y < 0.7 or in_hazard(hit.position) \
				or hit.position.y < pos.y - max_rise or hit.position.y > waypoint.y + 0.1:
			return false
	return true


# ---------------------------------------------------------------- Flights

## Velocity right after a jump from here.
func jump_velocity() -> Vector3:
	return Vector3(player.velocity.x, player.jump_speed / U, player.velocity.z)


## Where the body gets on the way from pos to p: p itself, or in front of the wall between them. A flight must not
## start inside a wall: it stays caught there for its whole span, which took 5-12 ms and looked like a void.
func reach(pos: Vector3, p: Vector3) -> Vector3:
	var hit := KinematicCollision3D.new()
	if player.test_move(Transform3D(player.global_basis, pos + Vector3.UP * 0.05), p - pos, hit) \
			and not hit.get_collider() is CharacterBody3D:
		return pos + hit.get_travel()
	return p


## Follow a flight without steering by sweeping the body: "points" (the feet) every AIR_STEP, "bump" when
## something overhead stops it, and the "landing", INF when it ends in a void or a hazard, or not within span
## seconds.
func trace_flight(pos: Vector3, v: Vector3, span := AIR_SPAN) -> Dictionary:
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
						"landing": Vector3.INF if in_hazard(at.origin) else at.origin}
			bump = bump or normal.y < -0.1      # The edge of a slab touches with a slanted normal.
			v = v.slide(normal)                 # Blocked by a wall or a ceiling: carry on along it.
		at.origin += motion
		if in_hazard(at.origin):
			break
		points.append(at.origin)
	return {"points": points, "bump": bump, "landing": Vector3.INF}


## True when a flight ends in a void, crosses one, or comes down within 2.5 m of one.
func risky(flight: Dictionary) -> bool:
	if flight.landing == Vector3.INF:
		return true
	for i in 8:
		var a := TAU * i / 8.0
		if deadly_below(flight.landing + Vector3(cos(a), 0.0, sin(a)) * 2.5):
			return true
	for i in range(0, flight.points.size(), 2):
		if deadly_below(flight.points[i]):
			return true
	return false


## A lower floor beyond an edge is no help to a bot too fast to land on it: at run speed the 4 m drop from mooring's
## deck carries it clean over the 4 m wide gallery below. p: where the bot will be, at the height it stands now.
func overshoots(p: Vector3, hv: Vector3) -> bool:
	return map_ray(p + Vector3.UP * 0.5, p + Vector3.DOWN * EDGE_DROP).is_empty() \
			and trace_flight(p, hv).landing == Vector3.INF


## Whether a flight that started at v comes down on safe floor (landing, from trace_flight), and the bot can also stop
## there or fall onto a safe one after that.
func stops_safely(landing: Vector3, v: Vector3) -> bool:
	if landing == Vector3.INF:
		return false
	var hv := flat(v)
	return not overshoots(landing + hv.normalized() * (hv.length_squared() / (2.0 * BRAKING) + hv.length() * 0.02), hv)


## Seconds until a flight comes down through height y; -1 when it never does.
func fall_time(y: float, pos: Vector3, v: Vector3) -> float:
	var g: float = player.gravity / U
	var room := v.y * v.y + 2.0 * g * (pos.y - y)
	return (v.y + sqrt(room)) / g if room >= 0.0 else -1.0


## How far (m) steering can still move the landing beyond what coming down at to takes; negative when to is
## out of reach. PM_AirAccelerate adds speed along the pressed direction only up to run speed.
func air_spare(to: Vector3, pos: Vector3, v: Vector3) -> float:
	var t := fall_time(to.y, pos, v)
	if t < 0.0:
		return -INF
	var miss := flat(to - pos - v * t)
	var top: float = player.run_speed() / U
	var accel: float = player.air_accel * top
	var gaining := clampf((top - v.dot(miss.normalized())) / accel, 0.0, t)
	return accel * gaining * (t - gaining * 0.5) * 0.9 - miss.length()


## Where a flight should come down: where it is heading when that is safe, else the navmesh point it can reach
## with the most steering to spare. INF when there is none.
func best_landing(nav: Node, pos: Vector3, v: Vector3, flight: Dictionary) -> Vector3:
	if flight.landing != Vector3.INF:
		var on_mesh: Vector3 = nav.closest(flight.landing)     # Pulls a landing on the rim half a meter inside.
		var near := on_mesh.distance_to(flight.landing) < 1.0 and air_spare(on_mesh, pos, v) > 0.0
		return on_mesh if near else flight.landing
	var best := Vector3.INF
	var most := AIR_SHORT
	for i in range(0, flight.points.size(), 3):
		var c: Vector3 = nav.closest(flight.points[i])
		var t := fall_time(c.y, pos, v)
		if t < 0.0:
			continue
		var there := pos + v * t                               # Where the flight passes that floor's height ...
		c = nav.closest(Vector3(there.x, c.y, there.z))        # ... and the floor nearest to that.
		var spare := air_spare(c, pos, v)
		if spare > most:
			most = spare
			best = c
	return best


static func flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z)
