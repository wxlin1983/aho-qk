extends SceneTree
## Exercise remote split seats on real ENet connections, controlled by server-only fixtures.
const Probe := preload("res://tests/net/lan_split_probe.gd")
var game: Node
var probe: Node
var args := {}
var fails := 0
var sequence := 0
var refused := 0                 # Peers that left without ever holding a seat.

func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	for i in range(0, a.size(), 2):
		args[a[i].trim_prefix("--")] = a[i + 1]
	run.call_deferred()

func wait(seconds: float) -> void:
	await create_timer(seconds).timeout

func check(label: String, ok: bool, detail: Variant = "") -> void:
	print("%s LAN_SPLIT %s (%s)" % ["PASS" if ok else "FAIL", label, detail])
	if not ok: fails += 1

func command(id: int, op: String, values: Array) -> Variant:
	sequence += 1
	var token := str(sequence)
	probe.action.rpc_id(game.owner_of(id), token, op, values)
	for i in 100:
		if probe.replies.has(token):
			return probe.replies[token]
		await wait(0.1)
	check("command completed", false, op)
	return null

func run() -> void:
	game = load("res://game.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	probe = Probe.new()
	probe.game = game
	probe.name = "LanSplitProbe"
	game.add_child(probe)
	var rules := {"map": "arena", "fraglimit": 0, "timelimit": 0, "split": true,
		"guest_name": "Host2", "pads": [-2, -2]}
	if args.role == "silent":
		await silent_server()
		return
	if args.role == "client":
		if args.get("expect", "") == "version": game.protocol -= 1
		game.join("127.0.0.1", int(args.port), args.name,
			{"split": args.get("split", "yes") == "yes", "guest_name": args.name + "2", "pads": [-2, -2]})
		if args.has("expect"):
			for i in 100:              # The menu consumes the message, so read what it shows.
				if current_scene != null and current_scene.has_method("choose_mode"): break
				await wait(0.1)
			await wait(0.2)
			print("REFUSED ", current_scene._status.text if current_scene and current_scene.has_method("choose_mode") else "none")
			quit(0)
			return
		await wait(65)
		quit(0)
		return
	var listen: bool = args.mode == "listen"
	if args.mode == "capacity":
		rules.bots = 7
		rules.cpm = true
	if args.mode == "bots": rules.bots = 8
	game.host(int(args.port), listen, "Host", rules)
	# Runs after the game's own handler, so look at the seats taken so far instead of the roster.
	var seated := {}
	game.multiplayer.peer_connected.connect(func(_id: int) -> void:
		for id in game.roster: seated[id] = true)
	game.multiplayer.peer_disconnected.connect(func(id: int) -> void:
		if not seated.has(id): refused += 1)
	var needed := 8 if args.mode != "capacity" else 7
	for i in 200:
		if game.roster.size() >= needed and game.roster.values().filter(func(v): return not v.bot).size() >= needed:
			break
		await wait(0.1)
	if args.mode == "capacity":
		await capacity()
	elif args.mode == "bots":
		await bot_seats()
	else:
		await multiplayer_cases()
	print("ALL PASS LAN_SPLIT" if fails == 0 else "FAILURES LAN_SPLIT")
	game.multiplayer.multiplayer_peer.close()
	game.multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	game.free()
	await wait(0.1)
	quit(0 if fails == 0 else 1)

## A peer that accepts the connection and then says nothing, like a server of an incompatible version.
func silent_server() -> void:
	var host := ENetConnection.new()
	host.create_host_bound("127.0.0.1", int(args.port), 4)
	process_frame.connect(func() -> void: host.service())
	game.welcome_timeout = 1.0
	game.join("127.0.0.1", int(args.port), "Lonely")
	for i in 60:
		if current_scene != null and current_scene.has_method("choose_mode"): break
		await wait(0.1)
	await wait(0.2)
	print("REFUSED ", current_scene._status.text if current_scene and current_scene.has_method("choose_mode") else "none")
	quit(0)


func bot_seats() -> void:
	check("four pairs displace eight bots", game.roster.size() == 8 and game.bots.count() == 0)
	var guests: Array = game.roster.keys().filter(func(id): return game.is_guest(id))
	check("all paired spawns exist", guests.size() == 4 and game.players.get_child_count() == 8)
	if guests.is_empty(): return
	for i in 100:
		if refused > 0: break
		await wait(0.1)
	check("fifth pair is refused and disconnected", refused == 1 and game.roster.size() == 8 and game.multiplayer.get_peers().size() == 4,
		[refused, game.roster.size(), game.multiplayer.get_peers().size()])
	var guest: int = guests[0]
	var peer: int = game.owner_of(guest)
	probe.action.rpc_id(peer, "leave", "leave", [])
	for i in 50:
		if not game.roster.has(peer) and game.bots.count() == 2: break
		await wait(0.1)
	check("departing pair restores two bots", game.roster.size() == 8 and not game.roster.has(guest) and game.bots.count() == 2)

func capacity() -> void:
	# Seven single-seat humans followed by one split connection: only its 1P fits.
	for i in 100:
		if game.roster.values().any(func(v): return v.name == "Last"):
			break
		await wait(0.1)
	await wait(0.5)
	var last := 0
	for id in game.roster:
		if game.roster[id].name == "Last": last = id
	check("eight-seat cap", game.roster.size() == 8 and game.bots.count() == 0, game.roster.size())
	check("second seat rejected", last != 0 and not game.roster.has(game.guest_id(last)))
	if last:
		var state: Dictionary = await command(last, "state", [last])
		check("single-seat fallback", not state.split and state.local)
		check("the host's movement mode reaches clients", state.cpm and game.rules_text().ends_with("CPM"))

func multiplayer_cases() -> void:
	check("eight humans", game.roster.size() == 8 and game.bots.count() == 0, game.roster.size())
	var guests: Array = game.roster.keys().filter(func(id): return game.is_guest(id) and game.owner_of(id) != 1)
	if guests.size() < 2:
		check("remote pairs registered", false, guests)
		return
	await wait(0.7)
	var g1: int = guests[0]
	var g2: int = guests[1]
	var peer1: int = game.owner_of(g1)
	check("unique guest identities", g1 != g2 and g1 == game.guest_id(peer1) and not game.is_server_local(g1))
	check("authority belongs to connection", game.player_node(g1).get_multiplayer_authority() == peer1)
	check("LAN counts all humans", game._discovery_info().players == 8)
	# Move unrelated players away from the test lane and map pickups.
	var n := 0
	for id in game.roster:
		await command(id, "place", [id, Vector3(-35 + n * 9, 0.1, 35)])
		n += 1
	var distance: float = await command(g1, "move", [g1, Vector3(0, 0.1, 20)])
	check("remote gamepad movement", distance > 5, distance)
	check("server receives guest movement", game.player_node(g1).global_position.z < 15)
	await command(g1, "equip", [g1, "rg"])
	var inventory: Dictionary = await command(g1, "state", [g1])
	var primary: Dictionary = await command(peer1, "state", [peer1])
	check("pickup reaches guest only", inventory.owned_rg and not primary.owned_rg and inventory.weapon == "rg")
	await command(g1, "place", [g1, Vector3(0, 0.1, 10)])
	await command(g2, "place", [g2, Vector3(0, 0.1, 0)])
	var hp: float = game.roster[g2].health
	await command(g1, "shoot", [g1, g2])
	var victim: Dictionary = await command(g2, "state", [g2])
	var attacker: Dictionary = await command(g1, "state", [g1])
	check("guest shot damages other guest", hp - float(victim.health) >= 100, [hp, victim.health])
	check("guest hit confirmation", int(attacker.hits) >= 1, attacker)
	primary = await command(game.owner_of(g2), "state", [game.owner_of(g2)])
	check("damage does not reach primary", primary.health > 100, primary.health)
	check("weapon rejection targets guest", await command(g1, "denied_weapon", [g1]))
	check("projectile sequences are separate per seat", await command(g1, "predictions", []))
	await command(g1, "move", [g1, Vector3(-20, 0.1, 12.5)])
	var teleported: Dictionary = await command(g1, "state", [g1])
	check("remote guest teleport is confirmed", teleported.teleport == 1 and
		game.player_node(g1).get_node("Net").teleport_id == 1 and absf(teleported.position.x - 20) < 0.1, teleported)
	var before: float = game.roster[g1].health
	await command(g1, "environment", [g1])
	check("guest environment damage", before - float(game.roster[g1].health) >= 10)
	await wait(0.3)
	var pos: Vector3 = game.player_node(g2).global_position
	var health: float = game.roster[g2].health
	await command(peer1, "spoof", [g2])
	await wait(0.4)
	check("other connection cannot control guest", not game.roster[g2].dead and
		game.player_node(g2).global_position.distance_to(pos) < 0.5 and game.roster[g2].health >= health - 1 and
		game.roster[g2].shots != 999)
	await command(g1, "place", [g1, Vector3(0, 0.1, 10)])
	await command(g2, "place", [g2, Vector3(0, 0.1, 0)])
	await command(g1, "shoot", [g1, g2])
	var scored: Dictionary = await command(g1, "state", [g1])
	var dead_guest: Dictionary = await command(g2, "state", [g2])
	check("guest kill and score reach correct seats", dead_guest.dead and game.roster[g2].dead and
		game.roster[g1].frags == 1 and scored.frags == 1 and game.roster[peer1].frags == 0)
	await command(g1, "die", [g1])
	check("guest death delivered", game.roster[g1].dead)
	await wait(1.6)
	await command(g1, "respawn", [g1])
	var respawned: Dictionary = await command(g1, "state", [g1])
	check("guest requested respawn", not respawned.dead and respawned.health >= 124 and respawned.life == 2, respawned)
	var departing: int = game.owner_of(g2)
	probe.action.rpc_id(departing, "leave", "leave", [])
	for i in 50:
		if not game.roster.has(departing): break
		await wait(0.1)
	check("disconnect removes only its pair", game.roster.size() == 6 and not game.roster.has(g2) and game.roster.has(g1))
