extends SceneTree
## Offline item tests: godot --headless -s tests/items_test.gd.

var main: Node3D
var p: CharacterBody3D
var fails := 0

func _initialize() -> void:
	main = load("res://maps/arena.tscn").instantiate()
	root.add_child(main)
	p = main.get_node("Player")
	_run.call_deferred()

func frames(sec: float) -> void:
	for i in int(round(sec * Engine.physics_ticks_per_second)):
		await physics_frame

func check(name: String, ok: bool, detail: String) -> void:
	print("%s  %s  (%s)" % ["PASS" if ok else "FAIL", name, detail])
	if not ok: fails += 1

func item(id: String) -> Node:
	for n in main.get_node("Items").get_children():
		if n.item_id == id:
			return n
	return null

func go(it: Node) -> void:
	p.global_position = it.global_position + Vector3(0, 0.05, 0)
	p.velocity = Vector3.ZERO
	await frames(0.1)
	p.global_position = Vector3(0, 0.1, 10)      # Move away to avoid collecting the item again after respawn.
	await frames(0.05)

func _run() -> void:
	await frames(0.2)
	check("All pickups loaded", main.get_node("Items").get_child_count() == 30, "count=%d" % main.get_node("Items").get_child_count())

	p.health = 50
	var h := item("health")
	await go(h)
	check("Health25: 50 -> 75 and pickup disappears", p.health == 75 and not h.available, "hp %d" % p.health)

	p.health = 100
	var h2 := main.get_node("Items/health_2")
	await go(h2)
	check("Health25 rejected at full health", p.health == 100 and h2.available, "hp %d available=%s" % [p.health, h2.available])

	await go(item("health_mega"))
	check("Mega：100 → 200", p.health == 200, "hp %d" % p.health)

	await go(item("armor_body"))
	check("Red armor adds 100", p.armor == 100, "armor %d" % p.armor)

	# Armor absorbs 66%: 100 damage removes 66 armor and 34 health.
	p.health = 100
	p.take_damage(100.0, null, Vector3.ZERO)
	check("Armor absorbs 66 percent", p.armor == 34 and p.health == 66, "hp %d armor %d" % [p.health, p.armor])

	p.armor = 10
	p.health = 100
	p.take_damage(100.0, null, Vector3.ZERO)
	check("Absorption is limited by available armor", p.armor == 0 and p.health == 10, "hp %d armor %d" % [p.health, p.armor])

	# Values above 100 decay by one per second.
	p.health = 150
	p.armor = 120
	await frames(3.05)
	check("Health/armor above 100 decay each second", p.health == 147 and p.armor == 117, "hp %d armor %d" % [p.health, p.armor])

	# Offline practice grants all weapons and infinite ammo.
	var w := p.get_node("Weapons")
	check("Practice grants all weapons and infinite ammo", w.owned.all(func(o): return o) and w.ammo.all(func(a): return a == -1), "")

	# Respawn.
	var sh := item("armor_shard")
	await go(sh)
	check("Armor shard collected", not sh.available, "")
	check("Nothing of a taken item stays visible", sh.find_children("*", "MeshInstance3D", true, false).all(func(m): return not m.is_visible_in_tree()), "")
	sh._respawn_left = 0.05
	await frames(0.2)
	check("Pickup respawns on schedule", sh.available, "")
	check("A returned item shows its base again", sh.find_children("*", "MeshInstance3D", true, false).all(func(m): return m.is_visible_in_tree()), "")

	# Important items: rim and spotlight go out, the plinth stays.
	var map: Node3D = load("res://maps/foundry2.tscn").instantiate()
	map.get_node("Lightmap").free()
	root.add_child(map)
	await frames(0.1)
	var mega: Node3D = map.get_node("Items").get_children().filter(func(i): return i.item_id == "health_mega")[0]
	var lit := func() -> int:
		return map.get_children().filter(func(n): return n is SpotLight3D and n.visible and n.position.distance_to(mega.position) < 5.0).size()
	var plinth := func() -> int:
		return map.get_children().filter(func(n): return n is MeshInstance3D and n.visible and n.position.distance_to(mega.position) < 0.1).size()
	check("Mega: spotlight, rim and plinth while it is there", lit.call() == 1 and plinth.call() == 2, "lights=%d meshes=%d" % [lit.call(), plinth.call()])
	mega.set_available(false)
	check("Mega taken: only the dark plinth is left", lit.call() == 0 and plinth.call() == 1, "lights=%d meshes=%d" % [lit.call(), plinth.call()])
	mega.set_available(true)
	check("Mega back: lights return", lit.call() == 1 and plinth.call() == 2, "")
	map.queue_free()

	print("ALL PASS (0 failed)" if fails == 0 else "FAILURES: %d" % fails)
	quit(fails)
