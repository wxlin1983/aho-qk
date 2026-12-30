extends Node3D
## Rocket/plasma/grenade simulation based on Q3 G_RunMissile / G_MissileImpact / G_BounceMissile.
## Projectiles are ray-tested points; direct collision excludes the shooter, but splash can damage them.

const U := 32.0
const BOUNCE_KEEP := 0.65        # EF_BOUNCE_HALF
const REST_SPEED := 40.0         # Stop grounded grenades below 40u/s.

var def: Dictionary
var shooter: Node3D
var vel := Vector3.ZERO          # m/s
var life := 10.0
var resting := false
## Shooter-assigned network ID; visual_only projectiles wait for authoritative explosion notifications.
var net_id := 0
var damage_scale := 1.0          # fire_rocket etc.: quad is applied when the missile is launched.
var shot_id := 0                 # Accuracy bookkeeping.
var visual_only := false
## Server copy of a remote projectile: deals damage and relays its impact while drawing nothing.
var quiet := false
var _exclude: Array[RID] = []
var _grenade: Node3D

## Shared by all projectiles and kept for good: a shader is dropped with its last material, so a new material for
## each shot compiled it again (about 1.5 ms) whenever no other projectile was in the air.
static var _steel_material: StandardMaterial3D
static var _rocket_mesh: CylinderMesh
static var _grenade_mesh: CapsuleMesh
static var _band_mesh: CylinderMesh


## Set weapon, shooter, origin, and direction before adding to the tree.
func setup(weapon: Dictionary, from: Node3D, pos: Vector3, dir: Vector3) -> void:
	def = weapon
	shooter = from
	position = pos
	vel = dir.normalized() * float(def.speed) / U
	life = def.get("life", 10.0)
	if shooter is CollisionObject3D:
		_exclude = [shooter.get_rid()]


func _ready() -> void:
	add_to_group("projectiles")
	if quiet:
		return
	var color: Color = def.color
	match def.proj:
		"rocket":
			if _rocket_mesh == null:
				_rocket_mesh = CylinderMesh.new()
				_rocket_mesh.top_radius = 0.05
				_rocket_mesh.bottom_radius = 0.05
				_rocket_mesh.height = 0.35
				_rocket_mesh.material = _steel()
			var body := MeshInstance3D.new()
			body.mesh = _rocket_mesh
			body.rotation.x = -PI / 2.0
			add_child(body)
			Fx.mark_figure(self)
			var flame := Fx.glow(color, 0.3)
			flame.position.z = 0.2
			add_child(flame)
			var tail := Fx.tail(color, 0.9, 0.055)
			tail.position.z = 0.18
			add_child(tail)
		"plasma":
			add_child(Fx.glow(color, 0.42))
		"grenade":
			_grenade = _make_grenade(color)
			add_child(_grenade)
	_face_velocity()


static func _steel() -> StandardMaterial3D:
	if _steel_material == null:
		_steel_material = StandardMaterial3D.new()
		_steel_material.albedo_color = Color(0.24, 0.25, 0.25)
		_steel_material.metallic = 0.6
		_steel_material.roughness = 0.4
	return _steel_material


## Dark steel capsule with a glowing band in the weapon's color, which keeps it visible on the floor.
static func _make_grenade(color: Color) -> Node3D:
	if _grenade_mesh == null:
		_grenade_mesh = CapsuleMesh.new()
		_grenade_mesh.radius = 0.075
		_grenade_mesh.height = 0.26
		_grenade_mesh.radial_segments = 16
		_grenade_mesh.rings = 4
		_grenade_mesh.material = _steel()
		_band_mesh = CylinderMesh.new()
		_band_mesh.top_radius = 0.082
		_band_mesh.bottom_radius = 0.082
		_band_mesh.height = 0.055
		_band_mesh.radial_segments = 16
		_band_mesh.material = Fx.glow_material(color, 2.5)       # Only one weapon fires grenades.
	var root := Node3D.new()
	for mesh: Mesh in [_grenade_mesh, _band_mesh]:
		var part := MeshInstance3D.new()
		part.mesh = mesh
		root.add_child(part)
	Fx.mark_figure(root)
	return root


## A flying grenade tumbles as fast as it moves; one that has come to rest lies still.
func _process(delta: float) -> void:
	if _grenade and not resting:
		_grenade.rotate_x(-vel.length() * delta * 0.9)


## Q3 MISSILE_PRESTEP_TIME advances 50 ms at launch so projectiles do not emerge inside the muzzle.
func prestep(seconds: float) -> void:
	step(seconds)
	# Enable physics interpolation for smooth flight and reset on spawn to avoid sliding from origin.
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_ON
	reset_physics_interpolation()


func _physics_process(delta: float) -> void:
	step(delta)


## Advance delta seconds and explode on collision; used for prestep and physics updates.
func step(delta: float) -> void:
	if not is_inside_tree() or is_queued_for_deletion():
		return
	life -= delta
	if life <= 0.0:
		if visual_only:
			queue_free()
		else:
			explode(global_position, null, Vector3.UP)
		return
	if resting:
		return
	if def.get("gravity", false):
		vel.y -= 800.0 / U * delta

	var from := global_position
	var to := from + vel * delta
	var hit := Damage.trace(get_world_3d(), from, to, _exclude)
	if hit.is_empty():
		global_position = to
		_face_velocity()
		return

	var col: Object = hit.collider
	var n: Vector3 = hit.normal
	if visual_only and not (def.get("bounce", false) and not col.has_method("take_damage")):
		# On visual collision, stop/hide until the server supplies the actual explosion point.
		global_position = hit.position
		resting = true
		visible = false
		life = minf(life, 1.0)
		return
	if def.get("bounce", false) and not col.has_method("take_damage"):
		# G_BounceMissile reflects velocity and retains 65% speed.
		vel = (vel - 2.0 * vel.dot(n) * n) * BOUNCE_KEEP
		global_position = hit.position + n * (1.0 / U)
		if n.y > 0.2 and vel.length() * U < REST_SPEED:
			resting = true
			vel = Vector3.ZERO
		return
	explode(hit.position + n * (1.0 / U), col, vel.normalized())


## G_MissileImpact deals full direct damage and splash to other targets without double counting.
func explode(pos: Vector3, direct: Object, dir: Vector3) -> void:
	if not is_instance_valid(shooter):
		# If the shooter left or a bot yielded, render the explosion without dealing damage,
		# otherwise the server could incorrectly credit it to the host.
		if not quiet:
			Fx.explosion(get_parent(), pos, float(def.radius) / U, def.color)
		queue_free()
		return
	_deal(pos, direct, dir)
	if not quiet:
		var r: float = float(def.radius) / U
		Fx.explosion(get_parent(), pos, r, def.color)
	if net_id > 0 and shooter.has_method("online_game"):
		var game: Node = shooter.online_game()
		if game and game.multiplayer.is_server():
			game.shot_fx.send_explosion(net_id, pos, game.id_of(shooter))
		elif game:
			game.shot_fx.predicted_impact(net_id, pos, game.id_of(shooter))
	queue_free()


func _deal(pos: Vector3, direct: Object, dir: Vector3) -> void:
	var direct_node: Node = direct as Node
	var w: Node = shooter.get_node_or_null("Weapons")
	if w and w.has_method("begin_shot"):
		w.begin_shot(def.id, shot_id)
	if direct_node and direct_node.has_method("take_damage"):
		direct_node.take_damage(float(def.damage) * damage_scale, shooter, dir, def.id)
	else:
		direct_node = null
	Damage.radius_damage(self, pos, shooter, float(def.splash) * damage_scale, float(def.radius), direct_node, def.id)
	if w and w.has_method("end_shot"):
		w.end_shot()


## Apply the shooter's online explosion notification.
func explode_visual(pos: Vector3) -> void:
	Fx.explosion(get_parent(), pos, float(def.radius) / U, def.color)
	queue_free()


func _face_velocity() -> void:
	if vel.length_squared() < 1e-6 or not is_inside_tree():
		return
	var up := Vector3.UP if absf(vel.normalized().y) < 0.99 else Vector3.RIGHT
	global_basis = Basis.looking_at(vel, up)
