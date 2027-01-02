extends PanelContainer
## Isolated rotating character preview with its own world, lights, and weapon model.

const WeaponManagerScript := preload("res://weapons/weapon_manager.gd")
const PREVIEW_COLOR := Color(0.9, 0.25, 0.2)
const C_PANEL := Color(0.17, 0.18, 0.22)
var _preview: Node3D


func _init(character: String) -> void:
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_theme_stylebox_override("panel", _panel_style())
	var vc := SubViewportContainer.new()
	vc.stretch = true
	vc.custom_minimum_size = Vector2(480, 480)
	add_child(vc)
	var vp := SubViewport.new()
	vp.own_world_3d = true
	vp.msaa_3d = Viewport.MSAA_4X
	vc.add_child(vp)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = C_PANEL
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.55, 0.58, 0.65)
	env.environment.ambient_light_energy = 0.6
	env.environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	vp.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-40, 30, 0)
	sun.light_energy = 1.4
	sun.shadow_enabled = true
	vp.add_child(sun)
	var rim := DirectionalLight3D.new()
	rim.rotation_degrees = Vector3(-20, 200, 0)
	rim.light_energy = 0.6
	vp.add_child(rim)
	var cam := Camera3D.new()
	cam.transform = Transform3D(Basis(), Vector3(0, 1.1, 3.4)).looking_at(Vector3(0, 0.92, 0))
	cam.fov = 40
	vp.add_child(cam)
	var disc := CylinderMesh.new()
	disc.top_radius = 0.75
	disc.bottom_radius = 0.75
	disc.height = 0.04
	var floor_mi := MeshInstance3D.new()
	floor_mi.mesh = disc
	floor_mi.position.y = -0.02
	var fm := StandardMaterial3D.new()
	fm.albedo_color = Color(0.24, 0.25, 0.3)
	floor_mi.material_override = fm
	vp.add_child(floor_mi)

	_preview = Node3D.new()
	_preview.name = "Preview"
	# Start three-quarters toward the camera, then turn through the front.
	_preview.rotation.y = PI - 0.6
	vp.add_child(_preview)
	var model := CharacterModel.create_model(character, PREVIEW_COLOR)
	_preview.add_child(model)
	var ap: AnimationPlayer = model.find_children("*", "AnimationPlayer", true, false)[0]
	ap.play("idle")
	var mount := model.find_child("WeaponMount", true, false)
	if mount:
		CharacterModel.pose_preview(model, "rl")
		mount.add_child(WeaponManagerScript.make_model(WeaponDefs.LIST[WeaponDefs.index_of("rl")]))


func _process(delta: float) -> void:
	_preview.rotate_y(delta * 0.6)


## The menu queues this page for deletion. Remove the preview's color overrides before
## a new preview or bot can reuse the same skinned mesh in the current frame.
func _exit_tree() -> void:
	clear_overrides(_preview)


static func clear_overrides(root: Node) -> void:
	for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		for i in mi.get_surface_override_material_count():
			if mi.get_surface_override_material(i) != null:
				mi.set_surface_override_material(i, null)


func _panel_style() -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = C_PANEL
	sb.set_corner_radius_all(8)
	sb.set_content_margin_all(10)
	return sb
