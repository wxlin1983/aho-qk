extends Node
## Authoritative powerup timers, attached as NetGame/Powerups. The server keeps end times in roster[id].powerups and
## sends every change to all peers, which store it in player.powerups for movement, damage, looks and the HUD.
## Movement and hits are computed by the player's own machine, so it needs the same list as the server.

const QUAD_GRACE := 10.0               # A missile fired with quad may land this long after it ends.

var game: Node                         # NetGame


## Server: whether a player has an active powerup.
func has(id: int, powerup: String) -> bool:
	return game.roster.has(id) and float(game.roster[id].powerups.get(powerup, 0.0)) > game.now()


## Largest damage the server accepts in one report from this player.
func damage_limit(id: int, base: float) -> float:
	var quad_end: float = game.roster[id].get("quad_end", -INF) if game.roster.has(id) else -INF
	return base * (ItemDefs.QUAD_FACTOR if game.now() < quad_end + QUAD_GRACE else 1.0)


func give(id: int, powerup: String, seconds: float) -> void:
	var v: Dictionary = game.roster[id]
	ItemDefs.extend_powerup(v.powerups, powerup, seconds, game.now())
	if powerup == "quad":
		v.quad_end = v.powerups.quad
	_send(id)
	_taken.rpc(id, powerup)
	Log.info("item", "Powerup taken: player=%s powerup=%s seconds=%.0f" % [v.name, powerup, seconds])


func clear(id: int) -> void:
	var v: Dictionary = game.roster[id]
	if v.powerups.is_empty():
		return
	if v.powerups.has("quad"):
		v.quad_end = minf(v.quad_end, game.now())
	v.powerups.clear()
	_send(id)


## Powerups still running, as ID -> seconds left.
func remaining(id: int) -> Dictionary:
	var out := {}
	for p in game.roster[id].powerups:
		var left: float = game.roster[id].powerups[p] - game.now()
		if left > 0.0:
			out[p] = left
	return out


func send_to(peer: int) -> void:
	for id in game.roster:
		if not game.roster[id].powerups.is_empty():
			_state.rpc_id(peer, id, remaining(id))


func _send(id: int) -> void:
	_state.rpc(id, remaining(id))


@rpc("authority", "call_local", "reliable")
func _state(id: int, left: Dictionary) -> void:
	var p: Node = game.player_node(id)
	if p == null:
		return
	p.powerups.clear()
	for k in left:
		p.powerups[k] = game.now() + float(left[k])


## Touch_Item broadcasts powerup pickups to everyone; the player who took it hears it from receive_item.
@rpc("authority", "call_local", "reliable")
func _taken(id: int, _powerup: String) -> void:
	if not id in game.local_ids():
		Sfx.play("pickup_powerup", -8.0)
