extends Node
## Q3 / Quake Live match lifecycle, attached as NetGame/Match.
##
##   Warmup -> MIN_PLAYERS -> countdown -> playing -> frag/time limit -> intermission -> countdown.
##                                          Tied time limits enter sudden death, decided by the next kill.
##
## Warmup/countdown kills do not count; both limits zero mean permanent free play.
## The server broadcasts phases with _match_state; peers compute remaining duration on local clocks.

enum Phase { WARMUP, COUNTDOWN, PLAYING, INTERMISSION }

## Phase names as sent to LAN menus, in Phase order, and their labels. "free" means a room without match rules.
const PHASE_IDS := ["warmup", "countdown", "playing", "intermission"]
const PHASE_NAMES := {"warmup": "Warmup", "countdown": "Starting", "playing": "In progress",
		"intermission": "Results", "free": "Open play"}
## Announcement event -> text. Only the event crosses the network, so every player reads their own language.
const ANNOUNCEMENTS := {
	"countdown_cancelled": "Not enough players, back to warmup",
	"match_aborted": "Not enough players, match stopped",
	"one_minute_remaining": "1 minute left",
	"match_started": "Fight!",
	"sudden_death": "Sudden death! The next frag wins",
}

const Teams := preload("res://net/team_rules.gd")

var game: Node                     # NetGame

## Server-selected rules, replicated to peers.
var mode := "ffa"
var friendly_fire := false
var team_scores: Array = [0, 0]     # Match lifetime: points remain when a scorer disconnects.
var winner_team := Teams.NONE

var fraglimit := 20
var timelimit := 600.0             # Seconds; zero disables the time limit.
var countdown_time := 10.0
var intermission_time := 10.0

## Replicated state on every peer.
var phase := Phase.PLAYING
var phase_end := 0.0               # Phase deadline on this peer's local clock.
var overtime := false              # Sudden death.
var winner_id := 0
var winner_name := ""               # Kept apart from the roster: the winner may leave during intermission.

var _frags_left_said := {}         # Server set of already announced remaining frag counts.
var _minute_said := false
var _started := false


## Host rules: fraglimit, timelimit seconds, countdown, intermission; omitted values use defaults.
func configure(rules: Dictionary) -> void:
	mode = "tdm" if rules.get("mode", "ffa") == "tdm" else "ffa"
	friendly_fire = bool(rules.get("friendly_fire", false))
	fraglimit = int(rules.get("fraglimit", fraglimit))
	timelimit = float(rules.get("timelimit", timelimit))
	countdown_time = float(rules.get("countdown", countdown_time))
	intermission_time = float(rules.get("intermission", intermission_time))


## Whether either limit enables match rules; both zero mean free play.
func has_rules() -> bool:
	return fraglimit > 0 or timelimit > 0.0


## Localized rules text for the interface.
func rules_text() -> String:
	return format_rules(fraglimit, timelimit, game.cpm, mode, friendly_fire)


## The home preview and live match use identical limit labels. Time is in seconds.
static func format_rules(frags: int, seconds: float, cpm := false, match_mode := "ffa", friendly := false) -> String:
	var parts := []
	if Teams.is_team(match_mode):
		parts.append(Lang.t("Team deathmatch"))
		parts.append(Lang.t("Friendly fire on") if friendly else Lang.t("Friendly fire off"))
	if frags <= 0 and seconds <= 0.0:
		parts.append(Lang.t("Free play"))
	if frags > 0:
		parts.append(Lang.t("First to %d") % frags)
	if seconds > 0.0:
		if fmod(seconds, 60.0) == 0.0:
			parts.append(Lang.t("%d min") % roundi(seconds / 60.0))
		else:
			parts.append(Lang.t("%d s") % int(seconds))
	if cpm:                                  # VQ3 is the default and goes unmentioned.
		parts.append("CPM")
	return " · ".join(parts)


## Phase for LAN listings; menus translate it with phase_text.
func phase_id() -> String:
	return PHASE_IDS[phase] if has_rules() else "free"


static func phase_text(id: String) -> String:
	return Lang.t(PHASE_NAMES[id]) if PHASE_NAMES.has(id) else ""


## Seconds remaining in this phase.
func phase_left() -> float:
	return maxf(phase_end - game.now(), 0.0)


## Intermission prevents movement and firing.
func frozen() -> bool:
	return phase == Phase.INTERMISSION


## Whether kills currently count toward scores.
func counts_frags() -> bool:
	return phase == Phase.PLAYING


# ---------------------------------------------------------------- Server lifecycle

## Start in warmup, or immediately play when rules are disabled.
func start() -> void:
	set_phase(Phase.WARMUP if has_rules() else Phase.PLAYING, 0.0)


## Change and broadcast the phase; duration is in seconds.
func set_phase(p: Phase, duration: float) -> void:
	if p != phase or not _started:
		Log.info("match", "Phase changed: previous=%s current=%s duration_seconds=%.1f overtime=%s" % [
				PHASE_IDS[phase] if _started else "none",
				PHASE_IDS[p], duration, overtime])
	_started = true
	phase = p
	phase_end = game.now() + duration
	_match_state.rpc(p, duration, overtime, winner_id, winner_name, fraglimit, timelimit, mode, friendly_fire, winner_team)


## Send current match state to a late joiner.
func send_to(id: int) -> void:
	if id != 1:
		_match_state.rpc_id(id, phase, phase_left(), overtime, winner_id, winner_name, fraglimit, timelimit, mode, friendly_fire, winner_team)


## Called every server frame.
func update(now: float) -> void:
	if not has_rules():
		return
	var enough: bool = game.roster.size() >= game.MIN_PLAYERS
	if game.is_team_match():
		enough = game.roster.values().any(func(v): return v.get("team", -1) == Teams.RED) and \
				game.roster.values().any(func(v): return v.get("team", -1) == Teams.BLUE)
	match phase:
		Phase.WARMUP:
			if enough:
				set_phase(Phase.COUNTDOWN, countdown_time)
		Phase.COUNTDOWN:
			if not enough:
				announce("countdown_cancelled")
				set_phase(Phase.WARMUP, 0.0)
			elif now >= phase_end:
				_start_match()
		Phase.PLAYING:
			if not enough:
				announce("match_aborted")
				set_phase(Phase.WARMUP, 0.0)
			elif timelimit > 0.0 and not overtime:
				if not _minute_said and timelimit > 90.0 and phase_end - now <= 60.0:
					_minute_said = true
					announce("one_minute_remaining")
				if now >= phase_end:
					_time_up()
		Phase.INTERMISSION:
			if now >= phase_end:
				set_phase(Phase.COUNTDOWN if enough else Phase.WARMUP, countdown_time if enough else 0.0)


## After score changes, check the frag limit, remaining-frag announcements, and sudden death.
func check_frags() -> void:
	if phase != Phase.PLAYING:
		return
	var leaders := _leaders()
	if leaders.is_empty():
		return
	var top: int = team_scores[leaders[0]] if game.is_team_match() else game.roster[leaders[0]].frags
	if fraglimit > 0:
		var left := fraglimit - top
		if left <= 0:
			_end_match(leaders[0])
			return
		if left <= 3 and not _frags_left_said.has(left):
			_frags_left_said[left] = true
			announce("frags_remaining", left)
	if overtime and leaders.size() == 1:
		_end_match(leaders[0])


## Display a centered announcement on every peer; count is the number of frags for "frags_remaining".
func announce(event: String, count := 0) -> void:
	Log.info("match", "Announcement sent: event=%s count=%d phase=%d players=%d" % [event, count, phase, game.roster.size()])
	_announcement.rpc(event, count)


static func announcement_text(event: String, count: int) -> String:
	if event == "frags_remaining":
		return Lang.n("%d frag left", "%d frags left", count) % count
	return Lang.t(ANNOUNCEMENTS.get(event, event))


## After countdown, reset scores/items and respawn everyone at distinct spawns.
func _start_match() -> void:
	overtime = false
	winner_id = 0
	winner_team = Teams.NONE
	team_scores = [0, 0]
	winner_name = ""
	_frags_left_said.clear()
	_minute_said = false
	for v in game.roster.values():
		game.reset_match_stats(v)
	game.item_sync.reset_all()                  # Restore every item.
	_match_reset.rpc()
	# Respawn at distinct positions, resetting equipment and health.
	var taken := []
	for id in game.roster.keys():
		taken.append(game.respawn_player(id, taken))
	set_phase(Phase.PLAYING, timelimit)
	announce("match_started")
	game.broadcast_scores()
	Log.info("match", "Match started: fraglimit=%d timelimit_seconds=%.0f players=%d" % [fraglimit, timelimit, game.roster.size()])


func _time_up() -> void:
	var leaders := _leaders()
	if leaders.size() == 1:
		_end_match(leaders[0])
	else:
		overtime = true
		set_phase(Phase.PLAYING, 0.0)
		announce("sudden_death")


## Return all tied score leaders.
func _leaders() -> Array:
	if game.is_team_match():
		if team_scores[0] == team_scores[1]:
			return [Teams.RED, Teams.BLUE]
		return [Teams.RED if team_scores[0] > team_scores[1] else Teams.BLUE]
	var best := -(1 << 30)
	var ids := []
	for id in game.roster.keys():
		var f: int = game.roster[id].frags
		if f > best:
			best = f
			ids = [id]
		elif f == best:
			ids.append(id)
	return ids


func _end_match(winner: int) -> void:
	winner_team = winner if game.is_team_match() else Teams.NONE
	winner_id = 0 if game.is_team_match() else winner
	winner_name = "" if game.is_team_match() else game.name_of(winner)
	set_phase(Phase.INTERMISSION, intermission_time)
	game.broadcast_scores()
	var board := []
	for e in game.scores:
		board.append("%s %d/%d" % [e.name, e.frags, e.deaths])
	Log.info("match", "Match ended: mode=%s winner_id=%d winner_team=%d winner=%s team_scores=%s scores=%s" % [
			mode, winner_id, winner_team, winner_name, team_scores, ", ".join(board)])


# ---------------------------------------------------------------- Peer updates

@rpc("authority", "call_local", "reliable")
func _match_state(p: int, remaining: float, ot: bool, winner: int, winner_label: String, flimit: int,
		tlimit: float, match_mode := "ffa", friendly := false, winning_team := -1) -> void:
	mode = match_mode
	friendly_fire = friendly
	winner_team = winning_team
	phase = p as Phase
	phase_end = game.now() + remaining
	overtime = ot
	winner_id = winner
	winner_name = winner_label
	fraglimit = flimit
	timelimit = tlimit


@rpc("authority", "call_local", "reliable")
func _announcement(event: String, count: int) -> void:
	var text := announcement_text(event, count)
	game.announced.emit(text)
	game.huds_call("announce", [text, event])


## Reset accuracy at match start; respawning resets equipment and health.
@rpc("authority", "call_local", "reliable")
func _match_reset() -> void:
	game.shot_fx.reset_match()
	for b in get_tree().get_nodes_in_group("bots"):
		b.get_node("Weapons").stats.clear()
	for me in get_tree().get_nodes_in_group("local_player"):
		me.items_taken.clear()
		if me.has_node("Weapons"):
			me.get_node("Weapons").stats.clear()
	game.reset_accuracy_report()
	game.huds_call("on_match_start")
