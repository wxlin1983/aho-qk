extends RefCounted
## Weapon models shared by the first-person view (weapon_view.gd), floor pickups (items/item.gd), the third-person
## character (characters/character_model.gd) and the menu preview: exported Blender glTF from models/weapons/, or a
## procedural fallback. Model origin is the grip, forward is -Z; optional Muzzle and Spin children locate effects
## and moving parts. weapon_manager.gd keeps make_model() / muzzle_of() / bounds_of() for existing callers.

const MODEL_DIR := "res://models/weapons/%s.glb"

static var _model_scenes := {}   # Weapon id -> PackedScene (null if missing); see model_scene().


## Weapon scene kept in memory; otherwise Godot frees a weapon nobody holds and rereads it on the next switch.
static func model_scene(id: String) -> PackedScene:
	if not _model_scenes.has(id):
		var path: String = MODEL_DIR % id
		_model_scenes[id] = load(path) if ResourceLoader.exists(path) else null
	return _model_scenes[id]


## Use exported Blender glTF when present, otherwise procedural geometry.
## Model origin is the grip, forward is -Z; optional Muzzle and Spin children locate effects and moving parts.
static func make_model(d: Dictionary) -> Node3D:
	var scene := model_scene(d.id)
	if scene:
		var m: Node3D = scene.instantiate()
		for mi in m.find_children("*", "MeshInstance3D", true, false):
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		Fx.mark_figure(m)
		return m
	return _procedural_model(d)


## Local muzzle position; fall back to the model's forward extent without a Muzzle node.
static func muzzle_of(model: Node3D) -> Vector3:
	var mz := model.find_child("Muzzle", true, false) as Node3D
	return _local_to(model, mz) if mz else Vector3(0, 0, -0.32)


static func _local_to(model: Node3D, n: Node3D) -> Vector3:
	return _xform_to(model, n).origin


static func _xform_to(model: Node3D, n: Node3D) -> Transform3D:
	var t := Transform3D.IDENTITY
	var cur: Node = n
	while cur != model and cur is Node3D:
		t = (cur as Node3D).transform * t
		cur = cur.get_parent()
	return t


## Model-local bounds used to center floor pickup weapons.
static func bounds_of(model: Node3D) -> AABB:
	var box := AABB()
	var first := true
	for mi: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		var b := _xform_to(model, mi) * mi.get_aabb()
		box = b if first else box.merge(b)
		first = false
	return box


## Legacy procedural fallback varies barrel length, thickness, and color by weapon.
static func _procedural_model(d: Dictionary) -> Node3D:
	var root := Node3D.new()
	var body_col := Color(0.25, 0.27, 0.3)
	var accent: Color = d.color
	var add_cyl := func(radius: float, length: float, z: float, col: Color, glow := false) -> void:
		var mesh := CylinderMesh.new()
		mesh.top_radius = radius
		mesh.bottom_radius = radius
		mesh.height = length
		mesh.radial_segments = 12
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.rotation.x = -PI / 2.0
		mi.position.z = z
		mi.material_override = Fx.glow_material(col, 1.5) if glow else _solid(col)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(mi)
	var add_box := func(size: Vector3, pos: Vector3, col: Color) -> void:
		var mesh := BoxMesh.new()
		mesh.size = size
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.position = pos
		mi.material_override = _solid(col)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(mi)
	match d.id:
		"gauntlet":
			add_box.call(Vector3(0.1, 0.1, 0.16), Vector3(0, 0, -0.05), body_col)
			add_cyl.call(0.03, 0.12, -0.2, accent, true)
		"mg":
			add_box.call(Vector3(0.07, 0.09, 0.24), Vector3(0, 0, 0), body_col)
			add_cyl.call(0.018, 0.22, -0.22, accent)
		"sg":
			add_box.call(Vector3(0.09, 0.08, 0.22), Vector3(0, 0, 0.02), Color(0.4, 0.28, 0.18))
			add_cyl.call(0.022, 0.3, -0.18, body_col)
			root.get_child(-1).position.x = -0.023
			add_cyl.call(0.022, 0.3, -0.18, body_col)
			root.get_child(-1).position.x = 0.023
		"gl":
			add_cyl.call(0.055, 0.3, -0.12, accent.darkened(0.5))
			add_cyl.call(0.06, 0.04, -0.27, body_col)
		"rl":
			add_cyl.call(0.06, 0.42, -0.1, body_col)
			add_cyl.call(0.065, 0.05, -0.3, accent)
		"lg":
			add_box.call(Vector3(0.08, 0.08, 0.2), Vector3(0, 0, 0.02), body_col)
			add_cyl.call(0.03, 0.18, -0.18, accent, true)
		"rg":
			add_box.call(Vector3(0.06, 0.08, 0.26), Vector3(0, 0, 0.02), body_col)
			add_cyl.call(0.012, 0.36, -0.2, accent, true)
		"pg":
			add_box.call(Vector3(0.1, 0.09, 0.22), Vector3(0, 0, 0), body_col)
			add_cyl.call(0.035, 0.14, -0.2, accent, true)
	return root


static func _solid(col: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.metallic = 0.4
	m.roughness = 0.5
	return m


