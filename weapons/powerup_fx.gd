extends RefCounted
## Powerup looks on characters, held weapons and viewmodels (CG_AddRefEntityWithPowerups, cg_players.c):
## a glowing shell over the normal model, or almost nothing at all for invisibility.

## Strongest first; only one shell shows at a time.
const ORDER := ["invis", "quad", "battlesuit", "regen", "haste"]

const SHELL := """
shader_type spatial;
render_mode blend_add, unshaded, depth_draw_never, shadows_disabled, fog_disabled;
uniform vec3 tint : source_color;
uniform float strength = 1.0;
uniform float fill = 0.12;
uniform float grow = 0.003;       // Meters; more than this splits the shell open along hard edges.
void vertex() {
	VERTEX += NORMAL * grow;
}
void fragment() {
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.0);
	float wave = 0.75 + 0.25 * sin(TIME * 6.0 + FRAGCOORD.y * 0.03);
	ALBEDO = tint * (rim + fill) * strength * wave;
}
"""

static var _shader: Shader
static var _materials := {}            # Look -> ShaderMaterial, shared by everyone.


## Which look a player has now; "" for none.
static func look_of(player: Node) -> String:
	if player.powerups.is_empty():
		return ""
	for id: String in ORDER:
		if player.has_powerup(id):
			return id
	return ""


static func material(look: String) -> ShaderMaterial:
	if not _materials.has(look):
		if _shader == null:
			_shader = Shader.new()
			_shader.code = SHELL
		var m := ShaderMaterial.new()
		m.shader = _shader
		m.set_shader_parameter("tint", ItemDefs.find(look).color)
		m.set_shader_parameter("strength", 0.16 if look == "invis" else 0.9)
		m.set_shader_parameter("fill", 0.03 if look == "invis" else 0.12)
		m.set_shader_parameter("grow", 0.0 if look == "invis" else 0.003)
		_materials[look] = m
	return _materials[look]


## Dress every mesh under root; "" restores the normal look.
static func apply(root: Node, look: String) -> void:
	for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		mi.material_override = material(look) if look == "invis" else null
		mi.material_overlay = material(look) if look != "" and look != "invis" else null
