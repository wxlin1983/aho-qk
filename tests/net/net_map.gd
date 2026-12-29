extends SceneTree
## Network map test joins a Foundry dedicated server launched by tests/net_test.sh.
## Verify server map selection, grounded spawning, bots/items, and the LAN map label.
##   --name X  --port P

const OwnRooms := preload("res://tests/net/own_rooms.gd")

var args := {}

func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	for i in a.size():
		if a[i].begins_with("--"):
			args[a[i].substr(2)] = a[i + 1] if i + 1 < a.size() and not a[i + 1].begins_with("--") else "1"
	_run.call_deferred()

func out(s: String) -> void:
	print("%s %s" % [args.get("name", "?"), s])

func _run() -> void:
	var disc := LanDiscovery.listener()
	root.add_child(disc)
	OwnRooms.add_decoy(disc, "?", int(args.port))
	var game: Node = load("res://game.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	game.join("127.0.0.1", int(args.port), args.name)
	var t := 0.0
	while game.get_local_player() == null and t < 10.0:
		await create_timer(0.1).timeout; t += 0.1
	await create_timer(1.5).timeout
	var me: Node = game.get_local_player()
	var on_floor: bool = me != null and me.is_on_floor()
	out("MAP %s items=%d spawned=%s on_floor=%s" % [game.map_id, game.items.size(), me != null, on_floor])
	var bots: Array = game.players.get_children().filter(func(n): return n is CharacterBody3D and n.is_bot)
	out("BOTS %d" % bots.size())
	var lan := ""
	for s in OwnRooms.of(disc):
		lan = MapList.name_of(s.map)
	out("LAN map=%s" % lan)
	quit(0)
