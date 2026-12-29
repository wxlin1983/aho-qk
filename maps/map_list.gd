class_name MapList
## Map catalog for multiplayer and bot matches.
##
## See docs/LEVEL_DESIGN.md for dimensions, layout, items, and spawns.
##
## New maps use maps/map_base.gd on the root and contain:
##   Level: CSG geometry, or an imported .glb with StaticBody3D colliders, for collision and bot navigation.
##   SpawnPoints: Marker3D spawns, two more than the largest suggested player count.
##   Items: items/item.gd nodes using IDs from items/item_defs.gd.
##   JumpPads (optional): maps/jump_pad.gd nodes; bots calculate landing points.
##   Teleporters (optional): maps/teleporter.gd nodes (one-way, Q3 trigger_teleport); bots get links.
##   Hazards (optional): maps/hazard.gd nodes, kind "kill" or "lava"; carved out of bot navigation.
##   NavLinks (optional): upward jumps and jumps across a gap, authored with a start Marker3D and an End child.
##                Drops need no authored links; bot_nav discovers them.
## Register in LIST, add a thumbnail camera in tools/map_thumbs.gd, and run tests/map_test.gd.

## Station zone order (01 foundry through 08 crusher; MAP_PLAN.md).
const LIST := [
	# The <id>2 suffix dates from the rebuild that replaced the CSG maps; geometry is models/maps/<id>.glb.
	{"id": "foundry2", "name": "Foundry", "scene": "res://maps/foundry2.tscn", "players": "4~8",
			"desc": "Smelting tower in the middle, ringed by channels and platforms on three sides\nService tunnels behind the walls; molten metal in the south casting room"},
	{"id": "mineshaft2", "name": "Mine Shaft", "scene": "res://maps/mineshaft2.tscn", "players": "4~8",
			"desc": "Three ring walkways lead down around a drill hung in the pit\nBare rock on the east side, a lower corridor outside the pit floor"},
	{"id": "dock2", "name": "Cargo Dock", "scene": "res://maps/dock2.tscn", "players": "4~8",
			"desc": "A 76 m runway beside a deadly drop\nJump pads cross the gap; teleporters link the control rooms at both ends"},
	{"id": "reactor2", "name": "Reactor", "scene": "res://maps/reactor2.tscn", "players": "6~8",
			"desc": "Six different bridges lead to the central reactor column\nJump pads on the level below reach the island; one broken bridge must be jumped"},
	{"id": "hydro2", "name": "Hydroponics", "scene": "res://maps/hydro2.tscn", "players": "4~6",
			"desc": "Four terraces; the crops grow taller with each level\nA long curved window to the east, a pump room and tunnel under the terraces"},
	{"id": "radiator2", "name": "Radiator Array", "scene": "res://maps/radiator2.tscn", "players": "4~8",
			"desc": "Three open lanes; the ramps in the side lanes rise above eye level\nBridges without railings, gaps at both ends open into space"},
	{"id": "tower2", "name": "Command Tower", "scene": "res://maps/tower2.tscn", "players": "4~6",
			"desc": "An atrium through four floors, and a light well to climb on the north side\nThe shaft on 1F teleports to the open observation deck"},
	{"id": "crusher2", "name": "Ore Crusher", "scene": "res://maps/crusher2.tscn", "players": "6~8",
			"desc": "A rust-red and a steel-blue base with a courtyard between them\nTunnels teleport to the far side; do not get pushed into the crusher"},
	{"id": "mooring", "name": "Mooring Yard", "scene": "res://maps/mooring.tscn", "players": "4~8",
			"desc": "Five platforms hang in space, linked by jump pads\nCargo holds lie under the deck; falling off is fatal"},
]
## Open test ground with fixed coordinates for the automated tests; servers can host it, menus do not list it.
const TEST_MAPS := [
	{"id": "arena", "name": "Arena (test)", "scene": "res://maps/arena.tscn", "players": "2~6", "desc": ""},
]
## Offline practice levels (docs/PRACTICE_LEVELS.md).
const PRACTICE := [
	{"id": "training", "name": "Training Ground", "scene": "res://maps/training.tscn",
			"desc": "Stations for strafe jumps, rocket jumps, jump pads and basic movement\nAn endless straight at the end; cleared exercises light up"},
	{"id": "gunrange", "name": "Gun Range", "scene": "res://maps/gunrange.tscn",
			"desc": "Fixed and moving targets from 5 to 60 m\nEvery weapon with unlimited ammo; a board shows damage and accuracy"},
]
const DEFAULT := "foundry2"


## Find a map by ID; return {} if missing.
static func find(id: String) -> Dictionary:
	for m in LIST + TEST_MAPS:
		if m.id == id:
			return m
	return {}


static func name_of(id: String) -> String:
	var m := find(id)
	return Lang.t(m.name) if not m.is_empty() else id
