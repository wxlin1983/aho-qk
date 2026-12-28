extends SceneTree
## Character model tests: godot --headless -s tests/character_test.gd.
##   Check model, skeleton, animations, WeaponMount, and gibs for every variant.
##   Check bot animation states, held weapons, aim pitch, player colors, and death gibs.

var fails := 0
var game: Node


func _initialize() -> void:
	_run.call_deferred()


func check(name: String, ok: bool, detail: String) -> void:
	print("%s  %s  (%s)" % ["PASS" if ok else "FAIL", name, detail])
	if not ok: fails += 1


func wait(sec: float) -> void:
	await create_timer(sec).timeout


func _run() -> void:
	# 1. Assets for every variant.
	for c in CharacterModel.LIST:
		var path: String = CharacterModel.MODEL_PATH % c.id
		var m: Node3D = load(path).instantiate()
		var ap: Array = m.find_children("*", "AnimationPlayer", true, false)
		var sk: Array = m.find_children("*", "Skeleton3D", true, false)
		var anims: Array = ap[0].get_animation_list() if not ap.is_empty() else []
		var missing := ["idle", "run", "crouch", "crouch_walk", "air"].filter(func(a): return not a in anims)
		var gibs: Node3D = load(CharacterModel.GIBS_PATH % c.id).instantiate()
		var pieces := gibs.find_children("*", "MeshInstance3D", true, false).size()
		check("%s: skeleton, animations, WeaponMount, gibs" % c.id,
				not sk.is_empty() and sk[0].get_bone_count() == 19 and missing.is_empty()
				and m.find_child("WeaponMount", true, false) != null and pieces >= 15,
				"bones=%d missing_animations=%s gib_pieces=%d" % [sk[0].get_bone_count() if not sk.is_empty() else 0, missing, pieces])
		m.free()
		gibs.free()

	# 2. Model attached to an actual bot.
	game = load("res://game.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	game.host(27996, false, "", {"map": "arena", "fraglimit": 0, "timelimit": 0})
	var b: CharacterBody3D = game.player_node(game.bots.add_bot(3))
	await wait(0.5)
	b.get_node("Brain").set_physics_process(false)          # Control directly for this test.
	b.bot_cmd = {"forward": 0.0, "side": 0.0, "jump": false, "crouch": false, "fire": false}
	var model: CharacterModel = b.get_node("Model")
	check("Bot has a character model", model != null and model.variant == b.character, b.character)
	b.global_position = Vector3(0, 0.1, 10)
	await wait(0.6)
	check("Standing selects idle", model.current_anim == "idle", model.current_anim)
	b.bot_cmd.forward = 1.0
	await wait(0.6)
	check("Moving selects run", model.current_anim == "run" and model.anim.speed_scale > 0.0,
			"%s × %.2f" % [model.current_anim, model.anim.speed_scale])
	b.bot_cmd.forward = -1.0
	await wait(0.8)
	check("Backward movement reverses run", model.current_anim == "run" and model.anim.speed_scale < 0.0,
			"%s × %.2f" % [model.current_anim, model.anim.speed_scale])
	b.bot_cmd.forward = 0.0
	b.bot_cmd.side = 1.0
	await wait(0.8)
	check("Sideways movement turns lower body", absf(model.aim.leg_turn) > 0.5, "%.0f°" % rad_to_deg(model.aim.leg_turn))
	b.bot_cmd.side = 0.0
	b.bot_cmd.crouch = true
	await wait(0.6)
	check("Crouching selects crouch", model.current_anim == "crouch", model.current_anim)
	b.bot_cmd.crouch = false
	await wait(0.5)
	b.bot_cmd.jump = true
	await wait(0.25)
	check("Jumping selects air", model.current_anim == "air", model.current_anim)
	b.bot_cmd.jump = false
	await wait(1.0)

	# Held weapon.
	var w: Node = b.get_node("Weapons")
	w.current = WeaponDefs.index_of("rg")
	await wait(0.1)
	var mz := model.muzzle()
	var hand_ok := mz != Vector3.INF and mz.distance_to(b.global_position + Vector3.UP * 1.2) < 1.2
	check("Held railgun muzzle is ahead of body", model.weapon_index == w.current and hand_ok, "muzzle=%s" % mz)

	# Pitch should rotate the upper body and raise the muzzle.
	b.camera.rotation.x = 0.0
	await wait(0.15)
	var mz_flat := model.muzzle()
	b.camera.rotation.x = 0.8
	await wait(0.15)
	var mz_up := model.muzzle()
	check("Looking up tilts upper body and raises muzzle", mz_up.y - mz_flat.y > 0.15 and model.aim.pitch > 0.7,
			"muzzle_height_delta=%.2f m" % (mz_up.y - mz_flat.y))
	b.camera.rotation.x = 0.0

	# Player colors.
	var col: Color = b.get_node("Net").COLORS[b.color_index % 8]
	var colored := false
	for mi: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		for i in mi.mesh.get_surface_count():
			var o := mi.get_surface_override_material(i) as StandardMaterial3D
			if o and o.albedo_color.is_equal_approx(col):
				colored = true
	check("Team panels use player color", colored, str(col))

	# Invoke gibbing directly because headless mode normally skips it.
	var world := game.get_tree().current_scene
	var count := func() -> int: return world.find_children("*", "RigidBody3D", true, false).size()
	var before: int = count.call()
	model.gib(Vector3(3, 0, 0))
	var pieces: Array = world.find_children("*", "RigidBody3D", true, false)
	check("Death spawns gibs", pieces.size() - before >= 15, "pieces=%d" % (pieces.size() - before))
	var near := pieces.filter(func(g): return g.global_position.distance_to(model.global_position) < 3.0).size()
	check("Gibs start at the character", near == pieces.size(), "near=%d/%d" % [near, pieces.size()])
	await wait(0.5)
	model.gib(Vector3(3, 0, 0))                       # A second death while the first pieces are still flying.
	check("Overlapping deaths use separate gibs", count.call() == before + 2 * (pieces.size() - before), "pieces=%d" % count.call())
	await wait(CharacterModel.GIB_LIFE + 0.3)
	check("Gibs expire after several seconds", count.call() == before, "remaining_pieces=%d" % (count.call() - before))
	model.gib(Vector3(3, 0, 0))
	var reused: Array = world.find_children("*", "RigidBody3D", true, false)
	near = 0
	for g in reused:
		if g.global_position.distance_to(model.global_position) < 3.0 and g.get_child(1).scale.is_equal_approx(Vector3.ONE):
			near += 1
	check("Reused gibs start again at the character, full size", near == pieces.size() and reused[0] in pieces, "near=%d" % near)
	await wait(0.4)
	var moved := reused.filter(func(g): return g.linear_velocity.length() > 0.1).size()
	check("Reused gibs fly again", moved >= 10, "moving=%d" % moved)

	print("\n%s (%d failed)" % ["ALL PASS" if fails == 0 else "FAILURES", fails])
	quit(1 if fails else 0)
