class_name ItemDefs
## Pickup definitions based on Q3 bg_misc.c bg_itemlist and g_items.c.
##   weapon: weapon plus ammo; an owned weapon grants only +1 if ammo already meets its base amount.
##   ammo: ammunition box.
##   health: amount restored, bounded by cap.
##   armor: amount added, capped at 200.
##   powerup: seconds of effect; a second one adds its time. Effects are listed below.
## Respawn seconds in DM: weapons 5, ammo 40, health 35, armor 25, powerups 120.

const MAX_AMMO := 200
const MAX_ARMOR := 200
const ARMOR_PROTECTION := 0.66

## Powerup effects.
const QUAD_FACTOR := 3.0               # g_quadfactor defaults to 3 (g_main.c); splash and knockback scale too.
const HASTE_FACTOR := 1.3              # Run speed (g_active.c ClientThink_real) and fire rate (bg_pmove.c PM_Weapon).
const BATTLESUIT_FACTOR := 0.5         # G_Damage: halves damage; ignores splash, falling and lava, not their push.
## FinishSpawningItem: powerups first appear 45 +/- 15 s after the match starts.
const POWERUP_FIRST := 45.0
const POWERUP_FIRST_SPREAD := 15.0

const LIST: Array[Dictionary] = [
	{"id": "weapon_sg", "type": "weapon", "weapon": "sg", "amount": 10, "respawn": 5.0},
	{"id": "weapon_mg", "type": "weapon", "weapon": "mg", "amount": 40, "respawn": 5.0},
	{"id": "weapon_gl", "type": "weapon", "weapon": "gl", "amount": 10, "respawn": 5.0},
	{"id": "weapon_rl", "type": "weapon", "weapon": "rl", "amount": 10, "respawn": 5.0},
	{"id": "weapon_lg", "type": "weapon", "weapon": "lg", "amount": 100, "respawn": 5.0},
	{"id": "weapon_rg", "type": "weapon", "weapon": "rg", "amount": 10, "respawn": 5.0},
	{"id": "weapon_pg", "type": "weapon", "weapon": "pg", "amount": 50, "respawn": 5.0},

	{"id": "ammo_sg", "type": "ammo", "weapon": "sg", "amount": 10, "respawn": 40.0, "name": "Shells"},
	{"id": "ammo_mg", "type": "ammo", "weapon": "mg", "amount": 50, "respawn": 40.0, "name": "Bullets"},
	{"id": "ammo_gl", "type": "ammo", "weapon": "gl", "amount": 5, "respawn": 40.0, "name": "Grenades"},
	{"id": "ammo_rl", "type": "ammo", "weapon": "rl", "amount": 5, "respawn": 40.0, "name": "Rockets"},
	{"id": "ammo_lg", "type": "ammo", "weapon": "lg", "amount": 60, "respawn": 40.0, "name": "Batteries"},
	{"id": "ammo_rg", "type": "ammo", "weapon": "rg", "amount": 10, "respawn": 40.0, "name": "Slugs"},
	{"id": "ammo_pg", "type": "ammo", "weapon": "pg", "amount": 30, "respawn": 40.0, "name": "Plasma cells"},

	{"id": "health_small", "type": "health", "amount": 5, "cap": 200, "respawn": 35.0,
			"name": "Small health +5", "color": Color(0.3, 0.9, 0.3), "size": 0.14},
	{"id": "health", "type": "health", "amount": 25, "cap": 100, "respawn": 35.0,
			"name": "Health +25", "color": Color(1.0, 0.85, 0.2), "size": 0.22},
	{"id": "health_large", "type": "health", "amount": 50, "cap": 100, "respawn": 35.0,
			"name": "Large health +50", "color": Color(1.0, 0.55, 0.15), "size": 0.28},
	{"id": "health_mega", "type": "health", "amount": 100, "cap": 200, "respawn": 35.0,
			"name": "Mega +100", "color": Color(0.3, 0.55, 1.0), "size": 0.36},

	{"id": "armor_shard", "type": "armor", "amount": 5, "respawn": 25.0,
			"name": "Armor shard +5", "color": Color(0.4, 0.9, 0.4), "size": 0.16},
	{"id": "armor_combat", "type": "armor", "amount": 50, "respawn": 25.0,
			"name": "Yellow armor +50", "color": Color(1.0, 0.85, 0.2), "size": 0.45},
	{"id": "armor_body", "type": "armor", "amount": 100, "respawn": 25.0,
			"name": "Red armor +100", "color": Color(0.95, 0.2, 0.2), "size": 0.55},

	{"id": "quad", "type": "powerup", "amount": 30, "respawn": 120.0,
			"name": "Triple damage", "color": Color(0.38, 0.32, 1.0)},
	{"id": "haste", "type": "powerup", "amount": 30, "respawn": 120.0,
			"name": "Haste", "color": Color(1.0, 0.6, 0.12)},
	{"id": "regen", "type": "powerup", "amount": 30, "respawn": 120.0,
			"name": "Regeneration", "color": Color(1.0, 0.22, 0.34)},
	{"id": "battlesuit", "type": "powerup", "amount": 30, "respawn": 120.0,
			"name": "Battle suit", "color": Color(0.95, 0.85, 0.3)},
	{"id": "invis", "type": "powerup", "amount": 30, "respawn": 120.0,
			"name": "Invisibility", "color": Color(0.72, 0.92, 1.0)},
]


## Look up an item ID; return {} if missing.
static func find(id: String) -> Dictionary:
	for d in LIST:
		if d.id == id:
			return d
	return {}


## Translated display name; weapons and ammo derive it from the weapon definition.
static func display_name(d: Dictionary) -> String:
	if d.has("name"):
		return Lang.t(d.name)
	return Lang.t(WeaponDefs.LIST[WeaponDefs.index_of(d.weapon)].name)


## Q3 CheckArmor absorbs 66%, rounded up and limited by armor; return [health loss, armor loss].
static func absorb(damage: float, armor: float) -> Array:
	var save := minf(ceilf(damage * ARMOR_PROTECTION), armor)
	return [damage - save, save]


## Apply health/armor pickup effects; return [health, armor].
static func apply_vitals(d: Dictionary, health: float, armor: float) -> Array:
	if d.type == "health":
		health = minf(health + float(d.amount), float(d.cap))
	elif d.type == "armor":
		armor = minf(armor + float(d.amount), MAX_ARMOR)
	return [health, armor]


## ClientTimerActions once per second: regeneration adds 15 up to 110, then 5 up to 200; otherwise health above
## 100 loses one. Armor above 100 always loses one. Return [health, armor].
static func tick_vitals(health: float, armor: float, regen: bool) -> Array:
	if regen:
		if health < 100.0:
			health = minf(health + 15.0, 110.0)
		elif health < 200.0:
			health = minf(health + 5.0, 200.0)
	elif health > 100.0:
		health = maxf(health - 1.0, 100.0)
	if armor > 100.0:
		armor = maxf(armor - 1.0, 100.0)
	return [health, armor]


## Pickup_Powerup: a new effect starts on a whole second, so several timers count down together; more adds time.
## list maps powerup ID -> end time in seconds.
static func extend_powerup(list: Dictionary, id: String, seconds: float, now: float) -> void:
	list[id] = (float(list[id]) if float(list.get(id, 0.0)) > now else floorf(now)) + seconds


## Whether a battle suit cancels this damage completely.
static func battlesuit_blocks(weapon: String, splash: bool) -> bool:
	return splash or weapon == "falling" or weapon == "lava"


## G_Damage after knockback, shared by offline practice (player.gd take_damage) and the server (net_game.gd
## _damage): battle suit (blocks or halves), self-damage half, the 1-point minimum, then CheckArmor.
## Return [health loss, armor loss], or [] when the battle suit cancels the hit. Callers keep what differs:
## the server's report clamp and knockback relay, offline practice's F4 self-damage switch.
static func weapon_damage(amount: float, armor: float, weapon: String, splash: bool, suit: bool,
		self_hit: bool) -> Array:
	if suit:
		if battlesuit_blocks(weapon, splash):
			return []
		amount *= BATTLESUIT_FACTOR
	if self_hit:
		amount *= 0.5                    # Q3 always halves self-damage (after knockback, so rocket jumps work).
	return absorb(maxf(amount, 1.0), armor)     # "if (damage < 1) damage = 1".


## Environment damage, shared like weapon_damage: the battle suit cancels falling and lava; lava goes through
## armor (P_WorldEffects passes dflags 0, so CheckArmor absorbs), falling is DAMAGE_NO_ARMOR.
## Return [health loss, armor loss], or [] when the battle suit cancels it. The server's per-hit cap
## (net_game.gd ENV_DAMAGE) and the offline F4 switch stay with the callers.
static func env_damage(weapon: String, amount: float, armor: float, suit: bool) -> Array:
	if suit and battlesuit_blocks(weapon, false):
		return []
	if weapon == "lava":
		return absorb(amount, armor)
	return [amount, 0.0]


## Health/armor eligibility from BG_CanItemBeGrabbed.
static func vitals_allow(d: Dictionary, health: float, armor: float) -> bool:
	if d.type == "health":
		return health < float(d.cap)
	if d.type == "armor":
		return armor < MAX_ARMOR
	return true
