extends Node
## Player/Net synchronizes movement and third-person presentation.
##
## Locally simulated players broadcast state every physics step.
## Buffer remote states and interpolate with INTERP_DELAY;
##             briefly extrapolate the last velocity when updates stop, and render the remote character.
##
## Each state includes the sender's physics-frame number for clock alignment.
## Estimate clock offset as the minimum local minus sender time, representing fastest delivery.
## Playback time = now - offset - INTERP_DELAY.

const INTERP_DELAY := 0.03         # 30 ms cushions jitter on a roughly 1 ms LAN.
const MAX_EXTRAPOLATE := 0.1
const BUFFER_SIZE := 32
const MAX_INPUT_AGE := 0.35        # Bound the amount of delayed input admitted at once.
const RESYNC_TIME := 0.1          # Every state late for this long: the sender lost time, not one packet.
const OFFSET_RELAX := 0.002        # Relax the clock offset per second to follow drift.
const Teleporter := preload("res://maps/teleporter.gd")
const TELEPORT_DIST := 4.0         # A displacement over 4 m between updates is a teleport, not an interpolated slide.
const RESPAWN_HIDE_MAX := 0.3      # Maximum time to hide a respawned model while waiting for its teleport state.

const COLORS: Array[Color] = [
	Color(0.9, 0.25, 0.2), Color(0.2, 0.5, 0.95), Color(0.25, 0.8, 0.3), Color(0.95, 0.8, 0.2),
	Color(0.7, 0.3, 0.9), Color(0.2, 0.85, 0.85), Color(1.0, 0.55, 0.15), Color(0.9, 0.9, 0.9),
]

var player: CharacterBody3D
var _game: Node
var _buf: Array = []               # Time-ordered [sender_time, pos, vel, yaw, pitch, crouch] buffer.
var _offset := INF
var _model: CharacterModel
var _name_label: Label3D
var name_hidden := false:          # Set by the character model while invisible.
	set(v):
		name_hidden = v
		_update_visible()
var life_id := 0
var teleport_id := 0
var _late_since := INF             # Receipt time of the first state in an unbroken run of late ones.
var _late_offset := INF            # Smallest clock offset in that run.
var last_state_time := -1.0        # Local receipt time of the last state, exposed to tests.
var _dead := false
var _await_teleport := 0.0         # Positive while awaiting the post-respawn position.
var _layer := 1
var _prev_pos := Vector3.INF          # Previous position for footstep and jump audio.
var _prev_vy := 0.0
var _step := 0.0


func _ready() -> void:
	player = get_parent()
	_game = _find_game()
	if player.is_simulated():
		set_process(false)                # Local simulation needs no remote interpolation.
	else:
		set_physics_process(false)
	if not player.is_local():
		_build_model.call_deferred()      # Defer model creation until the player's children finish initialization.


func _find_game() -> Node:
	var n := player.get_parent()
	while n:
		if n.has_method("send_player_state"):
			return n
		n = n.get_parent()
	return null


# ---------------------------------------------------------------- Sending local state

func _physics_process(_delta: float) -> void:
	# Net processes after its Player parent, so this state includes the current physics step's movement.
	if _game == null or not _game.is_online():
		return
	if multiplayer.is_server() and _game.id_of(player) != 1:      # The server sends on behalf of bots and split-screen 2P.
		_game.send_bot_state(_game.id_of(player), life_id, Engine.get_physics_frames(), player.global_position,
				player.velocity, player.head.rotation.y, player.camera.rotation.x, player.crouching, _weapon())
		return
	_game.send_player_state(life_id, teleport_id, Engine.get_physics_frames(), player.global_position, player.velocity,
			player.head.rotation.y, player.camera.rotation.x, player.crouching, _weapon(), _game.id_of(player))


## Advertise the destination weapon during switching so remote visuals reflect the new selection.
func _weapon() -> int:
	var w: Node = player.get_node("Weapons")
	return w._switching_to if w._switching_to >= 0 else w.current


# ---------------------------------------------------------------- Receiving remote state

## Respawns invalidate interpolation and the position used to verify a shot.
func begin_life(next_life: int) -> void:
	life_id = next_life
	teleport_id = 0
	_buf.clear()
	last_state_time = -1.0
	_prev_pos = Vector3.INF
	_step = 0.0


## Follow the sender's clock. The smallest offset is the least delayed state, so normally only that one counts.
## A sender that freezes loses physics steps for good (max_physics_steps_per_frame) and from then on every state is
## late. Waiting for OFFSET_RELAX would take minutes, during which the server rejects all its shots. A burst of
## delayed packets does not get here: its last states are on time and arrive within a few milliseconds.
func _sync_clock(now: float, offset: float) -> void:
	if offset <= _offset + INTERP_DELAY:
		_offset = minf(_offset, offset)
		_late_since = INF
		_late_offset = INF
		return
	_late_since = minf(_late_since, now)
	_late_offset = minf(_late_offset, offset)
	if now - _late_since >= RESYNC_TIME:
		Log.debug("net", "Clock resynchronized: player=%s lost_ms=%.0f" % [player.display_name, (_late_offset - _offset) * 1000.0])
		_offset = _late_offset
		_late_since = INF
		_late_offset = INF


## Keep the client input timeline close to the server's movement clock.
func input_tick_is_recent(tick: int) -> bool:
	if tick < 0:
		return false
	var time := float(tick) / Engine.physics_ticks_per_second
	var now := _now()
	if not is_finite(_offset):
		_offset = now - time
	var age := now - (time + _offset)
	return age >= -2.0 / Engine.physics_ticks_per_second and age <= MAX_INPUT_AGE


func latest_position() -> Vector3:
	return _buf[-1][1] if not _buf.is_empty() else player.global_position


func confirm_teleport(next_teleport: int, position: Vector3, yaw: float) -> void:
	teleport_id = next_teleport
	_buf.clear()
	_prev_pos = Vector3.INF
	_step = 0.0
	player.global_position = position
	player.head.rotation.y = yaw
	player.camera.rotation.x = 0.0
	player.velocity = Vector3.ZERO
	player.reset_physics_interpolation()


## Verify against the newest movement sample, before display interpolation.
func latest_eye() -> Vector3:
	if _buf.is_empty():
		return player.camera.global_position
	var state: Array = _buf[-1]
	var height: float = player.CROUCH_EYE if state[5] else player.STAND_EYE
	return state[1] + Vector3.UP * height


## Buffer remote movement; tick is the sender's physics-frame number.
func push_state(state_life: int, tick: int, pos: Vector3, vel: Vector3, yaw: float, pitch: float,
		crouch: bool, weapon := -1) -> bool:
	if state_life < life_id or not pos.is_finite() or not vel.is_finite() or not is_finite(yaw) or not is_finite(pitch):
		return false
	if state_life > life_id:
		begin_life(state_life)  # An observer may join after the player's initial spawn.
	var ts := float(tick) / Engine.physics_ticks_per_second
	if not _buf.is_empty() and ts <= _buf[-1][0]:
		return false
	if weapon >= 0 and weapon < WeaponDefs.LIST.size():
		player.get_node("Weapons").current = weapon
	var now := _now()
	last_state_time = now
	_sync_clock(now, now - ts)

	if not _buf.is_empty() and pos.distance_to(_buf[-1][1]) > TELEPORT_DIST:
		# A jump while alive and not waiting for a respawn position is a teleporter (EV_PLAYER_TELEPORT_OUT/IN
		# drawn locally from the state stream; the simulating machine draws its own in maps/teleporter.gd).
		if not _dead and _await_teleport <= 0.0 and not player.is_simulated():
			Teleporter.effect(player, _buf[-1][1], pos)
		_buf.clear()                            # Clear interpolation across respawn teleports.
	_await_teleport = 0.0
	_buf.append([ts, pos, vel, yaw, pitch, crouch])
	if _buf.size() > BUFFER_SIZE:
		_buf.pop_front()
	return true


func _process(delta: float) -> void:
	if _await_teleport > 0.0:
		_await_teleport -= delta
	_update_visible()
	if _buf.is_empty():
		return
	_offset += OFFSET_RELAX * delta
	var t := _now() - _offset - INTERP_DELAY

	var pos: Vector3
	var yaw: float
	var pitch: float
	var crouch: bool
	if t <= _buf[0][0]:
		var s: Array = _buf[0]
		pos = s[1]; yaw = s[3]; pitch = s[4]; crouch = s[5]
	elif t >= _buf[-1][0]:
		var s: Array = _buf[-1]
		var ahead := minf(t - float(s[0]), MAX_EXTRAPOLATE)
		pos = s[1] + s[2] * ahead
		yaw = s[3]; pitch = s[4]; crouch = s[5]
	else:
		var i := _buf.size() - 2
		while i > 0 and _buf[i][0] > t:
			i -= 1
		var a: Array = _buf[i]
		var b: Array = _buf[i + 1]
		var k := (t - float(a[0])) / (float(b[0]) - float(a[0]))
		pos = (a[1] as Vector3).lerp(b[1], k)
		yaw = lerp_angle(a[3], b[3], k)
		pitch = lerpf(a[4], b[4], k)
		crouch = b[5] if k > 0.5 else a[5]

	_sound_tick(pos, delta)
	player.global_position = pos
	player.head.rotation.y = yaw
	player.camera.rotation.x = pitch
	if crouch != player.crouching:
		player.crouching = crouch
		player._set_height(player.CROUCH_HEIGHT if crouch else player.STAND_HEIGHT)


## Derive remote jump/footstep audio from visible motion, converted to ups.
func _sound_tick(pos: Vector3, delta: float) -> void:
	if _prev_pos == Vector3.INF or delta <= 0.0 or _dead or _await_teleport > 0.0:
		_prev_pos = pos
		return
	var v := (pos - _prev_pos) / delta * 32.0
	_prev_pos = pos
	if v.length() > 4000.0:                 # Respawn or teleport.
		return
	if v.y > 180.0 and _prev_vy < 60.0:
		Sfx.play_at("jump", pos, -3.0, randf_range(0.95, 1.05))
	elif v.y > -20.0 and v.y < 20.0 and absf(_prev_vy) < 20.0:
		var hs := Vector2(v.x, v.z).length()
		if hs > 200.0 and not player.crouching:
			_step += hs * delta
			if _step >= 72.0:
				_step = 0.0
				Sfx.play_at("step", pos, 0.0, randf_range(0.9, 1.1))
	_prev_vy = v.y


## On death, scatter and hide the model and disable bullet collision.
func set_dead(d: bool) -> void:
	if d and not _dead and _model and _model.visible and not DisplayServer.get_name() == "headless":
		_model.gib(player.velocity * 0.3)
	_dead = d
	if d:
		_layer = player.collision_layer if player.collision_layer != 0 else _layer
		player.collision_layer = 0
	else:
		player.collision_layer = _layer
		# Hide remote respawns until their new position arrives; server-local bots already have that position.
		_await_teleport = 0.0 if player.is_simulated() else RESPAWN_HIDE_MAX
	_update_visible()


func _update_visible() -> void:
	if _model:
		var v := not _dead and _await_teleport <= 0.0
		_model.visible = v
		if _name_label:
			_name_label.visible = v and not name_hidden


func _now() -> float:
	return Time.get_ticks_usec() / 1e6


# ---------------------------------------------------------------- Appearance

## Third-person Blender model and overhead name; see characters/character_model.gd.
func _build_model() -> void:
	var col: Color = COLORS[player.color_index % COLORS.size()]
	_model = CharacterModel.new()
	_model.name = "Model"
	player.add_child(_model)
	_model.setup(player, player.character, col)

	_name_label = Label3D.new()
	_name_label.text = player.display_name
	_name_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_name_label.position = Vector3(0, 2.1, 0)
	_name_label.font_size = 48
	_name_label.pixel_size = 0.006
	_name_label.outline_size = 10
	_name_label.modulate = col.lightened(0.3)
	player.add_child(_name_label)
	_update_visible()


## Split-screen local players also need models for the other camera; layers hide each model from its owner.
func ensure_model(layers: int) -> void:
	if _model == null:
		_build_model()
	_model.render_layers = layers             # Future held-weapon replacements inherit this layer too.
	for n in [_model, _name_label]:
		for v in ([n] + n.find_children("*", "VisualInstance3D", true, false)):
			if v is VisualInstance3D:
				v.layers = layers


func has_model() -> bool:
	return _model != null


## Held muzzle where it is drawn this frame, for shot trails; return INF if no visible model exists. Locally simulated
## bodies are drawn between two physics steps, up to 8 cm from their node at running speed.
func muzzle() -> Vector3:
	var at: Vector3 = _model.muzzle() if _model else Vector3.INF
	var body := get_parent() as Node3D
	return at if at == Vector3.INF else body.get_global_transform_interpolated() * (body.global_transform.affine_inverse() * at)
