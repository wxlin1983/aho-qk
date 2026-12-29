extends Area3D
## Q3 jump pad, equivalent to trigger_push + target_position.
## apex is the trajectory peak in world coordinates, authored as the Q3-style target.
## Glowing disk and faint column; cyan in tests, GUIDE_COLOR on station maps.

const LATE := 0.5                              # How far (m) a fast body may be past the trigger when the signal comes.

@export var apex := Vector3(0, 10, 0)
@export var radius := 1.0
@export var color := Color(0.2, 0.8, 1.0)


func _ready() -> void:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = 2.0
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = 0.06
	mesh.material = mat
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.position.y = 0.03
	add_child(mi)
	# Use additive blending for a distant pad marker without obscuring the background.
	# Pads exist at load time, so their shaders compile before combat.
	var beam := CylinderMesh.new()
	beam.top_radius = radius * 0.7
	beam.bottom_radius = radius * 0.9
	beam.height = 2.4
	beam.cap_top = false
	beam.cap_bottom = false
	var beam_mat := StandardMaterial3D.new()
	beam_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	beam_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	beam_mat.albedo_color = color * 0.12
	beam_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	beam_mat.disable_fog = true
	var col := MeshInstance3D.new()
	col.mesh = beam
	col.material_override = beam_mat
	col.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	col.position.y = 1.2
	add_child(col)

	var box := BoxShape3D.new()
	box.size = Vector3(radius * 2.0, 0.5, radius * 2.0)
	var cs := CollisionShape3D.new()
	cs.shape = box
	cs.position.y = 0.25
	add_child(cs)

	body_entered.connect(_on_body_entered)


func _on_body_entered(body: Node3D) -> void:
	# The signal comes a physics step late: whoever died on the pad has respawned elsewhere by then, and the launch
	# from there to this pad's apex threw them across the map at up to 5000 ups.
	var box := global_transform * AABB(Vector3(-radius, 0, -radius), Vector3(radius * 2.0, 0.5, radius * 2.0))
	if body.has_method("launch_to") and box.grow(LATE).intersects(body.get_damage_aabb()):
		body.launch_to(apex)
