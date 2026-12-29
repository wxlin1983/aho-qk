extends Node
## Integration-only remote controls; production games never load this node.
const CombatInput := preload("res://tests/net/combat_input.gd")
var game: Node
var replies := {}
var gate_ready := false

func _process(_delta: float) -> void:
	if gate_ready or game.map == null:
		return
	gate_ready = true
	var gate := preload("res://maps/teleporter.gd").new()
	gate.name = "SplitTestGate"
	gate.position = Vector3(-20, 0, 10)
	gate.destination = Vector3(20, 0, -20)
	gate.draw_field = false
	game.map.add_child(gate)


@rpc("authority", "call_local", "reliable")
func action(token: String, operation: String, args: Array) -> void:
	var result: Variant = true
	match operation:
		"move":
			var p: Node = game.local_player(int(args[0]))
			p.global_position = args[1]
			p.velocity = Vector3.ZERO
			p.head.rotation.y = 0.0
			await get_tree().create_timer(0.2).timeout
			var start: Vector3 = p.global_position
			p.pad.fake = {"ly": -1.0}
			await get_tree().create_timer(0.7).timeout
			p.pad.fake = {}
			await get_tree().create_timer(0.2).timeout
			result = p.global_position.distance_to(start)
		"place":
			var p: Node = game.local_player(int(args[0]))
			p.global_position = args[1]
			p.velocity = Vector3.ZERO
			await get_tree().create_timer(0.3).timeout
		"equip":
			await CombatInput.equip(game, game.local_player(int(args[0])), str(args[1]))
		"shoot":
			var p: Node = game.local_player(int(args[0]))
			var target: Node = game.player_node(int(args[1]))
			var d: Vector3 = target.global_position + Vector3(0, 1, 0) - p.camera.global_position
			p.head.rotation.y = atan2(-d.x, -d.z)
			p.camera.rotation.x = atan2(d.y, Vector2(d.x, d.z).length())
			p.get_node("Weapons").require_capture = false
			CombatInput.fire(p.get_node("Weapons"))
			await get_tree().create_timer(0.35).timeout
		"denied_weapon":
			var p: Node = game.local_player(int(args[0]))
			var w: Node = p.get_node("Weapons")
			var index := WeaponDefs.index_of("pg")
			w.owned[index] = true
			w.ammo[index] = 5
			w.select(index)
			await get_tree().create_timer(1.1).timeout
			result = w.def().id == "rg" and w.ammo[index] == 0
		"predictions":
			var a := preload("res://weapons/projectile.gd").new()
			var b := preload("res://weapons/projectile.gd").new()
			var primary: int = multiplayer.get_unique_id()
			var guest: int = game.guest_id(primary)
			a.setup(WeaponDefs.LIST[WeaponDefs.index_of("rl")], game.local_player(primary), Vector3.ZERO, Vector3.FORWARD)
			b.setup(WeaponDefs.LIST[WeaponDefs.index_of("rl")], game.local_player(guest), Vector3.ZERO, Vector3.FORWARD)
			a.net_id = 777
			b.net_id = 777
			game.shot_fx.track_prediction(a)
			game.shot_fx.track_prediction(b)
			game.shot_fx.predicted_impact(777, Vector3.ONE, primary)
			game.shot_fx.predicted_impact(777, Vector3.ONE * 2, guest)
			var key1 := "%d:777" % primary
			var key2 := "%d:777" % guest
			result = game.shot_fx._predicted[key1][2] == Vector3.ONE and game.shot_fx._predicted[key2][2] == Vector3.ONE * 2
			game.shot_fx._predicted.erase(key1)
			game.shot_fx._predicted.erase(key2)
			a.free()
			b.free()
		"state":
			var p: Node = game.local_player(int(args[0]))
			result = {"cpm": p.cpm, "health": p.health, "armor": p.armor, "dead": p.dead,
				"local": p.is_local(), "weapon": p.get_node("Weapons").def().id,
				"owned_rg": p.get_node("Weapons").owned[WeaponDefs.index_of("rg")], "split": game.split,
				"position": p.global_position, "life": p.get_node("Net").life_id, "teleport": p.get_node("Net").teleport_id,
				"hits": p.get_node("Weapons").total_accuracy()[1],
				"frags": _frags(int(args[0])),
				"team": p.team_id, "mode": game.match_flow.mode, "friendly_fire": game.match_flow.friendly_fire,
				"team_scores": game.match_flow.team_scores, "winner_team": game.match_flow.winner_team,
				"won": game.won_match(int(args[0])), "score_teams": game.scores.map(func(e): return e.get("team", -1))}
		"spoof":
			var id := int(args[0])
			var p: Node = game.player_node(id)
			var body: Node = p.get_node("Net")
			game._player_state.rpc_id(1, body.life_id, body.teleport_id, Engine.get_physics_frames(),
				Vector3(39, 0, 39), Vector3.ZERO, 0.0, 0.0, false, 1, id)
			game._damage.rpc_id(1, id, 0.0, Vector3.ZERO, "hurt")
			game._report_accuracy.rpc_id(1, 999, 999, id)
			game.combat._select_weapon.rpc_id(1, WeaponDefs.index_of("gauntlet"), body.life_id, Engine.get_physics_frames(), id)
			game.item_sync._request_pickup.rpc_id(1, game.item_sync.index_of("weapon_rg"), id)
			game._request_respawn.rpc_id(1, id)
		"environment":
			var p: Node = game.local_player(int(args[0]))
			game.report_damage(p, 10.0, Vector3.ZERO, "falling")
			await get_tree().create_timer(0.2).timeout
		"die":
			var p: Node = game.local_player(int(args[0]))
			game.report_damage(p, 0.0, Vector3.ZERO, "hurt")
			await get_tree().create_timer(0.2).timeout
		"respawn":
			game.request_respawn(int(args[0]))
			await get_tree().create_timer(0.2).timeout
		"leave":
			# Closing transport is sufficient; leave() would replace the test scene.
			game.process_mode = Node.PROCESS_MODE_DISABLED
			game.multiplayer.multiplayer_peer.close()
			game.multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
			return
	if multiplayer.is_server():
		replies[token] = result
	else:
		reply.rpc_id(1, token, result)

@rpc("any_peer", "call_remote", "reliable")
func reply(token: String, result: Variant) -> void:
	if multiplayer.is_server():
		replies[token] = result


func _frags(id: int) -> int:
	for row in game.scores:
		if row.id == id: return row.frags
	return -999
