extends Node3D
## What moves in the sky of maps/storm_sky.gdshader: shreds of cloud rushing up past the falling ship, pieces of the
## station drifting into the eye, and lightning in the clouds. Three draw calls, all beyond the outer walls, so nothing
## ever hides a player. The shaders do the moving. Written into the scene by tools/mapgen.py.

const STREAKS := 70
const WRECKS := 46
const FLASHES := 8
const FAR := 640.0                # Distance of the eye for the wrecks, inside every camera's range.
const EVERYWHERE := AABB(Vector3.ONE * -10000.0, Vector3.ONE * 20000.0)      # The shaders move things, so never cull.

var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		return
	_rng.seed = 11
	var sky: ShaderMaterial = (get_node("../WorldEnvironment") as WorldEnvironment).environment.sky.sky_material
	var eye: Vector3 = (sky.get_shader_parameter("planet_dir") as Vector3).normalized()
	var star: Vector3 = (sky.get_shader_parameter("star_dir") as Vector3).normalized()
	_add_streaks()
	_add_wrecks(eye, star)
	_add_lightning(eye)


func _add_streaks() -> void:
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE
	var mm := _multimesh(quad, STREAKS)
	for i in STREAKS:
		var side := -1.0 if i % 2 else 1.0
		var at := Vector3(_rng.randf_range(-70.0, 130.0), 0.0, side * _rng.randf_range(42.0, 110.0))
		if i % 5 == 0:                # Some ahead of the bow.
			at = Vector3(_rng.randf_range(95.0, 170.0), 0.0, _rng.randf_range(-60.0, 60.0))
		mm.set_instance_transform(i, Transform3D(Basis.IDENTITY, at))
		mm.set_instance_custom_data(i, Color(_rng.randf(), _rng.randf_range(12.0, 30.0), _rng.randf_range(4.0, 11.0), _rng.randf()))
	_show("Streaks", mm, preload("res://maps/storm_streak.gdshader"))


func _add_wrecks(eye: Vector3, star: Vector3) -> void:
	var mm := _multimesh(_fragment(), WRECKS)
	var right := eye.cross(Vector3.UP).normalized()
	var up := right.cross(eye)
	for i in WRECKS:
		var a := _rng.randf() * TAU
		var spread := right * cos(a) * _rng.randf_range(0.15, 0.62) + up * absf(sin(a)) * _rng.randf_range(0.05, 0.42)
		mm.set_instance_transform(i, Transform3D(Basis.IDENTITY, (eye + spread).normalized() * _rng.randf_range(300.0, 560.0)))
		mm.set_instance_custom_data(i, Color(_rng.randf(), _rng.randf_range(0.03, 0.16), 0.5 + 2.6 * pow(_rng.randf(), 3.0), 0.0))
	var mat := _show("Wrecks", mm, preload("res://maps/storm_wreck.gdshader"))
	mat.set_shader_parameter("eye", eye * FAR)
	mat.set_shader_parameter("star", star)


## A torn girder frame with a few plates still on it, about 8 m long.
func _fragment() -> ArrayMesh:
	var st := SurfaceTool.new()
	for part: Array in [[Vector3(0, 0, -1.2), Vector3(8, 0.5, 0.5)], [Vector3(-0.8, 0, 1.2), Vector3(6, 0.5, 0.5)],
			[Vector3(-3, 0, 0), Vector3(0.4, 0.4, 2.8)], [Vector3(-0.4, 0, 0), Vector3(0.4, 0.4, 2.8)], [Vector3(1.8, 0, 0), Vector3(0.4, 0.4, 2.8)],
			[Vector3(-1.8, 0.3, 0.1), Vector3(2.2, 0.15, 3.4)], [Vector3(1.0, -0.4, -1.0), Vector3(1.8, 1.4, 0.15)]]:
		var box := BoxMesh.new()
		box.size = part[1]
		st.append_from(box, 0, Transform3D(Basis.IDENTITY, part[0]))
	return st.commit()


## Same flashes as on the night side of the planet, but in the clouds beside and behind the storm.
func _add_lightning(eye: Vector3) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in FLASHES:
		var turn := deg_to_rad(60.0 + 240.0 * (i + _rng.randf_range(0.1, 0.9)) / FLASHES)
		var d := Vector3(eye.x, 0.0, eye.z).normalized().rotated(Vector3.UP, turn)
		d = (d + Vector3.UP * _rng.randf_range(0.02, 0.22)).normalized()
		var size := _rng.randf_range(0.12, 0.24)
		var e1 := d.cross(Vector3.UP).normalized() * size * 1.5
		var e2 := Vector3.UP * size
		st.set_color(Color(_rng.randf(), 0, 0))
		for c: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, -1), Vector2(1, 1), Vector2(-1, 1)]:
			st.set_uv(c)
			st.add_vertex(d + e1 * c.x + e2 * c.y)
	var mat := _show("Lightning", st.commit(), preload("res://maps/planet_lightning.gdshader"))
	mat.render_priority = -100       # Before other transparent things: it is the farthest.


func _multimesh(mesh: Mesh, count: int) -> MultiMesh:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = mesh
	mm.instance_count = count
	return mm


func _show(title: String, what: Resource, shader: Shader) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = shader
	var node: GeometryInstance3D
	if what is MultiMesh:
		node = MultiMeshInstance3D.new()
		node.multimesh = what
	else:
		node = MeshInstance3D.new()
		node.mesh = what
	node.name = title
	node.material_override = mat
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.custom_aabb = EVERYWHERE
	add_child(node)
	return mat
