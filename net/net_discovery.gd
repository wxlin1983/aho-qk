class_name LanDiscovery
extends Node
## LAN discovery: servers broadcast once per second and menus collect room listings.
##
##   LanDiscovery.announcer(info_callable) sends UDP advertisements to DISCOVERY_PORT.
##   LanDiscovery.listener() collects advertisements into servers.
##
## Broadcasting lets several servers coexist on one machine without competing for a receive port;
## only the listener binds DISCOVERY_PORT.
## Packets are JSON marked g="aho-qk"; ignore other traffic.

signal servers_changed

const DISCOVERY_PORT := 27950
const INTERVAL := 1.0
const EXPIRE := 3.5                       # Remove rooms after this many seconds without advertisements.
const PROTOCOL := 5                       # Raise when an RPC signature changes: rooms of other versions are not listed or joined.

enum Role { ANNOUNCE, LISTEN }

var role := Role.LISTEN
var info: Callable                        # Server callback returning the advertisement dictionary.
var servers := {}                         # Listener ID -> {ip, port, name, players, max, map, fraglimit, timelimit, cpm, phase, seen}.
var error := ""                           # Localized listener bind error for menu display.
var _udp := PacketPeerUDP.new()
var _timer := 0.0
var _token := ""


## Create a server announcer broadcasting info.call() each second.
static func announcer(info_fn: Callable) -> LanDiscovery:
	var d := LanDiscovery.new()
	d.name = "LanDiscovery"
	d.role = Role.ANNOUNCE
	d.info = info_fn
	return d


## Create a menu listener collecting servers.
static func listener() -> LanDiscovery:
	var d := LanDiscovery.new()
	d.name = "LanDiscovery"
	d.role = Role.LISTEN
	return d


func _ready() -> void:
	if role == Role.ANNOUNCE:
		_token = "%x%x" % [randi(), Time.get_ticks_usec()]
		_udp.set_broadcast_enabled(true)
		_timer = INTERVAL                 # Advertise immediately on startup.
	else:
		var err := _udp.bind(DISCOVERY_PORT)
		if err != OK:
			error = Lang.t("Cannot search the LAN (port %d is in use; another game window may be open)") % DISCOVERY_PORT
			Log.warn("lan", "LAN listener bind failed: port=%d error=%s" % [DISCOVERY_PORT, error_string(err)])


func _exit_tree() -> void:
	_udp.close()


func _process(delta: float) -> void:
	if role == Role.ANNOUNCE:
		_timer += delta
		if _timer >= INTERVAL:
			_timer = 0.0
			_announce()
	else:
		_receive()


func _announce() -> void:
	var d: Dictionary = info.call()
	d["g"] = "aho-qk"
	d["v"] = PROTOCOL
	d["id"] = _token
	var bytes := JSON.stringify(d).to_utf8_buffer()
	# Also send to loopback when LAN broadcast does not loop back; listeners deduplicate by ID.
	for addr in ["255.255.255.255", "127.0.0.1"]:
		_udp.set_dest_address(addr, DISCOVERY_PORT)
		_udp.put_packet(bytes)


## Read one advertisement as {id, port, name, players, bots, max, map, fraglimit, timelimit, cpm, phase}, or {} for anything else:
## any program on the LAN can send to this port, so no field can be trusted to have the right type.
static func parse(bytes: PackedByteArray) -> Dictionary:
	var json := JSON.new()                  # JSON.parse_string would print an engine error for other traffic.
	if json.parse(bytes.get_string_from_utf8()) != OK or not json.data is Dictionary:
		return {}
	var d: Dictionary = json.data
	var port := _number(d, "port", 0)
	if str(d.get("g", "")) != "aho-qk" or _number(d, "v", 0) != PROTOCOL or port < 1 or port > 65535:
		return {}
	return {"id": str(d.get("id", "")), "port": port, "name": str(d.get("name", "?")),
			"players": _number(d, "players", 0), "bots": _number(d, "bots", 0), "max": _number(d, "max", 8),
			"map": str(d.get("map", "")), "fraglimit": _number(d, "fraglimit", 0), "timelimit": _number(d, "timelimit", 0),
			"cpm": d.get("cpm") is bool and d.cpm, "phase": str(d.get("phase", "")),
			"mode": "tdm" if d.get("mode") == "tdm" else "ffa",
			"friendly_fire": d.get("friendly_fire") is bool and d.friendly_fire}


static func _number(d: Dictionary, key: String, fallback: int) -> int:
	var v: Variant = d.get(key)
	return int(v) if v is float or v is int else fallback


## Drain advertisements and expire rooms silent for EXPIRE seconds.
## Emit servers_changed only for actual changes, avoiding redundant menu rebuilds.
func _receive() -> void:
	var changed := false
	var now := Time.get_ticks_msec() / 1000.0
	while _udp.get_available_packet_count() > 0:
		var bytes := _udp.get_packet()
		var ip := _udp.get_packet_ip()
		var e := parse(bytes)
		if e.is_empty():
			continue
		var id: String = e.id
		var old: Dictionary = servers.get(id, {})
		# Prefer a LAN address over loopback so other machines can connect too.
		if not old.is_empty() and ip == "127.0.0.1" and old.ip != "127.0.0.1":
			ip = old.ip
		e.ip = ip
		e.seen = now
		var same := not old.is_empty()
		for k in ["ip", "port", "name", "players", "bots", "max", "map", "fraglimit", "timelimit", "cpm", "phase", "mode", "friendly_fire"]:
			if same and old[k] != e[k]:
				same = false
		servers[id] = e
		changed = changed or not same
	for id in servers.keys():
		if now - servers[id].seen > EXPIRE:
			servers.erase(id)
			changed = true
	if changed:
		servers_changed.emit()


## Return rooms sorted by name.
func sorted() -> Array:
	var list := servers.values()
	list.sort_custom(func(a, b): return a.name < b.name or (a.name == b.name and a.port < b.port))
	return list
