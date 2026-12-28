extends SceneTree
## Network test client launched by tests/net_test.sh.
##   --role mover|watcher --host (listen server) --name X --port P --expect N.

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
	game = load("res://game.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	var port := int(args.get("port", "27960"))
	if args.has("host"):
		game.host(port, true, args.name, {"map": "arena", "fraglimit": 0, "timelimit": 0})
	else:
		game.join("127.0.0.1", port, args.name)
	if args.role == "mover":
		game.local_character = "scout"     # The remote peer must see this character variant.

	var t := 0.0
	while game.get_local_player() == null:
		await wait(0.1); t += 0.1
		if t > 8.0:
			out("FAIL no local player"); quit(1); return
	var me = game.get_local_player()
	out("READY id=%d spawn=%s" % [game.multiplayer.get_unique_id(), str(me.global_position.snapped(Vector3.ONE * 0.01))])

	var expect := int(args.get("expect", "2"))
	t = 0.0
	while _player_nodes().size() < expect:
		await wait(0.1); t += 0.1
		if t > 8.0:
			out("FAIL only %d players" % _player_nodes().size()); quit(1); return
	var names := []
	for p in _player_nodes():
		names.append(p.display_name)
	names.sort()
	out("NAMES %s" % ",".join(names))
	out("PLAYERS_CHILDREN %d" % game.players.get_child_count())

	if args.role == "mover":
		me.get_node("Weapons").select(WeaponDefs.index_of("gauntlet"))   # The remote peer must see the gauntlet selection.
		await wait(1.0)
		Input.action_press("move_forward")
		await wait(1.0)
		Input.action_release("move_forward")
		await wait(1.5)
		var pos: Vector3 = me.global_position
		out("FINAL %f %f %f" % [pos.x, pos.y, pos.z])
		await wait(0.5)
		quit(0)
	else:
		# Track the mover and record its final visible position before departure.
		var target: String = args.get("watch", "A")
		var last := Vector3.INF
		var seen_remote := false
		var max_step := 0.0
		var prev := Vector3.INF
		var saw_run := false
		var held := ""
		var char_id := ""
		t = 0.0
		while t < 15.0:
			await process_frame
			var found = null
			for p in _player_nodes():
				if p.display_name == target:
					found = p
			if found == null:
				if last != Vector3.INF:
					break
			else:
				seen_remote = not found.is_local() and found.has_node("Model")
				if seen_remote:
					var model = found.get_node("Model")
					saw_run = saw_run or model.current_anim == "run"
					char_id = model.variant
					if model.weapon_index >= 0:
						held = WeaponDefs.LIST[model.weapon_index].id
				last = found.global_position
				if prev != Vector3.INF:
					max_step = maxf(max_step, prev.distance_to(last))
				prev = last
			if Time.get_ticks_msec() > 20000:
				break
		out("REMOTE_MODEL %s" % seen_remote)
		out("REMOTE_LOOK char=%s weapon=%s run=%s" % [char_id, held, saw_run])
		out("LASTSEEN %f %f %f" % [last.x, last.y, last.z])
		out("MAXSTEP %f" % max_step)
		var gone := true
		for p in _player_nodes():
			if p.display_name == target:
				gone = false
		out("GONE %s" % gone)
		quit(0)


func _player_nodes() -> Array:
	return game.players.get_children().filter(func(n): return n is CharacterBody3D)
