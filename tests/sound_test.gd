extends SceneTree
## Offline audio tests verify assets and sound requests for each action.
##   godot --headless -s tests/sound_test.gd
## Headless mode records requested sounds without playing audio.

var main: Node3D
var p: CharacterBody3D
var w: Node
var fails := 0

const ALL := ["fire_gauntlet", "fire_mg", "fire_sg", "fire_gl", "fire_rl", "fire_lg", "fire_rg", "fire_pg",
	"explode", "plasma_hit", "noammo", "switch", "hit_1", "hit_2", "hit_3", "hit_4", "pain", "death", "frag",
	"jump", "land", "step", "pickup_weapon", "pickup_ammo", "pickup_health", "pickup_small", "pickup_mega",
	"pickup_armor", "pickup_shard", "item_respawn", "beep_count", "beep_go", "beep_alert", "overtime", "win", "lose",
	"fire_quad", "pickup_powerup", "powerup_respawn", "powerup_wearoff", "regen", "teleport"]

func _initialize() -> void:
	main = load("res://maps/arena.tscn").instantiate()
	root.add_child(main)
	p = main.get_node("Player")
	w = p.get_node("Weapons")
	w.require_capture = false
	_run.call_deferred()

func frames(sec: float) -> void:
	for i in int(round(sec * Engine.physics_ticks_per_second)):
		await physics_frame

func check(name: String, ok: bool, detail: String) -> void:
	print("%s  %s  (%s)" % ["PASS" if ok else "FAIL", name, detail])
	if not ok: fails += 1

func heard(sound: String) -> bool:
	return sound in Sfx.history

func item(id: String) -> Node:
	for n in main.get_node("Items").get_children():
		if n.item_id == id:
			return n
	return null

func dummy() -> Node:
	for n in main.get_children():
		if n.get_script() == preload("res://player/target_dummy.gd"):
			return n
	return null

func aim(at: Vector3) -> void:
	var d: Vector3 = at - p.camera.global_position
	p.head.rotation.y = atan2(-d.x, -d.z)
	p.camera.rotation.x = atan2(d.y, Vector2(d.x, d.z).length())

func use(id: String) -> void:
	w.current = WeaponDefs.index_of(id)

func _run() -> void:
	await frames(0.3)
	var missing := []
	for s in ALL:
		if not ResourceLoader.exists("res://sounds/%s.wav" % s) or load("res://sounds/%s.wav" % s) == null:
			missing.append(s)
	check("Sound files exist and load", missing.is_empty(), "count=%d missing=%s" % [ALL.size(), missing])
	var repeats := 0
	var kinds := {}
	var before: AudioStream = null
	for i in 40:
		var now := Sfx._stream("fire_mg")
		repeats += 1 if now == before else 0
		kinds[now] = true
		before = now
	check("Variations alternate without repeating", kinds.size() == 4 and repeats == 0, "variations=%d repeats=%d" % [kinds.size(), repeats])
	var hall := Sfx.space_reverb(PackedFloat32Array([20, 25, 30, 25, 30, 25, 30, 25]))
	var corridor := Sfx.space_reverb(PackedFloat32Array([2, 2, 15, 2, 2, 15, 2, 2]))
	var outside := Sfx.space_reverb(PackedFloat32Array([40, 40, 40, 8, 40, 40, 8, 40]))
	check("Reverb follows the space", hall[0] > corridor[0] and outside[1] < corridor[1] * 0.5, "hall=%s corridor=%s outside=%s" % [hall, corridor, outside])
	Sfx.record = true

	# Fire sound for every weapon.
	p.global_position = Vector3(0, 0.1, 10)
	aim(p.camera.global_position + Vector3(0, 0, 50))
	var no_sound := []
	for d in WeaponDefs.LIST:
		if d.type == "melee":
			continue
		Sfx.history.clear()
		use(d.id)
		w.fire()
		if not heard("fire_" + d.id):
			no_sound.append(d.id)
	check("Every weapon has fire audio", no_sound.is_empty(), "missing audio: %s" % [no_sound])

	# Rocket-wall explosion and plasma impact audio.
	Sfx.history.clear()
	use("rl")
	aim(p.camera.global_position + Vector3(0, -1, 0.2))
	w.fire()
	await frames(0.3)
	check("Rocket explosion audio is positional", heard("@explode"), str(Sfx.history))
	Sfx.history.clear()
	use("pg")
	w.fire()
	await frames(0.3)
	check("Plasma impact audio is positional", heard("@plasma_hit"), str(Sfx.history))
	await frames(0.5)

	# Higher damage uses lower hit tones: rail 100 -> hit_1, machinegun 7 -> hit_4.
	var dm := dummy()
	p.global_position = dm.global_position + Vector3(0, 0, 4)
	p.velocity = Vector3.ZERO
	await frames(0.2)
	aim(dm.global_position + Vector3(0, 1.0, 0))
	Sfx.history.clear()
	use("rg")
	w.fire()
	await process_frame
	await process_frame
	check("Rail 100 damage uses low hit_1 tone", heard("hit_1"), str(Sfx.history))
	await frames(0.3)
	Sfx.history.clear()
	use("mg")
	w.fire()
	await process_frame
	await process_frame
	check("Machinegun 7 damage uses high hit_4 tone", heard("hit_4"), str(Sfx.history))
	# Eleven shotgun pellets should produce one hit sound.
	Sfx.history.clear()
	use("sg")
	w.fire()
	await process_frame
	await process_frame
	var hits := Sfx.history.filter(func(s): return s.begins_with("hit_"))
	check("Shotgun pellets produce one hit sound", hits.size() == 1, str(Sfx.history))

	# Pain audio.
	Sfx.history.clear()
	p.health = 100
	p.take_damage(20.0, null, Vector3.ZERO)
	check("Pain audio", heard("pain"), str(Sfx.history))

	# Jump, land, and footstep audio.
	p.global_position = Vector3(-60, 0.1, 60)
	p.velocity = Vector3.ZERO
	p.head.rotation.y = 0
	await frames(0.3)
	Sfx.history.clear()
	Input.action_press("jump")
	await frames(0.1)
	Input.action_release("jump")
	check("Jump audio", heard("jump"), str(Sfx.history))
	await frames(1.0)
	Sfx.history.clear()
	p.global_position = Vector3(-60, 6.0, 60)
	p.velocity = Vector3.ZERO
	await frames(1.2)
	check("High falls trigger landing audio", heard("land"), str(Sfx.history))
	Sfx.history.clear()
	await frames(0.3)
	Input.action_press("move_forward")
	await frames(1.0)
	Input.action_release("move_forward")
	var steps := Sfx.history.count("step")
	check("Running footsteps (roughly four per second)", steps >= 3 and steps <= 6, "steps=%d" % steps)
	Sfx.history.clear()
	p.auto_bhop = true
	p.velocity = Vector3(0, 0, -15)
	Input.action_press("move_forward"); Input.action_press("jump")
	await frames(1.5)
	Input.action_release("move_forward"); Input.action_release("jump")
	check("Perfect hops play jumps without footsteps or landing audio", Sfx.history.count("step") == 0 and not heard("land") and heard("jump"), str(Sfx.history))
	await frames(0.5)

	# Weapon switching and empty-ammo audio.
	Sfx.history.clear()
	use("mg")
	w.select(WeaponDefs.index_of("rl"))
	await frames(0.1)
	check("Weapon-switch audio", heard("switch"), str(Sfx.history))
	await frames(0.5)
	Sfx.history.clear()
	var rg := WeaponDefs.index_of("rg")
	w.current = rg
	w.ammo[rg] = 0
	Input.action_press("fire")
	await frames(0.1)
	Input.action_release("fire")
	check("Empty-ammo click", heard("noammo"), str(Sfx.history))
	w.ammo[rg] = -1

	# Pickup-specific sounds and item respawn audio.
	var cases := [["health", 50.0, 0.0, "pickup_health"], ["health_mega", 100.0, 0.0, "pickup_mega"],
		["armor_body", 100.0, 0.0, "pickup_armor"], ["armor_shard", 100.0, 0.0, "pickup_shard"],
		["health_small", 100.0, 0.0, "pickup_small"]]
	for c in cases:
		var it := item(c[0])
		if it == null:
			check("Collect %s" % c[0], false, "not present in map")
			continue
		p.health = c[1]
		p.armor = c[2]
		Sfx.history.clear()
		p.global_position = it.global_position + Vector3(0, 0.05, 0)
		p.velocity = Vector3.ZERO
		await frames(0.1)
		p.global_position = Vector3(0, 0.1, 10)
		await frames(0.05)
		check("Collect %s -> %s" % [c[0], c[3]], heard(c[3]), str(Sfx.history))
	var h := item("health")
	Sfx.history.clear()
	h._respawn_left = 0.05
	await frames(0.2)
	check("Pickup respawn audio is positional", heard("@item_respawn") and h.available, str(Sfx.history))

	print("ALL PASS (0 failed)" if fails == 0 else "FAILURES (%d failed)" % fails)
	quit(1 if fails else 0)
