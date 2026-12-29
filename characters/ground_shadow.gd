extends MeshInstance3D
## Soft dark spot on the floor under a character. Baked lamps throw no shadows of moving things, which left everyone
## looking afloat; the spot also shows where a jump comes down.

const RADIUS := 0.62
const REACH := 6.0                     # Meters above the floor at which it is gone.
const LIFT := 0.012
const SHADER := """
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_back, fog_disabled, shadows_disabled;
instance uniform float strength = 0.85;
void fragment() {
	float r = length(UV * 2.0 - 1.0);
	ALBEDO = vec3(0.0);
	ALPHA = strength * (1.0 - smoothstep(0.1, 1.0, r));
}
"""

static var _mesh: QuadMesh


func _init() -> void:
	if _mesh == null:
		var shader := Shader.new()
		shader.code = SHADER
		var mat := ShaderMaterial.new()
		mat.shader = shader
		_mesh = QuadMesh.new()
		_mesh.size = Vector2(2.0, 2.0)
		_mesh.orientation = PlaneMesh.FACE_Y
		_mesh.material = mat
	mesh = _mesh
	top_level = true
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## feet: where the character is drawn this frame. The spot spreads and fades with the height above the floor.
func follow(feet: Vector3, exclude: Array[RID]) -> void:
	var hit := Damage.trace_map(get_world_3d(), feet + Vector3.UP * 0.4, feet + Vector3.DOWN * REACH, exclude)
	visible = not hit.is_empty() and hit.normal.y > 0.5
	if not visible:
		return
	var high := clampf((feet.y - hit.position.y) / REACH, 0.0, 1.0)
	var tilt := Basis(Quaternion(Vector3.UP, hit.normal))
	global_transform = Transform3D(tilt.scaled(Vector3.ONE * RADIUS * (1.0 + high)), hit.position + hit.normal * LIFT)
	set_instance_shader_parameter("strength", 0.85 * (1.0 - high) * (1.0 - high))
