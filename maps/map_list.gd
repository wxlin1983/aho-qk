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
	{"id": "foundry2", "name": "熔爐", "scene": "res://maps/foundry2.tscn", "players": "4~8 人",
			"desc": "中央熔煉塔，周圍是渠道和三面平台\n牆後維修道繞背，南側澆鑄室有熔漿"},
	{"id": "mineshaft2", "name": "採掘井", "scene": "res://maps/mineshaft2.tscn", "players": "4~8 人",
			"desc": "三圈環道往下，圍著吊在坑中的鑽頭\n東側是裸露岩壁，坑底外有下層走廊"},
	{"id": "dock2", "name": "貨運碼頭", "scene": "res://maps/dock2.tscn", "players": "4~8 人",
			"desc": "76 公尺跑道，旁邊是會摔死的深谷\n跳台過谷，兩端控制室互傳"},
	{"id": "reactor2", "name": "反應爐", "scene": "res://maps/reactor2.tscn", "players": "6~8 人",
			"desc": "六座各不相同的橋通往中央反應柱\n橋下維修層用跳台上島，斷橋要跳"},
	{"id": "hydro2", "name": "水耕農場", "scene": "res://maps/hydro2.tscn", "players": "4~6 人",
			"desc": "四階梯田，作物由低到高分辨樓層\n東側弧形大窗，梯田下有泵浦室和隧道"},
	{"id": "radiator2", "name": "散熱陣列", "scene": "res://maps/radiator2.tscn", "players": "4~8 人",
			"desc": "露天三巷，兩側巷道有高過視線的坡\n天橋沒有欄杆，兩端缺口通往太空"},
	{"id": "tower2", "name": "指揮塔", "scene": "res://maps/tower2.tscn", "players": "4~6 人",
			"desc": "中庭貫穿四層，北側光井也能往上爬\n1F 豎井傳送到全開放的觀景台"},
	{"id": "crusher2", "name": "碎礦場", "scene": "res://maps/crusher2.tscn", "players": "6~8 人",
			"desc": "鏽紅、鋼藍兩座基地夾著中庭\n地下隧道傳送到對面，別被逼進碎礦機"},
	{"id": "mooring", "name": "繫泊場", "scene": "res://maps/mooring.tscn", "players": "4~8 人",
			"desc": "五座平台懸在太空，靠跳台來回\n甲板下有貨艙，掉下去就死"},
]
## Open test ground with fixed coordinates for the automated tests; servers can host it, menus do not list it.
const TEST_MAPS := [
	{"id": "arena", "name": "Arena（測試場）", "scene": "res://maps/arena.tscn", "players": "2~6 人", "desc": ""},
]
## Offline practice levels (docs/PRACTICE_LEVELS.md).
const PRACTICE := [
	{"id": "training", "name": "訓練場", "scene": "res://maps/training.tscn",
			"desc": "分站練 strafe 跳遠、火箭跳、跳台和基本動作\n盡頭有無限直道，過關會亮燈"},
	{"id": "gunrange", "name": "武器靶場", "scene": "res://maps/gunrange.tscn",
			"desc": "5 到 60 公尺的固定靶和移動靶\n全部武器、無限彈藥，看板顯示傷害和命中率"},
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
	return m.name if not m.is_empty() else id
