extends RefCounted
## Real players without weapons, HUD and sounds, for tools that try out many spots of a map at once.

const PLAYER := preload("res://player/player.tscn")


## count players under map, which they collide with but not with each other.
static func make(map: Node3D, count: int) -> Array[CharacterBody3D]:
	var out: Array[CharacterBody3D] = []
	for i in count:
		var p: CharacterBody3D = PLAYER.instantiate()
		map.add_child(p)
		p.collision_layer = 0
		p.set_process(false)
		for c in p.get_children():
			if not c is CollisionShape3D and c.name != "Head":
				c.process_mode = Node.PROCESS_MODE_DISABLED
		out.append(p)
	return out
