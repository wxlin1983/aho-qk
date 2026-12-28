extends SceneTree
## A dedicated server or a scripted remote Arena player, launched by the benchmark runner.

const BenchReport := preload("res://tests/bench/bench_report.gd")

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var args := OS.get_cmdline_user_args()
	var role := args[0]
	var port := int(args[1])
	var marker := args[2]
	var game: Node = load("res://game.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	var server := role == "server"
	var player: Node
	if server:
		if game.host(port, false, "", {"map": "arena", "fraglimit": 0, "timelimit": 0}) != OK:
			quit(1)
			return
		game.child_entered_tree.connect(track_projectile)
	else:
		game.join("127.0.0.1", port, role)
		for attempt in 200:
			player = game.get_local_player()
			if player:
				break
			await create_timer(0.05).timeout
		if not player:
			quit(1)
			return
		var index := int(role.trim_prefix("peer")) - 1
		player.global_position = Vector3(-36 + index * 10, 0.05, -25)
		player.velocity = Vector3.ZERO
		player.get_node("Weapons").require_capture = false
	print("BENCH_READY ", role)
	while not FileAccess.file_exists(marker):
		await create_timer(0.03).timeout
	var cfg := FileAccess.get_file_as_string(marker).split(" ")
	var start := float(cfg[0])
	var duration := float(cfg[1])
	var mode := cfg[2]
	if server and mode != "idle":
		var supplies := ["weapon_rl", "weapon_sg"] if mode == "mixed" else ["ammo_mg"]
		for id in game.roster:
			for item in game.item_sync.items:
				if item.item_id in supplies:
					game.combat.grant(game.roster[id], item.def)
					game.item_sync._give.rpc_id(id, item.index)
	elif not server and mode == "mixed":
		await create_timer(0.3).timeout
		player.get_node("Weapons").select(WeaponDefs.index_of("rl"))
	while Time.get_unix_time_from_system() < start:
		await process_frame
	var intervals := PackedFloat64Array()
	var previous := Time.get_ticks_usec()
	var switched := false
	if not server and mode != "idle":
		player.camera.rotation.x = -0.31 if mode == "mixed" else 1.1
		if mode == "mixed":
			Input.action_press("move_forward")
		Input.action_press("fire")
	while Time.get_unix_time_from_system() < start + duration:
		await physics_frame
		if server:
			var now := Time.get_ticks_usec()
			intervals.append((now - previous) / 1000.0)
			previous = now
		elif mode == "mixed" and not switched and Time.get_unix_time_from_system() >= start + duration / 2:
			switched = true
			player.head.rotation.y = PI
			player.get_node("Weapons").select(WeaponDefs.index_of("sg"))
	if server:
		var timing := BenchReport.times(Array(intervals))
		if timing.is_empty():
			printerr("Server benchmark collected no physics samples.")
			quit(1)
			return
		print("BENCH_SERVER ", JSON.stringify({
			"ticks": intervals.size(), "peers": game.roster.size(),
			"engine": Engine.get_version_info().string, "cpu": OS.get_processor_name(),
			"physics_hz": Engine.physics_ticks_per_second,
			"interval_p95_ms": timing.p95_ms, "interval_p99_ms": timing.p99_ms,
			"interval_max_ms": timing.max_ms}))
	else:
		Input.action_release("fire")
		Input.action_release("move_forward")
		var weapons: Node = player.get_node("Weapons")
		print("BENCH_CLIENT ", role, " shots=", weapons.shots_fired,
			" rl=", weapons.stat("rl").shots, " sg=", weapons.stat("sg").shots)
	await create_timer(0.6).timeout
	quit()

func track_projectile(node: Node) -> void:
	if node.has_method("_deal") and node.def.id == "rl":
		node.tree_exiting.connect(func(): print("BENCH_ROCKET_END ", Time.get_ticks_usec()))
