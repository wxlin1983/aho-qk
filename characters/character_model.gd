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
var current_anim := ""
var _look := ""                        # Powerup look applied to the body and held weapon.
var _quad_light: OmniLight3D
var _shadow := GroundShadow.new()

var _prev_pos := Vector3.INF
var _vel := Vector3.ZERO               # Smoothed visual velocity in m/s, estimated from displacement.
var _air_time := 0.0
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
	if player == null or not visible:
		_prev_pos = Vector3.INF
		return
	_update_motion(delta)
	_update_weapon()
	_update_look()
	rotation.y = player.head.rotation.y
	aim.pitch = player.camera.rotation.x
	_shadow.layers = render_layers
	_shadow.follow(player.get_global_transform_interpolated().origin, [player.get_rid()])
	if _look == "invis":
		_shadow.visible = false


## Derive animation from displacement because remote players only supply visual positions:
##   enter air after 0.12 s off the floor to suppress flicker on steps and small hops.
##   Select crouch/crouch_walk while crouched, run while moving, otherwise idle.
##   Scale run playback by speed and reverse it when travel differs from facing by over 108 degrees.
##   Turn legs toward travel up to MAX_LEG_TURN; AimModifier counter-rotates the torso toward the crosshair.
func _update_motion(delta: float) -> void:
	var pos := player.global_position
	if _prev_pos != Vector3.INF and delta > 0.0:
		var v := (pos - _prev_pos) / delta
		if v.length() < 60.0:                          # Treat excessive displacement as a respawn teleport.
			_vel = _vel.lerp(v, clampf(delta * 15.0, 0.0, 1.0))
	_prev_pos = pos
	# Use physics grounding for simulated bots and vertical motion for remote players.
	var grounded: bool = player.is_on_floor() if player.is_simulated() else absf(_vel.y) < 1.5
	_air_time = 0.0 if grounded else _air_time + delta

	var flat := Vector3(_vel.x, 0, _vel.z)
	var speed := flat.length()
	# Reverse playback while moving backward and turn legs toward travel.
	var leg_turn := 0.0
	var backwards := false
	if speed > 0.5:
		var local := flat.rotated(Vector3.UP, -player.head.rotation.y)
		var ang := atan2(-local.x, -local.z)           # Zero faces forward; positive angles face left.
		if absf(ang) > PI * 0.6:
			backwards = true
			ang = wrapf(ang + PI, -PI, PI)
		leg_turn = clampf(ang, -MAX_LEG_TURN, MAX_LEG_TURN)
	aim.leg_turn = lerp_angle(aim.leg_turn, leg_turn, clampf(delta * 10.0, 0.0, 1.0))

	if _air_time > 0.12:
		play("air")
	elif player.crouching:
		if speed > 0.4:
			play("crouch_walk", clampf(speed / CROUCH_WALK_SPEED, 0.5, 2.0) * (-1.0 if backwards else 1.0))
		else:
			play("crouch")
	elif speed > 1.0:
		play("run", clampf(speed / RUN_SPEED, 0.5, 1.8) * (-1.0 if backwards else 1.0))
	else:
		play("idle")


## Replace the held model when Weapons.current changes locally or through network state.
func _update_weapon() -> void:
	var w := int(player.get_node("Weapons").current)
	if w == weapon_index or mount == null:
		return
	weapon_index = w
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
	var _bones := {}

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
		g.basis = Basis(Vector3.UP, leg_turn) * g.basis
		sk.set_bone_global_pose(hips, g)
		g = sk.get_bone_global_pose(spine)
		g.basis = Basis(Vector3.RIGHT, pitch * 0.5) * Basis(Vector3.UP, -leg_turn) * g.basis
		sk.set_bone_global_pose(spine, g)
		g = sk.get_bone_global_pose(chest)
		g.basis = Basis(Vector3.RIGHT, pitch * 0.5) * g.basis
		sk.set_bone_global_pose(chest, g)
