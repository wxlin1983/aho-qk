extends Area3D
## Q3 teleporter: trigger_teleport -> misc_teleporter_dest (g_trigger.c trigger_teleporter_touch,
## g_misc.c TeleportPlayer). One-way: a player who walks into the gate field reappears at destination,
## facing exit_yaw and pushed forward at 400 ups.
##
## The node sits at the gate's floor center; its local -Z is the direction a player walks into the gate.
## The trigger box covers the field from its back plate to TRIGGER_FRONT in front of it.
## Only the machine that simulates the player teleports it (player.gd teleport_to); remote machines draw
## the effect when net/net_body.gd sees the jump. Bots route through it via bots/bot_nav.gd links.
##
## Station maps model the frame and its light pane in the .glb (tools/blender/mapscene.py teleporters) and turn
## draw_field off; elsewhere this node draws the pane itself.

const GUIDE_COLOR := Color(1.0, 0.89, 0.72)    # maps/map_base.gd GUIDE_COLOR.
const TRIGGER_FRONT := 1.0                     # Trigger depth in front of the field (m).
const TRIGGER_BACK := 0.26                     # Up to the back plate's face (m).
const LATE := 0.5                              # How far (m) a fast body may be past the trigger when the signal comes.

@export var destination := Vector3.ZERO        # Exit point on the floor (world coordinates).
@export var exit_yaw := 0.0                    # Head yaw after the jump (radians, Godot Y rotation).
@export var size := Vector2(2.6, 3.4)          # Field width and height (m).
@export var draw_field := true


func _ready() -> void:
	add_to_group("teleporters")                # net_game.gd checks telefrags against these exits.
	var box := BoxShape3D.new()
	box.size = Vector3(size.x, size.y, TRIGGER_FRONT + TRIGGER_BACK)
	var cs := CollisionShape3D.new()
	cs.shape = box
	cs.position = Vector3(0, size.y * 0.5, (TRIGGER_FRONT - TRIGGER_BACK) * 0.5)
	add_child(cs)
	if draw_field:
		_add_field()
	body_entered.connect(_on_body_entered)


## Additive field plane: visible from afar without hiding what stands behind it (like the jump-pad beam).
## It exists at load time, so its shader compiles before combat.
func _add_field() -> void:
	var quad := QuadMesh.new()
	quad.size = size - Vector2(0.06, 0.06)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.albedo_color = GUIDE_COLOR * 0.35
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.disable_fog = true
	var mi := MeshInstance3D.new()
	mi.name = "Field"
	mi.mesh = quad
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = Vector3(0, size.y * 0.5, -0.12)
	add_child(mi)


## trigger_teleporter_touch: skip dead players (PM_DEAD); everything else is in player.teleport_to.
func _on_body_entered(body: Node3D) -> void:
	if body.has_method("teleport_to") and not body.dead and body.is_simulated():
		# The signal comes a physics step late: whoever died in the gate has respawned elsewhere by then.
		var box := global_transform * AABB(Vector3(-size.x * 0.5, 0, -TRIGGER_BACK), Vector3(size.x, size.y, TRIGGER_FRONT + TRIGGER_BACK))
		if not box.grow(LATE).intersects(body.get_damage_aabb()):
			return
		var game: Node = body.online_game()
		if game and not game.multiplayer.is_server():
			game.combat.request_teleport(self, body.get_node("Net"))
		effect(body, body.global_position, destination)
		body.teleport_to(destination, exit_yaw)


## The latest remote feet sample may precede entry by a few network frames.
func can_confirm_crossing(feet: Vector3) -> bool:
	var point := to_local(feet)
	return absf(point.x) <= size.x * 0.5 + 1.5 and absf(point.y) <= 1.5 \
		and point.z >= -TRIGGER_BACK - 1.5 and point.z <= TRIGGER_FRONT + 1.5


## EV_PLAYER_TELEPORT_OUT / _IN: a brief column at both ends plus a sound.
static func effect(at: Node, from: Vector3, to: Vector3) -> void:
	for p in [from, to]:
		Sfx.play_at("teleport", p + Vector3.UP, -2.0, randf_range(0.95, 1.05))
		var mat := Fx.material(GUIDE_COLOR, 0.6)
		var mesh := CylinderMesh.new()
		mesh.top_radius = 0.55
		mesh.bottom_radius = 0.55
		mesh.height = 2.0
		mesh.radial_segments = 12
		mesh.rings = 1
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var tree := at.get_tree()
		(tree.current_scene if tree.current_scene else tree.root).add_child(mi)
		mi.global_position = p + Vector3.UP
		var t := mi.create_tween().set_parallel(true)
		t.tween_property(mi, "scale", Vector3(0.2, 1.3, 0.2), 0.35).set_ease(Tween.EASE_IN)
		t.tween_property(mat, "albedo_color:a", 0.0, 0.35)
		t.chain().tween_callback(mi.queue_free)
