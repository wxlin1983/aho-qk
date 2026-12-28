class_name Fx
extends RefCounted
## Procedural effects use primitive meshes and emissive materials without asset files.

## Render layer of characters, weapons and pickups. The map stays on layer 1, so maps/map_base.gd can aim lights at
## moving things only: baked lamps do not reach them. Split screen moves local players to layers 11-14 instead
## (ui/split_view.gd).
const FIGURE_LAYER := 1 << 2
const FIGURE_LIGHT_MASK := FIGURE_LAYER | (0b1111 << 10)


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


## Explosion: brief white-yellow core, expanding fading weapon-colored fireball, faint gray smoke, and flash light.
## Use warmed unlit transparent material variants to avoid first-explosion shader stalls.
static func explosion(parent: Node, pos: Vector3, radius: float, color: Color) -> void:
	if radius < 1.5:
		Sfx.play_at("plasma_hit", pos, -6.0, randf_range(0.9, 1.1))
	else:
		Sfx.play_at("explode", pos, 2.0, randf_range(0.92, 1.05))
	var mat := material(color, 0.55)
	var ball := sphere(1.0, mat)
	parent.add_child(ball)
	ball.global_position = pos
	ball.scale = Vector3.ONE * radius * 0.15
	var light := OmniLight3D.new()
	light.light_color = color
	light.omni_range = radius * 3.0
	light.light_energy = 3.0
	ball.add_child(light)
	var t := ball.create_tween().set_parallel(true)
	t.tween_property(ball, "scale", Vector3.ONE * radius * 0.45, 0.2).set_ease(Tween.EASE_OUT)
	t.tween_property(mat, "albedo_color:a", 0.0, 0.25)
	t.tween_property(light, "light_energy", 0.0, 0.3)
	t.chain().tween_callback(ball.queue_free)
	# Small bright core lasting 0.12 s.
	var core_mat := material(Color(1.0, 0.95, 0.8), 0.95)
	var core := sphere(1.0, core_mat)
	parent.add_child(core)
	core.global_position = pos
	core.scale = Vector3.ONE * radius * 0.12
	var tc := core.create_tween().set_parallel(true)
	tc.tween_property(core, "scale", Vector3.ONE * radius * 0.22, 0.12)
	tc.tween_property(core_mat, "albedo_color:a", 0.0, 0.12)
	tc.chain().tween_callback(core.queue_free)
	# Only rockets/grenades add smoke; keep it faint, rising, and gone within one second for visibility.
	if radius >= 1.5:
		for i in 3:
			var smoke_mat := material(Color(0.35, 0.34, 0.33), 0.0)
			var puff := sphere(1.0, smoke_mat)
			parent.add_child(puff)
			var off := Vector3(randf_range(-0.4, 0.4), randf_range(0.0, 0.3), randf_range(-0.4, 0.4)) * radius * 0.3
			puff.global_position = pos + off
			puff.scale = Vector3.ONE * radius * 0.12
			var ts := puff.create_tween().set_parallel(true)
			ts.tween_property(puff, "scale", Vector3.ONE * radius * randf_range(0.28, 0.38), 1.0).set_ease(Tween.EASE_OUT)
			ts.tween_property(puff, "global_position:y", puff.global_position.y + radius * 0.35, 1.0)
			ts.tween_property(smoke_mat, "albedo_color:a", 0.3, 0.15)
			ts.tween_property(smoke_mat, "albedo_color:a", 0.0, 0.8).set_delay(0.2)
			ts.chain().tween_callback(puff.queue_free)


## Small impact spark.
static func impact(parent: Node, pos: Vector3, color: Color, size := 0.06) -> void:
	var mat := material(color, 1.0)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var s := sphere(size, mat)
	parent.add_child(s)
	s.global_position = pos
	var t := s.create_tween()
	t.tween_property(mat, "albedo_color:a", 0.0, 0.15)
	t.tween_callback(s.queue_free)


## Cylinder from a to b for rail and lightning trails. Without physics interpolation, which would drag it behind the gun.
static func make_line(parent: Node, color: Color, width: float, alpha := 1.0) -> Node3D:
	var root := Node3D.new()
	root.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var mesh := CylinderMesh.new()
	mesh.top_radius = width
	mesh.bottom_radius = width
	mesh.height = 1.0
	mesh.radial_segments = 6
	mesh.rings = 1
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = material(color, alpha)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.rotation.x = -PI / 2.0          # Rotate the cylinder's Y axis onto -Z.
	mi.name = "Mesh"
	root.add_child(mi)
	parent.add_child(root)
	return root


## Stretch a make_line primitive between a and b.
static func set_line(line: Node3D, a: Vector3, b: Vector3) -> void:
	var d := b - a
	var length := d.length()
	if length < 0.001:
		line.visible = false
		return
	var up := Vector3.UP if absf(d.normalized().y) < 0.99 else Vector3.RIGHT
	line.global_transform = Transform3D(Basis.looking_at(d, up), a)
	var mi: MeshInstance3D = line.get_node("Mesh")
	mi.position = Vector3(0, 0, -length * 0.5)
	mi.scale = Vector3(1, length, 1)
	line.visible = true


## Fading rail trail.
static func trail(parent: Node, a: Vector3, b: Vector3, color: Color, width: float, duration: float, layers := 1) -> void:
	var line := make_line(parent, color, width, 0.9)
	(line.get_node("Mesh") as MeshInstance3D).layers = layers
	set_line(line, a, b)
	var mat: StandardMaterial3D = line.get_node("Mesh").material_override
	var t := line.create_tween()
	t.tween_property(mat, "albedo_color:a", 0.0, duration)
	t.tween_callback(line.queue_free)


## Warm shaders with tiny invisible objects using the same materials and lighting variants as live effects,
## so compilation happens during startup rather than the first explosion.
## Free the returned node after several frames.
static func warmup(parent: Node, at: Vector3) -> Node3D:
	var root := Node3D.new()
	parent.add_child(root)
	root.global_position = at
	root.add_child(sphere(0.001, material(Color.WHITE, 0.5)))      # Transparent unlit explosion/spark/trail variants.
	root.add_child(sphere(0.001, glow_material(Color.WHITE)))      # Emissive projectiles, muzzle flashes, and weapon parts.
	root.add_child(sphere(0.001, load("res://items/item_models.gd").glass(Color.WHITE)))     # Health pickup glass.
	var powerup_fx := load("res://weapons/powerup_fx.gd")         # Powerup shells on characters and weapons.
	for look in ["quad", "invis"]:
		root.add_child(sphere(0.001, powerup_fx.material(look)))
	set_line(make_line(root, Color.WHITE, 0.001, 0.9), at, at + Vector3(0, 0, -0.001))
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
