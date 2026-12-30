extends Node3D
## game.tscn root: connections, roster, spawning, movement forwarding, health, and scoring.
##
## Simulation responsibilities:
##   Movement is client-owned and relayed through the server using the player's peer authority.
##   Weapon hits are resolved on the server (net/combat.gd): clients send aim, not damage amounts.
##   The server owns health, kills, respawns, scores, items, and match phases.
##   Bots run on server authority 1; see net/bot_manager.gd.
##
## Fixed-name children created in _ready keep RPC node paths identical across peers:
##   Match: net/match_flow.gd handles warmup/countdown/play/intermission.
##   ItemSync: net/item_sync.gd handles pickup and respawn synchronization.
##   ShotFx: net/shot_fx.gd mirrors remote shots.
##   Combat: net/combat.gd resolves weapon hits for remote shooters.
##   Powerups: net/powerup_sync.gd keeps powerup timers.
##   Bots: net/bot_manager.gd manages server-controlled bots.
##
## Forward match state accessors here so HUDs and tests can use game.phase directly.
##
## Each connection may own two humans. Player IDs and transport peer IDs are distinct.
## Only bots and the host guest receive direct server-local updates.
## 2P reads a gamepad; ui/split_view.gd provides separate left/right cameras and HUDs.

signal status_changed(text: String)
signal announced(text: String)
## Emitted after a peer applies the complete respawn state.
signal player_respawned(id: int)
## Server only: a death was recorded (attacker == victim for suicides and hazards). Used by tools/map_stats.gd.
signal killed(victim: int, attacker: int, weapon: String)

const PLAYER_SCENE := preload("res://player/player.tscn")
const NetHud := preload("res://ui/net_hud.gd")
const ConnectionStatus := preload("res://ui/connection_status.gd")
const NetBody := preload("res://net/net_body.gd")
const MatchFlow := preload("res://net/match_flow.gd")
const ItemSync := preload("res://net/item_sync.gd")
const PowerupSync := preload("res://net/powerup_sync.gd")
const ShotFx := preload("res://net/shot_fx.gd")
const Combat := preload("res://net/combat.gd")
const BotManager := preload("res://net/bot_manager.gd")
const SpawnPicker := preload("res://net/spawn_picker.gd")

const DEFAULT_PORT := 27960
const MAX_PLAYERS := 8
const MIN_PLAYERS := 2             # Minimum participants, including bots, to start a match.
const MAX_NAME_LEN := 16
const SPAWN_HEALTH := 125.0        # Q3 spawn health 125 decays by one per second down to 100.
const NORMAL_HEALTH := 100.0
const RESPAWN_MIN := 1.5           # Minimum wait before a fire-button respawn request.
const RESPAWN_AUTO := 5.0          # Automatic respawn delay.
const MAX_DAMAGE_REPORT := 200.0   # Maximum damage accepted per report as a basic guard.
## Environment damage the victim's own machine reports, with the largest amount accepted per report:
## EV_FALL_FAR 10 (bg_pmove.c PM_CrashLand), lava 30 * waterlevel 1 (g_active.c P_WorldEffects); "hurt" is
## a lethal hazard (g_trigger.c trigger_hurt).
const ENV_DAMAGE := {"falling": 10.0, "lava": 30.0, "hurt": 0.0}
const ENV_NAMES := {"falling": "fall", "lava": "lava", "hurt": "hazard", "telefrag": "telefrag"}
const VERSION_MESSAGE := "The server runs another version of the game; update both to the same one"
## Victim's death screen line for deaths without another player (CG_Obituary messages).
const DEATH_TEXT := {"falling": "You fell to your death", "lava": "You fell into the lava", "hurt": "You were in the wrong place"}
const CONNECT_TIMEOUT_MS := 5000   # LAN timeout after five seconds; ENet's default is much longer.
## A peer of another version can connect without either side understanding the other, and would wait forever.
const REGISTER_TIMEOUT := 20.0     # Server: seconds a peer may take to load the map and register.
const GUEST_BASE := 2_000_000
const GUEST_ID := GUEST_BASE + 1        # Split-screen 2P; bots begin at 1_000_000.
const SplitView := preload("res://ui/split_view.gd")
const Teams := preload("res://net/team_rules.gd")

const Phase := MatchFlow.Phase

## Child components.
var match_flow: Node
var item_sync: Node
var powerups: Node
var shot_fx: Node3D
var combat: Node
var bots: Node

var dedicated := false             # Dedicated servers have no local player and render no effects.
var local_name := ""
var local_character := CharacterModel.DEFAULT    # Selected character; see characters/character_model.gd.
var server_name := ""
var map: Node3D
var map_id := ""                   # Active map ID; see maps/map_list.gd.
## Split-screen state, 2P identity, and pad assignments (-1 accepts any pad).
var split := false
var guest_name := Lang.t("Player 2")
var guest_character := ""
var pads: Array[int] = [-1, -1]
var split_view: Node

## Server ID -> {name, color, frags, deaths, health, armor, dead, died_at, ping, shots, hits, bot, skill, team}.
var roster := {}
## Server-broadcast ranked scoreboard: [{id, name, color, frags, deaths, dead, ping, bot, acc}].
var scores: Array = []
var hud: CanvasLayer               # 1P HUD; huds contains both HUDs in split screen.
var huds: Array[CanvasLayer] = []
## Local human ID -> [local death time, localized cause], for 1P and 2P.
var _death := {}
var died_at: float:                # Legacy 1P accessor retained for tests.
	get: return death_time(multiplayer.get_unique_id())
var killer_text: String:
	get: return death_text(multiplayer.get_unique_id())

## Movement mode of the room, chosen by the host. Bots plan their jumps for VQ3 and keep it.
var cpm := false
var protocol := LanDiscovery.PROTOCOL
var welcome_timeout := 8.0         # Client: seconds to wait for the server's map.
var _welcome_by := INF             # Client deadline for _welcome.
var join_target := {}
var _leaving := false
var _register_by := {}             # Server: peer -> deadline for _register.

var _port := DEFAULT_PORT
var _spawn_points: Array[Node3D] = []
var _second := 0.0
var _report_timer := 0.0
var _last_report := {}

@onready var players: Node3D = $Players
@onready var spawner: MultiplayerSpawner = $Spawner


# ---------------------------------------------------------------- Match forwarding

var phase: int:
	get: return match_flow.phase
var winner_id: int:
	get: return match_flow.winner_id
var overtime: bool:
	get: return match_flow.overtime
var fraglimit: int:
	get: return match_flow.fraglimit
var timelimit: float:
	get: return match_flow.timelimit
var items: Array[Node]:
	get: return item_sync.items


## Whether match rules are enabled; see net/match_flow.gd.
func has_rules() -> bool:
	return match_flow.has_rules()


## Localized rules text for display.
func rules_text() -> String:
	return match_flow.rules_text()


## Seconds remaining in the phase.
func phase_left() -> float:
	return match_flow.phase_left()


## Whether intermission prevents movement and firing.
func frozen() -> bool:
	return match_flow.frozen()


# ---------------------------------------------------------------- Startup

func _ready() -> void:
	match_flow = _add_part(MatchFlow.new(), "Match")
	item_sync = _add_part(ItemSync.new(), "ItemSync")
	powerups = _add_part(PowerupSync.new(), "Powerups")
	shot_fx = _add_part(ShotFx.new(), "ShotFx")
	combat = _add_part(Combat.new(), "Combat")
	bots = _add_part(BotManager.new(), "Bots")
	spawner.spawn_function = _spawn_player
	# Hosts load the configured map; clients wait for the server's _welcome.


func _add_part(part: Node, part_name: String) -> Node:
	part.name = part_name
	part.game = self
	add_child(part)
	return part


## Load the shared map so item indices match; return false if unavailable.
func _load_map(id: String) -> bool:
	var info := MapList.find(id)
	if info.is_empty() or not ResourceLoader.exists(info.scene):
		Log.error("net", "Map unavailable: map=%s" % id)
		return false
	map_id = id
	map = load(info.scene).instantiate()
	# Remove offline players and practice dummies for multiplayer.
	for n in map.get_children():
		if n.name == "Player" or n.get_script() == preload("res://player/target_dummy.gd"):
			map.remove_child(n)
			n.free()
	add_child(map)
	move_child(map, 0)
	item_sync.load_from(map)
	var sp := map.get_node_or_null("SpawnPoints")
	if sp:
		for m in sp.get_children():
			_spawn_points.append(m)
	Log.info("net", "Map loaded: map=%s spawns=%d items=%d" % [id, _spawn_points.size(), items.size()])
	return true


func _start_hud() -> void:
	if hud == null and not dedicated and not split and DisplayServer.get_name() != "headless":
		hud = NetHud.new()
		hud.game = self
		add_child(hud)
		huds.append(hud)


## Create a HUD for a split-screen player; split_view attaches it to that player's viewport.
func make_hud(me_id: int) -> CanvasLayer:
	var h := NetHud.new()
	h.game = self
	h.me_id = me_id
	huds.append(h)
	if hud == null:
		hud = h
	return h


## Call every local HUD for kill feeds and announcements.
func huds_call(method: String, args: Array = []) -> void:
	for h in huds:
		if is_instance_valid(h):
			h.callv(method, args)


## Create a server; as_player includes the host as peer 1, otherwise run dedicated.
##   rules accepts map, fraglimit, timelimit seconds, countdown, intermission, bots, botskill, name, cpm.
func host(port := DEFAULT_PORT, as_player := true, player_name := "", rules := {}) -> Error:
	dedicated = not as_player
	_configure_split(rules if as_player else {})
	if map == null and not _load_map(str(rules.get("map", MapList.DEFAULT))):
		_status(Lang.t("Map not found: %s") % rules.get("map"), "Host failed: map=%s unavailable" % rules.get("map"), true)
		return ERR_FILE_NOT_FOUND
	cpm = bool(rules.get("cpm", false))
	match_flow.configure(rules)
	bots.configure(rules, MAX_PLAYERS - (0 if dedicated else (2 if split else 1)))
	server_name = str(rules.get("name", ""))
	if server_name.is_empty():
		server_name = Lang.t("%s's room") % player_name.strip_edges() if as_player else Lang.t("Dedicated server (%s)") % _hostname()
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_server(port, MAX_PLAYERS if dedicated else MAX_PLAYERS - (2 if split else 1))
	if err != OK:
		_status(Lang.t("Cannot create the server (port %d may be in use): %s") % [port, error_string(err)],
				"Server creation failed: port=%d error=%s" % [port, error_string(err)], true)
		return err
	multiplayer.multiplayer_peer = peer
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	_port = port
	Log.info("net", "Server started: name=%s map=%s port=%d max_players=%d dedicated=%s split=%s bots=%d skill=%d fraglimit=%d timelimit_seconds=%.0f" % [
			server_name, map_id, port, MAX_PLAYERS, dedicated, split, bots.target, bots.skill, fraglimit, timelimit])
	match_flow.start()
	item_sync.start()
	add_child(LanDiscovery.announcer(_discovery_info))     # Advertise to LAN menus.
	if as_player:
		local_name = player_name
		_start_hud()
		_add_player(1, player_name, local_character)
		if split:
			_add_guest()
	if bots.target > 0:
		bots.fill.call_deferred()
	return OK


## Connect, then register identity so the server can spawn the player.
func join(address: String, port := DEFAULT_PORT, player_name := "", rules := {}) -> Error:
	local_name = player_name
	_configure_split(rules)
	join_target = {"ip": address, "port": port}
	if DisplayServer.get_name() != "headless":
		var progress := ConnectionStatus.new()
		progress.game = self
		progress.address = "%s:%d" % [address, port]
		add_child(progress)
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_client(address, port)
	if err != OK:
		_status(Lang.t("Cannot connect: %s") % error_string(err),
				"Client creation failed: address=%s port=%d error=%s" % [address, port, error_string(err)], true)
		return err
	peer.get_peer(1).set_timeout(0, CONNECT_TIMEOUT_MS * 3 / 5, CONNECT_TIMEOUT_MS)
	multiplayer.multiplayer_peer = peer
	multiplayer.connected_to_server.connect(_on_connected)
	multiplayer.connection_failed.connect(_on_connection_failed)
	multiplayer.server_disconnected.connect(_on_server_disconnected)
	_status(Lang.t("Connecting to %s:%d ...") % [address, port], "Connecting: address=%s port=%d" % [address, port])
	_start_hud()
	return OK


## Return to the main menu.
func leave() -> void:
	if _leaving:
		return
	_leaving = true
	_welcome_by = INF
	Log.info("net", "Leaving game")
	if multiplayer.multiplayer_peer:
		multiplayer.multiplayer_peer.close()
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	get_tree().change_scene_to_file("res://menu.tscn")


## Close the transport before returning so late connection callbacks cannot restart a cancelled join.
func cancel_join() -> void:
	if _leaving:
		return
	get_tree().set_meta("menu_join_retry", join_target.duplicate())
	leave()


## False in offline or disconnected sessions.
func is_online() -> bool:
	var peer := multiplayer.multiplayer_peer
	return peer != null and not peer is OfflineMultiplayerPeer \
			and peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED


## Return 1P, or null on dedicated servers or before spawning.
func get_local_player() -> Node:
	if not is_online():
		return null
	return players.get_node_or_null(str(multiplayer.get_unique_id()))


## Configure local seats before any replicated player enters the tree.
func _configure_split(rules: Dictionary) -> void:
	split = bool(rules.get("split", false))
	guest_name = str(rules.get("guest_name", Lang.t("Player 2")))
	guest_character = str(rules.get("guest_character", ""))
	var devices: Array = rules.get("pads", [-1, -1])
	pads = [int(devices[0]), int(devices[1])]


static func guest_id(peer: int) -> int:
	return GUEST_BASE + peer


## Transport destination for a player. Clients read the same owner from spawn authority.
func owner_of(id: int) -> int:
	if roster.has(id):
		return int(roster[id].owner)
	var p := player_node(id)
	return p.get_multiplayer_authority() if p else id


## Resolve a claimed human identity only when the sending connection owns it.
## A zero claim retains the single-player RPC convention for existing callers.
func owned_sender(claimed := 0) -> int:
	var peer := sender()
	var id := peer if claimed == 0 else claimed
	if not roster.has(id) or roster[id].get("bot", false) or owner_of(id) != peer:
		return 0
	return id


## IDs of local human players; dedicated servers have no local humans.
func local_ids() -> Array[int]:
	if dedicated:
		return []
	var peer := multiplayer.get_unique_id()
	var ids: Array[int] = [peer]
	if split:
		ids.append(guest_id(peer))
	return ids


## Resolve a server reply to the correct local seat.
func local_player(id := 0) -> Node:
	if id == 0:
		id = multiplayer.get_unique_id()
	return player_node(id) if id in local_ids() else null


## Only server bots and the host's guest bypass RPC delivery.
func is_server_local(id: int) -> bool:
	return roster.has(id) and (roster[id].get("bot", false) or
			(roster[id].get("guest", false) and owner_of(id) == 1))


func is_guest(id: int) -> bool:
	var p := player_node(id)
	return roster.get(id, {}).get("guest", false) or (p != null and id != p.get_multiplayer_authority() and not p.is_bot)


## Player/bot node, or null if absent.
func player_node(id: int) -> Node:
	return players.get_node_or_null(str(id))


## Player ID encoded in its node name.
static func id_of(node: Node) -> int:
	return int(str(node.name))


## Local monotonic seconds; peer clocks are not synchronized, so use for durations only.
func now() -> float:
	return Time.get_ticks_msec() / 1000.0


## Resolve RPC sender; local host calls report zero, which maps to the local peer ID.
func sender() -> int:
	var id := multiplayer.get_remote_sender_id()
	return id if id != 0 else multiplayer.get_unique_id()


# ---------------------------------------------------------------- Connection events

func _on_connected() -> void:
	if _leaving:
		return
	_status(Lang.t("Connected; fetching room information..."),
			"Connected; awaiting map: peer=%d" % multiplayer.get_unique_id())
	_welcome_by = now() + welcome_timeout


## Receive the server's map, load it, then register so the world exists before spawning.
## Servers from before the version check send only the map, which leaves server_protocol at zero.
@rpc("authority", "reliable")
func _welcome(id: String, server_protocol := 0, room_cpm := false, mode := "ffa", friendly := false) -> void:
	if _leaving or map != null:
		return
	_welcome_by = INF
	if server_protocol != protocol:
		Log.error("net", "Server version differs: server=%d local=%d" % [server_protocol, protocol])
		multiplayer.multiplayer_peer.close()
		_back_to_menu(Lang.t(VERSION_MESSAGE))
		return
	cpm = room_cpm
	match_flow.mode = "tdm" if mode == "tdm" else "ffa"
	match_flow.friendly_fire = friendly
	_status(Lang.t("Loading map: %s...") % MapList.name_of(id), "Loading server map: map=%s" % id)
	if not _load_map(id):
		Log.error("net", "Server map unavailable locally: map=%s" % id)
		multiplayer.multiplayer_peer.close()
		_back_to_menu(Lang.t("This computer does not have the server's map \"%s\" (different version?)") % id)
		return
	_register.rpc_id(1, local_name, local_character, guest_name if split else "", guest_character)
	_status(Lang.t("Map ready; joining the match..."), "Map ready; awaiting local spawn: map=%s" % id)


func _on_connection_failed() -> void:
	_status(Lang.t("Connection failed"), "Connection failed", true)
	_back_to_menu(Lang.t("Connection failed: server not found"))


func _on_server_disconnected() -> void:
	Log.warn("net", "Server disconnected")
	_back_to_menu(Lang.t("Lost the connection to the server"))


func _back_to_menu(message: String) -> void:
	if _leaving:
		return
	_leaving = true
	_welcome_by = INF
	if not join_target.is_empty() and get_local_player() == null:
		get_tree().set_meta("menu_join_retry", join_target.duplicate())
	if multiplayer.multiplayer_peer:
		multiplayer.multiplayer_peer.close()
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	get_tree().set_meta("menu_message", message)
	get_tree().change_scene_to_file.call_deferred("res://menu.tscn")


func _on_peer_connected(id: int) -> void:
	Log.info("net", "Peer connected; awaiting registration: peer=%d" % id)
	_register_by[id] = now() + REGISTER_TIMEOUT
	_welcome.rpc_id(id, map_id, protocol, cpm, match_flow.mode, match_flow.friendly_fire)


## Free the slot of a peer that connected but never registered; it learns about it as a lost connection.
func _drop_silent_peers() -> void:
	for id in _register_by.keys():
		if now() >= _register_by[id]:
			_register_by.erase(id)
			Log.warn("net", "Peer never registered; disconnecting: peer=%d" % id)
			multiplayer.multiplayer_peer.disconnect_peer(id)


func _on_peer_disconnected(id: int) -> void:
	_register_by.erase(id)
	var info: Dictionary = roster.get(id, {})
	for player_id in roster.keys():
		if owner_of(player_id) != id:
			continue
		roster.erase(player_id)
		var p := player_node(player_id)
		if p:
			p.get_parent().remove_child(p)
			p.queue_free()                  # MultiplayerSpawner propagates both removals.
	Log.info("net", "Player disconnected: name=%s peer=%d remaining_players=%d" % [info.get("name", "?"), id, roster.size()])
	broadcast_scores()
	bots.fill.call_deferred()          # Refill bots previously removed to yield human slots.


## Keep localized status feedback separate from English diagnostics.
func _status(text: String, diagnostic: String, is_error := false) -> void:
	if is_error:
		Log.warn("net", diagnostic)
	else:
		Log.info("net", diagnostic)
	status_changed.emit(text)


# ---------------------------------------------------------------- Server roster and spawning

## Register client identity, then allocate a color and spawn point on the server.
@rpc("any_peer", "reliable")
func _register(player_name: String, character := "", second_name := "", second_character := "") -> void:
	if not multiplayer.is_server():
		return
	var id := multiplayer.get_remote_sender_id()
	if roster.has(id):
		return
	if not _add_player(id, player_name, character):
		return
	_register_by.erase(id)
	var accepted := false
	if not second_name.is_empty() and not roster.has(guest_id(id)) and _reserve_seat():
		add_entry(guest_id(id), second_name, false, 0, second_character, true, id)
		accepted = true
	_seats_registered.rpc_id(id, accepted)
	broadcast_scores()


@rpc("authority", "reliable")
func _seats_registered(second_accepted: bool) -> void:
	if not split:
		return
	if not second_accepted:
		split = false
		var p := get_local_player()
		if p:
			p.seat = 1
			p.pad_device = -1
			p.pad.device = -1
		_start_hud()
		_status(Lang.t("Only one slot was left: 1P joined, 2P did not"), "Second seat rejected: room full", true)
		announced.emit(Lang.t("Only one slot was left, 2P did not join"))
		huds_call("announce", [Lang.t("Only one slot was left, 2P did not join")])
	else:
		_setup_split.call_deferred()


## Add server-local 2P without sending item/match state to another peer, then split the view.
func _add_guest() -> void:
	if roster.has(GUEST_ID):
		return
	if CharacterModel.find(guest_character).is_empty():
		# If unset, choose a different character from 1P.
		var i := 0
		for k in CharacterModel.LIST.size():
			if CharacterModel.LIST[k].id == local_character:
				i = k + 1
		guest_character = CharacterModel.LIST[i % CharacterModel.LIST.size()].id
	add_entry(GUEST_ID, guest_name, false, 0, guest_character, true)
	broadcast_scores()
	_setup_split.call_deferred()


func _setup_split() -> void:
	var p1 := get_local_player()
	var p2 := player_node(guest_id(multiplayer.get_unique_id()))
	if split_view != null or p1 == null or p2 == null or DisplayServer.get_name() == "headless":
		return
	split_view = SplitView.new()
	split_view.name = "SplitView"
	split_view.game = self
	add_child(split_view)
	split_view.setup([p1, p2])


func _reserve_seat() -> bool:
	if roster.size() >= MAX_PLAYERS:
		bots.remove_one()
	return roster.size() < MAX_PLAYERS


func _add_player(id: int, player_name: String, character := "") -> bool:
	if roster.has(id) or not _reserve_seat():
		if id != 1:
			_room_full.rpc_id(id)
		return false
	add_entry(id, player_name, false, 0, character)
	item_sync.send_to(id)
	powerups.send_to(id)
	match_flow.send_to(id)
	broadcast_scores()
	return true


@rpc("authority", "reliable")
func _room_full() -> void:
	multiplayer.multiplayer_peer.close()     # Still connected: free the transport slot now instead of by timeout.
	_back_to_menu(Lang.t("The room is full"))


## Shared roster insertion and spawning for humans and bots.
func add_entry(id: int, player_name: String, bot: bool, skill: int, character := "", guest := false, owner := 0) -> void:
	if CharacterModel.find(character).is_empty():
		character = CharacterModel.LIST[id % CharacterModel.LIST.size()].id   # Cycle character variants for bots without a selection.
	var name_clean := _unique_name(player_name.strip_edges().left(MAX_NAME_LEN))
	var used := roster.values().map(func(r): return r.color)
	var color := 0
	while color in used:
		color += 1
	var team := Teams.assign(roster) if is_team_match() else Teams.NONE
	if team != Teams.NONE:
		color = team
	if owner == 0:
		owner = 1 if bot or guest else id
	var entry := {"owner": owner, "name": name_clean, "color": color, "died_at": 0.0, "ping": 0, "bot": bot, "skill": skill,
			"character": character, "guest": guest, "team": team, "powerups": {}, "quad_end": -INF}
	reset_match_stats(entry)
	reset_life(entry)
	roster[id] = entry
	var sp := _pick_spawn(id)
	spawner.spawn({"id": id, "name": name_clean, "color": color, "bot": bot, "skill": skill, "character": character,
			"pos": sp.global_position, "yaw": sp.global_rotation.y, "guest": guest, "owner": owner, "life_id": entry.life_id, "team": team})
	Log.info("net", "Player joined: id=%d name=%s bot=%s guest=%s skill=%d players=%d" % [
			id, name_clean, bot, guest, skill, roster.size()])
	send_health(id)
	if bot:
		broadcast_scores()


## Roster entries keep three lifetimes. For the whole connection: owner, name, color, bot, skill, character, guest,
## ping (set in add_entry). For one match: the fields below, reset at match start. For one life: health,
## armor, dead, may_drop, reset on every respawn (powerups are cleared by PowerupSync at the same points).
## A new field goes into the reset for its lifetime, so joining, respawning and a new match all agree.
func reset_match_stats(v: Dictionary) -> void:
	v.frags = 0
	v.deaths = 0
	v.shots = 0
	v.hits = 0


func reset_life(v: Dictionary) -> void:
	v.life_id = int(v.get("life_id", 0)) + 1
	v.health = SPAWN_HEALTH
	v.armor = 0.0
	v.dead = false
	v.may_drop = false
	combat.reset_loadout(v)


func _unique_name(n: String) -> String:
	if n.is_empty():
		n = Lang.t("Player")
	var names := roster.values().map(func(r): return r.name)
	var result := n
	var k := 2
	while result in names:
		result = "%s(%d)" % [n, k]
		k += 1
	return result


## Choose a spawn away from other players and out of their sight (net/spawn_picker.gd); taken contains positions
## assigned during simultaneous respawns.
func _pick_spawn(for_id := 0, taken: Array = []) -> Node3D:
	if _spawn_points.is_empty():
		Log.warn("net", "Map has no spawns; using fallback position (0, 0, 10)")
		var fallback := Node3D.new()
		add_child(fallback)
		fallback.position = Vector3(0, 0.1, 10)
		return fallback
	var others := players.get_children().filter(func(p: Node) -> bool:
		return p is CharacterBody3D and p.name != str(for_id) and not p.dead)
	return SpawnPicker.pick(_spawn_points, others, taken, get_world_3d().direct_space_state)


## MultiplayerSpawner invokes this on the server and every client.
func _spawn_player(data: Dictionary) -> Node:
	var p := PLAYER_SCENE.instantiate()
	p.name = str(data.id)
	p.is_bot = data.get("bot", false)
	p.bot_skill = int(data.get("skill", 3))
	var guest: bool = data.get("guest", false)
	var owner: int = data.owner
	p.cpm = cpm and not p.is_bot
	p.set_multiplayer_authority(owner)   # Assign transport ownership before entering the tree.
	if split and owner == multiplayer.get_unique_id():
		p.seat = 2 if guest else 1             # 2P uses only gamepad input.
		p.pad_device = pads[p.seat - 1]
	p.position = data.pos
	p.spawn_yaw = data.yaw
	p.display_name = data.name
	p.color_index = data.color
	p.team_id = int(data.get("team", Teams.NONE))
	p.character = str(data.get("character", CharacterModel.DEFAULT))
	p.health = SPAWN_HEALTH
	p.get_node("Net").life_id = int(data.life_id)
	if split and guest and owner == multiplayer.get_unique_id():
		_setup_split.call_deferred()
	return p


# ---------------------------------------------------------------- Movement state

## Send one movement update upstream. The server forwards the verified sender to observers.
func send_player_state(life_id: int, teleport_id: int, tick: int, pos: Vector3, vel: Vector3, yaw: float, pitch: float,
		crouch: bool, weapon: int, claimed := 0) -> void:
	if multiplayer.is_server():
		_remote_state.rpc(1 if claimed == 0 else claimed, life_id, tick, pos, vel, yaw, pitch, crouch, weapon)
	else:
		_player_state.rpc_id(1, life_id, teleport_id, tick, pos, vel, yaw, pitch, crouch, weapon, claimed)


## Plain unreliable: two seats share one connection, and an ordered channel would drop one seat's state whenever the
## other's newer packet arrives first. push_state rejects old ticks per player.
@rpc("any_peer", "call_remote", "unreliable")
func _player_state(life_id: int, teleport_id: int, tick: int, pos: Vector3, vel: Vector3, yaw: float, pitch: float,
		crouch: bool, weapon: int, claimed := 0) -> void:
	if not multiplayer.is_server():
		return
	var id := owned_sender(claimed)
	if not roster.has(id) or roster[id].dead or roster[id].life_id != life_id:
		return
	var player := player_node(id)
	if player == null or player.get_node("Net").teleport_id != teleport_id:
		return
	if not _apply_remote_state(id, life_id, tick, pos, vel, yaw, pitch, crouch, weapon):
		return
	_remote_state.rpc_id(-owner_of(id), id, life_id, tick, pos, vel, yaw, pitch, crouch, weapon)


## The server sends movement on behalf of bots and its local split-screen guest.
func send_bot_state(id: int, life_id: int, tick: int, pos: Vector3, vel: Vector3, yaw: float,
		pitch: float, crouch: bool, weapon: int) -> void:
	_remote_state.rpc(id, life_id, tick, pos, vel, yaw, pitch, crouch, weapon)


## Each player has its own tick sequence. Let the receive buffer order it independently.
@rpc("authority", "call_remote", "unreliable")
func _remote_state(id: int, life_id: int, tick: int, pos: Vector3, vel: Vector3, yaw: float,
		pitch: float, crouch: bool, weapon: int) -> void:
	_apply_remote_state(id, life_id, tick, pos, vel, yaw, pitch, crouch, weapon)


func _apply_remote_state(id: int, life_id: int, tick: int, pos: Vector3, vel: Vector3, yaw: float,
		pitch: float, crouch: bool, weapon: int) -> bool:
	var p := player_node(id)
	if p == null or p.is_simulated():
		return false
	return p.get_node("Net").push_state(life_id, tick, pos, vel, yaw, pitch, crouch, weapon)


# ---------------------------------------------------------------- Server combat

## Report environment damage or telefrags, or apply a server-local test hit.
func report_damage(victim: Node, amount: float, dir: Vector3, weapon: String, attacker: Node = null,
		splash := false) -> void:
	var aid := id_of(attacker) if attacker and attacker.has_method("is_local") else 0
	_damage.rpc_id(1, id_of(victim), amount, dir, weapon, aid, splash)


## Server processing of a reported hit against victim.
##   from is the reporting peer; attacker_id overrides it only for server-controlled players.
##   Clamp report -> forward knockback -> battle suit -> halve self-damage -> absorb armor -> subtract health -> kill at zero.
##   Environment damage is handled separately (ENV_DAMAGE): falling (player.gd _crash_land) and hazards
##   (maps/hazard.gd). Telefrag (maps/teleporter.gd) kills outright, credited to the teleporting player.
@rpc("any_peer", "call_local", "reliable")
func _damage(victim: int, amount: float, dir: Vector3, weapon: String, attacker_id := 0,
		splash := false) -> void:
	if not multiplayer.is_server() or not roster.has(victim):
		return
	if not is_finite(amount) or not dir.is_finite():
		return                               # NaN passes every clamp, and health that is NaN never reaches zero.
	var from := sender()
	var attacker := from
	if attacker_id != 0 and ((from == 1 and is_server_local(attacker_id)) or owned_sender(attacker_id) != 0):
		attacker = attacker_id               # A remote connection may report only for its own seats.
	var v: Dictionary = roster[victim]
	if v.dead or match_flow.frozen():
		return
	if ENV_DAMAGE.has(weapon):
		# Environment damage may target only self or server-local players; no self-damage reduction or
		# knockback. Q3 has no client attacker here, so a death costs the victim one frag (player_die).
		if owner_of(victim) != from and not (from == 1 and is_server_local(victim)):
			return
		if weapon == "hurt":                     # trigger_hurt in a lethal hazard: always kills.
			_kill(victim, victim, weapon)
			return
		var burn := ItemDefs.env_damage(weapon, clampf(amount, 0.0, ENV_DAMAGE[weapon]), v.armor,
				powerups.has(victim, "battlesuit"))
		if burn.is_empty():
			return
		v.armor -= burn[1]
		v.health -= burn[0]
		if v.health <= 0.0:
			_kill(victim, victim, weapon)
		else:
			send_health(victim)
		return
	if weapon == "telefrag":
		# G_KillBox: lethal, credited to the teleporter. The teleporting machine decides (like hits); accept it
		# only when the victim stands at a teleporter exit, so it cannot be used as an instant kill elsewhere.
		var vp := player_node(victim)
		if attacker == victim or vp == null or not _at_teleporter_exit(vp.global_position):
			Log.warn("net", "Telefrag rejected: sender=%s victim=%s" % [name_of(from), v.name])
			return
		_kill(victim, attacker, weapon)
		return
	if from != 1:
		return  # Weapon damage must come from server-side traces.
	var victim_node := player_node(victim)
	if victim_node == null:
		return
	apply_hit(attacker, victim_node, amount, dir, weapon, splash)


## Apply weapon damage the server has already decided. amount is pre-armor points from WeaponDefs
## (or a direct report_damage used by tests). Knockback uses that full amount; health is halved for
## a self hit inside ItemDefs. A remote shooter's own knockback is predicted on their machine and is
## not echoed.
func apply_hit(attacker_id: int, victim: Node, amount: float, dir: Vector3, weapon: String, splash: bool) -> bool:
	var vid := id_of(victim)
	if not roster.has(vid) or not roster.has(attacker_id):
		return false
	var v: Dictionary = roster[vid]
	if v.dead or match_flow.frozen():
		return false
	var limit: float = powerups.damage_limit(attacker_id, MAX_DAMAGE_REPORT)
	if amount > limit:
		Log.warn("net", "Damage clamped: attacker=%s reported=%.0f maximum=%.0f" % [name_of(attacker_id), amount, limit])
	amount = clampf(amount, 0.0, limit)
	if amount <= 0.0:
		return false
	var self_hit := attacker_id == vid
	if not permits_weapon_hit(attacker_id, vid):
		return false
	if victim.is_simulated():
		victim.apply_knockback(amount, dir)
		if victim.is_local() and not self_hit:
			victim.hit_from(dir)
	elif not self_hit:
		_send_knockback(vid, amount, dir)
	var taken := ItemDefs.weapon_damage(amount, v.armor, weapon, splash, powerups.has(vid, "battlesuit"), self_hit)
	if taken.is_empty():
		return false
	v.armor -= taken[1]
	v.health -= taken[0]
	if self_hit and weapon == "rl":
		Log.debug("net", "Rocket self-hit: player=%s health_loss=%.3f armor_loss=%.3f" % [
			v.name, taken[0], taken[1]])
	var attacker_node := player_node(attacker_id)
	if attacker_node and attacker_node != victim and attacker_node.is_simulated() and attacker_node.has_method("on_hit_other"):
		attacker_node.on_hit_other(amount)
	if v.health <= 0.0:
		_kill(vid, attacker_id, weapon)
	else:
		send_health(vid)
	return true


## True when pos is within 2.5 m of a teleporter destination (both player boxes plus network lag).
func _at_teleporter_exit(pos: Vector3) -> bool:
	for t in get_tree().get_nodes_in_group("teleporters"):
		if pos.distance_to(t.destination) < 2.5:
			return true
	return false


## Record death, score outside warmup, penalize suicide, broadcast _died, and check the frag limit.
func _kill(victim: int, attacker: int, weapon: String) -> void:
	if same_team(victim, attacker) and victim != attacker and not match_flow.friendly_fire:
		return
	var v: Dictionary = roster[victim]
	v.dead = true
	v.health = 0.0
	v.died_at = now()
	var counts: bool = match_flow.counts_frags()     # Warmup/countdown kills do not count.
	if counts:
		v.deaths += 1
		if attacker == victim or not roster.has(attacker):
			v.frags -= 1                         # Suicide costs one frag.
		else:
			roster[attacker].frags += -1 if same_team(attacker, victim) else 1
		if is_team_match():
			var scorer := victim if attacker == victim or not roster.has(attacker) else attacker
			var delta := -1 if scorer == victim or same_team(attacker, victim) else 1
			match_flow.team_scores[team_of(scorer)] += delta
	send_health(victim)
	v.may_drop = weapon != "hurt"                # TossClientItems is skipped in no-drop areas (player_die).
	if v.may_drop:
		item_sync.drop_powerups(victim)
	powerups.clear(victim)
	_died.rpc(victim, attacker, weapon)
	killed.emit(victim, attacker, weapon)
	broadcast_scores()
	if counts:
		match_flow.check_frags()
	Log.info("frag", "Kill recorded: attacker=%s victim=%s weapon=%s%s" % [roster.get(attacker, {}).get("name", "?"), v.name, weapon,
			"" if counts else " scored=false (warmup/countdown)"])


## Shooters report accuracy because hit detection is local.
@rpc("any_peer", "call_local", "reliable")
func _report_accuracy(shots: int, hits: int, claimed := 0) -> void:
	var id := owned_sender(claimed)
	if multiplayer.is_server() and roster.has(id):
		roster[id].shots = maxi(shots, 0)
		roster[id].hits = clampi(hits, 0, maxi(shots, 0))


## Dead player requests respawn by firing.
@rpc("any_peer", "call_local", "reliable")
func _request_respawn(claimed := 0) -> void:
	if multiplayer.is_server():
		_try_respawn(owned_sender(claimed))


func _try_respawn(id: int) -> void:
	if roster.has(id) and roster[id].dead and now() - roster[id].died_at >= RESPAWN_MIN \
			and not match_flow.frozen():
		respawn_player(id)


## Respawn on the server and return position; taken separates simultaneous match-start spawns.
func respawn_player(id: int, taken: Array = []) -> Vector3:
	var v: Dictionary = roster[id]
	reset_life(v)
	powerups.clear(id)
	var sp := _pick_spawn(id, taken)
	Log.debug("net", "Respawn reset: id=%d hp=%.1f armor=%.1f" % [id, v.health, v.armor])
	_respawned.rpc(id, sp.global_position, sp.global_rotation.y, v.health, v.armor, v.life_id)
	broadcast_scores()
	Log.debug("net", "Player respawned: name=%s spawn=%s" % [v.name, sp.name])
	return sp.global_position


## Send authoritative health/armor to the owner; only server-local roles bypass the RPC.
func send_health(id: int) -> void:
	if is_server_local(id):
		var p := player_node(id)
		if p:
			_apply_health(p, roster[id].health, roster[id].armor)
		return
	_set_health.rpc_id(owner_of(id), roster[id].health, roster[id].armor, id)


func _send_knockback(victim: int, amount: float, dir: Vector3) -> void:
	if is_server_local(victim):
		var p := player_node(victim)
		if p and not p.dead:
			p.apply_knockback(amount, dir)
			if p.is_local():
				p.hit_from(dir)
		return
	_knockback.rpc_id(owner_of(victim), amount, dir, victim)


func _process(delta: float) -> void:
	if _leaving:
		return
	_report_own_accuracy(delta)
	if now() >= _welcome_by:
		_welcome_by = INF
		Log.error("net", "No map from the server; its version probably differs")
		multiplayer.multiplayer_peer.close()
		_back_to_menu(Lang.t("The server does not answer; it may run another version of the game"))
		return
	if not multiplayer.is_server() or not is_online():
		return
	_drop_silent_peers()
	var t := now()
	match_flow.update(t)
	item_sync.update(t)
	for id in roster.keys():
		var v: Dictionary = roster[id]
		var wait := BotManager.RESPAWN_TIME if v.get("bot", false) else RESPAWN_AUTO
		if v.dead and t - v.died_at >= wait and not match_flow.frozen():
			respawn_player(id)
	_second += delta
	if _second >= 1.0:
		_second -= 1.0
		bots.pull_accuracy()
		_decay_vitals()
		broadcast_scores()                     # Refresh ping at the same time.


## Report local accuracy once per second only when changed.
func _report_own_accuracy(delta: float) -> void:
	_report_timer += delta
	if _report_timer < 1.0 or not is_online():
		return
	_report_timer = 0.0
	for id in local_ids():
		var me := player_node(id)
		if me and me.has_node("Weapons"):
			var acc: Array = me.get_node("Weapons").total_accuracy()
			if acc != _last_report.get(id, []):
				_last_report[id] = acc
				_report_accuracy.rpc_id(1, acc[0], acc[1], id)


## Force a fresh accuracy report after match-start resets.
func reset_accuracy_report() -> void:
	_last_report = {}


## ClientTimerActions: regeneration, and decay of health/armor above 100, once per second.
func _decay_vitals() -> void:
	for id in roster.keys():
		var v: Dictionary = roster[id]
		var regen: bool = powerups.has(id, "regen")
		if not v.dead and (regen or v.health > NORMAL_HEALTH or v.armor > NORMAL_HEALTH):
			var t := ItemDefs.tick_vitals(v.health, v.armor, regen)
			v.health = t[0]
			v.armor = t[1]
			send_health(id)


## Broadcast the ranked server scoreboard.
func broadcast_scores() -> void:
	var enet := multiplayer.multiplayer_peer as ENetMultiplayerPeer
	var list := []
	for id in roster.keys():
		var v: Dictionary = roster[id]
		var ping := 0
		if enet and id != 1 and not is_server_local(id):
			var pp := enet.get_peer(owner_of(id))
			if pp:
				ping = int(pp.get_statistic(ENetPacketPeer.PEER_ROUND_TRIP_TIME))
		list.append({"id": id, "name": v.name, "color": v.color, "frags": v.frags,
				"deaths": v.deaths, "dead": v.dead, "ping": ping, "bot": v.get("bot", false), "team": v.get("team", Teams.NONE),
				"acc": -1 if v.shots == 0 else roundi(100.0 * v.hits / v.shots)})
	list.sort_custom(func(a, b): return a.frags > b.frags or (a.frags == b.frags and a.deaths < b.deaths))
	_scores.rpc(list, match_flow.team_scores)


## LAN advertisement data emitted once per second; see net/net_discovery.gd.
func _discovery_info() -> Dictionary:
	return {"name": server_name, "port": _port, "players": roster.size() - bots.count(), "bots": bots.count(),
			"max": MAX_PLAYERS, "map": map_id, "fraglimit": fraglimit, "timelimit": timelimit, "cpm": cpm,
			"phase": match_flow.phase_id(), "mode": match_flow.mode, "friendly_fire": match_flow.friendly_fire}


static func _hostname() -> String:
	var h := OS.get_environment("HOSTNAME")
	if h.is_empty() and FileAccess.file_exists("/etc/hostname"):
		h = FileAccess.get_file_as_string("/etc/hostname").strip_edges()
	return h if not h.is_empty() else "server"


# ---------------------------------------------------------------- Peer combat updates

@rpc("authority", "call_local", "reliable")
func _knockback(amount: float, dir: Vector3, id := 0) -> void:
	var me := local_player(id)
	if me and not me.dead:
		me.apply_knockback(amount, dir)
		me.hit_from(dir)


@rpc("authority", "call_local", "reliable")
func _set_health(h: float, a: float, id := 0) -> void:
	var me := local_player(id)
	if me:
		_apply_health(me, h, a)


func _apply_health(p: Node, h: float, a: float) -> void:
	var hurt: bool = h < p.health - 0.5 and h > 0.0 and not p.dead
	if h > p.health and h > 0.0 and not p.dead and p.has_powerup("regen"):
		p.play_regen()
	p.health = h
	p.armor = a
	if hurt and p.is_local():
		p.play_pain()


## Handle death visuals/feed, local kill statistics, and local death cause on every peer.
@rpc("authority", "call_local", "reliable")
func _died(victim: int, attacker: int, weapon: String) -> void:
	var p := player_node(victim)
	if p:
		if p.is_simulated():
			var gun: String = p.get_node("Weapons").death_drop()
			if gun != "":
				item_sync.request_weapon_drop(p, gun)
		p.die()
	for me in local_ids():
		if attacker == me and victim != me:
			var lp := player_node(me)
			if lp and lp.has_node("Weapons"):
				lp.get_node("Weapons").stat(weapon).kills += 1
		if victim == me:
			var text: String = Lang.t(DEATH_TEXT.get(weapon, "You killed yourself")) if attacker == victim else \
					(Lang.t("Telefragged by %s") % name_of(attacker) if weapon == "telefrag"
					else Lang.t("Killed by %s's %s") % [name_of(attacker), weapon_name(weapon)])
			_death[me] = [now(), text]
	huds_call("on_kill", [victim, attacker, weapon])


@rpc("authority", "call_local", "reliable")
func _respawned(id: int, pos: Vector3, yaw: float, hp: float, armor: float, life_id: int) -> void:
	var p := player_node(id)
	if p:
		var body: Node = p.get_node("Net")
		if life_id < body.life_id:
			return
		body.begin_life(life_id)
		p.respawn_at(pos, yaw)
		p.health = hp
		p.armor = armor
	_death.erase(id)
	player_respawned.emit(id)


@rpc("authority", "call_local", "reliable")
func _scores(list: Array, totals: Array = [0, 0]) -> void:
	match_flow.team_scores = totals.duplicate()
	scores = list
	# Hide already-dead players for late joiners.
	for e in list:
		var p := player_node(e.id)
		if p and e.dead and not p.dead and not p.is_local():
			p.die()


## Local human death time (-1 if alive) and cause.
func death_time(id: int) -> float:
	return float(_death[id][0]) if _death.has(id) else -1.0


func death_text(id: int) -> String:
	return str(_death[id][1]) if _death.has(id) else ""


## HUD fire-button respawn request; id=0 selects 1P.
func request_respawn(id := 0) -> void:
	if id == 0:
		id = multiplayer.get_unique_id()
	var t := death_time(id)
	if t < 0.0 or now() - t < RESPAWN_MIN:
		return
	if multiplayer.is_server():
		_try_respawn(id)                     # 2P is already on the server.
	else:
		_request_respawn.rpc_id(1, id)


## Seconds until a fire-button respawn is allowed.
func respawn_wait(id := 0) -> float:
	if id == 0:
		id = multiplayer.get_unique_id()
	return maxf(RESPAWN_MIN - (now() - death_time(id)), 0.0)


## Player display name, or "?" if unknown.
func name_of(id: int) -> String:
	for e in scores:
		if e.id == id:
			return e.name
	if roster.has(id):
		return roster[id].name
	var p := player_node(id)
	return p.display_name if p else "?"


## Player color for scoreboards and the kill feed.
func color_of(id: int) -> Color:
	for e in scores:
		if e.id == id:
			return NetBody.COLORS[int(e.color) % NetBody.COLORS.size()]
	return Color(0.9, 0.9, 0.9)


## Weapon ID -> localized display name.
static func weapon_name(id: String) -> String:
	if ENV_NAMES.has(id):
		return Lang.t(ENV_NAMES[id])
	var i := WeaponDefs.index_of(id)
	return Lang.t(WeaponDefs.LIST[i].name) if i >= 0 else ""


## Team identity comes from the authoritative roster or replicated players/scores, never display colors.
func is_team_match() -> bool:
	return Teams.is_team(match_flow.mode)


func team_of(id: int) -> int:
	if not is_team_match():
		return Teams.NONE
	if roster.has(id):
		return int(roster[id].get("team", Teams.NONE))
	var player := player_node(id)
	if player != null:
		return player.team_id
	for entry: Dictionary in scores:
		if entry.id == id:
			return int(entry.get("team", Teams.NONE))
	return Teams.NONE


func same_team(a: int, b: int) -> bool:
	var team := team_of(a)
	return team != Teams.NONE and team == team_of(b)


## Share the team boundary between authoritative damage and local projectile prediction.
## Self hits keep rocket jumping enabled even when friendly fire is disabled.
func permits_weapon_hit(attacker: int, victim: int) -> bool:
	return attacker == victim or not same_team(attacker, victim) or match_flow.friendly_fire


func won_match(id: int) -> bool:
	if is_team_match():
		return match_flow.winner_team in [Teams.RED, Teams.BLUE] and team_of(id) == match_flow.winner_team
	return winner_id == id
