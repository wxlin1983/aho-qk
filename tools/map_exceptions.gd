extends RefCounted
## Findings of the map checks that were looked at and accepted: tools/map_exceptions.json, a list of
##   {"map": id, "check": "passage" | "clip" | "leaks" | "wedge" | "toes" | "headroom" | "perch", "kind": first word of the finding,
##    "at": [x, y, z], "why": reason, "later": true for a real defect that waits for the map's next rebuild}
## A listed finding is still printed, but does not fail the check, so that anything new does. Without "later" the reason
## must hold for players; "it was already there" is not one. Remove "later" entries together with the defect.

const FILE := "res://tools/map_exceptions.json"
const NEAR := 1.5

var _open: Array = []


func _init(map_id: String, check: String) -> void:
	var list: Variant = JSON.parse_string(FileAccess.get_file_as_string(FILE))
	assert(list is Array, "Broken " + FILE)
	_open = (list as Array).filter(func(e: Dictionary) -> bool: return e.map == map_id and e.check == check)
	for e: Dictionary in _open:
		assert(str(e.get("why", "")).length() > 10, "Exception without a reason: %s" % e)
		e.used = false


## The reason why a finding does not count, or "".
func accepted(kind: String, at: Vector3) -> String:
	for e: Dictionary in _open:
		if e.kind == kind and at.distance_to(Vector3(e.at[0], e.at[1], e.at[2])) < NEAR:
			e.used = true
			return ("LATER: " if e.get("later", false) else "") + str(e.why)
	return ""


## Exceptions that matched nothing: the map was fixed, so delete them before they hide something new there.
func report_unused() -> void:
	for e: Dictionary in _open:
		if not e.used:
			print("  NOTE exception no longer needed: %s at %s" % [e.kind, e.at])
