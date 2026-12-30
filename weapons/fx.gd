class_name Fx
extends RefCounted
## Procedural effects: primitive meshes, emissive materials and shaders, without texture files.

## Render layer of characters, weapons and pickups. The map stays on layer 1, so maps/map_base.gd can aim lights at
## moving things only: baked lamps do not reach them. Split screen moves local players to layers 11-14 instead
## (ui/split_view.gd).
const FIGURE_LAYER := 1 << 2
const FIGURE_LIGHT_MASK := FIGURE_LAYER | (0b1111 << 10)
const BLAST := preload("res://weapons/fx_blast.gdshader")
const SPARKS := preload("res://weapons/fx_sparks.gdshader")
const BOLT := preload("res://weapons/fx_bolt.gdshader")
const GLOW := preload("res://weapons/fx_glow.gdshader")
const Marks := preload("res://weapons/fx_marks.gd")

static var _quad: QuadMesh             # Shared by every fireball and puff, with its material.
static var _glow_quad: QuadMesh
static var _ribbon: ArrayMesh
static var _bursts := {}               # Spark count -> ArrayMesh.
static var _tails := {}                # [color, length, width] -> ArrayMesh.


## Put every mesh under node on the figure layer and light it from the map's light probes.
static func mark_figure(node: Node, layers := FIGURE_LAYER) -> void:
	for mi: MeshInstance3D in node.find_children("*", "MeshInstance3D", true, false):
		mi.layers = layers
		mi.gi_mode = GeometryInstance3D.GI_MODE_DYNAMIC


## Unlit solid material; alpha below one enables transparency.
static func material(color: Color, alpha := 1.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(color, alpha)
	if alpha < 1.0:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	return m


## Emissive material for projectiles and muzzle flashes.
static func glow_material(color: Color, energy := 2.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.emission_enabled = true
	m.emission = color
	m.emission_energy_multiplier = energy
	return m


## Sphere primitive for explosions, sparks, and projectiles.
static func sphere(radius: float, mat: Material) -> MeshInstance3D:
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	mesh.radial_segments = 12
	mesh.rings = 6
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


## Quad that weapons/fx_blast.gdshader turns into a fireball or smoke; radius in meters.
static func blast(color: Color, radius: float, smoke := false) -> MeshInstance3D:
	if _quad == null:
		_quad = QuadMesh.new()
		_quad.size = Vector2(2.0, 2.0)
		_quad.material = _shader_material(BLAST)
	var mi := _still(_quad)
	mi.scale = Vector3.ONE * radius
	mi.set_instance_shader_parameter("tint", color)
	mi.set_instance_shader_parameter("seed", randf())
	mi.set_instance_shader_parameter("smoke", 1.0 if smoke else 0.0)
	mi.set_instance_shader_parameter("pull", radius * 0.5)
	return mi


## Burst of count streaks that fly out around +Y of the node; speed in m/s.
static func sparks(color: Color, count: int, speed: float, life: float, width := 0.012) -> MeshInstance3D:
	if not _bursts.has(count):
		_bursts[count] = _burst_mesh(count)
	var mi := _still(_bursts[count])
	mi.scale = Vector3.ONE * speed
	mi.set_instance_shader_parameter("tint", color)
	mi.set_instance_shader_parameter("life", life)
	mi.set_instance_shader_parameter("width", width)
	return mi


static func _still(mesh: Mesh) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF      # It never moves; do not slide in from the origin.
	return mi


static func _shader_material(shader: Shader) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = shader
	return m


## One quad per spark; CUSTOM0 holds its velocity (1 = the speed of the burst) and its share of the lifetime.
static func _burst_mesh(count: int) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_custom_format(0, SurfaceTool.CUSTOM_RGBA_FLOAT)
	for i in count:
		var dir := Vector3.UP.rotated(Vector3.RIGHT, randf_range(0.1, 1.45)).rotated(Vector3.UP, TAU * (i + randf()) / count)
		dir *= randf_range(0.35, 1.0)
		var share := randf_range(0.5, 1.0)
		for corner: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 0), Vector2(1, 1), Vector2(0, 1)]:
			st.set_custom(0, Color(dir.x, dir.y, dir.z, share))
			st.set_uv(corner)
			st.add_vertex(Vector3.ZERO)
	st.set_material(_shader_material(SPARKS))
	var mesh := st.commit()
	mesh.custom_aabb = AABB(Vector3.ONE * -0.4, Vector3.ONE * 0.8)          # Scaled by the speed: how far they get.
	return mesh


## Flame behind a rocket: two crossed strips that fade toward the tail, along +Z.
static func tail(color: Color, length: float, width: float) -> MeshInstance3D:
	var key := [color, length, width]
	if not _tails.has(key):
		_tails[key] = _tail_mesh(color, length, width)
	var mi := MeshInstance3D.new()             # Not _still(): it flies.
	mi.mesh = _tails[key]
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


static func _tail_mesh(color: Color, length: float, width: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for side: Vector3 in [Vector3.RIGHT, Vector3.UP]:
		for corner: Vector2 in [Vector2(-1, 0), Vector2(1, 0), Vector2(0, 1)]:
			st.set_color(Color(color, 0.8) if corner.y == 0.0 else Color(color, 0.0))
			st.add_vertex(side * corner.x * width + Vector3.BACK * corner.y * length)
	var m := material(Color.WHITE, 0.99)
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.vertex_color_use_as_albedo = true
	st.set_material(m)
	return st.commit()


## Turn +Y of a node toward normal.
static func _face(node: Node3D, pos: Vector3, normal: Vector3) -> void:
	var size := node.scale
	node.global_transform = Transform3D(Basis(Quaternion(Vector3.UP, normal) if normal.y > -0.999 else Quaternion(Vector3.RIGHT, PI)), pos)
	node.scale = size


## Fireball in the weapon's color, sparks, a flash of light, thin smoke for rockets and grenades, and a scorch mark.
## Everything but the mark is gone within 0.6 s (docs/ART_STYLE.md section 6).
static func explosion(parent: Node, pos: Vector3, radius: float, color: Color) -> void:
	var big := radius >= 1.5
	if big:
		Sfx.play_at("explode", pos, 2.0, randf_range(0.92, 1.05))
	else:
		Sfx.play_at("plasma_hit", pos, -6.0, randf_range(0.9, 1.1))
	var wall := _wall_near(parent, pos)
	var normal: Vector3 = wall.get("normal", Vector3.UP)
	var ball := blast(color, radius * (0.5 if big else 0.6))
	parent.add_child(ball)
	_rest(ball, pos, normal, radius * 0.24, not wall.is_empty())
	var light := OmniLight3D.new()
	light.light_color = color
	light.omni_range = radius * 3.0
	light.light_energy = 3.0
	ball.add_child(light)
	var burst := sparks(color, 26 if big else 8, 24.0 if big else 9.0, 0.55 if big else 0.25, 0.022 if big else 0.012)
	parent.add_child(burst)
	_face(burst, pos, normal)
	var t := ball.create_tween().set_parallel(true)
	t.tween_method(_age.bind(ball), 0.0, 1.0, 0.45 if big else 0.22)
	t.tween_method(_age.bind(burst), 0.0, 0.55, 0.55)
	t.tween_property(light, "light_energy", 0.0, 0.3)
	if big:
		var puff := blast(color, radius * 0.5, true)
		parent.add_child(puff)
		_rest(puff, pos, normal, radius * 0.26, not wall.is_empty())
		t.tween_method(_age.bind(puff), 0.0, 1.0, 0.6)
		t.tween_property(puff, "global_position:y", puff.global_position.y + radius * 0.15, 0.6)
		t.chain().tween_callback(puff.queue_free)
	else:
		t.chain()
	t.tween_callback(burst.queue_free)
	t.tween_callback(ball.queue_free)
	if not wall.is_empty():
		mark(parent, wall.position, normal, radius * (0.24 if big else 0.3), true)


## Put a blast in front of the wall it happened at and let it fade toward that wall.
static func _rest(node: MeshInstance3D, pos: Vector3, normal: Vector3, height: float, at_wall: bool) -> void:
	_face(node, pos + normal * height, normal)
	if at_wall:
		node.set_instance_shader_parameter("lift", height + 0.03)


static func _age(value: float, node: MeshInstance3D) -> void:
	node.set_instance_shader_parameter("age", value)


## Sparks where a shot lands, and a hole if that is a wall. from: where the shot came from, to find the wall.
static func impact(parent: Node, pos: Vector3, color: Color, size := 0.06, from := Vector3.INF) -> void:
	var wall := {}
	if from != Vector3.INF and from.distance_squared_to(pos) > 0.0001:
		var dir := (pos - from).normalized()
		wall = _wall(parent, pos - dir * 0.1, pos + dir * 0.1)
	var normal: Vector3 = wall.get("normal", Vector3.UP)
	var burst := sparks(color, 7, 4.0 + 30.0 * size, 0.25, 0.008)
	parent.add_child(burst)
	_face(burst, pos, normal)
	var glint := blast(color, size * 2.0)
	burst.add_child(glint)
	glint.scale /= burst.scale
	var t := burst.create_tween().set_parallel(true)
	t.tween_method(_age.bind(burst), 0.0, 0.25, 0.25)
	t.tween_method(_age.bind(glint), 0.0, 1.0, 0.12)
	t.chain().tween_callback(burst.queue_free)
	if not wall.is_empty():
		mark(parent, pos, normal, size * 1.4, false)


static func _wall(parent: Node, from: Vector3, to: Vector3) -> Dictionary:
	var world := parent.get_viewport().find_world_3d()
	return Damage.trace_map(world, from, to) if world else {}


## The nearest wall or floor within reach of an explosion.
static func _wall_near(parent: Node, pos: Vector3) -> Dictionary:
	var best := {}
	for dir: Vector3 in [Vector3.DOWN, Vector3.UP, Vector3.LEFT, Vector3.RIGHT, Vector3.FORWARD, Vector3.BACK]:
		var hit := _wall(parent, pos, pos + dir * 0.35)
		if not hit.is_empty() and (best.is_empty() or pos.distance_to(hit.position) < pos.distance_to(best.position)):
			best = hit
	return best


## Leave a mark on a wall. Near an edge it shrinks, or is left out, rather than hang in the air.
static func mark(parent: Node, pos: Vector3, normal: Vector3, radius: float, scorch: bool) -> void:
	if radius > 0.2:
		while not _backed(parent, pos, normal, radius * 0.7):
			radius *= 0.6
			if radius < 0.2:
				return
	var marks: Node = parent.get_tree().get_first_node_in_group(Marks.GROUP)
	if marks == null:
		marks = Marks.new()
		parent.add_child(marks)
	marks.add(pos, normal, radius, scorch)


static func _backed(parent: Node, pos: Vector3, normal: Vector3, reach: float) -> bool:
	var side := normal.cross(Vector3.UP if absf(normal.y) < 0.9 else Vector3.RIGHT).normalized()
	var up := normal.cross(side)
	for corner: Vector3 in [side + up, side - up, -side + up, -side - up]:
		var at := pos + corner * reach
		if _wall(parent, at + normal * 0.05, at - normal * 0.05).is_empty():
			return false
	return true


## Ball of light, radius in meters including the halo.
static func glow(color: Color, radius: float) -> MeshInstance3D:
	if _glow_quad == null:
		_glow_quad = QuadMesh.new()
		_glow_quad.size = Vector2(2.0, 2.0)
		_glow_quad.material = _shader_material(GLOW)
	var mi := MeshInstance3D.new()             # Not _still(): it flies.
	mi.mesh = _glow_quad
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.scale = Vector3.ONE * radius
	mi.set_instance_shader_parameter("tint", color)
	return mi


## Flash at a gun that somebody else holds. Players see their own on the viewmodel (weapons/weapon_view.gd).
static func muzzle_flash(parent: Node, pos: Vector3, color: Color, radius: float, layers := 1) -> void:
	var ball := blast(flash_color(color), radius)
	ball.layers = layers
	ball.set_instance_shader_parameter("pull", 0.0)
	parent.add_child(ball)
	ball.global_position = pos
	var t := ball.create_tween()
	t.tween_method(_age.bind(ball), 0.1, 0.5, 0.06)
	t.tween_callback(ball.queue_free)


static func flash_color(weapon: Color) -> Color:
	return Color(1.0, 0.72, 0.4).lerp(weapon, 0.35)


## Lightning, or a rail trail, between two points; place it with set_line(). Without physics interpolation, which would
## drag it behind the gun.
static func make_line(parent: Node, color: Color, rail := false) -> Node3D:
	if _ribbon == null:
		_ribbon = _ribbon_mesh()
	var line := Node3D.new()
	line.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var mi := _still(_ribbon)
	mi.set_instance_shader_parameter("tint", color)
	mi.set_instance_shader_parameter("rail", 1.0 if rail else 0.0)
	mi.set_instance_shader_parameter("seed", randf())
	mi.name = "Mesh"
	line.add_child(mi)
	parent.add_child(line)
	return line


## Strip from 0 to 1 along -Z; the shader gives it its width. Several pieces, because it turns toward the camera at
## every point and starts right next to it. The bounds have that width, for culling.
static func _ribbon_mesh() -> ArrayMesh:
	const PIECES := 24
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in PIECES:
		for corner: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 0), Vector2(1, 1), Vector2(0, 1)]:
			var t := pow((i + corner.y) / PIECES, 2.0)          # Shorter pieces near the gun.
			st.set_uv(Vector2(corner.x, t))
			st.add_vertex(Vector3(0, 0, -t))
	st.set_material(_shader_material(BOLT))
	var mesh := st.commit()
	mesh.custom_aabb = AABB(Vector3(-0.2, -0.2, -1.0), Vector3(0.4, 0.4, 1.0))
	return mesh


## Stretch a make_line() between a and b.
static func set_line(line: Node3D, a: Vector3, b: Vector3) -> void:
	var d := b - a
	var length := d.length()
	if length < 0.001:
		line.visible = false
		return
	var up := Vector3.UP if absf(d.normalized().y) < 0.99 else Vector3.RIGHT
	line.global_transform = Transform3D(Basis.looking_at(d, up), a)
	(line.get_node("Mesh") as MeshInstance3D).scale = Vector3(1, 1, length)
	line.visible = true


## Fading rail trail.
static func trail(parent: Node, a: Vector3, b: Vector3, color: Color, duration: float, layers := 1) -> void:
	var line := make_line(parent, color, true)
	var mi: MeshInstance3D = line.get_node("Mesh")
	mi.layers = layers
	set_line(line, a, b)
	var t := line.create_tween()
	t.tween_method(_age.bind(mi), 0.0, 1.0, duration)
	t.tween_callback(line.queue_free)


## Warm shaders with tiny invisible objects using the same materials and lighting variants as live effects,
## so compilation happens during startup rather than the first explosion.
## Free the returned node after several frames.
static func warmup(parent: Node, at: Vector3) -> Node3D:
	var root := Node3D.new()
	parent.add_child(root)
	root.global_position = at
	root.add_child(sphere(0.001, material(Color.WHITE, 0.5)))      # Transparent unlit variants.
	root.add_child(glow(Color.WHITE, 0.001))
	root.add_child(blast(Color.WHITE, 0.001))
	root.add_child(sparks(Color.WHITE, 7, 0.001, 1.0, 0.0001))
	root.add_child(tail(Color.WHITE, 0.001, 0.001))
	var marks := Marks.new()                                      # Outside the group, so that no real mark goes into it.
	marks.remove_from_group(Marks.GROUP)
	root.add_child(marks)
	marks.add(at, Vector3.BACK, 0.001, true)
	var shadow: MeshInstance3D = load("res://characters/ground_shadow.gd").new()
	root.add_child(shadow)
	shadow.global_position = at
	shadow.scale = Vector3.ONE * 0.001
	root.add_child(sphere(0.001, glow_material(Color.WHITE)))      # Emissive projectiles, muzzle flashes, and weapon parts.
	root.add_child(sphere(0.001, load("res://items/item_models.gd").glass(Color.WHITE)))     # Health pickup glass.
	var powerup_fx := load("res://weapons/powerup_fx.gd")         # Powerup shells on characters and weapons.
	# On the real meshes: their vertex formats need other pipelines than a sphere, about 7 ms at the first pickup.
	for figure: Node3D in [load("res://characters/character_model.gd").create_model("", Color.WHITE),
			load("res://weapons/weapon_manager.gd").make_model(WeaponDefs.LIST[1])]:
		figure.scale = Vector3.ONE * 0.001
		powerup_fx.apply(figure, "quad")
		root.add_child(figure)
	root.add_child(sphere(0.001, powerup_fx.material("invis")))
	set_line(make_line(root, Color.WHITE), at, at + Vector3(0, 0, -0.001))
	# Warm explosion omni-light variants by reaching nearby geometry with the light's range.
	var light := OmniLight3D.new()
	light.omni_range = 60.0
	light.light_energy = 0.001
	root.add_child(light)
	# Warm damage-number Label3D without depth testing and its glyphs.
	var label := Label3D.new()
	label.text = "0123456789"
	label.no_depth_test = true
	label.font_size = 96
	label.outline_size = 16
	label.pixel_size = 0.00001
	label.modulate = Color(1, 1, 1, 0.01)
	root.add_child(label)
	return root
