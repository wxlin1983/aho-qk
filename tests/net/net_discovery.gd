extends SceneTree
## LAN discovery test launched by tests/net_test.sh.
##   --role host --name X --port P --time seconds hosts briefly before leaving.
##   --role find --name X discovers, joins the dedicated server, and waits for host expiry.

const OwnRooms := preload("res://tests/net/own_rooms.gd")
const MatchFlow := preload("res://net/match_flow.gd")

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

func _run() -> void:
	if args.role == "host":
		game = load("res://game.tscn").instantiate()
		root.add_child(game)
		current_scene = game
		game.host(int(args.port), true, args.name, {"map": "arena", "fraglimit": 0, "timelimit": 0})
		await wait(float(args.get("time", "8")))
		out("HOST_LEAVING")
		quit(0)
		return

	var d := LanDiscovery.listener()
	root.add_child(d)
	await process_frame
	out("BIND_ERROR '%s'" % d.error)
	OwnRooms.add_decoy(d, "測試房", 27990)
	var t := 0.0
	while OwnRooms.of(d).size() < 2 and t < 5.0:
		await wait(0.1); t += 0.1
	out("FOUND %d after=%.1f" % [OwnRooms.of(d).size(), t])
	var ded: Dictionary = {}
	for e in OwnRooms.of(d):
		out("ROOM name=%s players=%d/%d rules=%s phase=%s ip=%s port=%d" % [e.name, e.players, e.max,
				MatchFlow.format_rules(e.fraglimit, e.timelimit, e.cpm), MatchFlow.phase_text(e.phase), e.ip, e.port])
		if e.name == "測試房":
			ded = e
	if ded.is_empty():
		out("FAIL no dedicated"); quit(1); return

	# Join through the discovered listing.
	game = load("res://game.tscn").instantiate()
	root.add_child(game)
	game.join(ded.ip, ded.port, args.name)
	t = 0.0
	while game.get_local_player() == null and t < 5.0:
		await wait(0.1); t += 0.1
	out("JOINED %s" % (game.get_local_player() != null))
	# The next advertisement should report one player.
	t = 0.0
	var players := 0
	while t < 3.0:
		for e in OwnRooms.of(d):
			if e.name == "測試房":
				players = e.players
		if players == 1:
			break
		await wait(0.1); t += 0.1
	out("PLAYERS_UPDATED %d" % players)

	# A departed host expires from listings after a few seconds.
	var host_gone_at := -1.0
	var gone_after := -1.0
	t = 0.0
	while t < 15.0:
		var has_bob := false
		for e in OwnRooms.of(d):
			if e.name == "Bob 的房間":
				has_bob = true
		if not has_bob:
			gone_after = t
			break
		await wait(0.1); t += 0.1
	out("EXPIRED %s" % (gone_after >= 0.0))
	quit(0)
