extends CharacterBody3D
## Quake 3-style VQ3 / CPM movement.
##
## Movement math uses Quake units (ups = units per second),
## matching bg_pmove.c; convert to meters only around move_and_slide().
## Scale: 32u = 1 m; height 56u = 1.75 m, speed 320 ups = 10 m/s.
##
## Keep the body collider axis-aligned like Quake;
## rotate Head for yaw and Camera for pitch.

const UNITS_PER_METER := 32.0
const U := UNITS_PER_METER

# Q3 player dimensions from bg_public.h / bg_pmove.c.
const PLAYER_WIDTH := 32.0 / U      # Original horizontal mins/maxs are +/-15u; use a 32u width here.
const STAND_HEIGHT := 56.0 / U      # MINS_Z -24 .. maxs 32
const CROUCH_HEIGHT := 40.0 / U     # maxs 16 when ducked
const STAND_EYE := 50.0 / U         # 24 + DEFAULT_VIEWHEIGHT 26
const CROUCH_EYE := 36.0 / U        # 24 + CROUCH_VIEWHEIGHT 12
const MIN_WALK_NORMAL := 0.7        # Slopes steeper than approximately 45.6 degrees count as walls.
const STEP_TIME := 0.2              # Step camera smoothing time (cg_local.h STEP_TIME 200 ms).
const MAX_STEP_CHANGE := 32.0 / U   # Largest smoothed height (cg_local.h).

## Emitted on jump; ground_frames counts grounded steps before takeoff, zero for a perfect hop.
signal jumped(ground_frames: int)
## Emitted each airborne physics step for the strafe trainer.
signal air_tick

@export_group("Look")
## Quake mouse sensitivity: each count rotates sensitivity * m_yaw degrees.
@export var m_yaw := 0.022

@export_group("Quake movement (ups)")
@export var max_speed := 320.0        # g_speed
@export var gravity := 800.0          # g_gravity
@export var jump_speed := 270.0       # JUMP_VELOCITY
@export var ground_accel := 10.0      # pm_accelerate
@export var air_accel := 1.0          # pm_airaccelerate
@export var friction := 6.0           # pm_friction
@export var stop_speed := 100.0       # pm_stopspeed
@export var step_size := 18.0         # STEPSIZE
@export var duck_scale := 0.25        # pm_duckScale

@export_group("CPM (CPMA promode)")
@export var cpm := false              # Toggle with F1.
@export var cpm_air_stop_accel := 2.5
@export var cpm_strafe_accel := 70.0
@export var cpm_strafe_speed := 30.0  # Air wishspeed cap for A/D-only input.
@export var cpm_air_control := 150.0
@export var cpm_double_jump := 100.0  # CPM double-jump speed bonus.
@export var cpm_double_jump_window := 0.4

@export_group("Jump")
## Hold jump for automatic hopping; F2 toggles Q3-style release/repress behavior.
@export var auto_bhop := true

@export_group("Damage")
@export var max_health := 100.0
## F4 controls self-explosion damage for practice while preserving knockback; Q3 enables half damage.
@export var self_damage := false
@export var knockback_scale := 1000.0  # g_knockback
const MASS := 200.0                     # Q3 player mass.

@onready var head: Node3D = $Head
@onready var camera: Camera3D = $Head/Camera3D
@onready var shape_node: CollisionShape3D = $CollisionShape3D
@onready var speed_label: Label = $HUD/Speed
@onready var info_label: Label = $HUD/Info
@onready var strafe_hud: Control = $HUD/StrafeHud
var game_hud: Control
const GameHud := preload("res://ui/game_hud.gd")

var crouching := false
var grounded := false                 # Current grounded state for HUDs and consumers.

## Strafe trainer telemetry in Quake units and radians.
var hud_speed := 0.0
var hud_vel_yaw := 0.0
var hud_wish_yaw := 0.0
var hud_wishspeed := 0.0
var hud_accel := 0.0
var hud_active := false               # Whether air acceleration was evaluated this step.
var hud_gain := 0.0                   # Actual horizontal speed gained this step, in ups.
var hud_max_gain := 0.0               # Maximum gain at the optimal angle this step, in ups.
var hud_phi := 0.0                    # Signed wishdir angle relative to velocity, in radians.
var hud_fmove := 0.0
var hud_smove := 0.0
const YAW_RATE_SMOOTH := 0.025
var hud_yaw_rate := 0.0               # View angular velocity in radians/s, positive left.
var hud_dt := 0.0

var _box: BoxShape3D
var _jump_queued := false
var _jump_timer := 0.0                # CPM double-jump timer.
var _eye_height := STAND_EYE
var _step_change := 0.0               # Height still to smooth when the last step happened; positive after a step up.
var _step_left := 0.0                 # Seconds of smoothing left.
var _view_y := STAND_EYE              # Eye height above the feet at this and the previous physics step.
var _view_y_prev := STAND_EYE
var _spawn: Transform3D
var top_speed := 0.0
var _ground_frames := 0
var _last_yaw := 0.0
var _knockback_time := 0.0            # PMF_TIME_KNOCKBACK temporarily suppresses ground friction.
const PauseMenu := preload("res://ui/pause_menu.gd")
const BotBrain := preload("res://bots/bot_brain.gd")
## Server-controlled multiplayer bot.
var is_bot := false
var bot_skill := 3
var bot_cmd := {"forward": 0.0, "side": 0.0, "jump": false, "crouch": false, "fire": false}
var pause_menu: CanvasLayer
const LookControl := preload("res://player/look_control.gd")
var _look_control := LookControl.new(self)
const PadInput := preload("res://core/pad_input.gd")
## Human gamepad input; single-player accepts any pad alongside keyboard/mouse.
var pad: RefCounted
## Seat: 0 ordinary, 1 split-screen 1P, 2 gamepad-only 2P.
var seat := 0
var pad_device := -1                  # net_game assigns pads in split screen.
var keyboard := true                  # Whether keyboard/mouse input is enabled; false for 2P.
var health := 100.0
const LAND_SOUND_SPEED := 280.0       # Minimum landing speed for audio, in ups.
## PM_CrashLand / ClientEvents: delta = landing speed squared * 0.0001 in ups, doubled if crouched in air.
## delta >40 deals 5 (EV_FALL_MEDIUM, ~632 ups/7.8 m fall); >60 deals 10 (EV_FALL_FAR, ~775 ups/11.7 m).
## DAMAGE_NO_ARMOR; no self-damage reduction or knockback.
const FALL_MEDIUM_DELTA := 40.0
const FALL_FAR_DELTA := 60.0
const FALL_MEDIUM_DAMAGE := 5.0
const FALL_FAR_DAMAGE := 10.0
const STEP_MIN_SPEED := 200.0         # Footsteps require running speed in ups; Q3 walking is silent.
const STEP_DIST := 72.0               # Quake units traveled per footstep.
var _step_dist := 0.0
var _fall_speed := 0.0
const PAIN_INTERVAL := 700             # ms; pain_debounce_time (g_active.c P_DamageFeedback).
var _pain_at := -10000
var _clock := 0.0                  # Seconds simulated; stops while practice is paused.
var _hurt_sent := -10000           # Last lethal-hazard report (ms), so one death is not reported every frame.
## TeleportPlayer: velocity 400 ups along the exit facing, no ground friction for pm_time 160 ms (g_misc.c).
const TELEPORT_SPEED := 400.0
const TELEPORT_HOLD := 0.16
var armor := 0.0
## Active powerups: ID -> local time in seconds when it ends. Online the server decides (net/powerup_sync.gd).
var powerups := {}
var items_taken := {}              # Item ID -> count this match, for scoreboard statistics.
var _decay_timer := 0.0

## Replicated display name, color index, and spawn yaw, initialized by net_game.
var display_name := ""
var color_index := 0
var team_id := -1                  # Server-assigned team; -1 in free-for-all and practice.
## Third-person character ID; see characters/character_model.gd.
var character := "assault"
var spawn_yaw := 0.0
## Dead multiplayer players cannot move, fire, or be hit.
var dead := false


func _ready() -> void:
	_spawn = global_transform
	_box = BoxShape3D.new()
	shape_node.shape = _box
	set_height(STAND_HEIGHT)
	# Match Quake's floor classification.
	floor_max_angle = acos(MIN_WALK_NORMAL)
	floor_snap_length = step_size / U     # Snap to the ground while descending steps.
	floor_constant_speed = true           # Preserve horizontal speed across slopes.
	floor_stop_on_slope = true
	floor_block_on_wall = false
	collision_mask |= Damage.CLIP_LAYER
	# Godot carries a body along with what it stands on and adds that speed when it leaves. The only moving thing to
	# stand on is another player, whose respawn or teleport then reads as thousands of ups. In Q3 nobody is carried.
	platform_floor_layers = 0
	platform_on_leave = CharacterBody3D.PLATFORM_ON_LEAVE_DO_NOTHING
	health = max_health
	add_to_group("damageable")
	head.rotation.y = spawn_yaw
	_setup_interpolation()
	if not is_simulated():
		_setup_remote()
		return
	if is_bot:
		_setup_bot()
		return
	add_to_group("local_player")         # Pickups find local humans through this group; split screen has two.
	_setup_input()
	camera.current = true
	apply_view_settings()
	keyboard = seat != 2
	pad = PadInput.new(pad_device)
	if seat != 2:                        # 2P Start opens the shared 1P pause menu.
		pause_menu = PauseMenu.new()
		pause_menu.player = self
		add_child(pause_menu)
	speed_label.visible = false        # Rendered by game_hud instead.
	info_label.visible = false         # Replaced by the H control-help panel.
	game_hud = GameHud.new()
	game_hud.player = self
	game_hud.weapons = get_node_or_null("Weapons")
	$HUD.add_child(game_hud)
	if keyboard:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


## Whether this is a local human, including 2P; always false for bots.
func is_local() -> bool:
	return is_multiplayer_authority() and not is_bot


## Whether this machine simulates the player's movement and weapons.
func is_simulated() -> bool:
	return is_multiplayer_authority()


## Bots have no camera/HUD/hardware input; BotBrain fills bot_cmd each physics step.
func _setup_bot() -> void:
	camera.current = false
	$HUD.visible = false
	set_process_unhandled_input(false)
	auto_bhop = true                    # Holding jump hops immediately on landing.
	add_to_group("bots")
	var brain := BotBrain.new()
	brain.name = "Brain"
	brain.player = self
	brain.skill = bot_skill
	add_child(brain)


# ---------------------------------------------------------------- Human/bot input interface

## Movement axes: +x right, +y forward; digital keys use -1/0/1, analog pads clamp to unit length.
func input_move() -> Vector2:
	if is_bot:
		return Vector2(bot_cmd.side, bot_cmd.forward)
	var v := Vector2.ZERO
	if keyboard:
		v = Vector2(Input.get_axis("move_left", "move_right"), Input.get_axis("move_back", "move_forward"))
	if pad and v == Vector2.ZERO:
		v = pad.move()
		# Zero small off-axis stick components so CPM A/D-only acceleration remains accessible.
		if absf(v.x) < 0.25:
			v.x = 0.0
		if absf(v.y) < 0.25:
			v.y = 0.0
	return v


## Whether jump is held.
func input_jump_held() -> bool:
	if is_bot:
		return bot_cmd.jump
	return (keyboard and Input.is_action_pressed("jump")) or (pad != null and pad.held("jump"))


## Whether crouch is held.
func input_crouch() -> bool:
	if is_bot:
		return bot_cmd.crouch
	return (keyboard and Input.is_action_pressed("crouch")) or (pad != null and pad.held("crouch"))


## Whether fire is held.
func input_fire() -> bool:
	if is_bot:
		return bot_cmd.fire
	return (keyboard and Input.is_action_pressed("fire")) or input_fire_pad()


## Gamepad fire works without mouse capture.
func input_fire_pad() -> bool:
	return pad != null and pad.held("fire")


## Scoreboard held state from Tab or gamepad Back.
func input_scoreboard() -> bool:
	return (keyboard and Input.is_action_pressed("scoreboard")) or (pad != null and pad.held("scoreboard"))


## Remote players disable input, simulation, and HUD; Net interpolates position.
## Physics interpolation is enabled globally in project.godot:
##   disable it at the root for per-frame item animations, effects, and remote players,
##   which would otherwise gain latency and jitter from double interpolation.
##   Enable it for locally simulated bodies to smooth between physics steps.
##   Disable Head interpolation for immediate mouse look while retaining interpolated body position.
func _setup_interpolation() -> void:
	get_tree().root.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_ON if is_simulated() \
			else Node.PHYSICS_INTERPOLATION_MODE_OFF
	head.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	reset_physics_interpolation()


func _setup_remote() -> void:
	set_physics_process(false)
	set_process_unhandled_input(false)
	camera.current = false
	$HUD.visible = false


# ---------------------------------------------------------------- input

func _setup_input() -> void:
	Settings.ensure_input()          # Install default and customized bindings from settings.gd.


## Apply FOV/fullscreen/fps settings, including updates from the pause panel.
## Convert mouse counts to Quake-style look: sensitivity * m_yaw degrees per count.
func look(relative: Vector2) -> void:
	var k := deg_to_rad(m_yaw * Settings.sensitivity)
	var dy := -relative.y if Settings.invert_y else relative.y
	head.rotate_y(-relative.x * k)
	camera.rotation.x = clampf(camera.rotation.x - dy * k, deg_to_rad(-89.0), deg_to_rad(89.0))


## Update gamepad buttons per physics step, preserving Q3 jump release/queue semantics and weapon/menu edges.
func _pad_tick() -> void:
	if pad == null:
		return
	pad.update()
	var active := not dead and not is_frozen()
	if pad.just("jump") and active:
		_jump_queued = true
	elif pad.released("jump") and not (keyboard and Input.is_action_pressed("jump")):
		_jump_queued = false           # PMF_JUMP_HELD
	if pad.just("pause") and get_tree().get_first_node_in_group("keybind_panel") == null:     # There Start cancels a capture.
		_open_menu()
	var w := get_node_or_null("Weapons")
	if w == null or not active:             # In the menu the same buttons move the selection.
		return
	if pad.just("weapon_next"):
		w.cycle(1)
	if pad.just("weapon_prev"):
		w.cycle(-1)
	if pad.just("weapon_last"):
		w.select(w.last)
	for i in WeaponDefs.LIST.size():
		if pad.just("weapon_%d" % (i + 1)):
			w.select(i)


## The pause menu shown to this player; split-screen 2P shares the one of 1P. Null for bots and remote players.
func _menu() -> CanvasLayer:
	if pause_menu or seat != 2:
		return pause_menu
	for p in get_tree().get_nodes_in_group("local_player"):
		if p.pause_menu:
			return p.pause_menu
	return null


## Start toggles the pause menu.
func _open_menu() -> void:
	var menu := _menu()
	if menu:
		var nav := get_tree().get_first_node_in_group("pad_navigation")
		var device: int = pad.device if pad else -1
		if device < 0:
			for connected in Input.get_connected_joypads():
				if Input.is_joy_button_pressed(connected, JOY_BUTTON_START):
					device = connected
					break
		if nav and (nav.start_consumed(device) or (menu.is_open() and not nav.can_toggle(device))):
			return
		if menu.is_open():
			menu.close()
		else:
			menu.open(self)


## Integrate gamepad look per rendered frame independently of movement physics.
func _process(delta: float) -> void:
	_look_control.update(delta)
	if is_simulated() and not is_bot:
		# The body is drawn between its last two physics positions, so the eye offset must be too. Applied at once,
		# it dropped the view by up to a full step for a frame on every stair.
		head.position.y = lerpf(_view_y_prev, _view_y, Engine.get_physics_interpolation_fraction())
	if is_local() and seat != 2:
		Sfx.hear_space(get_world_3d(), camera.global_position, delta)


## Expose the shared visibility query for input diagnostics and tests.
func enemy_under_crosshair() -> bool:
	return _look_control.enemy_under_crosshair()


## Reapply FOV and display settings after changes.
func apply_view_settings() -> void:
	camera.fov = Settings.vertical_fov()
	Settings.apply_display()


func _unhandled_input(event: InputEvent) -> void:
	if not keyboard or event is InputEventJoypadButton or event is InputEventJoypadMotion:
		return                         # Each player's _pad_tick reads their assigned gamepad.
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		look(event.relative)
	elif event is InputEventMouseButton and event.pressed \
			and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		return
	elif event.is_action_pressed("ui_cancel"):
		if pause_menu:
			pause_menu.open()
		else:
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		return

	if event.is_action("jump"):
		if event.is_pressed():
			_jump_queued = not dead and not is_frozen()
		elif not event is InputEventMouseButton:
			_jump_queued = false   # Q3 PMF_JUMP_HELD clears only when jump is released.
	if event.is_action_pressed("reset") and online_game() == null:   # Disable the R teleport shortcut online.
		respawn()
	if event.is_action_pressed("toggle_cpm"):
		if online_game():                    # One movement mode for the whole room, chosen by its host.
			_toast(Lang.t("The host set this room to %s") % ("CPM" if cpm else "VQ3"))
		else:
			cpm = not cpm
			_toast(Lang.t("%s mode") % ("CPM" if cpm else "VQ3"))
	if event.is_action_pressed("toggle_autohop"):
		auto_bhop = not auto_bhop
		_toast(Lang.t("Auto-hop on") if auto_bhop else Lang.t("Auto-hop off"))
	if event.is_action_pressed("toggle_help") and game_hud:
		game_hud.show_help = not game_hud.show_help
	if event.is_action_pressed("leave_game"):
		_leave_game()
	if event.is_action_pressed("toggle_self_damage") and online_game() == null:  # The server controls multiplayer rules.
		self_damage = not self_damage
		_toast(Lang.t("Self-damage on") if self_damage else Lang.t("Self-damage off"))
	if event.is_action_pressed("toggle_strafe_hud"):
		strafe_hud.cycle_mode()
		_toast([Lang.t("Trainer: full"), Lang.t("Trainer: angle bar only"), Lang.t("Trainer: off")][strafe_hud.mode])


func _toast(text: String) -> void:
	if game_hud:
		game_hud.toast(text)


## F10 returns to the main menu, disconnecting first online.
func _leave_game() -> void:
	var scene := get_tree().current_scene
	if scene and scene.has_method("leave"):
		scene.leave()
	else:
		get_tree().change_scene_to_file("res://menu.tscn")


## Reset position, view, velocity, health, and equipment at the spawn point.
func respawn() -> void:
	global_transform = _spawn
	_reset_view()
	head.rotation = Vector3(0, spawn_yaw, 0)
	camera.rotation = Vector3.ZERO
	velocity = Vector3.ZERO
	top_speed = 0.0
	health = max_health
	armor = 0.0
	if online_game() == null:
		powerups.clear()
	_knockback_time = 0.0
	_jump_queued = false
	var w := get_node_or_null("Weapons")
	if w and w.has_method("reset_loadout"):
		w.reset_loadout()


func _wants_jump() -> bool:
	if dead or is_frozen():
		return false
	if auto_bhop and input_jump_held():
		return true
	return _jump_queued


# ---------------------------------------------------------------- movement

func _physics_process(delta: float) -> void:
	_clock += delta
	_pad_tick()
	_jump_timer = maxf(_jump_timer - delta, 0.0)
	_knockback_time = maxf(_knockback_time - delta, 0.0)
	_decay_vitals(delta)
	var match_game := online_game()
	if match_game and match_game.frozen():
		# PmoveSingle returns early for PM_INTERMISSION: nobody moves, so nobody falls past a pit that cannot kill now.
		velocity = Vector3.ZERO
		_fall_speed = 0.0
		_update_view(delta)
		_update_hud()
		return
	_update_crouch()

	var mv := input_move()
	var fmove := mv.y
	var smove := mv.x
	if dead or is_frozen():
		fmove = 0.0
		smove = 0.0

	# Use Head yaw only to keep wishdir horizontal.
	var hb := head.global_transform.basis
	var wishdir := -hb.z * fmove + hb.x * smove
	wishdir.y = 0.0
	var wishspeed := 0.0
	if wishdir.length_squared() > 0.0001:
		wishdir = wishdir.normalized()
		# PM_CmdScale: half analog input gives half speed; digital input is full speed.
		wishspeed = run_speed() * minf(Vector2(fmove, smove).length(), 1.0)

	var vel := velocity * U

	if not is_bot:                         # Bots have no HUD or strafe trainer.
		var yaw := head.global_rotation.y
		# Mouse look updates once per render frame; below 120 fps, physics steps see uneven angular deltas.
		# Smooth over about 25 ms to estimate turn rate independently of rendering cadence.
		var raw_rate := wrapf(yaw - _last_yaw, -PI, PI) / delta
		hud_yaw_rate = lerpf(hud_yaw_rate, raw_rate, 1.0 - exp(-delta / YAW_RATE_SMOOTH))
		_last_yaw = yaw
		hud_fmove = fmove
		hud_smove = smove
		hud_dt = delta

	# PM_GroundTrace: treat motion away from the floor as airborne,
	# suppressing friction for ramp jumps and ramp slides.
	var on_floor := is_on_floor()
	var stood := on_floor                  # A stair edge can fail the test below while the body still snaps down.
	if on_floor and vel.dot(get_floor_normal()) > 10.0:
		on_floor = false

	# PM_CheckJump skips friction on takeoff, preserving bunnyhop speed.
	# Landing and footstep audio.
	if on_floor and not grounded and _fall_speed < -LAND_SOUND_SPEED:
		_move_sound("land", linear_to_db(clampf(-_fall_speed / 700.0, 0.35, 1.0)), randf_range(0.95, 1.05))
	if on_floor and not grounded:
		_crash_land(_fall_speed)
	if on_floor:
		var hs := Vector2(vel.x, vel.z).length()
		if hs > STEP_MIN_SPEED and not crouching:
			_step_dist += hs * delta
			if _step_dist >= STEP_DIST:
				_step_dist = 0.0
				_move_sound("step", -8.0, randf_range(0.9, 1.1))
	else:
		_step_dist = STEP_DIST * 0.6           # Allow the first footstep shortly after landing.
	_fall_speed = vel.y

	if on_floor and _wants_jump():
		_move_sound("jump", -6.0, randf_range(0.95, 1.05))
		vel = _jump(vel)
		on_floor = false
		jumped.emit(_ground_frames)
		_ground_frames = 0
	elif on_floor:
		_ground_frames += 1

	hud_active = false
	if on_floor:
		if _knockback_time <= 0.0:
			vel = _friction(vel, delta)
		if crouching:
			wishspeed *= duck_scale
		vel = _accelerate(vel, wishdir, wishspeed, ground_accel, delta)
	else:
		vel = _air_move(vel, wishdir, wishspeed, fmove, smove, delta)
		air_tick.emit()

	vel.y -= gravity * delta
	grounded = on_floor

	velocity = vel / U
	_try_step_up(on_floor, delta)
	var before := global_position
	move_and_slide()
	if stood and is_on_floor():
		_smooth_step_down(before)

	_update_view(delta)
	_update_hud()


## PM_CheckJump: CPM adds jump speed to upward ramp velocity,
## and grants +100 ups when jumping again within cpm_double_jump_window.
func _jump(vel: Vector3) -> Vector3:
	_jump_queued = false
	if cpm:
		# CPM ramp jumps add upward speed; closely spaced jumps gain another 100 ups.
		vel.y = maxf(vel.y, 0.0) + jump_speed
		if _jump_timer > 0.0:
			vel.y += cpm_double_jump
		_jump_timer = cpm_double_jump_window
	else:
		vel.y = jump_speed
	return vel


## PM_Friction, grounded only.
func _friction(vel: Vector3, delta: float) -> Vector3:
	var speed := Vector2(vel.x, vel.z).length()
	if speed < 1.0:
		vel.x = 0.0
		vel.z = 0.0
		return vel
	var control := maxf(speed, stop_speed)
	var drop := control * friction * delta
	var f := maxf(speed - drop, 0.0) / speed
	vel.x *= f
	vel.z *= f
	return vel


## PM_Accelerate is the basis of strafe jumping.
## Cap only the velocity projection along wishdir at wishspeed,
## so nearly perpendicular input leaves room for further acceleration,
## allowing total speed to exceed max_speed.
func _accelerate(vel: Vector3, wishdir: Vector3, wishspeed: float,
		accel: float, delta: float) -> Vector3:
	var current := vel.x * wishdir.x + vel.z * wishdir.z
	var add := wishspeed - current
	if add <= 0.0:
		return vel
	var accel_speed := minf(accel * delta * wishspeed, add)
	vel.x += accel_speed * wishdir.x
	vel.z += accel_speed * wishdir.z
	return vel


## PM_AirMove for VQ3 with optional CPM behavior.
func _air_move(vel: Vector3, wishdir: Vector3, wishspeed: float,
		fmove: float, smove: float, delta: float) -> Vector3:
	if wishspeed == 0.0:
		return vel

	var accel := air_accel
	var air_wishspeed := wishspeed
	if cpm:
		if vel.x * wishdir.x + vel.z * wishdir.z < 0.0:
			accel = cpm_air_stop_accel
		# A/D-only input enables CPM air strafing.
		if fmove == 0.0 and smove != 0.0:
			air_wishspeed = minf(wishspeed, cpm_strafe_speed)
			accel = cpm_strafe_accel

	if is_bot:
		vel = _accelerate(vel, wishdir, air_wishspeed, accel, delta)
	else:
		var speed_before := Vector2(vel.x, vel.z).length()
		_record_strafe_hud(vel, wishdir, air_wishspeed, accel * delta * air_wishspeed)
		vel = _accelerate(vel, wishdir, air_wishspeed, accel, delta)
		hud_gain = Vector2(vel.x, vel.z).length() - speed_before
	if cpm:
		vel = _air_control(vel, wishdir, wishspeed, fmove, smove, delta)
	return vel


## CPM PM_Aircontrol turns W/S-only movement without losing speed.
func _air_control(vel: Vector3, wishdir: Vector3, wishspeed: float,
		fmove: float, smove: float, delta: float) -> Vector3:
	if fmove == 0.0 or smove != 0.0 or wishspeed == 0.0:
		return vel
	var zspeed := vel.y
	var h := Vector3(vel.x, 0.0, vel.z)
	var speed := h.length()
	if speed < 0.001:
		return vel
	h /= speed
	var dot := h.dot(wishdir)
	if dot > 0.0:
		var k := 32.0 * cpm_air_control * dot * dot * delta
		h = (h * speed + wishdir * k).normalized()
	h *= speed
	return Vector3(h.x, zspeed, h.z)


const STEP_LOOK := 0.1                 # Meters; see _try_step_up.
const STEP_LOOK_TOLERANCE := 0.06      # Rounded edge contacts read up to 5 cm low.


## The elevated retry portion of PM_StepSlideMove.
## When blocked horizontally, try up by step_size, forward, then down.
## Accept a walkable landing and raise the body before move_and_slide.
func _try_step_up(on_floor: bool, delta: float) -> void:
	# Q3 does not step up while ascending through the air.
	if not on_floor and velocity.y > 0.0:
		return
	var motion := Vector3(velocity.x, 0.0, velocity.z) * delta
	if motion.length_squared() < 1e-8:
		return

	var hit := KinematicCollision3D.new()
	if not test_move(global_transform, motion, hit):
		return                                        # No obstacle ahead.
	if hit.get_normal().y >= MIN_WALK_NORMAL:
		return                                        # Walkable slope, not a step.

	var t := global_transform
	var up := Vector3.UP * (step_size / U)
	var up_hit := KinematicCollision3D.new()
	if test_move(t, up, up_hit):
		up = up_hit.get_travel()                      # Ceiling blocks the upward move.
	if up.y < 0.01:
		return
	t.origin += up

	var heading := motion.normalized()
	var travel := _slide_probe(t, motion)
	if travel.dot(heading) <= hit.get_travel().dot(heading) + 0.001:
		return                                        # Still blocked when raised: this is a wall.
	t.origin += travel

	var down_hit := KinematicCollision3D.new()
	if not test_move(t, Vector3.DOWN * up.y, down_hit):
		return                                        # No floor below.
	var rise := up.y + down_hit.get_travel().y
	if down_hit.get_normal().y < MIN_WALK_NORMAL:
		# Either a slope too steep to stand on, or only the edge of a step: at low speed one tick covers a few
		# millimeters, and the contact with the edge has a slanted normal. Look STEP_LOOK further. The surface there
		# must be walkable and as high as the edge touched here, so nothing behind a gap or a wall lifts the player.
		var ahead := _slide_probe(t, heading * STEP_LOOK)
		if ahead.length() < STEP_LOOK * 0.2:
			return
		t.origin += ahead
		if not test_move(t, Vector3.DOWN * up.y, down_hit) or down_hit.get_normal().y < MIN_WALK_NORMAL:
			return
		var edge_rise := rise
		rise = up.y + down_hit.get_travel().y
		if absf(rise - edge_rise) > STEP_LOOK_TOLERANCE:
			return
	if rise < 0.01:
		return
	global_position.y += rise
	if on_floor:
		_add_step(rise)
	if velocity.y < 0.0:
		velocity.y = 0.0


## How far the body gets from a transform along a horizontal motion, sliding once along a wall in the way, like
## PM_SlideMove. Without the slide, stairs stop anyone who brushes their side wall.
func _slide_probe(from: Transform3D, motion: Vector3) -> Vector3:
	var hit := KinematicCollision3D.new()
	if not test_move(from, motion, hit):
		return motion
	var travel := hit.get_travel()
	var slide := hit.get_remainder().slide(hit.get_normal())
	slide.y = 0.0
	if slide.length_squared() > 1e-10:
		from.origin += travel
		travel += hit.get_travel() if test_move(from, slide, hit) else slide
	return travel


## CG_StepOffset (cg_view.c): a new step adds to what is left of the previous one and restarts the 200 ms.
func _add_step(height: float) -> void:
	_step_change = clampf(_step_offset() + height, -MAX_STEP_CHANGE, MAX_STEP_CHANGE)
	_step_left = STEP_TIME


func _step_offset() -> float:
	return _step_change * _step_left / STEP_TIME


## Floor snapping drops the body a whole stair at once; Q3 falls there instead. Smooth any drop steeper than a
## walkable slope.
func _smooth_step_down(before: Vector3) -> void:
	var moved := global_position - before
	var drop := -moved.y - Vector2(moved.x, moved.z).length() * 1.1
	if drop > 0.03:
		_add_step(moved.y)


# ---------------------------------------------------------------- powerups

func has_powerup(id: String) -> bool:
	return powerup_left(id) > 0.0


## Seconds left, or zero.
func powerup_left(id: String) -> float:
	return maxf(float(powerups[id]) - powerup_clock(), 0.0) if powerups.has(id) else 0.0


## Clock of the end times in powerups: the match clock online (net/powerup_sync.gd), simulated time in practice.
func powerup_clock() -> float:
	var game := online_game()
	return game.now() if game else _clock


## ps.speed: haste multiplies g_speed by 1.3 on the ground and in the air.
func run_speed() -> float:
	return max_speed * (ItemDefs.HASTE_FACTOR if has_powerup("haste") else 1.0)


## s_quadFactor for shots fired now.
func damage_scale() -> float:
	return ItemDefs.QUAD_FACTOR if has_powerup("quad") else 1.0


# ---------------------------------------------------------------- crouch

func _update_crouch() -> void:
	var want := input_crouch()
	if want and not crouching:
		crouching = true
		set_height(CROUCH_HEIGHT)
	elif not want and crouching and _can_stand():
		crouching = false
		set_height(STAND_HEIGHT)


func set_height(h: float) -> void:
	# Keep feet fixed at the origin and grow height upward.
	_box.size = Vector3(PLAYER_WIDTH, h, PLAYER_WIDTH)
	shape_node.position = Vector3(0.0, h * 0.5, 0.0)


func _can_stand() -> bool:
	# Sweep the crouched collider upward by the standing-height difference before allowing uncrouch.
	# Use test_move because Jolt intersect_shape can miss overlaps with large triangle faces.
	return not test_move(global_transform, Vector3.UP * (STAND_HEIGHT - CROUCH_HEIGHT))


# ---------------------------------------------------------------- jump pad

## Q3 AimAtTarget computes launch velocity whose trajectory peaks at apex.
func launch_to(apex: Vector3) -> void:
	var g := gravity / U
	var height := apex.y - global_position.y
	if height <= 0.0:
		return
	var time := sqrt(height / (0.5 * g))
	var dir := apex - global_position
	dir.y = 0.0
	var v := dir / time
	v.y = time * g
	velocity = v
	_jump_timer = 0.0


## TeleportPlayer (g_misc.c): move to the destination 1 unit up, face exit_yaw with level pitch, push out at
## 400 ups, suppress ground friction for 160 ms (PMF_TIME_KNOCKBACK), skip interpolation (EF_TELEPORT_BIT),
## then G_KillBox: telefrag every other player whose box overlaps ours. Called on the simulating machine only.
func teleport_to(dest: Vector3, exit_yaw: float) -> void:
	global_position = dest + Vector3.UP / U
	_reset_view()
	head.rotation = Vector3(0, exit_yaw, 0)
	camera.rotation = Vector3.ZERO
	velocity = -head.global_transform.basis.z * TELEPORT_SPEED / U
	_knockback_time = TELEPORT_HOLD
	_fall_speed = 0.0
	_last_yaw = head.global_rotation.y
	_telefrag()


## G_KillBox: 100000 damage, MOD_TELEFRAG, credited to the teleporting player. Online the teleporting
## machine decides, like weapon hits; the server checks that the victim stands at a teleporter exit.
func _telefrag() -> void:
	var box := get_damage_aabb()
	var game := online_game()
	for other in get_tree().get_nodes_in_group("damageable"):
		if other == self or not other.has_method("get_damage_aabb") or ("dead" in other and other.dead):
			continue
		if not box.intersects(other.get_damage_aabb()):
			continue
		if game:
			if other.has_method("is_local"):        # Report directly: no knockback, hit sound or damage number.
				game.report_damage(other, 100000.0, Vector3.ZERO, "telefrag", self)
		else:
			other.take_damage(100000.0, self, Vector3.ZERO, "telefrag")


## Hazard volumes (maps/hazard.gd): weapon "hurt" kills (trigger_hurt), "lava" deals amount with armor.
## Online the server applies it (net_game.gd _damage); offline a lethal hazard always respawns (there is
## no floor to stand on), while lava follows the F4 self-damage switch like falling damage.
func hazard_damage(weapon: String, amount: float) -> void:
	if dead or not is_simulated():
		return
	var game := online_game()
	if weapon == "hurt":
		if Time.get_ticks_msec() - _hurt_sent < 500:
			return
		_hurt_sent = Time.get_ticks_msec()
		if game:
			game.report_damage(self, 0.0, Vector3.ZERO, "hurt", self)
			return
		Sfx.play("death")
		respawn()
		return
	if game:
		game.report_damage(self, amount, Vector3.ZERO, weapon, self)
		if not has_powerup("battlesuit"):
			play_pain()
		return
	if not self_damage:
		return
	_env_hit(weapon, amount)


## Offline environment damage (falling, lava) once the F4 switch allows it.
func _env_hit(weapon: String, amount: float) -> void:
	_lose(ItemDefs.env_damage(weapon, amount, armor, has_powerup("battlesuit")))


## Offline: subtract [health, armor], the result of ItemDefs.env_damage or weapon_damage; empty means no damage at all.
func _lose(taken: Array) -> void:
	if taken.is_empty():
		return
	armor -= taken[1]
	health -= taken[0]
	if health <= 0.0:
		Sfx.play("death")
		respawn()
	else:
		play_pain()


# ---------------------------------------------------------------- view / HUD

## After a teleport, draw the new place at once instead of sliding there.
func _reset_view() -> void:
	reset_physics_interpolation()
	_step_left = 0.0
	_view_y = _eye_height
	_view_y_prev = _eye_height
	head.position.y = _eye_height


func _update_view(delta: float) -> void:
	var target := CROUCH_EYE if crouching else STAND_EYE
	_eye_height = move_toward(_eye_height, target, (STAND_EYE - CROUCH_EYE) / 0.1 * delta)
	_step_left = maxf(_step_left - delta, 0.0)
	_view_y_prev = _view_y
	_view_y = _eye_height - _step_offset()
	head.position.y = _view_y              # Shots in this physics step start from the exact eye; _process smooths the view.


func _record_strafe_hud(vel: Vector3, wishdir: Vector3, wishspeed: float, accel_speed: float) -> void:
	hud_speed = Vector2(vel.x, vel.z).length()
	hud_vel_yaw = atan2(-vel.x, -vel.z)
	hud_wish_yaw = atan2(-wishdir.x, -wishdir.z)
	hud_wishspeed = wishspeed
	hud_accel = accel_speed
	hud_phi = wrapf(hud_wish_yaw - hud_vel_yaw, -PI, PI)
	hud_max_gain = max_air_gain(hud_speed, wishspeed, accel_speed)
	hud_active = true


## Maximum horizontal speed gain at the optimal angle for one physics step, in ups.
## If v <= W-A, add all A forward; otherwise the optimal angle satisfies cos(phi)=(W-A)/v.
static func max_air_gain(v: float, w: float, a: float) -> float:
	if a <= 0.0 or w <= 0.0:
		return 0.0
	if v <= w - a:
		return a
	var c := (w - a) / v
	return sqrt(v * v + a * a + 2.0 * v * a * c) - v


func _update_hud() -> void:
	if is_bot:
		return
	var ups := Vector2(velocity.x, velocity.z).length() * U
	top_speed = maxf(top_speed, ups)
	speed_label.text = "%d ups" % roundi(ups)


# ---------------------------------------------------------------- damage

## Q3 G_Damage: knockback=min(damage,200), velocity += dir * g_knockback * knockback / mass.
## Each damage point adds 5 ups; suppress ground friction for 50-200 ms after knockback.
## Halve self-damage without reducing knockback.
func take_damage(amount: float, attacker: Node, dir: Vector3, weapon := "", splash := false) -> void:
	if dead:
		return
	var game := online_game()
	if game:
		# The server applies health. A remote client only predicts its own knockback and hit marker;
		# the server does not echo that knockback (net_game.gd apply_hit).
		if game.multiplayer.is_server():
			var aid: int = game.id_of(attacker) if attacker and attacker.has_method("is_local") else 0
			game.apply_hit(aid, self, amount, dir, weapon, splash)
			return
		var attacker_id: int = game.id_of(attacker) if attacker else 0
		if game.frozen() or not game.permits_weapon_hit(attacker_id, game.id_of(self)):
			return
		if is_local():
			apply_knockback(amount, dir)
			if attacker != self:
				hit_from(dir)
		if attacker and attacker != self and attacker.has_method("on_hit_other") and attacker.is_local():
			attacker.on_hit_other(amount)
		return
	apply_knockback(amount, dir)
	if attacker == self and not self_damage:     # F4 switch off: offline practice ignores self-damage.
		return
	_lose(ItemDefs.weapon_damage(amount, armor, weapon, splash, has_powerup("battlesuit"), attacker == self))


## Compute landing damage from the previous vertical velocity in ups; downward is negative.
func _crash_land(fall_speed: float) -> void:
	if dead or not is_simulated():
		return
	var delta := fall_speed * fall_speed * 0.0001
	if crouching:
		delta *= 2.0                           # Q3 doubles crash delta for crouched landings, halving the damage thresholds.
	var dmg := 0.0
	if delta > FALL_FAR_DELTA:
		dmg = FALL_FAR_DAMAGE
	elif delta > FALL_MEDIUM_DELTA:
		dmg = FALL_MEDIUM_DAMAGE
	if dmg <= 0.0:
		return
	var game := online_game()
	if game:
		game.report_damage(self, dmg, Vector3.ZERO, "falling", self)   # The server subtracts health without armor absorption.
		if not has_powerup("battlesuit"):
			play_pain()
		return
	if not self_damage:                     # Offline practice shares the F4 self-damage switch.
		return
	_env_hit("falling", dmg)


## Offline regeneration and decay above 100, once per second; online the server handles both.
func _decay_vitals(delta: float) -> void:
	var regen := has_powerup("regen")
	if online_game() or (health <= max_health and armor <= max_health and not regen):
		_decay_timer = 0.0
		return
	_decay_timer += delta
	if _decay_timer >= 1.0:
		_decay_timer -= 1.0
		var v := ItemDefs.tick_vitals(health, armor, regen)
		if v[0] > health:
			play_regen()
		health = v[0]
		armor = v[1]


## Pickup eligibility based on BG_CanItemBeGrabbed.
func can_pick_up(d: Dictionary) -> bool:
	if not ItemDefs.vitals_allow(d, health, armor):
		return false
	if d.type == "ammo":
		return $Weapons.can_take_ammo(d.weapon)
	return true


## Apply offline pickups directly; online vitals come from the server and equipment through receive_item.
func pick_up(d: Dictionary) -> void:
	var v := ItemDefs.apply_vitals(d, health, armor)
	health = v[0]
	armor = v[1]
	if d.type == "powerup":
		ItemDefs.extend_powerup(powerups, d.id, float(d.amount), powerup_clock())
	receive_item(d)


## Grant weapon/ammo and show pickup feedback.
func receive_item(d: Dictionary) -> void:
	var w := $Weapons
	if d.type == "weapon" or d.type == "ammo":
		w.give(d)
	if is_local():
		Sfx.play(_pickup_sound(d))
	else:
		Sfx.play_at(_pickup_sound(d), global_position, -4.0)
	if game_hud:
		game_hud.pickup(ItemDefs.display_name(d), _item_color(d))
	items_taken[d.id] = items_taken.get(d.id, 0) + 1


func _pickup_sound(d: Dictionary) -> String:
	match d.id:
		"health_mega": return "pickup_mega"
		"health_small": return "pickup_small"
		"armor_shard": return "pickup_shard"
	match d.type:
		"weapon": return "pickup_weapon"
		"ammo": return "pickup_ammo"
		"armor": return "pickup_armor"
		"powerup": return "pickup_powerup"
	return "pickup_health"


func _item_color(d: Dictionary) -> Color:
	if d.has("color"):
		return d.color
	return WeaponDefs.LIST[WeaponDefs.index_of(d.weapon)].color


## Show damage direction for authoritative online damage forwarded by net_game.
func hit_from(dir: Vector3) -> void:
	if game_hud:
		game_hud.damage_from(dir)


## G_Damage knockback = min(damage,200) * 1000 / player mass 200.
func apply_knockback(amount: float, dir: Vector3) -> void:
	var kb := minf(amount, 200.0)
	if kb > 0.0 and dir.length_squared() > 1e-8:
		velocity += dir.normalized() * (knockback_scale * kb / MASS) / U
		if _knockback_time <= 0.0:
			_knockback_time = clampf(kb * 2.0, 50.0, 200.0) / 1000.0


## Return the connected net_game, or null offline.
func online_game() -> Node:
	var net := get_node_or_null("Net")
	if net and net.net_game and net.net_game.is_online():
		return net.net_game
	return null


## Block movement and firing during intermission or while the pause menu is open.
func is_frozen() -> bool:
	var menu := _menu()
	if menu and menu.is_open():
		return true
	var game := online_game()
	return game != null and game.frozen()


## Apply server-declared multiplayer death.
func die() -> void:
	dead = true
	_knockback_time = 0.0
	if is_local():
		Sfx.play("death")
	else:
		Sfx.play_at("death", global_position + Vector3.UP, -2.0)
	$Net.set_dead(true)                    # Also for local players: bots on the host must not hit or bump into the body.


## Respawn at the server-selected point.
func respawn_at(pos: Vector3, yaw: float) -> void:
	dead = false
	if is_simulated():
		_spawn = Transform3D(Basis.IDENTITY, pos)
		spawn_yaw = yaw
		respawn()
		if crouching and _can_stand():
			crouching = false
			set_height(STAND_HEIGHT)
	else:
		global_position = pos
		head.rotation.y = yaw
		camera.rotation = Vector3.ZERO
		crouching = false
		set_height(STAND_HEIGHT)
		_reset_view()
		reset_physics_interpolation()
	$Net.set_dead(false)


## Damage AABB shrinks while crouched.
func get_damage_aabb() -> AABB:
	var h := CROUCH_HEIGHT if crouching else STAND_HEIGHT
	return AABB(global_position - Vector3(PLAYER_WIDTH * 0.5, 0, PLAYER_WIDTH * 0.5),
			Vector3(PLAYER_WIDTH, h, PLAYER_WIDTH))


## Q3 player origin is 24u above the feet.
func get_damage_origin() -> Vector3:
	return global_position + Vector3.UP * (24.0 / U)


## Targets report hits to trigger crosshair confirmation and hit audio.
func on_hit_other(amount := 0.0) -> void:
	var w := get_node_or_null("Weapons")
	if w:
		w.on_hit_other(amount)


## Local movement sounds are 2D; bots use positional audio for the host.
func _move_sound(sound: String, vol: float, pitch: float) -> void:
	if is_local():
		Sfx.play(sound, vol, pitch)
	elif is_bot:
		Sfx.play_at(sound, global_position, vol + 6.0, pitch)


## EV_POWERUP_REGEN: soft pulse on every healing tick.
func play_regen() -> void:
	if is_local():
		Sfx.play("regen", -10.0)
	else:
		Sfx.play_at("regen", global_position, -4.0)


## Pain pitch decreases as health drops. Like movement sounds: 2D for the local player, positional for bots.
func play_pain() -> void:
	var now := Time.get_ticks_msec()
	if now - _pain_at < PAIN_INTERVAL:
		return
	_pain_at = now
	var pitch := lerpf(0.8, 1.1, clampf(health / 100.0, 0.0, 1.0))
	if is_local():
		Sfx.play("pain", -2.0, pitch)
	else:
		Sfx.play_at("pain", global_position + Vector3.UP, -2.0, pitch)
