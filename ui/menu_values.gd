extends RefCounted
## Menu selections stored alongside Settings fields without replacing them.

const SETTINGS_PATH := "user://settings.cfg"


## Load prior name, character, map, rules, bots, and IP from user://settings.cfg.
## Fall back to defaults for removed or renamed maps and characters.
static func load_values() -> Dictionary:
	var cfg := ConfigFile.new()
	cfg.load(SETTINGS_PATH)
	var _v := {
		"name": str(cfg.get_value("net", "name", Lang.t("Player%d") % (randi() % 1000))),
		"character": str(cfg.get_value("net", "character", CharacterModel.DEFAULT)),
		"ip": str(cfg.get_value("net", "ip", "127.0.0.1")),
		"port": str(cfg.get_value("net", "port", "27960")),
		"map": str(cfg.get_value("match", "map", MapList.DEFAULT)),
		"fraglimit": str(cfg.get_value("match", "fraglimit", "20")),
		"timelimit": str(cfg.get_value("match", "timelimit", "10")),
		"cpm": bool(cfg.get_value("match", "cpm", false)),
		"match_mode": "tdm" if cfg.get_value("match", "mode", "ffa") == "tdm" else "ffa",
		"friendly_fire": bool(cfg.get_value("match", "friendly_fire", false)),
		"bot_count": clampi(int(cfg.get_value("bots", "count", 3)), 1, 7),
		"bot_skill": clampi(int(cfg.get_value("bots", "skill", 3)), 1, 5),
		"host_bots": int(cfg.get_value("bots", "host_count", 0)),
		"lan_split": bool(cfg.get_value("split", "lan", false)),
		"split_bots": int(cfg.get_value("bots", "split_count", 2)),
		"character2": str(cfg.get_value("split", "character", "")),
		"name2": str(cfg.get_value("split", "name", Lang.t("Player 2"))),
	}
	if not MapList.LIST.any(func(m: Dictionary) -> bool: return m.id == _v.map):
		_v.map = MapList.DEFAULT
	if CharacterModel.find(_v.character).is_empty():
		_v.character = CharacterModel.DEFAULT

	return _v


## Persist only menu fields from _v, preserving Settings fields in the shared configuration.
static func save_values(_v: Dictionary) -> void:
	var cfg := ConfigFile.new()
	cfg.load(SETTINGS_PATH)
	cfg.set_value("net", "name", _v.name)
	cfg.set_value("net", "character", _v.character)
	cfg.set_value("net", "ip", _v.ip)
	cfg.set_value("net", "port", _v.port)
	cfg.set_value("match", "map", _v.map)
	cfg.set_value("match", "fraglimit", _v.fraglimit)
	cfg.set_value("match", "timelimit", _v.timelimit)
	cfg.set_value("match", "cpm", bool(_v.cpm))
	cfg.set_value("match", "mode", _v.get("match_mode", "ffa"))
	cfg.set_value("match", "friendly_fire", bool(_v.get("friendly_fire", false)))
	cfg.set_value("bots", "count", int(_v.bot_count))
	cfg.set_value("bots", "skill", int(_v.bot_skill))
	cfg.set_value("bots", "host_count", int(_v.host_bots))
	cfg.set_value("bots", "split_count", int(_v.split_bots))
	cfg.set_value("split", "lan", bool(_v.get("lan_split", false)))
	cfg.set_value("split", "character", _v.character2)
	cfg.set_value("split", "name", _v.name2)
	cfg.save(SETTINGS_PATH)
