extends MultiMeshInstance3D
## Bullet holes and scorch marks of one world, drawn in a single call. The oldest one makes room for the next, and all
## of them fade by themselves. Fx.mark() finds or creates the node.

const GROUP := "fx_marks"
const SHADER := preload("res://weapons/fx_marks.gdshader")
const COUNT := 160
const HOLD := 8.0                      # Seconds at full strength ...
const FADE := 2.0                      # ... and until gone.
const LIFT := 0.006                    # Meters off the wall, against flicker.

var _next := 0
var _clock := 0.0
var _last := -INF                      # When the newest mark was made.
var _mat := ShaderMaterial.new()


func _init() -> void:
	name = "Marks"
	add_to_group(GROUP)
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	top_level = true
	# Marks appear anywhere on the map, so culling by the bounds of the first few would lose the rest.
	custom_aabb = AABB(Vector3.ONE * -500.0, Vector3.ONE * 1000.0)
	_mat.shader = SHADER
	_mat.set_shader_parameter("hold", HOLD)
	_mat.set_shader_parameter("fade", FADE)
	material_override = _mat
	var quad := QuadMesh.new()
	quad.size = Vector2(2.0, 2.0)
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_custom_data = true
	multimesh.mesh = quad
	multimesh.instance_count = COUNT
	multimesh.visible_instance_count = 0
	set_process(false)


func add(pos: Vector3, normal: Vector3, radius: float, scorch: bool) -> void:
	var up := Vector3.UP if absf(normal.y) < 0.9 else Vector3.RIGHT
	var turned := Basis.looking_at(-normal, up) * Basis(Vector3.BACK, randf() * TAU)       # The quad faces +Z.
	multimesh.set_instance_transform(_next, Transform3D(turned.scaled_local(Vector3.ONE * radius), pos + normal * LIFT))
	multimesh.set_instance_custom_data(_next, Color(_clock, randf(), 1.0 if scorch else 0.0, 0.0))
	_next = (_next + 1) % COUNT
	multimesh.visible_instance_count = COUNT if _next == 0 else maxi(multimesh.visible_instance_count, _next)
	_last = _clock
	visible = true
	set_process(true)


## Marks that can still be seen.
func count() -> int:
	return multimesh.visible_instance_count if visible else 0


func _process(delta: float) -> void:
	_clock += delta
	_mat.set_shader_parameter("now", _clock)
	if _clock - _last > HOLD + FADE:       # Nothing left to draw: start over, which also keeps the clock short.
		visible = false
		multimesh.visible_instance_count = 0
		_next = 0
		_clock = 0.0
		set_process(false)
