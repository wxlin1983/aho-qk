extends SceneTree
## Numeric map analysis from a bot-only match: where bots spend time, where they die, which weapons win,
## which items are taken, which spawns are unsafe, and where bots may be stuck.
##   godot --headless -s tools/map_stats.gd -- <map id> [seconds=300] [bots=8] [skill=3] [port=27991] [out=art/map_stats]
## Writes to <out>/ (default art/map_stats/, not in git):
##   <id>.json        raw events plus a "summary" block (read by tools/map_stats_table.py)
##   <id>.md          summary tables in Traditional Chinese
##   <id>_heat.png    top-down time density over the navmesh (brighter floor = higher)
##   <id>_deaths.png  deaths (red), hazard deaths (orange), attacker lines, spawns (cyan), stuck spots (magenta),
##                   where bots fell out of the map (white)
## Game clocks use wall time, so the match runs in real time: 300 s of play takes about five minutes.
## Uses its own UDP port and removes the LAN announcer; do not run it while tests/net_test.sh runs.

const SAMPLE_DT := 0.25           # Seconds between position samples.
const CELL := 0.5                 # Image grid cell in meters.
const PX := 4                     # Pixels per cell.
const VISIT_R := 2.0              # A sample marks walkable cells within this radius as visited.
const STUCK_MOVE := 1.5           # Moving less than this (m) ...
const STUCK_TIME := 6.0           # ... for this long (s) while alive and out of combat counts as possibly stuck.
const OUT_DROP := 3.0              # A sample this far (m) below the lowest navmesh floor or hazard has fallen out of the map.
const SPAWN_DEATH := 3.0          # Dying within this many seconds of spawning counts as a spawn death.
const ENV_WEAPONS := ["hurt", "lava", "falling"]
const DIST_BUCKETS := [5.0, 10.0, 20.0, 40.0]
const HIT_RECENT := 2.0           # An environment death this soon after taking damage counts as knocked off.
const JUMP_RECENT := 1.5          # ... else this soon after a jump counts as a missed jump.
const POWER_HOLD := 5.0           # A power-item pickup counts as kept if the picker lives this long after it.
const POWER_ITEMS := ["health_mega", "armor_body", "armor_combat"]
const LEVEL_CHANGE := 2.0         # A zone visit leaving at least this much higher/lower changed level.
const PAD_LAND := 6.0             # A pad flight ending this close (m) to the pad's landing point, on its level, arrived.

var map_id := ""
var seconds := 300.0
var bot_count := 8
var skill := 3
var port := 27991
var out_dir := "res://art/map_stats"

var game: Node
var t0 := 0.0
var samples: Array = []           # [t, id, x, y, z, weapon id]
var kills: Array = []             # Dictionaries, see _on_kill.
var pickups: Array = []           # [t, id, item id, x, y, z]
var spawns: Array = []            # [t, id, x, y, z, spawn index]
var stuck: Array = []             # [t, id, x, y, z]
var fell_out: Array = []          # [t, id, x, y, z]: last sample inside the map before a bot fell out.
var _alive_since := {}            # id -> time of last spawn.
var _was_dead := {}               # id -> dead flag at last frame.
var _anchor := {}                 # id -> [position, time, reported]
var _spawn_pos: Array[Vector3] = []
var levels := {}                  # Cell -> navmesh heights at that cell (several on multi-level maps).
var zones: Array = []             # [name, AABB] from the map's StatZones (tools/layouts STAT_ZONES).
var _last_hp := {}                # id -> health at the last frame.
var _last_hurt := {}              # id -> time health last dropped outside a hazard.
var _last_jump := {}              # id -> time of the last jump.
var _hooked := {}                 # Player node instance id -> true once its jumped signal is connected.
var pads: Array = []              # {name, land, launches, landed, missed, fell, shot} per jump pad with a bot link.
var _flights := {}                # id -> [pad index, launch time] while a bot is in the air from a pad.


func _initialize() -> void:
	_run.call_deferred()


func now() -> float:
	return game.now() - t0


func _parse_args() -> bool:
	for a in OS.get_cmdline_user_args():
		var kv := a.split("=", true, 1)
		if kv.size() == 1:
			map_id = a
		else:
			match kv[0]:
				"seconds": seconds = float(kv[1])
				"bots": bot_count = clampi(int(kv[1]), 2, 8)
				"skill": skill = clampi(int(kv[1]), 1, 5)
				"port": port = int(kv[1])
				"out": out_dir = kv[1] if kv[1].begins_with("res://") or kv[1].is_absolute_path() else "res://" + kv[1]
				_:
					printerr("Unknown argument: %s" % a)
					return false
	if MapList.find(map_id).is_empty():
		printerr("usage: godot --headless -s tools/map_stats.gd -- <map id> [seconds=300] [bots=8] [skill=3] [port=27991] [out=art/map_stats]")
		printerr("Map not found: '%s'" % map_id)
		return false
	return true


func _run() -> void:
	Lang.apply("zh_TW")                 # The report is written in Traditional Chinese.
	if not _parse_args():
		quit(1)
		return
	game = load("res://game.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	var err: int = game.host(port, false, "", {"map": map_id, "fraglimit": 0, "timelimit": 0,
			"bots": bot_count, "botskill": skill, "name": "map_stats"})
	if err != OK:
		printerr("Host failed: port=%d error=%s" % [port, error_string(err)])
		quit(1)
		return
	var lan := game.get_node_or_null("LanDiscovery")
	if lan:
		lan.queue_free()              # Analysis runs should not appear in LAN server lists.
	for sp in game._spawn_points:
		_spawn_pos.append(sp.global_position)
	var zroot := game.find_child("StatZones", true, false)
	if zroot:
		for z in zroot.get_children():
			var size: Vector3 = z.get_meta("size", Vector3.ONE)
			zones.append([String(z.name), AABB(z.global_position - size / 2.0, size)])
	var wait := 0.0
	while (game.bots.nav == null or not game.bots.nav.baked) and wait < 60.0:
		await physics_frame
		wait += 1.0 / Engine.physics_ticks_per_second
	if game.bots.nav == null or not game.bots.nav.baked:
		printerr("Navigation did not bake within 60 s")
		quit(1)
		return
	await create_timer(1.0).timeout
	_hook_pads()
	game.killed.connect(_on_kill)
	game.item_sync.picked_up.connect(_on_pickup)
	t0 = game.now()
	for id in game.roster:
		_was_dead[id] = true          # The first alive frame counts as a spawn.
	print("MAP_STATS start map=%s seconds=%.0f bots=%d skill=%d" % [map_id, seconds, bot_count, skill])
	var next_sample := 0.0
	var next_report := 60.0
	while now() < seconds:
		await physics_frame
		_track_spawns()
		_track_damage()
		_track_flights()
		if now() >= next_sample:
			next_sample += SAMPLE_DT
			_sample()
		if now() >= next_report:
			next_report += 60.0
			print("MAP_STATS t=%.0f kills=%d samples=%d" % [now(), kills.size(), samples.size()])
	var accuracy := _accuracy()
	_write(accuracy)
	game.leave()
	quit(0)


func _weapon_of(p: Node) -> String:
	var w := p.get_node_or_null("Weapons")
	return WeaponDefs.LIST[w.current].id if w else ""


func _track_spawns() -> void:
	for id in game.roster:
		var dead: bool = game.roster[id].dead
		if _was_dead.get(id, true) and not dead:
			var p: Node = game.player_node(id)
			if p:
				var pos: Vector3 = p.global_position
				_alive_since[id] = now()
				_anchor[id] = [pos, now(), false]
				spawns.append([now(), id, pos.x, pos.y, pos.z, _nearest_spawn(pos)])
		_was_dead[id] = dead


## Health drops outside hazards (so lava does not count as a hit) and jumps, for classifying environment
## deaths in _on_kill.
func _track_damage() -> void:
	for id in game.roster:
		var r: Dictionary = game.roster[id]
		var hp: float = r.health
		var p: Node = game.player_node(id)
		if not r.dead and p and hp < float(_last_hp.get(id, hp)) and not _in_hazard(p.global_position):
			_last_hurt[id] = now()
		_last_hp[id] = hp
		if p and not _hooked.has(p.get_instance_id()) and p.has_signal("jumped"):
			_hooked[p.get_instance_id()] = true
			p.jumped.connect(func(_f: int) -> void: _last_jump[id] = now())


## Count what becomes of every launch: a bot that lands short, or in the void, makes a pad useless on the map.
func _hook_pads() -> void:
	var links: Array = game.bots.nav.link_info.filter(func(l): return l[2] == "jump_pad")
	for pad in game.map.find_children("*", "Area3D", true, false).filter(func(n): return "apex" in n):
		for l in links:
			if l[0].distance_to(pad.global_position) < 1.5:
				var i := pads.size()
				pads.append({"name": String(pad.name), "land": l[1], "launches": 0, "landed": 0, "missed": 0, "fell": 0, "shot": 0})
				pad.body_entered.connect(func(body: Node3D) -> void:
					var id := int(str(body.name))
					if game.roster.has(id) and not body.dead:
						if _flights.has(id):
							pads[_flights[id][0]].missed += 1     # Fell back onto a pad without touching the floor.
						pads[i].launches += 1
						_flights[id] = [i, now()])
				break


func _track_flights() -> void:
	for id in _flights.keys():
		var p: Node = game.player_node(id)
		if p == null or not p.is_on_floor() or now() - _flights[id][1] < 0.15:
			continue
		var pad: Dictionary = pads[_flights[id][0]]
		var off: Vector3 = p.global_position - pad.land
		pad["landed" if off.length() < PAD_LAND and absf(off.y) < 1.0 else "missed"] += 1
		_flights.erase(id)


func _in_hazard(pos: Vector3) -> bool:
	for h in game.get_tree().get_nodes_in_group("hazards"):
		if h.world_box().grow(0.5).has_point(pos):
			return true
	return false


func _nearest_spawn(pos: Vector3) -> int:
	var best := -1
	var bd := 3.0
	for i in _spawn_pos.size():
		var d := pos.distance_to(_spawn_pos[i])
		if d < bd:
			bd = d
			best = i
	return best


func _sample() -> void:
	var t := now()
	for id in game.roster:
		if game.roster[id].dead:
			continue
		var p: Node = game.player_node(id)
		if p == null:
			continue
		var pos: Vector3 = p.global_position
		samples.append([snappedf(t, 0.01), id, snappedf(pos.x, 0.01), snappedf(pos.y, 0.01), snappedf(pos.z, 0.01), _weapon_of(p)])
		var a: Array = _anchor.get(id, [pos, t, false])
		var brain := p.get_node_or_null("Brain")
		if pos.distance_to(a[0]) > STUCK_MOVE or (brain and brain._enemy != null):
			# Dodging in place during a fight is not being stuck.
			_anchor[id] = [pos, t, false]
		elif t - a[1] > STUCK_TIME and not a[2]:
			a[2] = true
			stuck.append([t, id, pos.x, pos.y, pos.z])


## Server-side death hook: positions, the killing weapon, the victim's held weapon and life time.
func _on_kill(victim: int, attacker: int, weapon: String) -> void:
	var vp: Node = game.player_node(victim)
	var ap: Node = game.player_node(attacker) if attacker != victim else null
	if vp == null:
		return
	if _flights.has(victim):
		pads[_flights[victim][0]]["fell" if weapon in ENV_WEAPONS else "shot"] += 1
		_flights.erase(victim)
	var v: Vector3 = vp.global_position
	var e := {"t": now(), "victim": victim, "attacker": attacker, "weapon": weapon,
			"victim_weapon": _weapon_of(vp), "pos": [v.x, v.y, v.z],
			"life": now() - float(_alive_since.get(victim, 0.0))}
	if ap:
		var a: Vector3 = ap.global_position
		e["attacker_pos"] = [a.x, a.y, a.z]
		e["distance"] = a.distance_to(v)
	if weapon in ENV_WEAPONS:
		# spawn: right after spawning; hit: knocked off by damage; jump: a missed jump; walk: walked or slid off.
		if e.life < SPAWN_DEATH:
			e["env_kind"] = "spawn"
		elif now() - float(_last_hurt.get(victim, -INF)) < HIT_RECENT:
			e["env_kind"] = "hit"
		elif now() - float(_last_jump.get(victim, -INF)) < JUMP_RECENT:
			e["env_kind"] = "jump"
		else:
			e["env_kind"] = "walk"
	kills.append(e)


func _on_pickup(id: int, idx: int) -> void:
	var it: Node = game.item_sync.items[idx]
	var p: Vector3 = it.global_position
	pickups.append([now(), id, it.item_id, p.x, p.y, p.z])


## Shots, hits and kills per weapon summed over all bots (Weapons.stats survives respawns).
func _accuracy() -> Dictionary:
	var acc := {}
	for id in game.roster:
		var p: Node = game.player_node(id)
		var w := p.get_node_or_null("Weapons") if p else null
		if w == null:
			continue
		for wid in w.stats:
			if not acc.has(wid):
				acc[wid] = {"shots": 0, "hits": 0}
			acc[wid].shots += int(w.stats[wid].shots)
			acc[wid].hits += int(w.stats[wid].hits)
	return acc


# ---------------------------------------------------------------- Analysis

## Rasterize the navmesh onto the grid: cell -> highest walkable y. Roofs and equipment tops that no route leads to are
## left out, or they would count as cold zones.
func _walkable() -> Dictionary:
	var nm: NavigationMesh = game.bots.nav.navmesh
	var verts := nm.get_vertices()
	var cells := {}
	for i in nm.get_polygon_count():
		var poly := nm.get_polygon(i)
		var pts: Array[Vector2] = []
		var ys := 0.0
		for vi in poly:
			pts.append(Vector2(verts[vi].x, verts[vi].z))
			ys += verts[vi].y
		ys /= poly.size()
		var mid := Vector3.ZERO
		for vi in poly:
			mid += verts[vi] / poly.size()
		if not game.bots.nav.reachable(mid):
			continue
		var lo := pts[0]
		var hi := pts[0]
		for q in pts:
			lo = lo.min(q)
			hi = hi.max(q)
		for cx in range(floori(lo.x / CELL), floori(hi.x / CELL) + 1):
			for cz in range(floori(lo.y / CELL), floori(hi.y / CELL) + 1):
				var c := Vector2((cx + 0.5) * CELL, (cz + 0.5) * CELL)
				if Geometry2D.is_point_in_polygon(c, PackedVector2Array(pts)):
					var k := Vector2i(cx, cz)
					cells[k] = maxf(cells.get(k, -INF), ys)
					if not levels.has(k):
						levels[k] = PackedFloat32Array()
					levels[k].append(ys)
	return cells


## Floor height under a sample: the highest navmesh level at its cell not above its feet.
func _floor_at(x: float, y: float, z: float) -> float:
	var best := y
	var found := false
	for ly in levels.get(Vector2i(floori(x / CELL), floori(z / CELL)), PackedFloat32Array()):
		if ly <= y + 0.6 and (not found or ly > best):
			best = ly
			found = true
	return best


## Record excursions below every navmesh floor and hazard, even if the station boundary guard later kills the bot.
## Record the last point inside the map and drop samples outside it, which would otherwise mark cells under the map
## as visited and spoil the heat map and height bands. A recorded excursion does not imply a permanently lost bot.
func _find_fell_out() -> void:
	var floor_min := INF
	for k in levels:
		for y in levels[k]:
			floor_min = minf(floor_min, y)
	for h in get_nodes_in_group("hazards"):          # Falling into a kill pit (dock2's chasm) is a death, not a leak.
		floor_min = minf(floor_min, h.world_box().end.y)
	var last := {}                # id -> last sample inside the map
	var out := {}                 # id -> already reported for this fall
	var keep: Array = []
	for s in samples:
		if s[3] < floor_min - OUT_DROP:
			if not out.get(s[1], false) and last.has(s[1]):
				var l: Array = last[s[1]]
				fell_out.append([l[0], s[1], l[2], l[3], l[4]])
			out[s[1]] = true
			continue
		out[s[1]] = false
		last[s[1]] = s
		keep.append(s)
	samples = keep


func _summary(cells: Dictionary, accuracy: Dictionary) -> Dictionary:
	var minutes := seconds / 60.0
	# Coverage: walkable cells near any sample.
	var visited := {}
	var r := ceili(VISIT_R / CELL)
	for s in samples:
		var c := Vector2i(floori(s[2] / CELL), floori(s[4] / CELL))
		for dx in range(-r, r + 1):
			for dz in range(-r, r + 1):
				if dx * dx + dz * dz <= r * r:
					var k := c + Vector2i(dx, dz)
					if cells.has(k):
						visited[k] = true
	# Largest unvisited walkable regions (4-connected), in square meters.
	var seen := {}
	var dead_zones: Array = []
	for k in cells:
		if visited.has(k) or seen.has(k):
			continue
		var stack: Array = [k]
		seen[k] = true
		var n := 0
		var sum := Vector3.ZERO
		while not stack.is_empty():
			var c: Vector2i = stack.pop_back()
			n += 1
			sum += Vector3(c.x, cells[c], c.y)
			for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var q: Vector2i = c + d
				if cells.has(q) and not visited.has(q) and not seen.has(q):
					seen[q] = true
					stack.append(q)
		var ctr := sum / n
		dead_zones.append({"area": n * CELL * CELL, "x": (ctr.x + 0.5) * CELL, "y": ctr.y, "z": (ctr.z + 0.5) * CELL})
	dead_zones.sort_custom(func(a, b): return a.area > b.area)
	# Height bands: share of time per 1 m elevation.
	var bands := {}
	for s in samples:
		var b := roundi(_floor_at(s[2], s[3], s[4]))
		bands[b] = bands.get(b, 0) + 1
	# Weapons: kills credited, deaths while holding, holding time, kill distance.
	var weapons := {}
	for w in WeaponDefs.LIST:
		weapons[w.id] = {"kills": 0, "losses": 0, "held": 0, "dist": 0.0, "dist_n": 0,
				"shots": int(accuracy.get(w.id, {}).get("shots", 0)), "hits": int(accuracy.get(w.id, {}).get("hits", 0))}
	for s in samples:
		if weapons.has(s[5]):
			weapons[s[5]].held += 1
	var pvp := 0
	var env := 0
	var suicide := 0
	var spawn_deaths := 0
	var dist_hist := [0, 0, 0, 0, 0]
	for k in kills:
		if k.life < SPAWN_DEATH:
			spawn_deaths += 1
		if k.weapon in ENV_WEAPONS:
			env += 1
			continue
		if k.attacker == k.victim:
			suicide += 1
			continue
		pvp += 1
		if weapons.has(k.weapon):
			weapons[k.weapon].kills += 1
			if k.has("distance"):
				weapons[k.weapon].dist += k.distance
				weapons[k.weapon].dist_n += 1
		if weapons.has(k.victim_weapon):
			weapons[k.victim_weapon].losses += 1
		if k.has("distance"):
			var bi := DIST_BUCKETS.size()
			for i in DIST_BUCKETS.size():
				if k.distance < DIST_BUCKETS[i]:
					bi = i
					break
			dist_hist[bi] += 1
	# Items: pickups per item id and per item index (position).
	var items := {}
	for p in pickups:
		var key := "%s@%.0f,%.0f,%.0f" % [p[2], p[3], p[4], p[5]]
		if not items.has(key):
			items[key] = {"item": p[2], "x": p[3], "y": p[4], "z": p[5], "count": 0}
		items[key].count += 1
	for it in game.item_sync.items:
		var key := "%s@%.0f,%.0f,%.0f" % [it.item_id, it.global_position.x, it.global_position.y, it.global_position.z]
		if not items.has(key):
			items[key] = {"item": it.item_id, "x": it.global_position.x, "y": it.global_position.y, "z": it.global_position.z, "count": 0}
	# Spawns: uses and spawn deaths per spawn point.
	var spawn_use := []
	for i in _spawn_pos.size():
		spawn_use.append({"x": _spawn_pos[i].x, "y": _spawn_pos[i].y, "z": _spawn_pos[i].z, "uses": 0, "spawn_deaths": 0})
	var last_spawn := {}
	for s in spawns:
		last_spawn[s[1]] = s
		if s[5] >= 0:
			spawn_use[s[5]].uses += 1
	# Attribute spawn deaths to the spawn the victim last used before dying.
	var by_victim := {}
	for s in spawns:
		if not by_victim.has(s[1]):
			by_victim[s[1]] = []
		by_victim[s[1]].append(s)
	for k in kills:
		if k.life >= SPAWN_DEATH:
			continue
		var prev: Variant = null
		for s in by_victim.get(k.victim, []):
			if s[0] <= k.t:
				prev = s
		if prev != null and prev[5] >= 0:
			spawn_use[prev[5]].spawn_deaths += 1
	# Who kills spawn victims: per spawn, mean shooter distance and height above the victim, and the compass
	# side the shots come from most (north = -z).
	for i in spawn_use.size():
		spawn_use[i]["shooters"] = []
	for k in kills:
		if k.life >= SPAWN_DEATH or not k.has("attacker_pos"):
			continue
		var prev: Variant = null
		for s in by_victim.get(k.victim, []):
			if s[0] <= k.t:
				prev = s
		if prev != null and prev[5] >= 0:
			spawn_use[prev[5]].shooters.append([k.attacker_pos[0] - k.pos[0], k.attacker_pos[1] - k.pos[1], k.attacker_pos[2] - k.pos[2]])
	for su in spawn_use:
		var sh: Array = su.shooters
		if sh.is_empty():
			continue
		var dist := 0.0
		var dy := 0.0
		var sides := {}
		for d in sh:
			dist += Vector3(d[0], d[1], d[2]).length()
			dy += d[1]
			var side: String = _compass(d[0], d[2])
			sides[side] = sides.get(side, 0) + 1
		var best_side := ""
		for k2 in sides:
			if best_side == "" or sides[k2] > sides[best_side]:
				best_side = k2
		su["shooter_dist"] = dist / sh.size()
		su["shooter_dy"] = dy / sh.size()
		su["shooter_side"] = "%s %d/%d" % [best_side, sides[best_side], sh.size()]
	# Environment deaths by cause (see _on_kill).
	var env_kinds := {"spawn": 0, "hit": 0, "jump": 0, "walk": 0}
	for k in kills:
		if k.has("env_kind"):
			env_kinds[k.env_kind] += 1
	# Power items: pickups, and how many pickers lived POWER_HOLD seconds after.
	var power := {}
	for id in POWER_ITEMS:
		power[id] = {"pickups": 0, "kept": 0}
	for pk in pickups:
		if not power.has(pk[2]):
			continue
		power[pk[2]].pickups += 1
		var lost := false
		for k in kills:
			if k.victim == pk[1] and k.t > pk[0] and k.t <= pk[0] + POWER_HOLD:
				lost = true
				break
		if not lost and pk[0] + POWER_HOLD <= seconds:
			power[pk[2]].kept += 1
	# Hot spots and zones.
	var zone_stats := _zone_stats()
	# Death hot spots: 4 m cells.
	var hot := {}
	for k in kills:
		var c := Vector2i(floori(k.pos[0] / 4.0), floori(k.pos[2] / 4.0))
		if not hot.has(c):
			hot[c] = {"x": (c.x + 0.5) * 4.0, "z": (c.y + 0.5) * 4.0, "y": 0.0, "count": 0}
		hot[c].count += 1
		hot[c].y += k.pos[1]
	var hot_list := hot.values()
	for h in hot_list:
		h.y /= h.count
	hot_list.sort_custom(func(a, b): return a.count > b.count)
	return {
		"map": map_id, "seconds": seconds, "bots": bot_count, "skill": skill,
		"kills": kills.size(), "pvp": pvp, "env_deaths": env, "suicides": suicide,
		"kills_per_min": kills.size() / minutes, "spawn_deaths": spawn_deaths,
		"coverage": float(visited.size()) / maxf(cells.size(), 1.0), "walkable_m2": cells.size() * CELL * CELL,
		"dead_zones": dead_zones.slice(0, 5), "bands": bands, "weapons": weapons, "dist_hist": dist_hist,
		"items": items.values(), "spawns": spawn_use, "death_spots": hot_list.slice(0, 6),
		"stuck": stuck.size(), "fell_out": fell_out.size(), "pickups_per_min": pickups.size() / minutes,
		"env_kinds": env_kinds, "power": power, "zones": zone_stats,
		"pads": pads.map(func(q): return {"name": q.name, "launches": q.launches, "landed": q.landed, "missed": q.missed,
				"fell": q.fell, "shot": q.shot}),
	}


## Per StatZones box: visits (consecutive samples of one bot inside), share of time, visits that left on
## another level (|exit floor - entry floor| >= LEVEL_CHANGE, floors taken from the samples just outside),
## visits that left on the same level, deaths inside, and the mean visit length.
func _zone_stats() -> Array:
	var out: Array = []
	for zn in zones:
		var box: AABB = zn[1]
		var st := {"name": zn[0], "visits": 0, "samples": 0, "changed": 0, "same": 0, "died": 0, "time": 0.0,
				"up": 0, "down": 0}
		var state := {}         # id -> [entry time, entry floor, last sample time]
		var last := {}          # id -> last sample [t, floor, inside]
		var deaths := {}        # id -> kill times
		for k in kills:
			if not deaths.has(k.victim):
				deaths[k.victim] = []
			deaths[k.victim].append(k.t)
		for s in samples:
			var id: int = s[1]
			var inside := box.has_point(Vector3(s[2], s[3] + 0.3, s[4]))
			var fl := _floor_at(s[2], s[3], s[4])
			var prev: Variant = last.get(id)
			# A gap longer than two sample steps means the bot died (or fell out) between samples.
			var gap: bool = prev != null and s[0] - prev[0] > SAMPLE_DT * 2.5
			if state.has(id) and (gap or not inside):
				var v: Array = state[id]
				st.visits += 1
				st.time += prev[0] - v[0] + SAMPLE_DT
				var died: bool = gap and (deaths.get(id, []) as Array).any(func(t): return t > v[0] and t <= s[0])
				if died:
					st.died += 1
				elif not inside:
					var d: float = fl - v[1]
					if absf(d) >= LEVEL_CHANGE:
						st.changed += 1
						if d > 0: st.up += 1
						else: st.down += 1
					else:
						st.same += 1
				state.erase(id)
			if inside:
				st.samples += 1
				if not state.has(id):
					var entry_floor: float = prev[1] if prev != null and not gap else fl
					state[id] = [s[0], entry_floor]
			last[id] = [s[0], fl, inside]
		st["share"] = float(st.samples) / maxf(samples.size(), 1)
		st["mean_visit"] = st.time / maxf(st.visits, 1)
		out.append(st)
	return out


func _compass(dx: float, dz: float) -> String:
	var a := fposmod(rad_to_deg(atan2(dx, -dz)), 360.0)      # 0 = north (-z), 90 = east (+x).
	return ["北", "東北", "東", "東南", "南", "西南", "西", "西北"][int(roundf(a / 45.0)) % 8]


# ---------------------------------------------------------------- Output

func _write(accuracy: Dictionary) -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out_dir))
	var cells := _walkable()
	_find_fell_out()
	var sm := _summary(cells, accuracy)
	var base := out_dir.path_join(map_id)
	var f := FileAccess.open(base + ".json", FileAccess.WRITE)
	f.store_string(JSON.stringify({"summary": sm, "samples": samples, "kills": kills, "pickups": pickups,
			"spawns": spawns, "stuck": stuck, "fell_out": fell_out}))
	f.close()
	var img := _draw(cells)
	img[0].save_png(base + "_heat.png")
	img[1].save_png(base + "_deaths.png")
	f = FileAccess.open(base + ".md", FileAccess.WRITE)
	f.store_string(_markdown(sm))
	f.close()
	print("MAP_STATS done map=%s kills=%d kills_per_min=%.1f coverage=%.0f%% stuck=%d fell_out=%d spawn_deaths=%d out=%s" % [
			map_id, sm.kills, sm.kills_per_min, sm.coverage * 100.0, sm.stuck, sm.fell_out, sm.spawn_deaths,
			ProjectSettings.globalize_path(base)])
	for e in fell_out:
		print("WARNING  %s: bot %d fell out of the map at (%.1f, %.1f, %.1f), t=%.0f s" % [map_id, e[1], e[2], e[3], e[4], e[0]])


func _markdown(sm: Dictionary) -> String:
	var L: Array[String] = []
	L.append("# %s 地圖分析 (bot 對戰)" % MapList.name_of(map_id))
	L.append("")
	L.append("%d 個 bot，等級 %d，%.0f 秒。數字來自一場 bot 對戰，有隨機性，比較時要用相同設定、最好跑多場。" % [sm.bots, sm.skill, sm.seconds])
	L.append("")
	L.append("| 項目 | 數值 |")
	L.append("|---|---|")
	L.append("| 死亡次數 | %d (玩家擊殺 %d、環境 %d、自殺 %d) |" % [sm.kills, sm.pvp, sm.env_deaths, sm.suicides])
	var ek: Dictionary = sm.env_kinds
	L.append("| 環境死亡原因 | 剛出生 %d、被打下去 %d、跳失敗 %d、走或滑出去 %d |" % [ek.spawn, ek.hit, ek.jump, ek.walk])
	L.append("| 每分鐘死亡 | %.1f |" % sm.kills_per_min)
	L.append("| 出生 %.0f 秒內死亡 | %d |" % [SPAWN_DEATH, sm.spawn_deaths])
	L.append("| 走過的地面 | %.0f%% (可走 %.0f m²) |" % [sm.coverage * 100.0, sm.walkable_m2])
	L.append("| 可能卡住 (沒在交戰，%.0f 秒內移動不到 %.1f m) | %d 次 |" % [STUCK_TIME, STUCK_MOVE, sm.stuck])
	L.append("| 掉出地圖 (低於最低地面 %.0f m) | %d 次 |" % [OUT_DROP, sm.fell_out])
	L.append("| 每分鐘撿物品 | %.1f |" % sm.pickups_per_min)
	L.append("")
	L.append("## 武器")
	L.append("")
	L.append("「對拿勝率」= 用這把擊殺 ÷ (用這把擊殺 + 拿著這把被殺)。只算玩家之間的擊殺。")
	L.append("")
	L.append("| 武器 | 擊殺 | 佔比 | 對拿勝率 | 平均擊殺距離 | 命中率 | 拿著的時間 |")
	L.append("|---|---|---|---|---|---|---|")
	var held_total := 0
	for w in sm.weapons.values():
		held_total += w.held
	for wd in WeaponDefs.LIST:
		var w: Dictionary = sm.weapons[wd.id]
		if w.kills == 0 and w.losses == 0 and w.held == 0:
			continue
		L.append("| %s | %d | %.0f%% | %s | %s | %s | %.0f%% |" % [Lang.t(wd.name), w.kills, 100.0 * w.kills / maxf(sm.pvp, 1),
				"%.0f%%" % (100.0 * w.kills / (w.kills + w.losses)) if w.kills + w.losses > 0 else "-",
				"%.1f m" % (w.dist / w.dist_n) if w.dist_n > 0 else "-",
				"%.0f%%" % (100.0 * w.hits / w.shots) if w.shots > 0 else "-",
				100.0 * w.held / maxf(held_total, 1)])
	L.append("")
	L.append("## 交戰距離 (玩家擊殺)")
	L.append("")
	L.append("| 0~5 m | 5~10 m | 10~20 m | 20~40 m | 40 m 以上 |")
	L.append("|---|---|---|---|---|")
	L.append("| %d | %d | %d | %d | %d |" % sm.dist_hist)
	L.append("")
	L.append("## 強力物品撿到後 %.0f 秒內有沒有活著" % POWER_HOLD)
	L.append("")
	L.append("| 物品 | 被撿次數 | 活過 %.0f 秒 |" % POWER_HOLD)
	L.append("|---|---|---|")
	for id in POWER_ITEMS:
		var pw: Dictionary = sm.power[id]
		if pw.pickups > 0:
			L.append("| %s | %d | %d |" % [id, pw.pickups, pw.kept])
	L.append("")
	if not sm.pads.is_empty():
		L.append("## 跳台")
		L.append("")
		L.append("「落到目標」= 落在跳台預定落點那一層、水平 %.0f m 內。" % PAD_LAND)
		L.append("")
		L.append("| 跳台 | 起跳 | 落到目標 | 落在別處 | 掉進危險區 | 空中被打死 |")
		L.append("|---|---|---|---|---|---|")
		for q in sm.pads:
			L.append("| %s | %d | %d | %d | %d | %d |" % [q.name, q.launches, q.landed, q.missed, q.fell, q.shot])
		L.append("")
	if not sm.zones.is_empty():
		L.append("## 分析區域")
		L.append("")
		L.append("區域由佈局的 STAT_ZONES 定義。「換層」= 離開時的地板比進來時高或低 %.0f m 以上；「同層離開」包含沒爬上去就回頭。" % LEVEL_CHANGE)
		L.append("")
		L.append("| 區域 | 進入次數 | 停留時間 | 平均每次 | 換層 (上 / 下) | 每分鐘換層 | 同層離開 | 在裡面死亡 |")
		L.append("|---|---|---|---|---|---|---|---|")
		for z in sm.zones:
			L.append("| %s | %d | %.1f%% | %.1f s | %d (%d / %d) | %.1f | %d | %d |" % [z.name, z.visits, 100.0 * z.share,
					z.mean_visit, z.changed, z.up, z.down, z.changed / (sm.seconds / 60.0), z.same, z.died])
		L.append("")
	L.append("## 高度分佈 (停留時間，以腳下的地板高度算)")
	L.append("")
	L.append("| 高度 | 時間 |")
	L.append("|---|---|")
	var bands: Array = sm.bands.keys()
	bands.sort()
	var total := 0
	for b in bands:
		total += sm.bands[b]
	for b in bands:
		var share: float = 100.0 * sm.bands[b] / maxf(total, 1)
		if share >= 1.0:
			L.append("| %d m | %.0f%% |" % [b, share])
	L.append("")
	L.append("## 死亡熱點 (4 m 格)")
	L.append("")
	L.append("| 位置 (x, y, z) | 死亡 |")
	L.append("|---|---|")
	for h in sm.death_spots:
		L.append("| (%.0f, %.0f, %.0f) | %d |" % [h.x, h.y, h.z, h.count])
	L.append("")
	L.append("## 沒人去的地方 (最大的幾塊)")
	L.append("")
	L.append("| 中心 (x, y, z) | 面積 |")
	L.append("|---|---|")
	for d in sm.dead_zones:
		L.append("| (%.0f, %.0f, %.0f) | %.0f m² |" % [d.x, d.y, d.z, d.area])
	L.append("")
	L.append("## 物品")
	L.append("")
	L.append("| 物品 | 位置 (x, y, z) | 被撿次數 |")
	L.append("|---|---|---|")
	var items: Array = sm.items.duplicate()
	items.sort_custom(func(a, b): return a.item < b.item if a.item != b.item else a.count > b.count)
	for it in items:
		L.append("| %s | (%.0f, %.0f, %.0f) | %d |" % [it.item, it.x, it.y, it.z, it.count])
	L.append("")
	L.append("## 出生點")
	L.append("")
	L.append("射手 = 出生 %.0f 秒內被殺時，攻擊者的平均距離、比死者高多少、最常來自哪個方向 (北 = -z)。" % SPAWN_DEATH)
	L.append("")
	L.append("| # | 位置 (x, y, z) | 使用次數 | 出生 %.0f 秒內死亡 | 射手距離 | 射手高低差 | 射手方向 |" % SPAWN_DEATH)
	L.append("|---|---|---|---|---|---|---|")
	for i in sm.spawns.size():
		var s: Dictionary = sm.spawns[i]
		var has_sh := s.has("shooter_dist")
		L.append("| %d | (%.0f, %.0f, %.0f) | %d | %d | %s | %s | %s |" % [i, s.x, s.y, s.z, s.uses, s.spawn_deaths,
				"%.0f m" % s.shooter_dist if has_sh else "-", "%+.1f m" % s.shooter_dy if has_sh else "-",
				s.shooter_side if has_sh else "-"])
	L.append("")
	L.append("## 可能卡住的位置")
	L.append("")
	if stuck.is_empty():
		L.append("沒有。")
	else:
		L.append("| 時間 | 位置 (x, y, z) |")
		L.append("|---|---|")
		for s in stuck.slice(0, 20):
			L.append("| %.0f s | (%.1f, %.1f, %.1f) |" % [s[0], s[2], s[3], s[4]])
	L.append("")
	L.append("## 掉出地圖的位置")
	L.append("")
	if fell_out.is_empty():
		L.append("沒有。")
	else:
		L.append("掉出去之前最後一個在地圖裡的取樣。遊戲沒有地圖下方的死亡區，掉出去的 bot 會一直往下掉，這些取樣不算進其他統計。")
		L.append("")
		L.append("| 時間 | 位置 (x, y, z) |")
		L.append("|---|---|")
		for e in fell_out:
			L.append("| %.0f s | (%.1f, %.1f, %.1f) |" % [e[0], e[2], e[3], e[4]])
	L.append("")
	L.append("圖：`%s_heat.png` (停留時間，地面越亮越高)、`%s_deaths.png` (紅 = 死亡、橘 = 環境死亡、白線 = 從攻擊者到死者、青 = 出生點、洋紅 = 可能卡住、白叉 = 掉出地圖、藍 / 紅 / 黃方塊 = Mega / 紅甲 / 黃甲、綠方塊 = 武器)。" % [map_id, map_id])
	L.append("")
	return "\n".join(L)


## Draw [heat, deaths] images over the rasterized navmesh, north (-z) up.
func _draw(cells: Dictionary) -> Array:
	var lo := Vector2i(1 << 30, 1 << 30)
	var hi := -lo
	var ylo := INF
	var yhi := -INF
	for k in cells:
		lo = Vector2i(mini(lo.x, k.x), mini(lo.y, k.y))
		hi = Vector2i(maxi(hi.x, k.x), maxi(hi.y, k.y))
		ylo = minf(ylo, cells[k])
		yhi = maxf(yhi, cells[k])
	lo -= Vector2i(4, 4)
	hi += Vector2i(4, 4)
	var w := (hi.x - lo.x + 1)
	var h := (hi.y - lo.y + 1)
	# Density per cell from samples, splatted with a small kernel.
	var dens := PackedFloat32Array()
	dens.resize(w * h)
	for s in samples:
		var c := Vector2i(floori(s[2] / CELL), floori(s[4] / CELL)) - lo
		for dx in range(-2, 3):
			for dz in range(-2, 3):
				var q := c + Vector2i(dx, dz)
				if q.x >= 0 and q.y >= 0 and q.x < w and q.y < h:
					dens[q.y * w + q.x] += exp(-(dx * dx + dz * dz) / 2.0)
	var top := 0.0
	for d in dens:
		top = maxf(top, d)
	var heat := Image.create(w * PX, h * PX, false, Image.FORMAT_RGBA8)
	var deaths := Image.create(w * PX, h * PX, false, Image.FORMAT_RGBA8)
	var bg := Color(0.06, 0.07, 0.09)
	heat.fill(bg)
	deaths.fill(bg)
	for k in cells:
		var c: Vector2i = k - lo
		var lum := lerpf(0.18, 0.55, (cells[k] - ylo) / maxf(yhi - ylo, 0.1))
		var floor_c := Color(lum, lum, lum * 1.05)
		var hc := floor_c
		var d := dens[c.y * w + c.x]
		if d > 0.0:
			var a := clampf(log(1.0 + d) / log(1.0 + top), 0.0, 1.0)
			hc = floor_c.lerp(_ramp(a), clampf(0.35 + a, 0.0, 0.95))
		_fill_cell(heat, c, hc)
		_fill_cell(deaths, c, floor_c)
	for it in game.item_sync.items:
		var col := _item_color(it.item_id)
		if col.a > 0.0:
			for img in [heat, deaths]:
				_square(img, _px(it.global_position, lo), 3, col)
	for p in _spawn_pos:
		for img in [heat, deaths]:
			_cross(img, _px(p, lo), 4, Color(0.3, 1.0, 1.0))
	for k in kills:
		if k.has("attacker_pos"):
			_line(deaths, _px(Vector3(k.attacker_pos[0], 0, k.attacker_pos[2]), lo), _px(Vector3(k.pos[0], 0, k.pos[2]), lo), Color(1, 1, 1, 0.25))
	for k in kills:
		var col := Color(1.0, 0.55, 0.1) if k.weapon in ENV_WEAPONS else Color(1.0, 0.15, 0.15)
		_dot(deaths, _px(Vector3(k.pos[0], 0, k.pos[2]), lo), 2, col)
	for s in stuck:
		for img in [heat, deaths]:
			_cross(img, _px(Vector3(s[2], 0, s[4]), lo), 5, Color(1.0, 0.2, 1.0))
	for e in fell_out:
		for img in [heat, deaths]:
			_cross(img, _px(Vector3(e[2], 0, e[4]), lo), 7, Color(1.0, 1.0, 1.0))
	return [heat, deaths]


func _ramp(a: float) -> Color:
	# Blue -> yellow -> red.
	if a < 0.5:
		return Color(0.1, 0.3, 1.0).lerp(Color(1.0, 0.9, 0.1), a * 2.0)
	return Color(1.0, 0.9, 0.1).lerp(Color(1.0, 0.1, 0.05), (a - 0.5) * 2.0)


func _item_color(id: String) -> Color:
	match id:
		"health_mega": return Color(0.3, 0.55, 1.0)
		"armor_body": return Color(1.0, 0.2, 0.2)
		"armor_combat": return Color(1.0, 0.85, 0.2)
	return Color(0.3, 1.0, 0.45) if id.begins_with("weapon_") else Color(0, 0, 0, 0)


func _px(p: Vector3, lo: Vector2i) -> Vector2i:
	return Vector2i(roundi((p.x / CELL - lo.x) * PX), roundi((p.z / CELL - lo.y) * PX))


func _fill_cell(img: Image, c: Vector2i, col: Color) -> void:
	img.fill_rect(Rect2i(c.x * PX, c.y * PX, PX, PX), col)


func _blend(img: Image, x: int, y: int, col: Color) -> void:
	if x < 0 or y < 0 or x >= img.get_width() or y >= img.get_height():
		return
	img.set_pixel(x, y, img.get_pixel(x, y).lerp(Color(col, 1.0), col.a))


func _dot(img: Image, c: Vector2i, r: int, col: Color) -> void:
	for dx in range(-r, r + 1):
		for dy in range(-r, r + 1):
			if dx * dx + dy * dy <= r * r:
				_blend(img, c.x + dx, c.y + dy, col)


func _square(img: Image, c: Vector2i, r: int, col: Color) -> void:
	for dx in range(-r, r + 1):
		for dy in range(-r, r + 1):
			var edge := absi(dx) == r or absi(dy) == r
			_blend(img, c.x + dx, c.y + dy, Color.BLACK if edge else col)


func _cross(img: Image, c: Vector2i, r: int, col: Color) -> void:
	for i in range(-r, r + 1):
		_blend(img, c.x + i, c.y + i, col)
		_blend(img, c.x + i, c.y - i, col)


func _line(img: Image, a: Vector2i, b: Vector2i, col: Color) -> void:
	var n := maxi(absi(b.x - a.x), absi(b.y - a.y))
	for i in n + 1:
		var t := float(i) / maxf(n, 1)
		_blend(img, roundi(lerpf(a.x, b.x, t)), roundi(lerpf(a.y, b.y, t)), col)
