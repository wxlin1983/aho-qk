extends Area3D
## Hazard volume (docs/LEVEL_DESIGN.md "危險區"), two kinds after Q3:
##   kill: trigger_hurt with lethal damage (g_trigger.c hurt_touch, MOD_TRIGGER_HURT), e.g. the void
##         outside a broken dock bay or the crusher throat.
##   lava: CONTENTS_LAVA (g_active.c P_WorldEffects): 30 damage per hit (30 * waterlevel, waterlevel 1:
##         the channels are shallow), armor absorbs it, repeated while inside. Q3 gates the repeat with
##         pain_debounce_time (700 ms, P_DamageFeedback); we keep a per-player 0.7 s timer instead, so other
##         damage taken meanwhile does not delay the next burn.
## The node sits at the box's center; size is the box in local axes. The machine that simulates a player
## applies the effect (player.gd hazard_damage), like falling damage. Bot navigation carves these boxes out
## of the navmesh (bots/bot_nav.gd). Hazards draw nothing: the map models the pit, void or molten channel.

const LAVA_DAMAGE := 30.0                      # g_active.c P_WorldEffects: 30 * waterlevel.
const LAVA_INTERVAL := 0.7                     # g_active.c P_DamageFeedback: pain_debounce_time + 700.

@export_enum("kill", "lava") var kind := "kill"
@export var size := Vector3(4, 4, 4)

var _next := {}                                # Player instance id -> physics time of the next lava hit.
var _clock := 0.0                              # Physics time, so the burn rate follows the simulation.


func _ready() -> void:
	add_to_group("hazards")                    # bots/bot_nav.gd carves these out of the navmesh.
	var box := BoxShape3D.new()
	box.size = size
	var cs := CollisionShape3D.new()
	cs.shape = box
	add_child(cs)


func _physics_process(delta: float) -> void:
	_clock += delta
	if not has_overlapping_bodies():
		return
	var now := _clock
	var box := world_box().grow(0.05)
	for body in get_overlapping_bodies():
		if not body.has_method("hazard_damage") or body.dead or not body.is_simulated():
			continue
		# The overlap list lags one physics step behind a teleport: without this check a player who died in here
		# was killed again the moment they respawned elsewhere.
		if not box.intersects(body.get_damage_aabb()):
			continue
		if kind == "kill":
			body.hazard_damage("hurt", 0.0)
			continue
		var id := body.get_instance_id()
		if now >= _next.get(id, 0.0):
			_next[id] = now + LAVA_INTERVAL
			body.hazard_damage("lava", LAVA_DAMAGE)


## World AABB of the box, for checks and bot navigation (the node is never rotated off the Y axis).
func world_box() -> AABB:
	var corners := []
	for sx in [-0.5, 0.5]:
		for sz in [-0.5, 0.5]:
			corners.append(global_transform * Vector3(size.x * sx, 0, size.z * sz))
	var box := AABB(corners[0] - Vector3(0, size.y * 0.5, 0), Vector3.ZERO)
	for c in corners:
		box = box.expand(c - Vector3(0, size.y * 0.5, 0))
		box = box.expand(c + Vector3(0, size.y * 0.5, 0))
	return box
