extends "res://player/target_dummy.gd"
## Weapon-range target: an armored steel dummy that can stand, run along a track, hop, jump in place or ride a lift.
## maps/gunrange.gd creates them from the layout. Motion uses player speeds and the Q3 jump (270 ups, 800 gravity).

const MODEL := preload("res://models/props/target.glb")
const U := 32.0
const JUMP_SPEED := 270.0 / U
const GRAVITY := 800.0 / U
const JUMP_PAUSE := 0.35               # Seconds on the ground between two jumps in place.

var kind := "still"                    # still, move, hop, jump, lift.
var from := 0.0                        # Track ends: x for move/hop, height for lift.
var to := 0.0
var speed := 0.0                       # m/s along the track.
var _home := Vector3.ZERO
var _time := 0.0
var _flash_mat: StandardMaterial3D
var _meshes: Array[MeshInstance3D] = []


## spec: [x, y, z, kind, from, to, speed in ups] as in tools/layouts/gunrange.py.
func setup(spec: Array) -> void:
	_home = Vector3(spec[0], spec[1], spec[2])
	position = _home
	kind = spec[3]
	if spec.size() > 4:
		from = float(spec[4])
		to = float(spec[5])
		speed = float(spec[6]) / U
	_time = randf() * 3.0
	set_physics_process(kind != "still")


func _build_look() -> void:
	var model := MODEL.instantiate()
	add_child(model)
	for mi: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		_meshes.append(mi)
	Fx.mark_figure(model)
	_flash_mat = Fx.material(Color.WHITE, 0.55)


func _show_flash() -> void:
	var overlay: Material = _flash_mat if _flash > 0.0 else null
	for mi in _meshes:
		mi.material_overlay = overlay


func _physics_process(delta: float) -> void:
	_time += delta
	position = place_at(_time)


## Position after t seconds; pure so tests can check the path.
func place_at(t: float) -> Vector3:
	var p := _home
	match kind:
		"move", "hop":
			p.x = from + pingpong(t * speed, to - from)
			if kind == "hop":
				p.y += _jump_height(fmod(t, 2.0 * JUMP_SPEED / GRAVITY))
		"jump":
			p.y += _jump_height(fmod(t, 2.0 * JUMP_SPEED / GRAVITY + JUMP_PAUSE))
		"lift":
			p.y = from + pingpong(t * speed, to - from)
	return p


static func _jump_height(t: float) -> float:
	return maxf(JUMP_SPEED * t - 0.5 * GRAVITY * t * t, 0.0)
