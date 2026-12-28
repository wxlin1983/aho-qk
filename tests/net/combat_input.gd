extends RefCounted
## Network test fixture: obtain legal weapon pickups and respect the gameplay switch and reload.

static func equip(game: Node, player: Node, id: String) -> void:
	var weapons: Node = player.get_node("Weapons")
	var index := WeaponDefs.index_of(id)
	if not weapons.owned[index]:
		for item in game.item_sync.items:
			if item.item_id == "weapon_" + id:
				player.global_position = item.global_position
				player.velocity = Vector3.ZERO
				break
		for attempt in 25:
			if weapons.owned[index]:
				break
			await game.get_tree().create_timer(0.08).timeout
	weapons.select(index)
	for attempt in 30:
		if weapons.current == index and weapons._cooldown <= 0.0:
			break
		await game.get_tree().create_timer(0.08).timeout


static func fire(weapons: Node) -> void:
	if weapons.fire():
		weapons._cooldown = float(weapons.def().reload)
		if weapons.ammo[weapons.current] > 0:
			weapons.ammo[weapons.current] -= 1
