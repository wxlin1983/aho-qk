extends Node
## Recover simulated players below the map even when a fast fall skips every Area3D overlap.
## This is a last-resort boundary; authored hazards still define ordinary gameplay deaths.

var floor_y := -64.0
var _left := 0.0


func _physics_process(delta: float) -> void:
	_left -= delta
	if _left > 0.0:
		return
	_left = 0.2
	for body in get_tree().get_nodes_in_group("damageable"):
		if not body.has_method("hazard_damage") or body.dead or not body.is_simulated():
			continue
		if body.global_position.y < floor_y:
			Log.warn("app", "Player below map boundary: map=%s player=%s position=%s floor_y=%.1f" % [
					get_parent().name, body.name, body.global_position, floor_y])
			body.hazard_damage("hurt", 0.0)
