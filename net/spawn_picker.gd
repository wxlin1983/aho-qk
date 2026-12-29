extends RefCounted
## Choose a respawn point on the server. Q3 picks at random from the farther half of the spots
## (SelectRandomFurthestSpawnPoint, g_client.c); maps here have about ten spots, so that would include poor ones.
## Instead each spot scores its distance to the nearest living player, reduced when any of them can see it, and the
## pick is random among the best few.

# Tuned on 120,000 bot respawns: at equal distance, spots in view had three times the deaths within 3 s, and a wider
# pool (three spots at 0.7) cost as much safety as the line-of-sight check gained.
const SEEN_FACTOR := 0.7           # Score multiplier for a spot in an enemy's line of sight.
const POOL := 3                    # Pick among at most this many spots ...
const POOL_SCORE := 0.9            # ... whose score is at least this share of the best one.
const BODY_POINTS := [0.4, 1.5]    # Heights (m) above the spot that count as seen: legs and head.


## spots: spawn markers. others: living players other than the one respawning. taken: positions already assigned
## in the same round of respawns; they only count for distance. With nobody else around the first spot is used.
static func pick(spots: Array[Node3D], others: Array, taken: Array, space: PhysicsDirectSpaceState3D) -> Node3D:
	if others.is_empty() and taken.is_empty():
		return spots[0]
	var ranked: Array = []                 # [score, spot]
	for sp in spots:
		var pos := sp.global_position
		var score := INF
		for p in others:
			score = minf(score, pos.distance_to(p.global_position))
		for t in taken:
			score = minf(score, pos.distance_to(t))
		if seen(pos, others, space):
			score *= SEEN_FACTOR
		ranked.append([score, sp])
	ranked.sort_custom(func(a, b): return a[0] > b[0])
	var pool := ranked.slice(0, POOL).filter(func(r): return r[0] >= ranked[0][0] * POOL_SCORE)
	return pool.pick_random()[1]


## True when any of the players has a clear line from the eyes to a body standing at pos. Bodies do not block it.
static func seen(pos: Vector3, others: Array, space: PhysicsDirectSpaceState3D) -> bool:
	var bodies: Array[RID] = []
	for p in others:
		bodies.append(p.get_rid())
	for p in others:
		var eye: Vector3 = p.camera.global_position
		for h: float in BODY_POINTS:
			var q := PhysicsRayQueryParameters3D.create(eye, pos + Vector3.UP * h, Damage.HIT_MASK)
			q.exclude = bodies
			if space.intersect_ray(q).is_empty():
				return true
	return false
