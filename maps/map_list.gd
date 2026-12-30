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
			"desc": "Smelting tower in the middle, ringed by channels and platforms on three sides\nService tunnels behind the walls; molten metal in the south casting room",
			"intro": "Ore once became metal inside this smelting tower, then flowed south to the casting room. The crews are gone, but the furnace still stains the hall a deep red, like a heart that has yet to go cold."},
	{"id": "mineshaft2", "name": "Mine Shaft", "scene": "res://maps/mineshaft2.tscn", "players": "4~8",
			"desc": "Three ring walkways lead down around a drill hung in the pit\nBare rock on the east side, a lower corridor outside the pit floor",
			"intro": "This shaft once drew ore from deep inside the asteroid and sent it toward the station's furnaces. Now the great drill hangs above a sealed opening, surrounded by bare rock and tier upon tier of silent walkways."},
	{"id": "dock2", "name": "Cargo Dock", "scene": "res://maps/dock2.tscn", "players": "4~8",
			"desc": "A 76 m runway beside a deadly drop\nJump pads cross the gap; teleporters link the control rooms at both ends",
			"intro": "Cargo ships once came here to collect refined metal and deliver supplies. After the last ship departed, the overhead rails and freight were left behind; beyond the open bays, the planet kept drawing closer."},
	{"id": "reactor2", "name": "Reactor", "scene": "res://maps/reactor2.tscn", "players": "6~8",
			"desc": "Six different bridges lead to the central reactor column\nJump pads on the level below reach the island; one broken bridge must be jumped",
			"intro": "Power from this reactor once reached every working part of ANVIL-7. The control rooms are empty now, and the bridges still lead toward the core, but no new shift will descend to the maintenance level."},
	{"id": "hydro2", "name": "Hydroponics", "scene": "res://maps/hydro2.tscn", "players": "4~6",
			"desc": "Four terraces; the crops grow taller with each level\nA long curved window to the east, a pump room and tunnel under the terraces",
			"intro": "Beneath the grow lights, these terraces once supplied fresh food to the station's crews. Evacuation left the crops and irrigation channels behind, along with a curved window framing a planet that grows larger by the day."},
	{"id": "radiator2", "name": "Radiator Array", "scene": "res://maps/radiator2.tscn", "players": "4~8",
			"desc": "Three open lanes; the ramps in the side lanes rise above eye level\nBridges without railings, gaps at both ends open into space",
			"intro": "Waste heat once travelled through these pipes and radiator fins before escaping into space. The maintenance sheds are empty, and the planet fills half the sky; there is less and less room left for the station to cool."},
	{"id": "tower2", "name": "Command Tower", "scene": "res://maps/tower2.tscn", "players": "4~6",
			"desc": "An atrium through four floors, and a light well to climb on the north side\nThe shaft on 1F teleports to the open observation deck",
			"intro": "Across four floors, this tower once brought the station's machinery, communications, power and command together. The consoles still face the windows, but nobody remains here to correct ANVIL-7's course."},
	{"id": "crusher2", "name": "Ore Crusher", "scene": "res://maps/crusher2.tscn", "players": "6~8",
			"desc": "A rust-red and a steel-blue base with a courtyard between them\nTunnels teleport to the far side; do not get pushed into the crusher",
			"intro": "Raw ore once rode these conveyors to be crushed into pieces small enough for the furnaces. Evacuation stopped the line halfway through its work; the rust-red and steel-blue buildings still face each other, waiting for a shift bell that will never sound."},
	{"id": "mooring", "name": "Mooring Yard", "scene": "res://maps/mooring.tscn", "players": "4~8",
			"desc": "Five platforms hang in space, linked by jump pads\nCargo holds lie under the deck; falling off is fatal",
			"intro": "Barges and workboats once moored beside these decks, with supplies stored in the cargo holds below. Now the platforms hang over the void, a few crates remain beneath the cranes, and the evacuation ships are long gone."},
	{"id": "descent", "name": "Final Descent", "scene": "res://maps/descent.tscn", "players": "6~8",
			"desc": "A dying ore carrier slopes from the bridge down to the bow\nCabins to port lead back up; the torn starboard side drops into the clouds",
			"intro": "The last ore carrier left ANVIL-7 with its holds full, and gravity took it back. Its foredeck is gone, its engines are dead, and the bow points straight into the eye of the storm. Everything still worth taking is on this deck, for the few minutes it has left."},
]
## Open test ground with fixed coordinates for the automated tests; servers can host it, menus do not list it.
const TEST_MAPS := [
	{"id": "arena", "name": "Arena (test)", "scene": "res://maps/arena.tscn", "players": "2~6", "desc": ""},
]
## Offline practice levels (docs/PRACTICE_LEVELS.md).
const PRACTICE := [
	{"id": "training", "name": "Training Ground", "scene": "res://maps/training.tscn",
			"desc": "Stations for strafe jumps, rocket jumps, jump pads and basic movement\nAn endless straight at the end; cleared exercises light up",
			"intro": "New arrivals once learned to handle powered armor here, repeating jumps, turns and landings until they became instinct. The station's crews have left, but the training hall is still lit, as though another class might arrive at any moment."},
	{"id": "gunrange", "name": "Gun Range", "scene": "res://maps/gunrange.tscn",
			"desc": "Fixed and moving targets from 5 to 60 m\nEvery weapon with unlimited ammo; a board shows damage and accuracy",
			"intro": "This range once gave the station's personnel a place to test their weapons before a shift. Targets and firing lines remain in place, while the boards wait for the next shot, indifferent to the evacuation beyond these walls."},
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
