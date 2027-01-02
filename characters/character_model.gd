class_name CharacterModel
extends Node3D
## Third-person skinned character from models/characters/<id>.glb; see docs/CHARACTER_MODELS.md.
##
## Read the same Player state for remote characters and server-controlled bots:
##   derive idle/run/crouch/air animation from displacement and turn legs toward travel.
##   head yaw and camera pitch drive body orientation and AimModifier.
##   Weapons.current selects the weapon on the right-hand WeaponMount.
##   color_index colors team panels and emissive parts.
## gib() scatters per-bone pieces from models/characters/<id>_gibs.glb on death.

const LIST := [
	{"id": "assault", "name": "Assault", "desc": "Standard power armor, wide visor, twin thrusters"},
	{"id": "heavy", "name": "Heavy", "desc": "Square pauldrons, chest reactor, flared greaves"},
	{"id": "scout", "name": "Scout", "desc": "Light armor, narrow visor, calf thrusters"},
	{"id": "engineer", "name": "Engineer", "desc": "Diving helmet, headlamps, air tank and wrench"},
	{"id": "pilot", "name": "Pilot", "desc": "Glass helmet, oxygen hoses, jet engine, wings"},
	{"id": "robot", "name": "Robot", "desc": "Exposed frame, single camera eye, two-toed feet"},
]
const DEFAULT := "assault"
const MODEL_PATH := "res://models/characters/%s.glb"
const GIBS_PATH := "res://models/characters/%s_gibs.glb"
const LOOPS := ["idle", "run", "crouch", "crouch_walk"]
const RUN_SPEED := 8.0                 # Original run-cycle speed in m/s, used to scale playback.
const CROUCH_WALK_SPEED := 2.5
const BLEND := 0.15
const MAX_LEG_TURN := deg_to_rad(60.0)
const GIB_LIFE := 4.0
const GIB_LAYER := Damage.GIB_LAYER   # Gibs use a separate collision layer: they hit players without blocking player movement or shots.
const WeaponManager := preload("res://weapons/weapon_manager.gd")
const PowerupFx := preload("res://weapons/powerup_fx.gd")
const GroundShadow := preload("res://characters/ground_shadow.gd")

static var _gib_scenes := {}          # Variant id -> PackedScene (null if missing); see gib_scene().

var player: CharacterBody3D
var variant := DEFAULT
var anim: AnimationPlayer
var skeleton: Skeleton3D
var mount: Node3D
var aim: AimModifier
var weapon_model: Node3D
var render_layers := Fx.FIGURE_LAYER   # Render layers let split-screen cameras hide their own character; see ui/split_view.gd.
var weapon_index := -1
# Rearward travel (m), barrel rise (degrees), recovery (seconds).
const KICK := {
	"mg": Vector3(0.023, 1.9, 0.115),
	"sg": Vector3(0.085, 8.5, 0.38),
	"gl": Vector3(0.062, 5.5, 0.31),
	"rl": Vector3(0.052, 4.0, 0.28),
	"lg": Vector3(0.006, 0.35, 0.075),
	"rg": Vector3(0.079, 4.4, 0.42),
	"pg": Vector3(0.016, 1.25, 0.14),
}
var _seen_shot := -1
var _kick := Vector3.ZERO
var _kick_time := 0.0
var current_anim := ""
var _look := ""                        # Powerup look applied to the body and held weapon.
var _quad_light: OmniLight3D
var _shadow := GroundShadow.new()

var _prev_pos := Vector3.INF
var _vel := Vector3.ZERO               # Smoothed visual velocity in m/s, estimated from displacement.
var _air_time := 0.0
var _fall_speed := 0.0
var _momentum := Vector3.ZERO
var _air_pose := false
var _level_time := 0.0
var _landing := 0.0
var _impact := 0.0
var _backwards := false
const LAND_TIME := 0.24
var _team_mats: Array[StandardMaterial3D] = []
var _gib_sets := []                    # GibSet: prebuilt death pieces; a second set exists only if deaths overlap.


static func find(id: String) -> Dictionary:
	for c in LIST:
		if c.id == id:
			return c
	return {}


static func name_of(id: String) -> String:
	var c := find(id)
	return Lang.t(c.name) if not c.is_empty() else id


## Build the model using the player's color.
func setup(p: CharacterBody3D, id: String, color: Color) -> void:
	player = p
	variant = id if not find(id).is_empty() else DEFAULT
	var model := create_model(variant, color, _team_mats)
	add_child(model)
	add_child(_shadow, false, Node.INTERNAL_MODE_BACK)     # Internal: powerup looks dress every ordinary child.
	anim = model.find_children("*", "AnimationPlayer", true, false)[0]
	skeleton = model.find_children("*", "Skeleton3D", true, false)[0]
	mount = model.find_child("WeaponMount", true, false)
	aim = AimModifier.new()
	skeleton.add_child(aim)
	play("idle")
	if DisplayServer.get_name() != "headless":
		_free_gib_set()                # Build the pieces while loading, not during the first death.


## Load a model for gameplay or preview, loop animations, and collect recolored team materials.
static func create_model(id: String, color: Color, team_mats: Array[StandardMaterial3D] = []) -> Node3D:
	var model: Node3D = load(MODEL_PATH % (id if not find(id).is_empty() else DEFAULT)).instantiate()
	var ap: AnimationPlayer = model.find_children("*", "AnimationPlayer", true, false)[0]
	for a in LOOPS:
		if ap.has_animation(a):
			ap.get_animation(a).loop_mode = Animation.LOOP_LINEAR
	_recolor(model, color, team_mats)
	Fx.mark_figure(model)
	return model


## Replace team / team_glow materials with the player's color.
static func _recolor(model: Node3D, color: Color, team_mats: Array[StandardMaterial3D]) -> void:
	for mi: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		for i in mi.mesh.get_surface_count():
			var m := mi.mesh.surface_get_material(i)
			if m == null or not m.resource_name.begins_with("team"):
				continue
			var mat: StandardMaterial3D = m.duplicate()
			if m.resource_name == "team_glow":
				mat.albedo_color = color.lightened(0.2)
				mat.emission_enabled = true
				mat.emission = color.lightened(0.2)
				mat.emission_energy_multiplier = 3.0
			else:
				mat.albedo_color = color
			mi.set_surface_override_material(i, mat)
			team_mats.append(mat)


func play(a: String, speed := 1.0) -> void:
	if a != current_anim:
		anim.play(a, BLEND)
		current_anim = a
	anim.speed_scale = speed


## Update animation, held weapon, body yaw, and aim pitch from player state each frame.
func _process(delta: float) -> void:
	if player == null:
		return
	if not visible:
		aim.follow_floor = false
		_prev_pos = Vector3.INF
		_kick = Vector3.ZERO
		aim.recoil = Vector2.ZERO
		return
	_update_motion(delta)
	_update_weapon(delta)
	_update_look()
	rotation.y = player.head.rotation.y
	aim.pitch = player.camera.rotation.x
	_shadow.layers = render_layers
	_shadow.follow(player.get_global_transform_interpolated().origin, [player.get_rid()])
	if _look == "invis":
		_shadow.visible = false


## Derive animation from displacement because remote players only supply visual positions:
##   Start on a clear upward launch, but delay the falling pose on steps.
##   Select crouch/crouch_walk while crouched, run while moving, otherwise idle.
##   Steer the stride continuously and add a short compression on touchdown.
func _update_motion(delta: float) -> void:
	var pos := player.global_position
	var v := Vector3.ZERO
	if _prev_pos != Vector3.INF and delta > 0.0:
		v = (pos - _prev_pos) / delta
	if _prev_pos == Vector3.INF or v.length_squared() >= 3600.0:
		_vel = Vector3.ZERO
		_momentum = Vector3.ZERO
		_level_time = 0.0
		_air_pose = false
		aim.lift = 0.0
		aim.clear_floor()
		_air_time = 0.0
		_fall_speed = 0.0
		_landing = 0.0
		_backwards = false
		aim.leg_turn = 0.0
		aim.swing = 0.0
		aim.lean = Vector2.ZERO
	else:
		_vel = _vel.lerp(v, clampf(delta * 15.0, 0.0, 1.0))
	_prev_pos = pos
	var grounded := player.is_on_floor()
	if not player.is_simulated():
		# The apex also has near-zero vertical speed. Keep the airborne state until descent.
		_level_time = _level_time + delta if absf(v.y) < 0.05 else 0.0
		grounded = absf(_vel.y) < 1.5
		if _air_pose:
			if _fall_speed > 1.5:
				grounded = grounded or _level_time >= 0.03
			else:
				grounded = _level_time >= 0.1
	aim.follow_floor = grounded and DisplayServer.get_name() != "headless"
	if grounded:
		if _air_pose and _fall_speed > 2.0:
			_vel.y = 0.0
			_landing = LAND_TIME
			_impact = clampf((_fall_speed - 2.0) * 0.012, 0.0, 0.09)
		_air_time = 0.0
		_fall_speed = 0.0
		_air_pose = false
	else:
		_air_time += delta
		_fall_speed = maxf(_fall_speed, -_vel.y)
		if _air_time > 0.12 or (_air_time >= 0.03 and _vel.y > 2.5):
			_air_pose = true
			_landing = 0.0

	# Raise the leading leg on ascent and reach down before contact. Retain the
	# reach through the air-to-ground blend so the feet do not pop back up.
	var lift := 0.0
	if _air_pose:
		lift = smoothstep(0.0, 0.16, _air_time) * lerpf(0.065, -0.2, smoothstep(0.0, 5.0, -_vel.y))
	aim.lift = lerpf(aim.lift, lift, 1.0 - exp(-22.0 * delta))
	if absf(aim.lift) < 0.0005:
		aim.lift = 0.0

	_landing = maxf(0.0, _landing - delta)
	var t := 1.0 - _landing / LAND_TIME
	var compression := _impact * 9.48 * t * pow(1.0 - t, 3)
	# Keep momentum in world space so looking around cannot trigger braking.
	var flat := Vector3(_vel.x, 0, _vel.z)
	_momentum = _momentum.lerp(flat, 1.0 - exp(-8.0 * delta))
	var change := (flat - _momentum).rotated(Vector3.UP, -player.head.rotation.y)
	var brake := 0.0
	if grounded:
		brake = clampf((_momentum.length() - flat.length() - 1.0) / 5.0, 0.0, 1.0)
	aim.drop = maxf(compression, brake * 0.055) * (0.5 if player.crouching else 1.0)
	var local := _vel.rotated(Vector3.UP, -player.head.rotation.y)
	var travel := Vector2(local.x, -local.z)
	var speed := travel.length()
	var angle := 0.0
	if speed > 0.5:
		angle = atan2(-travel.x, travel.y)
		# Hysteresis prevents repeated playback reversals near a lateral strafe.
		_backwards = absf(angle) > deg_to_rad(98.0 if _backwards else 108.0)
		if _backwards:
			angle = wrapf(angle + PI, -PI, PI)
	else:
		_backwards = false
	var turn := clampf(angle, -MAX_LEG_TURN, MAX_LEG_TURN)
	var blend := 1.0 - exp(-14.0 * delta)
	aim.leg_turn = lerpf(aim.leg_turn, turn, blend)
	var moving := speed > (0.4 if player.crouching else 1.0)
	var stride := angle - turn if moving and not _air_pose else 0.0
	aim.swing = lerpf(aim.swing, stride, blend)
	var lean := Vector2.ZERO
	if moving:
		lean = (travel / RUN_SPEED).limit_length() * Vector2(0.21, 0.09)
		if player.crouching:
			lean *= 0.5
		elif _air_pose:
			lean *= 0.65
	if grounded:
		var push := (Vector2(change.x, -change.z) / 5.0).limit_length()
		lean += push * (0.11 if player.crouching else 0.23)
	aim.lean = aim.lean.lerp(lean.limit_length(0.36), 1.0 - exp(-14.0 * delta))

	if _air_pose:
		play("air")
	elif player.crouching:
		if speed > 0.4:
			play("crouch_walk", clampf(speed / CROUCH_WALK_SPEED, 0.5, 2.0) * (-1.0 if _backwards else 1.0))
		else:
			play("crouch")
	elif speed > 1.0:
		play("run", clampf(speed / RUN_SPEED, 0.5, 1.8) * (-1.0 if _backwards else 1.0))
	else:
		play("idle")


## Fast attack with a slower return. Retrigger a bounded pulse for automatic fire.
func _advance_recoil(delta: float) -> void:
	if _kick.z <= 0.0:
		return
	_kick_time += delta
	var t := minf(_kick_time / _kick.z, 1.0)
	var peak := minf(0.045 / _kick.z, 0.32)
	var gain := smoothstep(0.0, peak, t) * (1.0 - smoothstep(peak, 1.0, t))
	aim.recoil = Vector2(_kick.x, deg_to_rad(_kick.y)) * gain
	if t >= 1.0:
		_kick = Vector3.ZERO


## Standalone menu figures do not run CharacterModel._process.
static func pose_preview(model: Node3D, weapon_id: String) -> void:
	var sk := model.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	var modifier := AimModifier.new()
	modifier.hold = AimModifier.HOLDS.get(weapon_id, [])
	sk.add_child(modifier)


## Use the original weapon ID even if a remote snapshot changes guns between shots.
func _update_weapon(delta: float) -> void:
	var weapons := player.get_node("Weapons")
	var w := int(weapons.current)
	var stamp := int(weapons.last_fire)
	if w != weapon_index:
		_kick = Vector3.ZERO
		aim.recoil = Vector2.ZERO
	if stamp != _seen_shot:
		_seen_shot = stamp
		if weapons.last_fire_weapon == w and w >= 0 and w < WeaponDefs.LIST.size() and Time.get_ticks_msec() - stamp < 150:
			_kick = KICK.get(WeaponDefs.LIST[w].id, Vector3.ZERO)
			_kick_time = 0.0
	_advance_recoil(delta)
	if w == weapon_index or mount == null:
		return
	weapon_index = w
	aim.hold = AimModifier.HOLDS.get(WeaponDefs.LIST[w].id, [])
	if weapon_model:
		weapon_model.queue_free()
	weapon_model = WeaponManager.make_model(WeaponDefs.LIST[w])
	mount.add_child(weapon_model)
	for mi: MeshInstance3D in weapon_model.find_children("*", "MeshInstance3D", true, false):
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		mi.layers = render_layers
	PowerupFx.apply(weapon_model, _look)


## CG_PlayerPowerups: shell on the body and weapon, blue light around a quad carrier, no name while invisible.
func _update_look() -> void:
	var look := PowerupFx.look_of(player)
	if look == _look:
		return
	_look = look
	PowerupFx.apply(self, look)
	player.get_node("Net").name_hidden = look == "invis"
	if look == "quad" and _quad_light == null:
		_quad_light = OmniLight3D.new()
		_quad_light.position.y = 1.0
		_quad_light.omni_range = 6.0
		_quad_light.light_color = ItemDefs.find("quad").color
		_quad_light.light_energy = 1.5
		add_child(_quad_light)
	if _quad_light:
		_quad_light.visible = look == "quad"


## Held weapon muzzle in world coordinates, or INF without a weapon.
func muzzle() -> Vector3:
	if weapon_model == null or not is_visible_in_tree():
		return Vector3.INF
	var mz := weapon_model.find_child("Muzzle", true, false) as Node3D
	return mz.global_position if mz else weapon_model.global_position


## Gib scene kept in memory. Without this reference Godot frees it after each use and rereads the file
## (1-5 ms) at the next one, which showed as a frame spike on every kill.
static func gib_scene(id: String) -> PackedScene:
	if not _gib_scenes.has(id):
		var path := GIBS_PATH % id
		_gib_scenes[id] = load(path) if ResourceLoader.exists(path) else null
	return _gib_scenes[id]


## An idle gib set, building one if needed; null without a gib model.
func _free_gib_set() -> GibSet:
	_gib_sets = _gib_sets.filter(func(s): return is_instance_valid(s))      # Changing maps frees active sets.
	for s in _gib_sets:
		if not s.active:
			return s
	var scene := gib_scene(variant)
	if scene == null or skeleton == null:
		return null
	var gs := GibSet.new()
	gs.build(scene, skeleton, _team_mats)
	_gib_sets.append(gs)
	return gs


## Scatter pieces from the current pose on death; push is impact velocity in m/s.
func gib(push := Vector3.ZERO) -> void:
	var world := get_tree().current_scene
	var gs := _free_gib_set() if world else null
	if gs == null:
		return
	var center := global_position + Vector3.UP * 1.0
	gs.scatter(world, skeleton, center, push, render_layers)
	Fx.explosion(world, center, 1.2, Color(1, 0.7, 0.3))


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		for s in _gib_sets:
			if not is_instance_valid(s):
				continue
			if s.active:
				s.retired = true               # Let flying pieces fade first; the set then frees itself.
			else:
				s.free()


## The rigid pieces of one character, built once and reused for each death.
class GibSet extends Node3D:
	var active := false
	var _pieces := []                      # [body, mesh, bone index, bind-pose offset, mesh center]
	var retired := false

	func build(scene: PackedScene, skeleton: Skeleton3D, team_mats: Array[StandardMaterial3D]) -> void:
		name = "Gibs"
		top_level = true
		var gibs: Node3D = scene.instantiate()
		for mi: MeshInstance3D in gibs.find_children("*", "MeshInstance3D", true, false):
			var bone := skeleton.find_bone(mi.name)
			if bone < 0:
				bone = skeleton.find_bone(String(mi.name).replace("_", "."))
			if bone < 0:
				continue
			var body := RigidBody3D.new()
			body.collision_layer = GIB_LAYER
			body.collision_mask = 1
			body.mass = 2.0
			var shape := CollisionShape3D.new()
			var box := BoxShape3D.new()
			var aabb := mi.get_aabb()
			box.size = aabb.size.max(Vector3.ONE * 0.04)
			shape.shape = box
			shape.position = aabb.get_center()
			body.add_child(shape)
			var piece := MeshInstance3D.new()
			piece.mesh = mi.mesh
			piece.gi_mode = GeometryInstance3D.GI_MODE_DYNAMIC
			for i in mi.mesh.get_surface_count():
				var m := mi.mesh.surface_get_material(i)
				if m and m.resource_name.begins_with("team") and not team_mats.is_empty():
					piece.set_surface_override_material(i, team_mats[0] if m.resource_name == "team" else team_mats[-1])
			body.add_child(piece)
			add_child(body)
			# Transform bind-pose gib origins by current bone pose * inverse bind pose.
			var rest := skeleton.get_bone_global_rest(bone)
			_pieces.append([body, piece, bone, rest.affine_inverse() * Transform3D(Basis.IDENTITY, rest.origin),
					aabb.get_center()])
		gibs.free()

	## Enter the world in the character's current pose. The set stays out of the tree while idle, so idle
	## pieces cost nothing to simulate or draw.
	func scatter(world: Node, skeleton: Skeleton3D, center: Vector3, push: Vector3, layers: int) -> void:
		active = true
		for p in _pieces:
			var body: RigidBody3D = p[0]
			var xf: Transform3D = skeleton.global_transform * skeleton.get_bone_global_pose(p[2]) * p[3]
			body.transform = xf                # The set itself sits at the world origin.
			p[1].scale = Vector3.ONE
			p[1].layers = layers               # Hide a player's own gibs from their split-screen camera.
			var out: Vector3 = xf.origin + p[4] - center
			out.y = maxf(out.y, 0.2)
			body.linear_velocity = push + out.normalized() * randf_range(2.5, 6.0) + Vector3.UP * randf_range(1.5, 4.0)
			body.angular_velocity = Vector3(randf_range(-12, 12), randf_range(-12, 12), randf_range(-12, 12))
			body.sleeping = false
		world.add_child(self)
		reset_physics_interpolation()          # Do not blend from where the previous death ended.
		var tw := create_tween()
		tw.tween_interval(GIB_LIFE - 0.6)
		tw.tween_method(_shrink, 1.0, 0.01, 0.6)
		tw.tween_callback(_finish)

	func _shrink(size: float) -> void:
		for p in _pieces:
			p[1].scale = Vector3.ONE * size

	func _finish() -> void:
		get_parent().remove_child(self)
		active = false
		if retired:
			queue_free()


## Apply aim pitch and leg turning after animation has posed the bones.
class AimModifier extends SkeletonModifier3D:
	var pitch := 0.0
	var leg_turn := 0.0
	var swing := 0.0
	var lean := Vector2.ZERO
	var drop := 0.0
	var lift := 0.0
	# Grip from right shoulder, support wrist from grip (meters in aim space), elbow flare.
	const HOLDS := {
		"mg": [Vector3(-0.067, -0.107, -0.262), Vector3(-0.038, -0.035, -0.177), 0.46],
		"sg": [Vector3(-0.043, -0.026, -0.305), Vector3(-0.035, -0.025, -0.182), 0.72],
		"rl": [Vector3(0.009, 0.078, -0.155), Vector3(-0.043, -0.042, -0.158), 0.95],
		"gl": [Vector3(-0.045, -0.083, -0.284), Vector3(-0.04, -0.034, -0.183), 0.69],
		"lg": [Vector3(-0.065, -0.17, -0.31), Vector3(-0.049, -0.02, -0.146), 0.62],
		"rg": [Vector3(-0.054, -0.044, -0.309), Vector3(-0.038, -0.026, -0.19), 0.59],
		"pg": [Vector3(-0.062, -0.13, -0.286), Vector3(-0.04, -0.024, -0.141), 0.53],
	}
	var hold: Array = []
	var recoil := Vector2.ZERO
	var _bones := {}
	# Foundry steps rise 0.375 m. Leave room for interpolation across the lip.
	const PROBE := 0.42
	var follow_floor := false
	var _heights := Vector2.ZERO
	var _normals := [Vector3.UP, Vector3.UP]
	var _pelvis := 0.0

	func clear_floor() -> void:
		_heights = Vector2.ZERO
		_normals[0] = Vector3.UP
		_normals[1] = Vector3.UP
		_pelvis = 0.0

	func _bone(sk: Skeleton3D, n: String) -> int:
		if not _bones.has(n):
			_bones[n] = sk.find_bone(n)
		return _bones[n]

	func _process_modification() -> void:
		var sk := get_skeleton()
		if sk == null:
			return
		var hips := _bone(sk, "hips")
		var spine := _bone(sk, "spine")
		var chest := _bone(sk, "chest")
		if hips < 0 or spine < 0 or chest < 0:
			return
		# Turn hips and legs toward travel while counter-rotating the torso to preserve aim.
		var g := sk.get_bone_global_pose(hips)
		g.origin.y -= drop
		g.basis = Basis(Vector3.UP, leg_turn) * g.basis
		sk.set_bone_global_pose(hips, g)
		var terrain := false
		if follow_floor:
			terrain = _sample_floor(sk)
			if _pelvis < -0.0001:
				g.origin.y += _pelvis
				sk.set_bone_global_pose(hips, g)
		else:
			clear_floor()
		if terrain or absf(swing) > 0.001 or drop > 0.0001 or lift != 0.0:
			_stride(sk, "thigh.L", "shin.L", "foot.L")
			_stride(sk, "thigh.R", "shin.R", "foot.R")
		var bank := Basis(Vector3.BACK, -lean.x) * Basis(Vector3.RIGHT, -lean.y - drop)
		g = sk.get_bone_global_pose(spine)
		g.basis = bank * Basis(Vector3.RIGHT, pitch * 0.5) * Basis(Vector3.UP, -leg_turn) * g.basis
		sk.set_bone_global_pose(spine, g)
		g = sk.get_bone_global_pose(chest)
		g.basis = Basis(Vector3.RIGHT, pitch * 0.5) * bank.transposed() * g.basis
		sk.set_bone_global_pose(chest, g)
		if not hold.is_empty():
			_hold_weapon(sk)
		if recoil != Vector2.ZERO:
			_apply_kick(sk, chest, g)

	## Retain the authored wrist orientations and the right-hand weapon socket.
	## Pose both arms before recoil so the kick moves both grips together.
	func _hold_weapon(sk: Skeleton3D) -> void:
		var shoulder := _bone(sk, "upper_arm.R")
		var wrist := _bone(sk, "hand.R")
		if shoulder < 0 or wrist < 0:
			return
		var sight := Basis(Vector3.RIGHT, pitch)
		var grip: Vector3 = sk.get_bone_global_pose(shoulder).origin + sight * hold[0]
		var flare: float = hold[2]
		_reach(sk, shoulder, _bone(sk, "forearm.R"), wrist, grip, sight * Vector3(flare, -1, 0.25))
		var support: Vector3 = sk.get_bone_global_pose(wrist).origin + sight * hold[1]
		_reach(sk, _bone(sk, "upper_arm.L"), _bone(sk, "forearm.L"), _bone(sk, "hand.L"),
				support, sight * Vector3(-flare, -1, 0.0))

	## Bend a two-link chain toward a target, keeping its lengths and end orientation.
	func _reach(sk: Skeleton3D, root: int, joint: int, tip: int, goal: Vector3, pole: Vector3) -> void:
		if root < 0 or joint < 0 or tip < 0:
			return
		var base := sk.get_bone_global_pose(root)
		var mid := sk.get_bone_global_pose(joint)
		var end_pose := sk.get_bone_global_pose(tip)
		var a := mid.origin - base.origin
		var b := end_pose.origin - mid.origin
		var target := goal - base.origin
		var axis := target.normalized()
		var plane := pole.slide(axis)
		if plane.length_squared() < 0.000001 or axis.is_zero_approx():
			return
		var length := clampf(target.length(), absf(a.length() - b.length()) + 0.001, a.length() + b.length() - 0.001)
		var along := (a.length_squared() - b.length_squared() + length * length) / (2.0 * length)
		var bent := axis * along + plane.normalized() * sqrt(maxf(0.0, a.length_squared() - along * along))
		base.basis = Basis(Quaternion(a.normalized(), bent.normalized())) * base.basis
		mid.origin = base.origin + bent
		mid.basis = Basis(Quaternion(b.normalized(), (axis * length - bent).normalized())) * mid.basis
		end_pose.origin = base.origin + axis * length
		sk.set_bone_global_pose(root, base)
		sk.set_bone_global_pose(joint, mid)
		sk.set_bone_global_pose(tip, end_pose)

	## Pivot both shoulder chains together so the support hand stays on the gun.
	func _apply_kick(sk: Skeleton3D, chest: int, torso: Transform3D) -> void:
		var left := _bone(sk, "shoulder.L")
		var right := _bone(sk, "shoulder.R")
		if left < 0 or right < 0:
			return
		var back := Vector3.BACK.rotated(Vector3.RIGHT, pitch)
		var pivot := torso.origin + Vector3.UP.rotated(Vector3.RIGHT, pitch) * 0.06
		var tilt := Basis(Vector3.RIGHT, recoil.y * 0.32)
		torso.origin += back * recoil.x * 0.52
		torso.basis = tilt * torso.basis
		sk.set_bone_global_pose(chest, torso)
		var rise := Basis(Vector3.RIGHT, recoil.y * 0.68)
		for side in 2:
			var index := left if side == 0 else right
			var arm := sk.get_bone_global_pose(index)
			arm.origin = pivot + rise * (arm.origin - pivot) + back * recoil.x * 0.48
			arm.basis = rise * arm.basis
			sk.set_bone_global_pose(index, arm)

	## Probe the ankle after stride steering. Ignore steep faces and surfaces beyond a step.
	## Heights are relative to the player origin, never fed back to character physics.
	func _sample_floor(sk: Skeleton3D) -> bool:
		var world := sk.get_world_3d()
		var frame := sk.get_global_transform_interpolated()
		var yaw := Basis(Vector3.UP, swing)
		var blend := 1.0 - exp(-32.0 * get_process_delta_time())
		for side in 2:
			var foot := _bone(sk, "foot.L" if side == 0 else "foot.R")
			var thigh := _bone(sk, "thigh.L" if side == 0 else "thigh.R")
			if foot < 0 or thigh < 0:
				clear_floor()
				return false
			var hip := sk.get_bone_global_pose(thigh).origin
			var ankle := sk.get_bone_global_pose(foot).origin
			var point := frame * (hip + yaw * (ankle - hip))
			point.y = frame.origin.y
			var hit := Damage.trace_map(world, point + Vector3.UP * PROBE, point - Vector3.UP * PROBE)
			var height := 0.0
			var normal := Vector3.UP
			if not hit.is_empty() and hit.normal.y >= 0.7:
				var contact := 1.0 - smoothstep(0.115, 0.245, ankle.y + drop)
				var rise: float = hit.position.y - point.y
				# Clear a higher step even during swing, but never pull a raised foot down.
				if absf(rise) > 0.002:
					height = rise * contact
					if rise > 0.0:
						height = maxf(height, rise + 0.10 - ankle.y - drop)
				normal = Vector3.UP.lerp(frame.basis.inverse() * hit.normal, contact).normalized()
				height += 0.1 * (1.0 / normal.y - 1.0)
			# Clear a rising tread immediately. Smooth only the descent into open space.
			_heights[side] = maxf(height, lerpf(_heights[side], height, blend))
			_normals[side] = _normals[side].lerp(normal, blend).normalized()
		_pelvis = clampf(minf(_heights.x, _heights.y), -0.32, 0.0)
		return _heights.length_squared() > 0.00000001 or _normals[0].y < 0.99999 or _normals[1].y < 0.99999

	## Steer the stride and solve two links when the ankle height changes.
	## The shoe keeps its animated orientation without ground raycasts.
	func _stride(sk: Skeleton3D, upper: String, lower: String, shoe: String) -> void:
		var thigh := _bone(sk, upper)
		var shin := _bone(sk, lower)
		var foot := _bone(sk, shoe)
		if thigh < 0 or shin < 0 or foot < 0:
			return
		var hip := sk.get_bone_global_pose(thigh)
		var ankle := sk.get_bone_global_pose(foot)
		var yaw := Basis(Vector3.UP, swing)
		hip.basis = yaw * hip.basis
		sk.set_bone_global_pose(thigh, hip)
		var side := 0 if shoe == "foot.L" else 1
		var correction := _heights[side] - _pelvis
		if absf(correction) > 0.0001 or drop > 0.0001 or lift != 0.0:
			var goal := hip.origin + yaw * (ankle.origin - hip.origin) + Vector3.UP * drop
			var offset := lift * (1.0 if shoe == "foot.L" else 0.8)
			goal.y += maxf(offset, minf(0.0, 0.1 + _pelvis - goal.y))
			goal.y += correction
			var pole := sk.get_bone_global_pose(shin).origin - hip.origin
			if pole.slide((goal - hip.origin).normalized()).length_squared() < 0.00001:
				pole = Vector3.FORWARD.rotated(Vector3.UP, leg_turn + swing)
			_reach(sk, thigh, shin, foot, goal, pole)
		var tilt := Basis(Quaternion(Vector3.UP, _normals[side]))
		sk.set_bone_global_pose(foot, Transform3D(tilt * ankle.basis, sk.get_bone_global_pose(foot).origin))
