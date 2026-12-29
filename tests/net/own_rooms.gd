extends RefCounted
## LAN rooms hosted by this machine. Real servers elsewhere on the network advertise to the same port, so the
## discovery tests must not count or join them.

## A room no test may pick up: a foreign address (TEST-NET-1, RFC 5737) with the names and port the tests look for.
static func add_decoy(discovery: Node, room_name: String, port: int) -> void:
	discovery.servers["decoy"] = {"ip": "192.0.2.1", "port": port, "name": room_name, "players": 5, "bots": 1, "max": 8,
			"map": "decoy", "fraglimit": 0, "timelimit": 0, "cpm": false, "phase": "", "seen": INF}


static func of(discovery: Node) -> Array:
	var mine := IP.get_local_addresses()
	return discovery.sorted().filter(func(room): return room.ip in mine)
