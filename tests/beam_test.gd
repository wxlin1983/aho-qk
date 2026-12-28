extends SceneTree
## Lightning beams start at the gun as it is drawn, also while the shooter moves (weapons/weapon_view.gd):
##   godot --headless -s tests/beam_test.gd
## Split screen with a bot: both players' own guns, and the hands of the other player and the bot. Bodies are drawn between
## two physics steps, so a start taken from the node positions is up to 14 cm off.

const PORT := 28590
const FRAMES := 150
const OWN := 0.01                  # Meters.
const HAND := 0.08                 # The arm animation may move on after the beam was placed.

var fails := 0


## Measures after everything else has moved this frame.
class Probe extends Node:
	var measure := Callable()

	func _process(_delta: float) -> void:
		if measure.is_valid():
			measure.call()


func _initialize() -> void:
	_run.call_deferred()


func check(name: String, ok: bool, detail: String) -> void:
	print("%s  %s  (%s)" % ["PASS" if ok else "FAIL", name, detail])
	if not ok:
		fails += 1


func _run() -> void:
	var game: Node = load("res://game.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	game.host(PORT, true, "P1", {"map": "arena", "fraglimit": 0, "timelimit": 0, "bots": 1, "botskill": 1, "split": true,
			"guest_name": "P2", "pads": [-2, -2]})
	await create_timer(3.0).timeout
	Engine.max_fps = 144               # Not in step with physics.
	# The game builds neither the split view nor the bodies without a window.
	if game.split_view == null:
		var split: Node = preload("res://ui/split_view.gd").new()
		split.game = game
		game.add_child(split)
		split.setup([game.get_local_player(), game.player_node(game.GUEST_ID)])
	for p in game.players.get_children():
		if not p.get_node("Net").has_model():
			p.get_node("Net").ensure_model(Fx.FIGURE_LAYER)
	await process_frame
	var probe := Probe.new()
	probe.process_priority = 100
	root.add_child(probe)
	for p in game.players.get_children():
		var view: Node = p.get_node("Weapons").view
		if view._view_root:
			await _measure(probe, p, "%s: beam starts at the own gun" % p.display_name, view._beam, OWN, func() -> Vector3:
				return view._view_root.get_parent().global_transform * view._view_root.transform * view._muzzle_flash.position)
		await _measure(probe, p, "%s: others see it start at the hand" % p.display_name, view._hand_beam if view._hand_beam else view._beam, HAND,
				func() -> Vector3:
					var hand: Vector3 = p.get_node("Net")._model.muzzle()
					return p.get_global_transform_interpolated() * (p.global_transform.affine_inverse() * hand))
	print("ALL PASS (0 failed)" if fails == 0 else "FAILURES: %d" % fails)
	quit(1 if fails else 0)


## Strafe back and forth at running speed with the beam on; compare its start with gun() every frame.
func _measure(probe: Probe, p: CharacterBody3D, label: String, beam: Node3D, limit: float, gun: Callable) -> void:
	var view: Node = p.get_node("Weapons").view
	p.get_node("Weapons").current = WeaponDefs.index_of("lg")
	p.get_node("Weapons")._select_model()
	var off := {"worst": 0.0, "frames": 0}
	probe.measure = func() -> void:
		if beam.visible and not p.dead and gun.call() != Vector3.INF:
			off.worst = maxf(off.worst, beam.global_position.distance_to(gun.call()))
			off.frames += 1
	for i in FRAMES:
		p.health = 100
		p.velocity.x = 10.0 if (i / 40) % 2 == 0 else -10.0
		view.show_beam()
		await process_frame
	probe.measure = Callable()
	check(label, off.frames > FRAMES / 2 and off.worst < limit, "worst=%.1f cm frames=%d" % [off.worst * 100.0, off.frames])
