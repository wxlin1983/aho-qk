extends RefCounted
## Stable team identifiers and localized labels shared by menus, the server and HUDs.

const NONE := -1
const RED := 0
const BLUE := 1


static func is_team(mode: String) -> bool:
	return mode == "tdm"


static func label(team: int) -> String:
	if team == RED:
		return Lang.t("Red team")
	return Lang.t("Blue team") if team == BLUE else ""


## Place new seats on the smaller team. Existing players keep their team for the whole connection.
static func assign(roster: Dictionary) -> int:
	var counts := [0, 0]
	for entry: Dictionary in roster.values():
		var team := int(entry.get("team", NONE))
		if team in [RED, BLUE]:
			counts[team] += 1
	return RED if counts[RED] <= counts[BLUE] else BLUE
