extends SceneTree
## Bots in the air (bots/bot_brain.gd "Air control"), on platforms added beside Arena at runtime: jump-pad
## flights with and without an enemy in view, a pad partly below the floor it leads to, a shove in mid-flight,
## being knocked off a platform above another one, authored jumps across a gap (NavLinks), and hops over solid
## ground, which stay unsteered (bot_test.gd covers strafe jumping).
##   godot --headless --fixed-fps 120 -s tests/bot_air_test.gd

const PORT := 27985
const JumpPad := preload("res://maps/jump_pad.gd")
const Hazard := preload("res://maps/hazard.gd")

# Platforms: [x0, x1, z0, z1, top], 1 m thick. Nothing lies below them except a lethal volume 12 m down.
const DECK := [100.0, 114.0, -6.0, 6.0, 0.0]
const HIGH := [127.0, 137.0, -5.0, 5.0, 6.0]
const LEDGE := [127.0, 137.0, 11.0, 16.0, 0.0]        # Below and beside HIGH: 6 m out, 6 m down.
const LEVEL_FAR := [100.0, 112.0, -24.0, -12.0, -1.0]  # 6 m gap, 1 m lower than DECK.
const RISE_FAR := [100.0, 112.0, 9.5, 19.0, 1.0]       # 3.5 m gap, 1 m higher than DECK.
const PILLAR := [150.0, 154.0, -2.0, 2.0, 6.0]         # The enemy's place, in view of all of them.
const YARD := [162.0, 178.0, -6.0, 6.0, 0.0]
const ROOF := [168.42, 180.0, -5.0, 5.0, 8.0]          # Above YARD_PAD's near rim: an unsteered launch bumps the edge.
const PAD := Vector3(112, 0, 0)
const PAD_LAND := Vector3(132, 6, 0)
const YARD_PAD := Vector3(166, 0, 0)
const YARD_LAND := Vector3(172, 8, 0)
const FAR_AWAY := Vector3(-70, 0.1, 0)                 # Beyond BotBrain.VIEW_RANGE.
const ROUNDS := 8

var game: Node
var me: CharacterBody3D
var bot: CharacterBody3D
var brain: Node
var fails := 0


func _initialize() -> void:
	_run.call_deferred()


func check(name: String, ok: bool, detail: String) -> void:
	print("%s  %s  (%s)" % ["PASS" if ok else "FAIL", name, detail])
	if not ok: fails += 1


func frames(n: int) -> void:
	for i in n:
		await physics_frame


## True when b stands on the platform.
func on(b: CharacterBody3D, r: Array) -> bool:
	var p := b.global_position
	return b.is_on_floor() and p.x > r[0] - 0.5 and p.x < r[1] + 0.5 and p.z > r[2] - 0.5 and p.z < r[3] + 0.5 and absf(p.y - r[4]) < 0.2


func center(r: Array) -> Vector3:
	return Vector3((r[0] + r[1]) / 2.0, r[4], (r[2] + r[3]) / 2.0)


## Put a player somewhere alive and at rest, with a clean brain.
func place(b: CharacterBody3D, pos: Vector3, velocity := Vector3.ZERO) -> void:
	var id := int(str(b.name))
	if game.roster[id].dead:
		game.respawn_player(id)
		await frames(2)
	game.roster[id].health = 100.0 if b.is_bot else 1000.0     # The enemy must outlive every round.
	b.health = game.roster[id].health
	b.global_position = pos
	b.velocity = velocity
	b.reset_physics_interpolation()
	if b.is_bot:
		brain._path = PackedVector3Array()
		brain._rethink = 0.0


func platform(r: Array) -> void:
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(r[1] - r[0], 1.0, r[3] - r[2])
	shape.shape = box
	body.add_child(shape)
	game.map.get_node("Level").add_child(body)
	body.global_position = center(r) + Vector3.DOWN * 0.5


## A pad whose flight peaks 3.5 m above the landing, as tools/make_maps.py.
func add_pad(from: Vector3, to: Vector3) -> void:
	var pad: Area3D = JumpPad.new()
	var top := to.y + 3.5
	var up := sqrt(top - from.y)
	pad.apex = from.lerp(to, up / (up + sqrt(3.5)))
	pad.apex.y = top
	game.map.add_child(pad)
	pad.global_position = from


func link(a: Vector3, b: Vector3) -> void:
	var start := Marker3D.new()
	var end := Marker3D.new()
	end.name = "End"
	start.add_child(end)
	game.map.get_node("NavLinks").add_child(start)
	start.global_position = a
	end.global_position = b


## Wait until the bot stands on r; false when it died first or limit seconds passed.
func lands_on(r: Array, limit: float) -> bool:
	for i in int(limit * 120.0):
		await physics_frame
		if bot.dead or game.roster[int(str(bot.name))].dead:
			return false
		if on(bot, r):
			return true
	return false


## Rounds in which the bot gets from DECK to platform r on its own.
func crossings(r: Array, enemy_at: Vector3) -> int:
	var n := 0
	for i in ROUNDS:
		await place(me, enemy_at)
		await place(bot, Vector3(101.5 + i % 4 * 2.0, 0.05, -3.0 + i * 0.8))
		brain.forced_goal = center(r)
		if await lands_on(r, 8.0):
			n += 1
	return n


func _run() -> void:
	seed(1)
	game = load("res://game.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	check("Host starts", game.host(PORT, true, "tester", {"map": "arena", "fraglimit": 0, "timelimit": 0}) == OK, "port %d" % PORT)
	if fails:
		quit(1)
		return
	for r in [DECK, HIGH, LEDGE, LEVEL_FAR, RISE_FAR, PILLAR, YARD, ROOF]:
		platform(r)
	add_pad(PAD, PAD_LAND)
	add_pad(YARD_PAD, YARD_LAND)
	var void_box: Area3D = Hazard.new()
	void_box.size = Vector3(120, 10, 60)
	game.map.add_child(void_box)
	void_box.global_position = Vector3(145, -17, 0)
	link(Vector3(106, 0, -2.5), Vector3(106, -1, -14))
	link(Vector3(106, 0, 2.5), Vector3(106, 1, 11.5))
	await frames(5)
	me = game.get_local_player()
	bot = game.player_node(game.bots.add_bot(4))
	brain = bot.get_node("Brain")
	for i in 600:
		if game.bots.nav.baked:
			break
		await physics_frame

	# ---- Pad flights: the bot walks to the pad by itself and must come down on the platform.
	var n := await crossings(HIGH, FAR_AWAY)
	check("Pad flight over a void", n == ROUNDS, "landed %d of %d" % [n, ROUNDS])
	n = await crossings(HIGH, center(PILLAR))
	check("Pad flight with an enemy in view", n == ROUNDS, "landed %d of %d" % [n, ROUNDS])

	# ---- Entering a pad from below the floor it leads to: back off until the head clears the edge.
	n = 0
	for i in ROUNDS:
		await place(me, FAR_AWAY)
		await place(bot, Vector3(173.0, 0.05, -1.4 + i * 0.4))
		brain.forced_goal = center(ROOF)
		if await lands_on(ROOF, 3.0):              # Too short for a second try.
			n += 1
	check("Pad under the floor it leads to", n == ROUNDS, "landed %d of %d" % [n, ROUNDS])

	# ---- Launched too far below the roof to clear its edge: fall back onto the pad's far side, not in place.
	n = 0
	for i in ROUNDS:
		await place(me, FAR_AWAY)
		await place(bot, YARD_PAD + Vector3(1.6, 0.5, -1.4 + i * 0.4), Vector3(4, 23, 0))
		brain.forced_goal = center(ROOF)
		if await lands_on(ROOF, 4.0):              # Time for one more flight.
			n += 1
	check("Bumped the floor overhead, next launch lands", n == ROUNDS, "landed %d of %d" % [n, ROUNDS])

	# ---- An item back on the deck becomes the goal in mid-flight: turning round would end in the void.
	n = 0
	for i in ROUNDS:
		await place(me, FAR_AWAY)
		await place(bot, PAD + Vector3(0, 0.05, 0))
		brain.forced_goal = center(HIGH)
		await frames(10 + i * 8)
		brain.forced_goal = center(DECK)
		brain._rethink = 0.0
		if await lands_on(HIGH, 3.0):
			n += 1
	check("New goal in mid-flight, still lands", n == ROUNDS, "landed %d of %d" % [n, ROUNDS])

	# ---- A shove across the flight that would carry the bot past the platform's side.
	n = 0
	for i in ROUNDS:
		await place(me, FAR_AWAY)
		await place(bot, PAD + Vector3(0, 0.05, 0))
		brain.forced_goal = center(HIGH)
		await frames(42)
		bot.velocity += Vector3(0, 0, 6.0 if i % 2 == 0 else -6.0)
		if await lands_on(HIGH, 3.0):
			n += 1
	check("Shoved in mid-flight, still lands", n == ROUNDS, "landed %d of %d" % [n, ROUNDS])

	# ---- Knocked off HIGH at 224 ups: without steering the bot falls just short of the ledge below.
	n = 0
	for i in ROUNDS:
		await place(me, FAR_AWAY if i % 2 == 0 else center(PILLAR))
		await place(bot, Vector3(129.0 + i * 0.8, 6.0, 5.6), Vector3(0, 0, 7.0))
		brain.forced_goal = center(DECK)
		if await lands_on(LEDGE, 3.0):
			n += 1
	check("Knocked off, reaches the ledge below", n == ROUNDS, "landed %d of %d" % [n, ROUNDS])

	# ---- Authored links across the gap, down and up.
	n = await crossings(LEVEL_FAR, FAR_AWAY)
	check("Gap jump to a lower platform", n == ROUNDS, "crossed %d of %d" % [n, ROUNDS])
	n = await crossings(LEVEL_FAR, center(PILLAR))
	check("Gap jump with an enemy in view", n == ROUNDS, "crossed %d of %d" % [n, ROUNDS])
	n = await crossings(RISE_FAR, FAR_AWAY)
	check("Gap jump to a higher platform", n == ROUNDS, "crossed %d of %d" % [n, ROUNDS])

	# ---- A hop over solid ground needs no steering: the bot keeps turning and strafing along its path.
	await place(me, center(PILLAR))
	await place(bot, Vector3(0, 0.05, 10), Vector3(5, 8.4, 0))
	var held := false
	for i in 60:
		await physics_frame
		held = held or brain._air_hold
	check("Hop over solid ground is not steered", not held, "held=%s" % held)

	print("\n%s" % ("ALL PASS" if fails == 0 else "%d FAILED" % fails))
	game.leave()
	quit(1 if fails else 0)
