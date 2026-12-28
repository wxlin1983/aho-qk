extends SceneTree
## Network bot client, launched by tests/net_test.sh against a dedicated server with two bots.
##   --name X  --port P

const OwnRooms := preload("res://tests/net/own_rooms.gd")

const CombatInput := preload("res://tests/net/combat_input.gd")

var args := {}
var game: Node

func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	for i in a.size():
		if a[i].begins_with("--"):
			args[a[i].substr(2)] = a[i + 1] if i + 1 < a.size() and not a[i + 1].begins_with("--") else "1"
	_run.call_deferred()

func wait(sec: float) -> void:
	await create_timer(sec).timeout

func out(s: String) -> void:
	print("%s %s" % [args.get("name", "?"), s])

func bots() -> Array:
	return game.players.get_children().filter(func(n): return n is CharacterBody3D and n.is_bot)

func score_of(pname: String) -> Dictionary:
	for e in game.scores:
		if e.name == pname:
			return e
	return {}

func aim(me: Node, at: Vector3) -> void:
	var d: Vector3 = at - me.camera.global_position
	me.head.rotation.y = atan2(-d.x, -d.z)
	me.camera.rotation.x = atan2(d.y, Vector2(d.x, d.z).length())

func _run() -> void:
	# LAN listings distinguish humans and bots.
	var disc := LanDiscovery.listener()
	root.add_child(disc)
	OwnRooms.add_decoy(disc, "?", int(args.port))
	game = load("res://game.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	game.join("127.0.0.1", int(args.port), args.name)
	var t := 0.0
	while (game.get_local_player() == null or bots().size() < 2 or game.scores.size() < 3) and t < 10.0:
		await wait(0.1); t += 0.1
	var me: Node = game.get_local_player()
	var bot_scores: Array = game.scores.filter(func(e): return e.get("bot", false))
	out("SEE_BOTS %d score_bots=%d" % [bots().size(), bot_scores.size()])

	# Bot models are visible and move.
	var start := {}
	for b in bots():
		start[b] = b.global_position
	await wait(2.5)
	var moved := 0
	var models := 0
	for b in bots():
		if b.global_position.distance_to(start[b]) > 1.0:
			moved += 1
		if b.has_node("Model"):
			models += 1
	out("BOTS_MOVED %d models=%d" % [moved, models])
	var room := {}
	for e in OwnRooms.of(disc):
		if e.port == int(args.port):
			room = e
	out("LAN players=%s bots=%s" % [room.get("players", "?"), room.get("bots", "?")])

	# Approach a bot and kill it with two rail shots.
	var w: Node = me.get_node("Weapons")
	w.require_capture = false
	var tname: String = bots()[0].display_name
	var deadline := Time.get_ticks_msec() + 26000
	while score_of(args.name).get("frags", 0) < 1 and Time.get_ticks_msec() < deadline:
		if me.dead:
			await wait(0.3)
			continue
		await CombatInput.equip(game, me, "rg")
		var active := bots().filter(func(bot: Node) -> bool: return not bot.dead)
		if me.dead or active.is_empty() or w.current != WeaponDefs.index_of("rg"):
			await wait(0.3)
			continue
		active.sort_custom(func(a: Node, b: Node) -> bool: return a.health < b.health)
		var target: Node = active[0]
		tname = target.display_name
		me.global_position = target.global_position + Vector3(0, 0.2, 3)
		me.velocity = Vector3.ZERO
		# Movement updates precede the shot so the server sees the new muzzle position.
		await wait(0.2)
		if not me.dead and not target.dead:
			aim(me, target.global_position + Vector3(0, 0.9, 0))
			CombatInput.fire(w)
		await wait(0.3)
	await wait(0.5)
	out("KILLED_BOT %s frags=%d bot_deaths=%d" % [score_of(tname).get("deaths", 0) >= 1,
			score_of(args.name).get("frags", 0), mini(score_of(tname).get("deaths", 0), 1)])

	# Wait for bots to damage and kill this client; the death cause must name the bot.
	me.global_position = Vector3(0, 0.1, 0)
	me.velocity = Vector3.ZERO
	var hurt := false
	var died_by := ""
	t = 0.0
	while t < 40.0 and died_by == "":
		await wait(0.1); t += 0.1
		if me.health < 100.0:
			hurt = true
		if me.dead:
			died_by = game.killer_text
	var names: Array = bots().map(func(b): return b.display_name)
	var by_bot := false
	for n in names:
		if died_by.contains(n):
			by_bot = true
	out("HURT_BY_BOT %s died=%s by_bot=%s killer='%s' after=%.1f" % [hurt, died_by != "", by_bot, died_by, t])
	await wait(0.3)
	quit(0)
