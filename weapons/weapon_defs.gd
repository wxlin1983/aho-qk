class_name WeaponDefs
extends RefCounted
## Q3 weapon data from g_weapon.c / bg_pmove.c, expressed in Quake units.
##
## type:
##   melee: consume the firing interval only on contact.
##   bullet: hitscan; spread is the offset in units at 8192u.
##   rail: penetrating hitscan.
##   beam: continuous beam checked each reload interval.
##   projectile: moving projectile with optional splash damage/radius.

const LIST: Array[Dictionary] = [
	{"id": "gauntlet", "name": "拳套", "type": "melee",
		"damage": 50.0, "reload": 0.4, "range": 32.0,
		"color": Color(0.55, 0.7, 1.0)},
	{"id": "mg", "name": "機槍", "type": "bullet",
		"damage": 7.0, "reload": 0.1, "spread": 200.0, "pellets": 1, "pattern": "circle",
		"color": Color(1.0, 0.85, 0.3)},
	{"id": "sg", "name": "霰彈槍", "type": "bullet",
		"damage": 10.0, "reload": 1.0, "spread": 700.0, "pellets": 11, "pattern": "square",
		"color": Color(1.0, 0.6, 0.3)},
	{"id": "gl", "name": "榴彈", "type": "projectile", "proj": "grenade",
		"damage": 100.0, "splash": 100.0, "radius": 150.0, "speed": 700.0, "reload": 0.8,
		"life": 2.5, "gravity": true, "bounce": true, "up": 0.2,
		"color": Color(0.4, 0.9, 0.4)},
	{"id": "rl", "name": "火箭筒", "type": "projectile", "proj": "rocket",
		"damage": 100.0, "splash": 100.0, "radius": 120.0, "speed": 900.0, "reload": 0.8,
		"life": 15.0,
		"color": Color(1.0, 0.45, 0.2)},
	{"id": "lg", "name": "閃電槍", "type": "beam",
		"damage": 8.0, "reload": 0.05, "range": 768.0,
		"color": Color(0.6, 0.8, 1.0)},
	{"id": "rg", "name": "電軌槍", "type": "rail",
		"damage": 100.0, "reload": 1.5, "range": 8192.0, "pierce": 4,
		"color": Color(0.3, 1.0, 0.5)},
	{"id": "pg", "name": "電漿槍", "type": "projectile", "proj": "plasma",
		"damage": 20.0, "splash": 15.0, "radius": 20.0, "speed": 2000.0, "reload": 0.1,
		"life": 10.0,
		"color": Color(0.4, 0.6, 1.0)},
]


## Weapon ID -> LIST index, or -1 if absent.
static func index_of(id: String) -> int:
	for i in LIST.size():
		if LIST[i].id == id:
			return i
	return -1
