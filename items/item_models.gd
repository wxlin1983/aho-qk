extends RefCounted
## Procedural floor-pickup models for health, armor, ammo and powerups: abstract shapes in dark metal with small glowing parts.
##   health: colored glass ball in a steel ring with a solid glowing cross, readable from both sides (Mega adds a halo).
##   armor: beveled chest plate; shards are small faceted crystals.
##   ammo: chamfered metal crate with the projectile symbol on all four sides, so ammo is not told apart by color alone.
##   powerup: a glass crystal inside a glowing ring, holding a thick symbol; the HUD draws the same outlines.
## Each model is one mesh with one surface per material. Meshes are cached for the whole session because every map
## places several copies.

const AMMO_WIDTH := 0.68
const AMMO_HEIGHT := 0.6
const SYMBOL_SIZE := 0.47

## Outlines in a unit box, flattened x, y pairs.
const VEST := [-0.24, -0.5, 0.24, -0.5, 0.4, -0.32, 0.4, 0.02, 0.5, 0.18, 0.5, 0.46, 0.24, 0.5, 0.14, 0.3,
		-0.14, 0.3, -0.24, 0.5, -0.5, 0.46, -0.5, 0.18, -0.4, 0.02, -0.4, -0.32]
const CHEVRON := [-0.2, -0.05, 0.0, -0.16, 0.2, -0.05, 0.2, 0.04, 0.0, -0.07, -0.2, 0.04]
const SHARD := [-0.05, -0.5, 0.26, -0.12, 0.2, 0.28, 0.04, 0.5, -0.24, 0.12, -0.2, -0.2]

## Powerup symbols, in the same unit box.
const POWERUPS := {
	"quad": [[0.0, -0.5, 0.13, -0.13, 0.5, 0.0, 0.13, 0.13, 0.0, 0.5, -0.13, 0.13, -0.5, 0.0, -0.13, -0.13]],
	"haste": [[-0.42, -0.4, -0.2, -0.4, 0.1, 0.0, -0.2, 0.4, -0.42, 0.4, -0.12, 0.0],
			[0.0, -0.4, 0.22, -0.4, 0.5, 0.0, 0.22, 0.4, 0.0, 0.4, 0.28, 0.0]],
	"regen": [[0.0, -0.48, 0.46, 0.04, 0.46, 0.28, 0.28, 0.44, 0.12, 0.42, 0.0, 0.26, -0.12, 0.42, -0.28, 0.44, -0.46, 0.28, -0.46, 0.04]],
	"battlesuit": [[0.0, -0.5, 0.28, -0.3, 0.42, 0.0, 0.42, 0.36, 0.0, 0.5, -0.42, 0.36, -0.42, 0.0, -0.28, -0.3]],
	"invis": [[-0.5, 0.0, -0.26, 0.22, 0.0, 0.3, 0.26, 0.22, 0.5, 0.0, 0.4, 0.0, 0.2, 0.14, 0.0, 0.19, -0.2, 0.14, -0.4, 0.0],
			[-0.5, -0.06, -0.4, -0.06, -0.2, -0.2, 0.0, -0.25, 0.2, -0.2, 0.4, -0.06, 0.5, -0.06, 0.26, -0.28, 0.0, -0.36, -0.26, -0.28],
			[-0.12, -0.03, 0.0, -0.15, 0.12, -0.03, 0.0, 0.09]],
}

static var _cache := {}                # Item id -> ArrayMesh.

var _parts := {}                       # Material -> [vertices, normals].


## Shared model mesh for an ItemDefs entry of any type except weapon.
static func mesh_for(def: Dictionary, color: Color) -> ArrayMesh:
	if not _cache.has(def.id):
		_cache[def.id] = new()._build(def, color)
	return _cache[def.id]


## Tinted glass; also used by Fx.warmup because it is a separate shader variant.
static func glass(color: Color) -> StandardMaterial3D:
	var m := _metal(Color(color, 0.28), 0.1, 0.08)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.rim_enabled = true
	m.rim = 1.0
	m.rim_tint = 0.6
	m.emission_enabled = true
	m.emission = color
	m.emission_energy_multiplier = 0.25
	return m


static func _metal(color: Color, metallic := 0.6, roughness := 0.38) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.metallic = metallic
	m.roughness = roughness
	return m


func _build(def: Dictionary, color: Color) -> ArrayMesh:
	var dark := _metal(Color(0.13, 0.14, 0.15))
	var paint := _metal(color.darkened(0.12), 0.35, 0.36)
	match def.type:
		"health":
			_health(def.size * 1.45, color, def.id == "health_mega")
		"armor":
			if def.id == "armor_shard":
				_slab(_points(SHARD, 0.6), 0.14, 0.045, paint)
				_slab(_points(SHARD, 0.28), 0.16, 0.01, Fx.glow_material(color, 1.5))
			else:
				var k: float = def.size * 1.65
				_slab(_points(VEST, k), k * 0.26, k * 0.05, dark)
				_slab(_points(VEST, k * 0.89), k * 0.36, k * 0.07, paint)
				_slab(_points(CHEVRON, k), k * 0.39, k * 0.01, Fx.glow_material(color, 1.5))
		"ammo":
			_ammo(def.weapon, color, dark)
		"powerup":
			_powerup(def.id, color)
	var mesh := ArrayMesh.new()
	for mat: Material in _parts:
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = _parts[mat][0]
		arrays[Mesh.ARRAY_NORMAL] = _parts[mat][1]
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		mesh.surface_set_material(mesh.get_surface_count() - 1, mat)
	return mesh


func _health(r: float, color: Color, mega: bool) -> void:
	var ball := SphereMesh.new()
	ball.radius = r
	ball.height = r * 2.0
	ball.radial_segments = 24
	ball.rings = 11
	_primitive(ball, glass(color))
	var a := r * 0.62
	var w := r * 0.21
	var cross := _points([w, -a, w, -w, a, -w, a, w, w, w, w, a, -w, a, -w, w, -a, w, -a, -w, -w, -w, -w, -a])
	_slab(cross, r * 0.42, r * 0.06, Fx.glow_material(color.lerp(Color.WHITE, 0.25), 1.3))
	_ring(r * 1.04, r * 0.07, _metal(Color(0.42, 0.43, 0.44), 0.75, 0.32), Vector3(PI / 2.0, 0, 0))
	if mega:
		_ring(r * 1.22, r * 0.05, Fx.glow_material(color, 1.5), Vector3(0.35, 0, 0.35))


func _ammo(weapon: String, color: Color, dark: Material) -> void:
	var w := AMMO_WIDTH / 2.0
	var c := w - 0.08
	var outline := _points([-c, -w, c, -w, w, -c, w, c, c, w, -c, w, -w, c, -w, -c])
	var flat := Basis(Vector3.RIGHT, PI / 2.0)
	var glow := Fx.glow_material(color, 1.4)
	_slab(outline, AMMO_HEIGHT, 0.035, dark, Transform3D(flat, Vector3.ZERO))
	for side in [-1.0, 1.0]:
		_slab(_inset(outline, -0.012), 0.035, 0.005, glow, Transform3D(flat, Vector3(0, side * (AMMO_HEIGHT / 2.0 - 0.05), 0)))
	for face in 4:
		var turn := Basis(Vector3.UP, face * PI / 2.0)
		for shape: PackedVector2Array in _symbol(weapon):
			_slab(shape, 0.03, 0.004, glow, Transform3D(turn, turn * Vector3(0, 0, w + 0.008)))


func _powerup(id: String, color: Color) -> void:
	var crystal := SphereMesh.new()        # Six sides and one ring make a faceted gem.
	crystal.radius = 0.42
	crystal.height = 1.0
	crystal.radial_segments = 6
	crystal.rings = 1
	_primitive(crystal, glass(color))
	var glow := Fx.glow_material(color.lerp(Color.WHITE, 0.3), 1.8)
	for shape: Array in POWERUPS[id]:
		_slab(_points(shape, 0.5), 0.12, 0.02, glow)
	_ring(0.52, 0.03, Fx.glow_material(color, 2.0), Vector3(0.3, 0, 0))


## Projectile symbol outlines per weapon, scaled to SYMBOL_SIZE.
func _symbol(weapon: String) -> Array:
	var s := SYMBOL_SIZE
	match weapon:
		"mg":                          # Three rounds.
			var rounds := []
			for x: float in [-0.32, 0.0, 0.32]:
				rounds.append(_points([-0.11, -0.45, 0.11, -0.45, 0.11, 0.15, 0.0, 0.47, -0.11, 0.15], s, Vector2(x * s, 0)))
			return rounds
		"sg":                          # Shell with a separate brass base.
			return [_points([-0.27, -0.47, 0.27, -0.47, 0.27, -0.24, -0.27, -0.24], s),
					_points([-0.22, -0.16, 0.22, -0.16, 0.22, 0.38, 0.13, 0.47, -0.13, 0.47, -0.22, 0.38], s)]
		"gl":                          # Round grenade with a fuse cap.
			return [_circle(8, 0.35 * s, Vector2(0, -0.12 * s)), _points([-0.13, 0.28, 0.13, 0.28, 0.13, 0.47, -0.13, 0.47], s)]
		"rl":                          # Finned rocket.
			return [_points([-0.34, -0.47, -0.14, -0.3, 0.14, -0.3, 0.34, -0.47, 0.34, -0.2, 0.14, 0.02, 0.14, 0.2,
					0.0, 0.5, -0.14, 0.2, -0.14, 0.02, -0.34, -0.2], s)]
		"lg":                          # Lightning bolt.
			return [_points([-0.1, -0.5, 0.32, 0.1, 0.06, 0.1, 0.2, 0.5, -0.3, -0.08, -0.02, -0.08], s)]
		"rg":                          # Slug between coil bars.
			var parts := [_points([-0.08, -0.48, 0.08, -0.48, 0.08, 0.28, 0.0, 0.5, -0.08, 0.28], s)]
			for y: float in [-0.3, -0.06, 0.18]:
				for side: float in [-0.25, 0.25]:
					parts.append(_points([-0.12, -0.07, 0.12, -0.07, 0.12, 0.07, -0.12, 0.07], s, Vector2(side, y) * s))
			return parts
		_:                             # Plasma: cluster of three balls.
			return [_circle(12, 0.25 * s, Vector2(0, 0.2) * s), _circle(10, 0.18 * s, Vector2(-0.25, -0.26) * s),
					_circle(10, 0.18 * s, Vector2(0.25, -0.26) * s)]


# ---------------------------------------------------------------- Geometry

func _points(flat: Array, scale := 1.0, offset := Vector2.ZERO) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in range(0, flat.size(), 2):
		out.append(Vector2(flat[i], flat[i + 1]) * scale + offset)
	return out


func _circle(sides: int, r: float, center: Vector2) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in sides:
		out.append(center + Vector2.from_angle(TAU * (i + 0.5) / sides) * r)
	return out


## Move every edge of a counter-clockwise outline inward by d, keeping the point count (negative d grows it).
func _inset(p: PackedVector2Array, d: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	var n := p.size()
	for i in n:
		var a := (p[i] - p[(i + n - 1) % n]).normalized()
		var b := (p[(i + 1) % n] - p[i]).normalized()
		var na := Vector2(-a.y, a.x)
		var nb := Vector2(-b.y, b.x)
		out.append(p[i] + (na + nb) * (d / maxf(1.0 + na.dot(nb), 0.3)))
	return out


## Add a flat-shaded triangle given counter-clockwise; Godot front faces are clockwise.
func _tri(part: Array, xf: Transform3D, a: Vector3, b: Vector3, c: Vector3) -> void:
	var normal := (xf.basis * (b - a).cross(c - a)).normalized()
	for v: Vector3 in [a, c, b]:
		part[0].append(xf * v)
		part[1].append(normal)


func _part(mat: Material) -> Array:
	if not _parts.has(mat):
		_parts[mat] = [PackedVector3Array(), PackedVector3Array()]
	return _parts[mat]


## Extrude a counter-clockwise outline along Z with beveled front and back edges.
func _slab(p: PackedVector2Array, depth: float, bevel: float, mat: Material, xf := Transform3D.IDENTITY) -> void:
	var part := _part(mat)
	var q := _inset(p, bevel)
	var h := depth / 2.0
	var idx := Geometry2D.triangulate_polygon(q)
	for i in range(0, idx.size(), 3):
		var a := q[idx[i]]
		var b := q[idx[i + 1]]
		var c := q[idx[i + 2]]
		if (b - a).cross(c - a) < 0.0:
			var swap := b
			b = c
			c = swap
		_tri(part, xf, Vector3(a.x, a.y, h), Vector3(b.x, b.y, h), Vector3(c.x, c.y, h))
		_tri(part, xf, Vector3(a.x, a.y, -h), Vector3(c.x, c.y, -h), Vector3(b.x, b.y, -h))
	var loops := [[q, h], [p, h - bevel], [p, bevel - h], [q, -h]]
	for r in 3:
		for i in p.size():
			var j := (i + 1) % p.size()
			var a := Vector3(loops[r][0][i].x, loops[r][0][i].y, loops[r][1])
			var b := Vector3(loops[r][0][j].x, loops[r][0][j].y, loops[r][1])
			var c := Vector3(loops[r + 1][0][i].x, loops[r + 1][0][i].y, loops[r + 1][1])
			var d := Vector3(loops[r + 1][0][j].x, loops[r + 1][0][j].y, loops[r + 1][1])
			_tri(part, xf, a, c, d)
			_tri(part, xf, a, d, b)


func _ring(r: float, thickness: float, mat: Material, rotation: Vector3) -> void:
	var torus := TorusMesh.new()
	torus.inner_radius = r - thickness
	torus.outer_radius = r + thickness
	torus.rings = 32
	torus.ring_segments = 6
	_primitive(torus, mat, Transform3D(Basis.from_euler(rotation), Vector3.ZERO))


## Append an engine primitive with its smooth normals.
func _primitive(mesh: PrimitiveMesh, mat: Material, xf := Transform3D.IDENTITY) -> void:
	var part := _part(mat)
	var arrays := mesh.get_mesh_arrays()
	for i: int in arrays[Mesh.ARRAY_INDEX]:
		part[0].append(xf * arrays[Mesh.ARRAY_VERTEX][i])
		part[1].append(xf.basis * arrays[Mesh.ARRAY_NORMAL][i])
