extends StaticBody3D
## Player-sized practice dummy (32x32x56u) displays damage and respawns after defeat.

@export var max_health := 200.0
@export var respawn_time := 1.5

const SIZE := Vector3(1.0, 1.75, 1.0)

var health := 0.0
var total_damage := 0.0          # Accumulated damage, exposed to tests.
var _pending := 0.0              # Combine same-frame pellet damage into one number.
var _mat: StandardMaterial3D
var _hp_label: Label3D
var _flash := 0.0


func _ready() -> void:
	health = max_health
	add_to_group("damageable")
	var shape := BoxShape3D.new()
	shape.size = SIZE
	var cs := CollisionShape3D.new()
	cs.shape = shape
	cs.position.y = SIZE.y * 0.5
	add_child(cs)

	_build_look()

	_hp_label = Label3D.new()
	_hp_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_hp_label.position.y = SIZE.y + 0.4
	_hp_label.pixel_size = 0.006
	_hp_label.font_size = 64
	_hp_label.outline_size = 12
	add_child(_hp_label)
	_update_label()


## Plain test box; player/range_dummy.gd replaces it with a model.
func _build_look() -> void:
	_mat = StandardMaterial3D.new()
	_mat.albedo_color = Color(0.75, 0.2, 0.2)
	var mesh := BoxMesh.new()
	mesh.size = SIZE
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = _mat
	mi.position.y = SIZE.y * 0.5
	add_child(mi)
	# Eyes indicate facing direction.
	var eye := MeshInstance3D.new()
	var em := BoxMesh.new()
	em.size = Vector3(0.6, 0.12, 0.05)
	eye.mesh = em
	eye.position = Vector3(0, 1.5, 0.51)
	eye.material_override = Fx.glow_material(Color(1, 0.9, 0.3), 2.0)
	add_child(eye)


## White while _flash runs after a hit.
func _show_flash() -> void:
	_mat.albedo_color = Color(1, 1, 1) if _flash > 0.0 else Color(0.75, 0.2, 0.2)


## Subtract health and display damage; reset at zero.
func take_damage(amount: float, attacker: Node, _dir: Vector3, _weapon := "", _splash := false) -> void:
	if health <= 0.0 or amount <= 0.0:
		return
	health -= amount
	total_damage += amount
	_pending += amount
	_flash = 0.1
	if attacker and attacker.has_method("on_hit_other"):
		attacker.on_hit_other(amount)
	_update_label()
	if health <= 0.0:
		_die()


## Damage AABB.
func get_damage_aabb() -> AABB:
	return AABB(global_position - Vector3(SIZE.x * 0.5, 0, SIZE.z * 0.5), SIZE)


## Origin used for radius-damage calculations.
func get_damage_origin() -> Vector3:
	return global_position + Vector3.UP * (24.0 / 32.0)


func _process(delta: float) -> void:
	if _pending > 0.0:
		_spawn_number(_pending)
		_pending = 0.0
	_flash = maxf(_flash - delta, 0.0)
	_show_flash()


func _spawn_number(amount: float) -> void:
	var l := Label3D.new()
	l.text = "%d" % roundi(amount)
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = true
	l.font_size = 96
	l.pixel_size = 0.006
	l.outline_size = 16
	l.modulate = Color(1, 0.85, 0.3) if amount < 100 else Color(1, 0.4, 0.3)
	l.position = Vector3(randf_range(-0.3, 0.3), SIZE.y + 0.8, randf_range(-0.3, 0.3))
	add_child(l)
	var t := l.create_tween().set_parallel(true)
	t.tween_property(l, "position:y", l.position.y + 1.0, 0.8)
	t.tween_property(l, "modulate:a", 0.0, 0.8).set_delay(0.3)
	t.chain().tween_callback(l.queue_free)


func _update_label() -> void:
	_hp_label.text = "%d" % maxi(ceili(health), 0)


func _die() -> void:
	visible = false
	collision_layer = 0
	remove_from_group("damageable")
	await get_tree().create_timer(respawn_time).timeout
	health = max_health
	visible = true
	collision_layer = 1
	add_to_group("damageable")
	_update_label()
