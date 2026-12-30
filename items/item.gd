extends Node3D
## A floor pickup whose item_id selects an ItemDefs entry.
## Q3 pickup detection uses a 30u box (ITEM_RADIUS 15) overlapping the player AABB.
## Offline pickups apply and respawn locally; online pickups are granted and timed by the server.

## Taken or back: maps/map_base.gd switches the lights of important items with it.
signal availability_changed(available: bool)

const U := 32.0
const ITEM_RADIUS := 15.0
const WeaponManager := preload("res://weapons/weapon_manager.gd")
const ItemModels := preload("res://items/item_models.gd")

@export var item_id := "health"

var def: Dictionary
var index := -1                    # Index under Items, used as the shared network identifier.
var available := true
var _respawn_left := 0.0           # Offline respawn timer.
var _pending := 0.0                # Online timeout while awaiting a server response.
var _model: Node3D
var _base: Node3D                  # Floor disk and ring; null for dropped items.
var _color := Color.WHITE
var _spin := 0.0
var _flash := 0.0


func _ready() -> void:
	if def.is_empty():
		def = ItemDefs.find(item_id)
	assert(not def.is_empty(), "Unknown item: id=" + item_id)
	if index < 0:                      # Dropped items get theirs from net/item_sync.gd.
		index = get_index()
	_spin = randf() * TAU
	_build()
	Fx.mark_figure(_model)


## Show/hide a pickup with its base (owner 2026-12-26: whatever is lit is there to take); optionally play respawn audio.
func set_available(v: bool, sound := false) -> void:
	if v and not available:
		_flash = 0.3                   # Flash on respawn.
		if sound and def.type == "powerup":
			Sfx.play("powerup_respawn", -4.0)     # RespawnItem: a powerup's return is heard everywhere.
		elif sound:
			Sfx.play_at("item_respawn", global_position, -4.0)
	available = v
	_model.visible = v
	if _base:
		_base.visible = v
	availability_changed.emit(v)


# ---------------------------------------------------------------- Pickup detection

func _physics_process(delta: float) -> void:
	if _pending > 0.0:
		_pending -= delta
		if _pending <= 0.0 and not available:
			set_available(true)        # Restore visibility if a server reply times out.
	if not available:
		if _respawn_left > 0.0:
			_respawn_left -= delta
			if _respawn_left <= 0.0:
				set_available(true, true)
		return
	if def.type == "ammo":             # The server scan (net/item_sync.gd) grants bots everything else.
		_bot_touch()
	for p in get_tree().get_nodes_in_group("local_player"):     # Split screen can have two local players.
		if p.dead or not touching(p) or not p.can_pick_up(def):
			continue
		var game: Node = p.online_game()
		if game and game.frozen():
			continue                    # Results must not hide items or send pickup requests.
		if game:
			game.item_sync.request_pickup(index, p)
			set_available(false)           # Hide optimistically; rejection restores the item.
			_pending = 1.0
		else:
			p.pick_up(def)
			set_available(false)
			_respawn_left = float(def.respawn)
		return


## Server-controlled bots collect ammo directly through the server.
func _bot_touch() -> void:
	for b in get_tree().get_nodes_in_group("bots"):
		if not b.dead and touching(b) and b.can_pick_up(def):
			var game: Node = b.online_game()
			if game and not game.frozen():
				game.item_sync.bot_pickup(b, index)
			return


## Called when an online pickup is confirmed.
func confirm() -> void:
	_pending = 0.0


## True when the player overlaps the pickup, or stands within slop meters of that box.
## The server passes a small slop so a body that is one replicated tick behind still counts.
func overlaps(p: Node, slop := 0.0) -> bool:
	if touching(p):
		return true
	if slop <= 0.0:
		return false
	return global_position.distance_to(p.get_damage_origin()) <= ITEM_RADIUS / U + slop


## Q3 contact test: intersect the item's 30u box with the player's AABB.
func touching(p: Node) -> bool:
	var r := ITEM_RADIUS / U
	var box := AABB(global_position - Vector3(r, 0, r), Vector3(r, r, r) * 2.0)
	return box.intersects(p.get_damage_aabb())


# ---------------------------------------------------------------- Appearance

func _process(delta: float) -> void:
	_spin += delta * TAU / 4.0         # Q3 items rotate about once every four seconds.
	_model.rotation.y = _spin
	_model.position.y = 0.7 + sin(_spin * 2.0) * 0.1
	if _flash > 0.0:
		_flash -= delta
		_model.scale = Vector3.ONE * (1.0 + _flash * 2.0)
	else:
		_model.scale = Vector3.ONE


## Floor pickup visuals: glowing base plus a rotating, bobbing model.
## Scale weapon models to 0.9 m maximum extent; health, armor and ammo come from item_models.gd.
func _build() -> void:
	_color = def.color if def.has("color") else WeaponDefs.LIST[WeaponDefs.index_of(def.weapon)].color
	if has_base():
		_build_base()

	_model = Node3D.new()
	add_child(_model)
	match def.type:
		"weapon":
			# Center the side-facing model and scale its longest side to about 0.9 m.
			var m := WeaponManager.make_model(WeaponDefs.LIST[WeaponDefs.index_of(def.weapon)])
			var box := WeaponManager.bounds_of(m)
			var k := 0.9 / maxf(box.get_longest_axis_size(), 0.1)
			var holder := Node3D.new()
			holder.rotation.y = PI / 2.0
			holder.scale = Vector3.ONE * k
			m.position = -box.get_center()
			holder.add_child(m)
			_model.add_child(holder)
		_:
			var mi := MeshInstance3D.new()
			mi.mesh = ItemModels.mesh_for(def, _color)
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if def.type == "health" else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
			_model.add_child(mi)


## Map pickups stand on a base; dropped ones do not.
func has_base() -> bool:
	return true


## Dark base disk and item-colored emissive ring.
func _build_base() -> void:
	_base = Node3D.new()
	add_child(_base)
	var base := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.55
	cyl.bottom_radius = 0.6
	cyl.height = 0.06
	base.mesh = cyl
	base.position.y = 0.03
	var dark := StandardMaterial3D.new()
	dark.albedo_color = Color(0.16, 0.17, 0.2)
	base.material_override = dark
	_base.add_child(base)
	var ring := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.5
	torus.outer_radius = 0.6
	ring.mesh = torus
	ring.scale.y = 0.4
	ring.position.y = 0.06
	var glow := Fx.glow_material(_color, 1.2)
	glow.albedo_color = _color.darkened(0.3)
	ring.material_override = glow
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_base.add_child(ring)


## Whether this player has asked the server for the item and not heard back.
func awaiting_reply() -> bool:
	return _pending > 0.0
