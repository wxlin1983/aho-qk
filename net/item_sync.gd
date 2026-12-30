extends Node
## Authoritative pickup synchronization, attached as NetGame/ItemSync.
##
## The server grants a pickup only when the player's body overlaps the item. It scans every server
## frame, and still accepts _request_pickup as a hint that must pass the same overlap test.
## item.gd hides pending pickups optimistically and restores them on rejection.
## Server bots call _try_pickup directly.
##
## Indices follow map Items child order, which must match across peers.
##
## Dead players toss their weapon and powerups (TossClientItems): items/dropped_item.gd nodes numbered from DROP_BASE,
## created and removed on every peer by _drop_added / _drop_removed and collected like map items.

const DroppedItem := preload("res://items/dropped_item.gd")
const DROP_BASE := 10000           # Dropped items use indices from here, clear of the map's items.
const DROP_LIFE := 30.0            # LaunchItem removes the item after 30 s.
const PICKUP_SLOP := 0.75          # Extra meters allowed for a replicated body that is a tick behind.
const SCAN_RANGE := 4.0                # Meters between origins; beyond this no overlap is possible, slop included.

## Server only: player id took the map item at index idx (not dropped items). Used by tools/map_stats.gd.
signal picked_up(id: int, idx: int)

var game: Node                     # NetGame
var drops := {}                    # Index -> dropped item node.
var _drop_ends := {}               # Server index -> removal time.
var _next_drop := DROP_BASE
var items: Array[Node] = []        # Index -> item node.
var _respawn_at := {}              # Server index -> respawn deadline; missing entries are available.


## Collect map Items children in network index order.
func load_from(map: Node) -> void:
	var it := map.get_node_or_null("Items")
	if it:
		for n in it.get_children():
			items.append(n)


## Find an index by item_id; return -1 if absent.
func index_of(item_id: String) -> int:
	for i in items.size():
		if items[i].item_id == item_id:
			return i
	return -1


## Map items followed by dropped ones.
func all_items() -> Array[Node]:
	var out := items.duplicate()
	out.append_array(drops.values())
	return out


## Item node for a network index, or null.
func item_at(idx: int) -> Node:
	if idx >= DROP_BASE:
		return drops.get(idx)
	return items[idx] if idx >= 0 and idx < items.size() else null


## Server availability query.
func is_available(idx: int) -> bool:
	return drops.has(idx) if idx >= DROP_BASE else not _respawn_at.has(idx)


## Seconds until respawn, or zero if available; used by bot timing.
func respawn_left(idx: int) -> float:
	return maxf(_respawn_at[idx] - game.now(), 0.0) if _respawn_at.has(idx) else 0.0


# ---------------------------------------------------------------- Pickup requests

## Local contact from item.gd; only host guests bypass the owner-checked pickup RPC.
func request_pickup(idx: int, picker: Node = null) -> void:
	if picker and multiplayer.is_server() and game.is_server_local(game.id_of(picker)):
		_try_pickup(game.id_of(picker), idx)
	else:
		_request_pickup.rpc_id(1, idx, game.id_of(picker) if picker else 0)


## Server bot contact with ammo from item.gd.
func bot_pickup(bot: Node, idx: int) -> void:
	if multiplayer.is_server():
		_try_pickup(game.id_of(bot), idx)


@rpc("any_peer", "call_local", "reliable")
func _request_pickup(idx: int, claimed := 0) -> void:
	if multiplayer.is_server():
		_try_pickup(game.owned_sender(claimed), idx)


## Server first-come-first-served pickup arbitration for id and idx.
## Validate server vitals and availability; rejected clients receive the actual item state.
## On success, update respawn/vitals and hide globally; grant weapons/ammo by RPC or directly to bots.
func _try_pickup(id: int, idx: int, notify := true) -> void:
	var item := item_at(idx)
	if item == null or not game.roster.has(id):    # A drop may have just been taken or expired.
		return
	var bot: bool = game.is_server_local(id)       # Server bots and host guests receive items directly.
	var v: Dictionary = game.roster[id]
	var picker: Node = game.player_node(id)
	var reached: bool = picker != null and item.overlaps(picker, PICKUP_SLOP)
	var ok: bool = not game.frozen() and not v.dead and is_available(idx) and reached and ItemDefs.vitals_allow(item.def, v.health, v.armor)
	if ok and not game.is_server_local(id) and id != 1 and item.def.type == "ammo":
		ok = game.combat.can_take_ammo(v, item.def)
	if not ok:
		Log.debug("item", "Pickup rejected: player=%s item=%s reason=%s" % [v.name, item.item_id,
				"out of range" if not reached else ("unavailable" if not is_available(idx) else "ineligible")])
		# Correct optimistic visibility when unavailable or ineligible.
		if notify and not bot:
			_item_state.rpc_id(game.owner_of(id), idx, is_available(idx))
		elif notify and game.is_guest(id):
			_item_state(idx, is_available(idx))     # Restore 2P's optimistic visibility locally too.
		return
	var dropped := idx >= DROP_BASE
	if not dropped:
		_respawn_at[idx] = game.now() + float(item.def.respawn)
	var vit := ItemDefs.apply_vitals(item.def, v.health, v.armor)
	v.health = vit[0]
	v.armor = vit[1]
	game.send_health(id)
	if item.def.type == "powerup":
		game.powerups.give(id, item.item_id, float(item.def.amount))
	if not dropped:
		_item_state.rpc(idx, false)
		picked_up.emit(id, idx)
	Log.debug("item", "Pickup granted: player=%s item=%s dropped=%s respawn_seconds=%.0f" % [v.name, item.item_id, dropped,
			0.0 if dropped else float(item.def.respawn)])
	if id != 1 and not game.is_server_local(id):
		game.combat.grant(v, item.def)
	if bot:
		var p: Node = game.player_node(id)
		if p:
			p.receive_item(item.def)
	else:
		_give.rpc_id(game.owner_of(id), idx, id)
	if dropped:
		_drop_removed.rpc(idx)               # After _give, which still needs the item.


# ---------------------------------------------------------------- Server lifecycle

## Respawn expired items each server frame and grant anything a living player is standing on.
## Ammo stays request-driven so a full player need not request the pickup each frame.
func update(now: float) -> void:
	_scan_pickups()
	for idx in _respawn_at.keys():
		if now >= _respawn_at[idx]:
			_respawn_at.erase(idx)
			_item_state.rpc(idx, true)
	for idx in _drop_ends.keys():
		if now >= _drop_ends[idx] or _in_hazard(drops[idx]):     # G_RunItem frees items in no-drop areas.
			_drop_removed.rpc(idx)


## Grant health, armor, weapons and powerups the body is touching. Ammo is not scanned.
## Runs for every body and item in each frame, so compare distances before the exact but slower overlap test.
func _scan_pickups() -> void:
	if game.frozen() or game.roster.is_empty():
		return
	var candidates := all_items().filter(func(item: Node) -> bool:
			return item.def.type != "ammo" and is_available(item.index))
	var places := PackedVector3Array(candidates.map(func(item: Node3D) -> Vector3: return item.global_position))
	for id in game.roster:
		if game.roster[id].dead:
			continue
		var picker: Node = game.player_node(id)
		if picker == null:
			continue
		var at: Vector3 = picker.global_position
		for i in places.size():
			if at.distance_squared_to(places[i]) > SCAN_RANGE * SCAN_RANGE:
				continue
			var item: Node = candidates[i]
			# An earlier player may have picked up this item during the same scan.
			if is_available(item.index) and item.overlaps(picker, PICKUP_SLOP):
				_try_pickup(id, item.index, false)


## Reset all pickups at match start.
func reset_all() -> void:
	_respawn_at.clear()
	for idx in drops.keys():
		_drop_removed.rpc(idx)
	_hold_powerups()
	_items_full.rpc(_full_state())


## FinishSpawningItem: powerups are missing at first and appear 30-60 s into the match.
func _hold_powerups() -> void:
	for i in items.size():
		if items[i].def.type == "powerup":
			_respawn_at[i] = game.now() + ItemDefs.POWERUP_FIRST \
					+ randf_range(-1.0, 1.0) * ItemDefs.POWERUP_FIRST_SPREAD


## Server start, before any player joins.
func start() -> void:
	_hold_powerups()
	_items_full(_full_state())


func _full_state() -> PackedByteArray:
	var state := PackedByteArray()
	for i in items.size():
		state.append(1 if is_available(i) else 0)
	return state


## Send the complete availability state to a late joiner.
func send_to(id: int) -> void:
	_items_full.rpc_id(id, _full_state())
	if id == 1:
		return
	for idx in drops:
		var d: Node = drops[idx]
		_drop_added.rpc_id(id, idx, d.item_id, d.global_position, d.velocity, int(d.def.amount))


# ---------------------------------------------------------------- Dropped items

## Server: toss a dead player's powerups with their remaining time (Drop_Item: yaw offsets of 45 degrees).
func drop_powerups(id: int) -> void:
	var angle := 45.0
	var left: Dictionary = game.powerups.remaining(id)
	for p in left:
		_toss(id, p, angle, maxi(int(left[p]), 1))
		angle += 45.0


## The dead player's machine names the weapon. The server checks remote inventory and drops one per death.
func request_weapon_drop(victim: Node, weapon: String) -> void:
	if game.is_server_local(game.id_of(victim)):
		_try_weapon_drop(game.id_of(victim), weapon)
	else:
		_request_weapon_drop.rpc_id(1, weapon, game.id_of(victim))


@rpc("any_peer", "call_local", "reliable")
func _request_weapon_drop(weapon: String, claimed := 0) -> void:
	if multiplayer.is_server():
		_try_weapon_drop(game.owned_sender(claimed), weapon)


func _try_weapon_drop(id: int, weapon: String) -> void:
	if not game.roster.has(id) or not game.roster[id].get("may_drop", false) or weapon in ["gauntlet", "mg"] \
			or ItemDefs.find("weapon_" + weapon).is_empty():
		return
	var entry: Dictionary = game.roster[id]
	if id != 1 and not game.is_server_local(id) and not game.combat.has_weapon_ammo(entry, WeaponDefs.index_of(weapon)):
		return
	entry.may_drop = false
	_toss(id, "weapon_" + weapon, 0.0, 0)


func _toss(id: int, item_id: String, angle: float, seconds: int) -> void:
	var p: Node3D = game.player_node(id)
	if p == null:
		return
	var yaw: float = p.head.global_rotation.y + deg_to_rad(angle)
	var vel := Vector3(-sin(yaw) * 150.0, 200.0 + randf_range(-50.0, 50.0), -cos(yaw) * 150.0) / 32.0
	var idx := _next_drop
	_next_drop += 1
	_drop_ends[idx] = game.now() + DROP_LIFE
	_drop_added.rpc(idx, item_id, p.global_position + Vector3.UP * 0.3, vel, seconds)
	Log.debug("item", "Item dropped: player=%s item=%s index=%d seconds=%d" % [game.name_of(id), item_id, idx, seconds])


func _in_hazard(item: Node3D) -> bool:
	for h in get_tree().get_nodes_in_group("hazards"):
		if h.world_box().has_point(item.global_position):
			return true
	return false


@rpc("authority", "call_local", "reliable")
func _drop_added(idx: int, item_id: String, pos: Vector3, vel: Vector3, seconds: int) -> void:
	if drops.has(idx) or ItemDefs.find(item_id).is_empty():
		return
	var it := DroppedItem.new()
	it.setup(idx, item_id, pos, vel, seconds)
	drops[idx] = it
	game.add_child(it)


@rpc("authority", "call_local", "reliable")
func _drop_removed(idx: int) -> void:
	_drop_ends.erase(idx)
	if drops.has(idx):
		drops[idx].queue_free()
		drops.erase(idx)


# ---------------------------------------------------------------- Peer updates

## Grant the confirmed pickup and show local feedback.
@rpc("authority", "call_local", "reliable")
func _give(idx: int, id := 0) -> void:
	var me: Node = game.local_player(id)
	var item := item_at(idx)
	if me and item:
		item.confirm()
		me.receive_item(item.def)


@rpc("authority", "call_local", "reliable")
func _item_state(idx: int, available: bool) -> void:
	var item := item_at(idx)
	if item:
		var mine: bool = item.awaiting_reply()    # A pending request is a reply to this player, not a respawn; suppress respawn audio.
		item.confirm()
		item.set_available(available, not mine)


@rpc("authority", "call_local", "reliable")
func _items_full(state: PackedByteArray) -> void:
	for i in mini(state.size(), items.size()):
		items[i].set_available(state[i] == 1)
