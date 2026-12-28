class_name Sfx
extends RefCounted
## Sound playback; res://sounds/ is mixed by tools/mix_sounds.py (docs/SOUND.md).
##
##   Sfx.play("pickup_health"): non-positional feedback for the local player.
##   Sfx.play_at("explode", pos): positional shots, explosions, and footsteps.
##
## A sound may have variations named <sound>-2.wav, <sound>-3.wav ...; repeated plays pick another one each time.
## Sounds made in the world (weapons, explosions, bodies) go through the World bus, whose reverb follows the space around the listener (hear_space);
## everything else is feedback for the player and stays dry. A limiter on the master bus prevents clipping.
##
## Players live under a persistent root node and free themselves after playback; headless mode is silent.

const DIR := "res://sounds/"
const MAX_VOICES := 64
const WORLD_BUS := "World"
const SPACE_RANGE := 40.0                  # Meters; a probe ray that hits nothing within this is open sky.
const SPACE_INTERVAL := 0.25               # Seconds between probes of the listener's surroundings.
const SETTINGS_PATH := "user://settings.cfg"

static var _cache := {}
static var _last := {}                     # Sound -> index of the variation played last.
static var _reverb: AudioEffectReverb
static var _space_timer := 0.0
static var _probe := 0
static var _distances := PackedFloat32Array()
static var _host: Node
static var _enabled := -1                  # -1 means not yet detected.
static var record := false                 # Test hook: record requested sounds even in headless mode.
static var history: Array[String] = []


## Whether audio playback is available; disabled in headless mode.
static func enabled() -> bool:
	if _enabled < 0:
		_enabled = 0 if DisplayServer.get_name() == "headless" else 1
	return _enabled == 1


## Play local 2D feedback, dropping requests above MAX_VOICES.
static func play(sound: String, volume_db := 0.0, pitch := 1.0) -> void:
	if record:
		history.append(sound)
	var host := _get_host()
	if host == null or host.get_child_count() >= MAX_VOICES:
		return
	var stream := _stream(sound)
	if stream == null:
		return
	var p := AudioStreamPlayer.new()
	p.stream = stream
	p.bus = _bus_of(sound)
	p.volume_db = volume_db
	p.pitch_scale = pitch
	host.add_child(p)
	p.finished.connect(p.queue_free)
	p.play()


## Play positional audio at pos, attenuating and filtering distant sounds.
static func play_at(sound: String, pos: Vector3, volume_db := 0.0, pitch := 1.0) -> void:
	if record:
		history.append("@" + sound)
	var host := _get_host()
	if host == null or host.get_child_count() >= MAX_VOICES:
		return
	var stream := _stream(sound)
	if stream == null:
		return
	var p := AudioStreamPlayer3D.new()
	p.stream = stream
	p.bus = _bus_of(sound)
	p.volume_db = volume_db
	p.pitch_scale = pitch
	p.unit_size = 8.0                       # Meters; little attenuation within 8 m (Arena is roughly 100 m wide).
	p.max_distance = 140.0
	p.attenuation_filter_cutoff_hz = 6000.0  # Muffle distant sounds.
	p.attenuation_filter_db = -12.0
	host.add_child(p)
	p.global_position = pos
	p.finished.connect(p.queue_free)
	p.play()


## Menu volume, from 0 to 100.
static func set_volume(percent: float) -> void:
	var v := clampf(percent, 0.0, 100.0) / 100.0
	AudioServer.set_bus_volume_db(0, linear_to_db(maxf(v, 0.0001)))
	AudioServer.set_bus_mute(0, v <= 0.0)


## Volume saved by the menu, from 0 to 100.
static func saved_volume() -> float:
	var cfg := ConfigFile.new()
	cfg.load(SETTINGS_PATH)
	return float(cfg.get_value("audio", "volume", 80))


## Preload sounds to avoid stalls on first playback.
static func preload_all() -> void:
	if not enabled():
		return
	for f in ResourceLoader.list_directory(DIR):
		if f.ends_with(".wav"):
			_stream(f.get_basename().get_slice("-", 0))


## One variation of a sound, never the same twice in a row.
static func _stream(sound: String) -> AudioStream:
	if not _cache.has(sound):
		var list: Array[AudioStream] = []
		var path := DIR + sound + ".wav"
		while ResourceLoader.exists(path):
			list.append(load(path))
			path = "%s%s-%d.wav" % [DIR, sound, list.size() + 1]
		_cache[sound] = list
		if list.is_empty():
			Log.warn("sound", "Sound asset missing: path=" + path)
	var all: Array[AudioStream] = _cache[sound]
	if all.is_empty():
		return null
	var i := randi() % all.size()
	if all.size() > 1 and i == int(_last.get(sound, -1)):
		i = (i + 1) % all.size()
	_last[sound] = i
	return all[i]


static func _bus_of(sound: String) -> StringName:
	return WORLD_BUS if sound.begins_with("fire_") or sound in ["explode", "plasma_hit", "land", "step", "jump", "pain", "death", "teleport", "switch", "noammo"] else &"Master"


static func _build_buses() -> void:
	if AudioServer.get_bus_index(WORLD_BUS) >= 0:
		return
	AudioServer.add_bus()
	var bus := AudioServer.bus_count - 1
	AudioServer.set_bus_name(bus, WORLD_BUS)
	AudioServer.set_bus_send(bus, "Master")
	_reverb = AudioEffectReverb.new()
	_reverb.dry = 1.0
	_reverb.wet = 0.0
	_reverb.hipass = 0.15
	_reverb.spread = 1.0
	_reverb.predelay_msec = 20.0
	AudioServer.add_bus_effect(bus, _reverb)
	var limiter := AudioEffectHardLimiter.new()
	limiter.ceiling_db = -0.5
	AudioServer.add_bus_effect(0, limiter)


## Match the reverb to the listener's surroundings: called every frame by the local player, it measures one of
## eight directions per call after each interval. Large closed halls ring longest; open sky removes most of it.
static func hear_space(world: World3D, ear: Vector3, delta: float) -> void:
	if not enabled() or _reverb == null:
		return
	_space_timer -= delta
	if _space_timer > 0.0:
		return
	if _distances.is_empty():
		_distances.resize(8)
		_distances.fill(12.0)
	var dir := Vector3.UP if _probe == 0 else Vector3(0.0, 0.25, -1.0).normalized().rotated(Vector3.UP, TAU * _probe / 7.0)
	var hit := Damage.trace(world, ear, ear + dir * SPACE_RANGE)
	_distances[_probe] = SPACE_RANGE if hit.is_empty() else ear.distance_to(hit.position)
	_probe = (_probe + 1) % 8
	if _probe != 0:
		return
	_space_timer = SPACE_INTERVAL
	var target := space_reverb(_distances)
	_reverb.room_size = lerpf(_reverb.room_size, target[0], 0.4)
	_reverb.wet = lerpf(_reverb.wet, target[1], 0.4)
	_reverb.damping = lerpf(_reverb.damping, target[2], 0.4)


## [room size, wet level, damping] for probe distances in meters; the first one points up.
static func space_reverb(distances: PackedFloat32Array) -> Array[float]:
	var open := 0
	var sum := 0.0
	for d in distances:
		open += 1 if d >= SPACE_RANGE else 0
		sum += d
	var size := clampf(sum / distances.size() / 25.0, 0.0, 1.0)
	var closed := 1.0 - float(open) / distances.size()
	if distances[0] >= SPACE_RANGE:            # No ceiling: only the walls answer.
		closed *= 0.5
	return [lerpf(0.25, 0.85, size), lerpf(0.03, 0.2, closed), lerpf(0.35, 0.65, size)]


## Create a persistent root node lazily; do not create audio players in headless mode.
static func _get_host() -> Node:
	if not enabled():
		return null
	if _host == null or not is_instance_valid(_host):
		var tree := Engine.get_main_loop() as SceneTree
		if tree == null or tree.root == null:
			return null
		_host = Node3D.new()
		_host.name = "Sfx"
		_host.process_mode = Node.PROCESS_MODE_ALWAYS
		tree.root.add_child(_host)
		_build_buses()
		set_volume(saved_volume())
	return _host
