extends Node3D
## First-person presentation for weapon_manager.gd, added as its "View" child on players this machine simulates:
## the cached viewmodels and their pose (lowering while switching, recoil, FOV correction), muzzle flash, gauntlet
## rotor, powerup shell, the lightning beam and rail trail, and the hit tone / crosshair flash. Bots get beam and trail only.
## The manager keeps combat timing, ammo and hits and calls on_fire / show_beam / on_hit / select here; this node
## never changes combat state.

const WeaponModels := preload("res://weapons/weapon_models.gd")
const PowerupFx := preload("res://weapons/powerup_fx.gd")
const U := 32.0
# Muzzle position in camera space: at VIEW_FOV it lands lower right on screen, where Q3 draws the gun barrel.
const VIEW_MUZZLE := Vector3(0.118, -0.1, -0.42)
const VIEW_REAR := 0.17          # Farthest a gun's rear end may sit ahead of the eye; short guns move closer.
const VIEW_YAW := 3.0            # Slight muzzle convergence toward the crosshair, in degrees.
const VIEW_SCALE := 0.45
const VIEW_FOV := 90.0           # cg_fov the viewmodel is drawn for; its screen size ignores the FOV setting.
const SPIN_SPEED := 40.0         # Gauntlet rotor speed in radians/s.
const FLASH := 0.085            # Radius of the muzzle flash in meters; it must show past a wide barrel.
const FLASHES := {"sg": 0.13, "gl": 0.15, "rl": 0.17, "rg": 0.12}
const BEAM_RANGE := 768.0        # Lightning gun range in units, for redrawing the beam as the view turns.

var weapons: Node3D              # The owning weapon_manager.gd.
var player: CharacterBody3D
var camera: Camera3D
var models: Array[Node3D] = []   # One hidden first-person model per weapon (humans only).
var hit_time := 0.0              # Crosshair hit flash left, in seconds (ui/game_hud.gd).

var _view_root: Node3D
var _view_poses: Array[Transform3D] = []  # Resting viewmodel transform per weapon.
var _muzzle_flash: MeshInstance3D
var _spin := 0.0                 # Current gauntlet rotor angular speed.
var _flash_time := 0.0
var _recoil := 0.0
var _beam: Node3D                # From the gun the shooter sees, or from a bot's hand.
var _hand_beam: Node3D           # Split screen: the same beam from the character's hand, for the other player.
var _beam_time := 0.0
var _trails: Array[Array] = []   # Rail shots [end, color] to draw this frame.
var _layers := 0                 # Split screen: render layer of this player's own view.
var _hit_damage := 0.0           # Damage dealt this frame for aggregated hit audio.
var _shell := ""                 # Powerup look currently applied to the viewmodel.


## Build the view for manager w; humans get viewmodels, bots only the beam line.
func setup(w: Node3D) -> void:
	weapons = w
	player = w.player
	camera = w.camera
	if not player.is_bot:
		_build_viewmodels()
	_beam = _make_beam()
	process_priority = 10           # After ui/split_view.gd has moved its cameras: lines start at the gun as drawn.


## A shot left the gun: kick the view back and flash the muzzle (not for beams or melee).
func on_fire(d: Dictionary) -> void:
	_recoil = 1.0
	if d.type != "beam" and d.type != "melee":
		_flash_time = 0.05
		if _muzzle_flash:
			_muzzle_flash.scale = Vector3.ONE * flash_radius(d)
			_muzzle_flash.set_instance_shader_parameter("seed", randf())
			_muzzle_flash.set_instance_shader_parameter("tint", Fx.flash_color(d.color))
		if _muzzle_flash == null or _layers:        # The gun in the hands of a bot, or of the other player in split screen.
			Fx.muzzle_flash(weapons.world_root(), _hand(), d.color, flash_radius(d) * 1.6, _body_layer() if _layers else 1)


static func flash_radius(d: Dictionary) -> float:
	return FLASHES.get(d.id, FLASH)


## Lightning beam, held 0.1 s and redrawn every frame.
func show_beam() -> void:
	_beam_time = 0.1


## Rail trail to end, drawn with the next frame.
func show_trail(end: Vector3, color: Color) -> void:
	_trails.append([end, color])


func _make_beam() -> Node3D:
	var line := Fx.make_line(self, WeaponDefs.LIST[WeaponDefs.index_of("lg")].color)
	line.top_level = true           # Use world coordinates so effects do not move with the player.
	line.visible = false
	return line


func stop_beam() -> void:
	_beam_time = 0.0


## Targets report hits: flash the crosshair and aggregate same-frame damage into one hit sound.
func on_hit(amount: float) -> void:
	hit_time = 0.12
	_hit_damage += maxf(amount, 1.0)


## Show only the held weapon's model and move the flash to its muzzle.
func select(index: int) -> void:
	for i in models.size():
		models[i].visible = i == index
	if _muzzle_flash and index < models.size():
		_muzzle_flash.position = WeaponModels.muzzle_of(models[index])


## The player's camera where it is drawn this frame, between two physics steps.
func _eye() -> Transform3D:
	return player.get_global_transform_interpolated() * player.head.transform * camera.transform


## World position on screen where trails and beams start: the viewmodel muzzle, or a bot's hand.
func muzzle() -> Vector3:
	if _view_root == null:
		return _hand()
	var cam := _view_root.get_parent() as Camera3D
	return (_eye() if cam == camera else cam.global_transform) * _view_root.transform * _muzzle_flash.position


## Muzzle of the gun the character holds; just ahead of the eye without a visible model.
func _hand() -> Vector3:
	var eye := _eye()
	var net := player.get_node_or_null("Net")
	var hand: Vector3 = net.muzzle() if net else Vector3.INF
	return hand if hand != Vector3.INF and hand.distance_to(eye.origin) < 1.5 else eye * Vector3(0, -0.15, -0.4)


## Split screen reparents viewmodels under their own follow camera and isolates them with render layers.
func attach(cam: Camera3D, layers: int) -> void:
	if _view_root == null:
		return
	_layers = layers
	_hand_beam = _make_beam()
	(_beam.get_node("Mesh") as MeshInstance3D).layers = layers
	(_hand_beam.get_node("Mesh") as MeshInstance3D).layers = _body_layer()
	_view_root.reparent(cam, false)
	for v in _view_root.find_children("*", "VisualInstance3D", true, false):
		v.layers = layers


## ui/split_view.gd hides BODY_LAYER + i from player i, two layers above VIEW_LAYER + i.
func _body_layer() -> int:
	return _layers << 2


func _process(delta: float) -> void:
	if _view_root:
		_view_root.visible = not player.dead
		var shell := PowerupFx.look_of(player)      # CG_AddWeaponWithPowerups draws the shell on the held gun too.
		if shell != _shell:
			_shell = shell
			for m in models:
				PowerupFx.apply(m, shell)
	_recoil = move_toward(_recoil, 0.0, delta * 6.0)
	_flash_time = maxf(_flash_time - delta, 0.0)
	_beam_time = maxf(_beam_time - delta, 0.0)
	hit_time = maxf(hit_time - delta, 0.0)
	if _hit_damage > 0.0 and player.is_local():
		# Quake Live-style hit pitch decreases as damage increases.
		var level := 1 if _hit_damage >= 75.0 else 2 if _hit_damage >= 50.0 else 3 if _hit_damage >= 25.0 else 4
		Sfx.play("hit_%d" % level, -2.0)
	_hit_damage = 0.0                        # Bots do not need local hit tones.
	if _muzzle_flash:
		_muzzle_flash.visible = _flash_time > 0.0
	_update_spin(delta)
	var current: int = weapons.current
	if _view_root and current < _view_poses.size():
		# Widening x/y by the FOV ratio cancels the perspective change, so the muzzle stays a real world position.
		var cam := _view_root.get_parent() as Camera3D
		# VIEW_MUZZLE was set on a view whose width followed VIEW_FOV, so wide screens scale by their aspect.
		var screen := cam.get_viewport().get_visible_rect().size
		var k := maxf(screen.x / screen.y, 1.0) * tan(deg_to_rad(cam.fov) * 0.5) / tan(deg_to_rad(Settings.vertical_fov(VIEW_FOV)) * 0.5)
		var pose := _view_poses[current].translated(Vector3(0, -0.15 * weapons.view_lower(), 0.03 * _recoil))
		_view_root.transform = Transform3D(Basis.from_scale(Vector3(k, k, 1.0)), Vector3.ZERO) * pose
	_draw_lines()


## Beam and trails, once the gun is in its place for this frame.
func _draw_lines() -> void:
	for t in _trails:
		Fx.trail(weapons.world_root(), muzzle(), t[0], t[1], 0.6, _layers if _layers else 1)
		if _layers:
			Fx.trail(weapons.world_root(), _hand(), t[0], t[1], 0.6, _body_layer())
	_trails.clear()
	if _beam_time > 0.0:
		var eye := _eye()
		var end := eye * Vector3(0, 0, -BEAM_RANGE / U)
		var hit := Damage.trace(get_world_3d(), eye.origin, end, [player.get_rid()])
		if not hit.is_empty():
			end = hit.position
		Fx.set_line(_beam, muzzle(), end)
		if _hand_beam:
			Fx.set_line(_hand_beam, _hand(), end)
	else:
		_beam.visible = false
		if _hand_beam:
			_hand_beam.visible = false


## Cache one hidden first-person model per weapon under the camera and show only the selected one.
func _build_viewmodels() -> void:
	_view_root = Node3D.new()
	camera.add_child(_view_root)
	for d in WeaponDefs.LIST:
		var m := WeaponModels.make_model(d)
		m.visible = false
		_view_root.add_child(m)
		models.append(m)
		_view_poses.append(_view_pose(m))
	_muzzle_flash = Fx.blast(Color.WHITE, FLASH)
	_muzzle_flash.set_instance_shader_parameter("age", 0.12)
	_muzzle_flash.set_instance_shader_parameter("pull", 0.0)
	_muzzle_flash.visible = false
	var light := OmniLight3D.new()         # Lights up the walls around the gun for the moment of the shot.
	light.light_color = Color(1.0, 0.8, 0.5)
	light.omni_range = 5.0
	light.light_energy = 0.9
	_muzzle_flash.add_child(light)
	_view_root.add_child(_muzzle_flash)


## Resting camera-space transform that puts the muzzle at VIEW_MUZZLE's screen position.
static func _view_pose(model: Node3D) -> Transform3D:
	var muzzle_at := WeaponModels.muzzle_of(model)
	var rear := 0.0
	for mi: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		rear = maxf(rear, (WeaponModels.xform_to(model, mi) * mi.get_aabb()).end.z)
	var depth := minf(-VIEW_MUZZLE.z, (rear - muzzle_at.z) * VIEW_SCALE + VIEW_REAR)
	var at := VIEW_MUZZLE * (depth / -VIEW_MUZZLE.z)
	var b := Basis(Vector3.UP, deg_to_rad(VIEW_YAW)).scaled(Vector3.ONE * VIEW_SCALE)
	return Transform3D(b, at - b * muzzle_at)


## Spin the gauntlet rotor while firing and coast down after release.
func _update_spin(delta: float) -> void:
	if models.is_empty():
		return
	var current: int = weapons.current
	var target := SPIN_SPEED if WeaponDefs.LIST[current].id == "gauntlet" and player.input_fire() and not player.dead else 0.0
	_spin = move_toward(_spin, target, delta * (SPIN_SPEED * 4.0 if target > 0.0 else SPIN_SPEED * 1.5))
	if _spin > 0.0:
		var sp := models[current].find_child("Spin", true, false) as Node3D
		if sp:
			sp.rotate_object_local(Vector3.FORWARD, _spin * delta)
