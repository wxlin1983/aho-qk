extends "res://items/item.gd"
## A weapon or powerup tossed by a dying player (TossClientItems, g_combat.c). net/item_sync.gd creates the same
## drop on every peer and removes it once taken or after 30 s; each peer runs the short throw itself.
## Drop_Item / LaunchItem (g_items.c): thrown at 150 ups forward and about 200 ups up. LaunchItem leaves
## physicsBounce at zero, so the first floor stops it and a wall only kills its speed.

const GRAVITY := 800.0
const FLOOR_NORMAL := 0.7
const KILL_DEPTH := 100.0              # Meters fallen without finding a floor.

var velocity := Vector3.ZERO           # m/s
var resting := false
var _start_y := 0.0


## Call before adding to the tree. drop_index is the network identifier; seconds is the powerup time left.
func setup(drop_index: int, id: String, pos: Vector3, vel: Vector3, seconds: int) -> void:
	index = drop_index
	item_id = id
	position = pos
	velocity = vel
	_start_y = pos.y
	def = ItemDefs.find(id).duplicate()
	def.dropped = true                     # Pickup_Weapon: dropped weapons always give their full ammo.
	if seconds > 0:
		def.amount = seconds


func has_base() -> bool:
	return false


func _physics_process(delta: float) -> void:
	if not resting:
		_fly(delta)
	super(delta)


func _fly(delta: float) -> void:
	velocity.y -= GRAVITY / U * delta
	var motion := velocity * delta
	var reach := motion.normalized() * (ITEM_RADIUS / U)
	var center := global_position + Vector3.UP * (ITEM_RADIUS / U)
	var skip: Array[RID] = []
	var hit := Damage.trace(get_world_3d(), center, center + motion + reach, skip)
	while not hit.is_empty() and hit.collider.has_method("take_damage"):      # MASK_SOLID ignores players.
		skip.append(hit.rid)
		hit = Damage.trace(get_world_3d(), center, center + motion + reach, skip)
	if hit.is_empty():
		global_position += motion
		resting = global_position.y < _start_y - KILL_DEPTH
		return
	velocity = Vector3.ZERO
	if hit.normal.y > FLOOR_NORMAL:
		global_position = hit.position
		resting = true
	else:
		global_position += hit.normal * (1.0 / U)
