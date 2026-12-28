extends MeshInstance3D
## Lightning on the night side of the planet: a few patches of cloud that flash in turn, as far away as the sky.
## A mesh of its own, because animating maps/space_sky.gdshader would redraw the reflections every frame.
## Everything is one draw call and is built once; the shader does the flashing. Written into the scene by tools/mapgen.py.

const SHADER := preload("res://maps/planet_lightning.gdshader")
const DARK := -0.05              # Storms sit where maps/space_sky.gdshader shows no sunlight.
const TRIES := 1000

@export var storms := 6


func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var env: Environment = (get_node("../WorldEnvironment") as WorldEnvironment).environment
	var sky: ShaderMaterial = env.sky.sky_material
	mesh = _build(sky.get_shader_parameter("planet_dir").normalized(), sky.get_shader_parameter("planet_radius"),
			sky.get_shader_parameter("star_dir").normalized())
	var mat := ShaderMaterial.new()
	mat.shader = SHADER
	mat.render_priority = -100                # Before other transparent things: it is the farthest.
	material_override = mat
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	custom_aabb = AABB(Vector3.ONE * -10000.0, Vector3.ONE * 20000.0)      # Drawn relative to the camera, so never culled.


## Quads on the visible part of the sphere of maps/space_sky.gdshader (center at distance 1, radius s).
## Vertices are lines of sight. UV: -1..1 across the patch. COLOR.r: random number of the storm.
func _build(n: Vector3, radius: float, star: Vector3) -> ArrayMesh:
	var right := n.cross(Vector3.UP).normalized()
	var up := right.cross(n)
	var s := sin(radius)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var placed: Array[Vector3] = []
	for i in TRIES:
		if placed.size() >= storms:
			break
		var p := Vector2.from_angle(rng.randf() * TAU) * sqrt(rng.randf()) * 0.88 * s
		var d := right * p.x + up * p.y + n * sqrt(1.0 - p.length_squared())
		var b := d.dot(n)
		var normal := (d * (b - sqrt(s * s - 1.0 + b * b)) - n) / s
		var size := rng.randf_range(0.11, 0.22) * radius * (1.0 - s) / s        # Share of the disc, whatever its distance.
		if d.y < 0.05 or normal.dot(star) > DARK:                               # Below the horizon the floor hides it.
			continue
		if placed.any(func(o: Vector3) -> bool: return o.distance_to(normal) < size * 1.8):
			continue
		placed.append(normal)
		var e1 := normal.cross(Vector3.UP).normalized() * size * 1.5            # Storms stretch along the cloud bands.
		var e2 := normal.cross(e1).normalized() * size
		st.set_color(Color(rng.randf(), 0, 0))
		for c: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, -1), Vector2(1, 1), Vector2(-1, 1)]:
			var eye := (n + (normal + e1 * c.x + e2 * c.y).normalized() * s).normalized()
			st.set_uv(c)
			st.add_vertex(eye)
	if placed.size() < storms:
		Log.warn("app", "No room for all planet storms: map=%s placed=%d wanted=%d" % [get_parent().name, placed.size(), storms])
	return st.commit()
