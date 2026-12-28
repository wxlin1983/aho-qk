extends Node
## Server bot roster, attached to NetGame as the fixed-name Bots child.
##
## Bots use player/player.tscn with is_bot=true and server authority 1.
## bots/bot_brain.gd controls them; reserved IDs start at ID_BASE.
## Roster entries have bot=true; health, knockback, and pickups apply directly on the server.
##
## Maintain target bots, yielding a bot slot to joining humans and refilling after departures.

const BotNav := preload("res://bots/bot_nav.gd")
const ID_BASE := 1_000_000
const RESPAWN_TIME := 2.0             # Bot respawn delay; humans wait five seconds or request respawn by firing.
const NAMES := ["鐵柱", "小花", "阿福", "黑熊", "飛鳥", "石頭", "閃電", "老王", "麻糬", "阿光"]

var game: Node                        # NetGame
var target := 0                       # Desired bot count.
var skill := 3                        # New bot skill, from 1 to 5.
var nav: Node                         # Navigation is baked lazily when the first bot joins.
var _next := 0


## Configure count and skill at hosting; max_bots leaves room for local humans.
func configure(rules: Dictionary, max_bots: int) -> void:
	target = clampi(int(rules.get("bots", 0)), 0, max_bots)
	skill = clampi(int(rules.get("botskill", 3)), 1, 5)


## Current bot count.
func count() -> int:
	var n := 0
	for v in game.roster.values():
		if v.get("bot", false):
			n += 1
	return n


## Fill to target without exceeding the player limit.
func fill() -> void:
	if not multiplayer.is_server() or not game.is_online():
		return
	while count() < target and game.roster.size() < game.MAX_PLAYERS:
		add_bot(skill)


## Add a bot and return its ID; bake navigation on the first addition.
func add_bot(bot_skill := 3) -> int:
	if nav == null:
		nav = BotNav.new()
		nav.name = "BotNav"
		add_child(nav)
		nav.build(game.map)
	var id := ID_BASE + _next
	var bot_name: String = NAMES[_next % NAMES.size()]
	_next += 1
	game.add_entry(id, bot_name, true, bot_skill)
	return id


## Remove one bot to yield a slot; return whether removal succeeded.
func remove_one() -> bool:
	for id in game.roster.keys():
		if game.roster[id].get("bot", false):
			Log.info("bot", "Bot removed to free a slot: name=%s" % game.roster[id].name)
			game.roster.erase(id)
			var p: Node = game.player_node(id)
			if p:
				# Unregister the spawn now, before a joining human reuses the eighth slot.
				p.get_parent().remove_child(p)
				p.queue_free()
			return true
	return false


## Test helper: remove all bots.
func remove_all() -> void:
	while remove_one():
		pass


## Read bot accuracy directly each second; human clients report their own.
func pull_accuracy() -> void:
	for id in game.roster.keys():
		var v: Dictionary = game.roster[id]
		if not game.is_server_local(id):     # Remote guests report their own accuracy.
			continue
		var p: Node = game.player_node(id)
		if p and p.has_node("Weapons"):
			var acc: Array = p.get_node("Weapons").total_accuracy()
			v.shots = acc[0]
			v.hits = acc[1]
