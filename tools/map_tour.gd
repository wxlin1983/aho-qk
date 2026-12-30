extends SceneTree
## Capture several player views and an overhead view for concept comparison.
##   godot --disable-vsync -s tools/map_tour.gd -- <map_id> -> art/maps/shots/<id>_<view>.png.
## VIEWS contains [eye, target]; requires a window. Use tools/map_shots.gd for Foundry comparisons.

const VIEWS := {
	"foundry2": {
		"concept": [Vector3(6, 1.9, 21), Vector3(-1.5, 8, -8)],
		"gap": [Vector3(-6, 1.6, 22), Vector3(26, 1, 20)],
		"balcony": [Vector3(-14, 7.6, -26), Vector3(6, 1, 10)],
		"crown": [Vector3(3, 10.6, 8.5), Vector3(-20, 4, 20)],
		"pit": [Vector3(-10.5, -2.4, 10), Vector3(6, 3, -6)],
		"molten": [Vector3(-6, 1.7, 38), Vector3(2, -1.5, 46)],
		"casting": [Vector3(-11, 1.9, 36.4), Vector3(4, 0.8, 44)],
		"southpair": [Vector3(-29, 1.7, 33), Vector3(-10, 1.5, 33.4)],
		"westpair": [Vector3(-33, 1.7, 16), Vector3(-33, 1.5, -4)],
		"rise": [Vector3(33, 1.7, 14), Vector3(33, 2.6, -6)],
		"risedoor": [Vector3(21.5, 4.7, 5), Vector3(30, 4.6, -3.5)],
		"overview": [Vector3(0, 18, 28), Vector3(0, 0, -6)],
		"tap": [Vector3(5.5, 1.7, 15.5), Vector3(0, 0, 7.5)],
		"corner": [Vector3(-17, 7.7, -24), Vector3(-29, 8.4, -28)],
	},
	"mineshaft2": {
		"concept": [Vector3(-8, 12.5, 26), Vector3(2, 2.5, -3)],
		"ring3": [Vector3(-24, 7.6, 10), Vector3(8, 4, -8)],
		"sump": [Vector3(-6, -2.4, 7), Vector3(2, 8, -3)],
		"balcony": [Vector3(-34, 11.6, 0), Vector3(0, 9, 0)],
		"crown": [Vector3(2, 10.6, 6.5), Vector3(-24, 6, -12)],
		"lowring": [Vector3(17.5, -2.3, 4), Vector3(8, -2.6, 16)],
		"maint": [Vector3(-30.5, 7.7, -12), Vector3(-14, 7.2, -28.5)],
		"well": [Vector3(29.2, 7.7, -11.81), Vector3(25.52, -2, -18.52)],
		"rings": [Vector3(-3, 1.7, 12.5), Vector3(-14, 3.5, -12)],
		"ore": [Vector3(-20, 8, 0), Vector3(28, 14, 0)],
		"headframe": [Vector3(18, 7.7, 4), Vector3(-30, 22, 0)],
	},
	"dock2": {
		"monorail": [Vector3(-22, 1.8, -4), Vector3(-4, 9.5, 6)],
		"tele": [Vector3(-43.6, 7.7, -8), Vector3(-42.2, 7.4, 2.6)],
		"teleexit": [Vector3(40.6, 7.7, 1), Vector3(43.4, 6.4, 11)],
		"concept": [Vector3(-20.5, 1.8, -4.2), Vector3(20, 4.8, 1.5)],
		"mezz": [Vector3(-24, 4.7, -15.5), Vector3(28, 2, 0)],
		"walkway": [Vector3(26, 2.2, 16.3), Vector3(-20, 4, 4)],
		"end": [Vector3(34, 7.6, 14), Vector3(-20, 1, -4)],
		"corridor": [Vector3(-36, 4.7, -21), Vector3(20, 4, -21)],
		"control": [Vector3(42.2, 7.7, -10), Vector3(42, 6.5, 12)],
		"broken": [Vector3(-19, 2.4, 11), Vector3(-29, 0.8, 19)],
		"airlock": [Vector3(-12, 4.2, 4), Vector3(-38, 9, 0)],
		"loader": [Vector3(14, 4.2, -3), Vector3(38, 10, 0)],
		"portico": [Vector3(-8, 1.8, -6), Vector3(2, 5, -18)],
		"freighter": [Vector3(-10, 2.2, 13), Vector3(10, 8, 60)],
		"chasm": [Vector3(-24, 4, 4), Vector3(10, -2, 10)],
		"island": [Vector3(8, 3, -2), Vector3(0, 0.5, 11)],
		"pad": [Vector3(-14, 1.7, -3), Vector3(-12.5, 1.5, 15.8)],
		"bank": [Vector3(26, 2.2, 16.3), Vector3(-20, 1, 8)],
	},
	"reactor2": {
		"concept": [Vector3(-11.5, 15, 21), Vector3(2, 1, -2)],
		"gallery": [Vector3(22.5, 1.7, 6), Vector3(-6, 3, -20)],
		"band": [Vector3(0, -2.3, 16.5), Vector3(14, -1, -6)],
		"portal": [Vector3(0, 4.7, -34.5), Vector3(0, 1.5, -12)],
		"island": [Vector3(6, 1.7, 8.5), Vector3(-14, 4, -10)],
		"room": [Vector3(27.26, 4.7, -9.92), Vector3(27.26, 3.6, 9.92)],
		"roomdoor": [Vector3(21.5, 1.7, 2), Vector3(25, 1.5, 7.6)],
		"broken": [Vector3(3, 2.2, 5), Vector3(12, 0, 20.8)],
		"covered": [Vector3(-3, 2.2, -5), Vector3(-11, 1, -19)],
		"arched": [Vector3(3, 2.2, -5), Vector3(11, 1, -19)],
		"gatesN": [Vector3(0, 2, -10), Vector3(0, 6, -26)],
		"gatesS": [Vector3(0, 2, 10), Vector3(0, 6, 26)],
	},
	"hydro2": {
		"concept": [Vector3(-17, 1.7, 26.5), Vector3(3, 6.5, -6)],
		"t4": [Vector3(-24, 10.7, -24), Vector3(12, 2, 10)],
		"bay": [Vector3(24, 4.7, -8), Vector3(2, 7, -22)],
		"channel": [Vector3(9, 1.7, 26), Vector3(0, 1, 10)],
		"corridor": [Vector3(-31.5, 1.7, 26), Vector3(-31.5, 4, 8)],
		"pump": [Vector3(7.5, 0.7, -7.5), Vector3(-6, 1, -17)],
		"tunnel": [Vector3(2, 0.7, 10.5), Vector3(2, 0.6, -10)],
		"seedling": [Vector3(12.5, 10.7, -30), Vector3(-20, 10, -33)],
		"crops": [Vector3(-6, 5.2, 27), Vector3(-12, 5, -18)],
		"pumpdoor": [Vector3(2, 1.7, 22), Vector3(2, 1.2, 12)],
		"weir": [Vector3(-2.5, 4.7, 7.6), Vector3(2.5, 3, 11.8)],
		"ramp": [Vector3(-1.5, 1.7, 22.5), Vector3(6, -0.4, 27.2)],
		"control": [Vector3(17, 4.7, -21.2), Vector3(14.8, 3.9, -26.5)],
	},
	"radiator2": {
		"concept": [Vector3(-17.5, 8, 31.5), Vector3(3, 1, -12)],
		"laneB": [Vector3(0, 1.7, 30), Vector3(0, 3, -20)],
		"catwalk": [Vector3(-18, 7.6, -6), Vector3(14, 4, -6)],
		"laneC": [Vector3(17, 4.7, -29.5), Vector3(17, 2, 10)],
		"tunnel": [Vector3(-17, -2.3, 16), Vector3(10, -2.8, 16)],
		"duct": [Vector3(0, -2.3, -11), Vector3(0, -2.5, 10)],
		"trench": [Vector3(-3, 1.7, 8), Vector3(1.5, -3, 16.5)],
		"void": [Vector3(0, 2.2, -22), Vector3(7, 0, -40)],
		"pump": [Vector3(2.5, 1.7, -14), Vector3(-1.5, 2.5, 4)],
		"shed": [Vector3(17, 4.8, -31), Vector3(17, 1.2, -14)],
		"lanes": [Vector3(0, 14, 34), Vector3(0, 0, -10)],
		"hoodW": [Vector3(-14, 1.7, 22), Vector3(-21, 5, 2)],
		"hoodE": [Vector3(15, 4.2, 22), Vector3(21, 5, 2)],
		"manifold": [Vector3(3.6, 1.7, 12), Vector3(0, 2, 0)],
		"exitA": [Vector3(-17.5, 1.7, -3.5), Vector3(-16, 1.5, -10)],
		"shedC": [Vector3(17, 1.7, -2), Vector3(17, 2.5, -14)],
		"exitTunnel": [Vector3(-8, -2.3, -16), Vector3(-16, -2.5, -14)],
		"ridgeA": [Vector3(-17, 1.7, -4), Vector3(-17, 2, -30)],
		"ridgeMid": [Vector3(-17, 1.7, 14), Vector3(-15, 1.5, -6)],
		"crest": [Vector3(-17, 4.2, 2.25), Vector3(-17, 1.5, -30)],
		"ridgeC": [Vector3(17, 1.7, 8.5), Vector3(17, 2, 30)],
	},
	"tower2": {
		"tele": [Vector3(21.4, 1.7, -6.8), Vector3(24.6, 1.6, 0)],
		"teleexit": [Vector3(-19, 13.8, -15), Vector3(-6, 12.4, -6)],
		"concept": [Vector3(-10.5, 5.7, 7.5), Vector3(10, 12, -3)],
		"atrium": [Vector3(0, 1.7, 7), Vector3(0, 20, 0)],
		"obs": [Vector3(-12, 13.7, -14), Vector3(14, 14.5, 12)],
		"corridor": [Vector3(-2, 5.7, 11.8), Vector3(11.5, 5.2, -1)],
		"room": [Vector3(-13.5, 5.7, 18.5), Vector3(-22, 4.5, -1)],
		"wiring": [Vector3(5, 1.7, 15.5), Vector3(1.5, 1.2, 25)],
		"comm": [Vector3(5, 5.7, 15.5), Vector3(1.5, 5.2, 25)],
		"power": [Vector3(5, 9.7, 15.5), Vector3(1.5, 9.2, 25)],
		"command": [Vector3(6, 13.7, 14), Vector3(16, 13.2, 19)],
		"shaft": [Vector3(12, 5.7, 0), Vector3(22, 8, 0)],
		"column": [Vector3(-7.5, 1.7, 5), Vector3(0, 9, 0)],
		"masts": [Vector3(18, 1.7, 6.8), Vector3(24, 11, -3)],
		"portal": [Vector3(-2.5, 5.7, -11.2), Vector3(-7.5, 4.2, -11.2)],
		"well": [Vector3(9.5, 1.7, -16.5), Vector3(-1, 3.5, -22)],
		"wellTop": [Vector3(-1, 13.7, -16.2), Vector3(5, 2, -22)],
		"well2F": [Vector3(-3, 5.7, -15), Vector3(6, 6, -23)],
		"wellDoor": [Vector3(1, 9.7, -6), Vector3(5, 8.5, -20)],
		"flights": [Vector3(15.5, 5.7, 5.5), Vector3(21, 6.5, -3)],
		"spiral": [Vector3(-21.5, 5.7, 3), Vector3(-21, 6.5, -9)],
		"padAtrium": [Vector3(2, 1.7, -8.5), Vector3(-5, 5, -7)],
	},
	"mooring": {
		"concept": [Vector3(9, 11, 43), Vector3(0, 9.6, -8)],
		"reverse": [Vector3(10, 16, -35), Vector3(-2, 3, 0)],
		"hold": [Vector3(0.6, -2, 21.6), Vector3(0.6, -2.6, 9)],
		"hold_east": [Vector3(11, -2.4375, 17), Vector3(-8, -2.4, 11)],
		"gallery": [Vector3(-3, -2.2, 3.8), Vector3(-4, 1, -20)],
		"tender": [Vector3(-37.8, 6, 17), Vector3(-10, 1.8, 6)],
		"aerial": [Vector3(35, 40, -35), Vector3(-6, 0, 6)],
	},
	"descent": {
		"concept": [Vector3(-27, 10.6, 5), Vector3(20, 10, 1)],
		"door": [Vector3(-32, 10.6, 5), Vector3(20, 9, 4)],
		"reverse": [Vector3(41, 1.6, 4), Vector3(-20, 9, 0)],
		"bow": [Vector3(24, 4.6, 5), Vector3(60, 3, -2)],
		"starboard": [Vector3(-8, 7.6, 13), Vector3(20, 4, 18)],
		"lower": [Vector3(22, 4.6, 20), Vector3(-16, 9, 6)],
		"cabin": [Vector3(5, 7.6, -10), Vector3(-9, 7, -16)],
		"gantry": [Vector3(9, 8.6, -9), Vector3(38, 1, 2)],
		"aerial": [Vector3(46, 40, 52), Vector3(0, 3, 0)],
	},
	"crusher2": {
		"tele": [Vector3(-23.5, -2.8, 22), Vector3(-31.2, -3, 22.5)],
		"teleexit": [Vector3(29.5, 5.8, 1), Vector3(22, 4.8, 5)],
		"concept": [Vector3(0, 6.2, 24.9), Vector3(0, 7, -20)],
		"dais": [Vector3(0, 4.7, -16.5), Vector3(0, 1, 20)],
		"base": [Vector3(-27, 9.7, 15.5), Vector3(10, 2, -10)],
		"trench": [Vector3(11, -1.3, 17), Vector3(11, -0.5, -14)],
		"armory": [Vector3(-21.5, 1.7, 7), Vector3(-29, 1.2, -5)],
		"control": [Vector3(-21.5, 5.7, -3.5), Vector3(-30, 5, -20)],
		"tunnel": [Vector3(-20, -2.8, 22.5), Vector3(10, -3.5, 22.5)],
		"pit": [Vector3(3, 7.5, -12), Vector3(7, -2, -19)],
		"padroof": [Vector3(-12.5, 2.2, 14), Vector3(-22, 6.5, 3)],
		"catgap": [Vector3(-4, 4.7, -12.5), Vector3(20, 3.4, -12.5)],
		"wingW": [Vector3(8, 2.2, 14), Vector3(-20, 4, 2)],
		"wingE": [Vector3(-8, 2.2, 14), Vector3(20, 4, 2)],
		"machine": [Vector3(0, 8, 10), Vector3(0, 20, -40)],
		"exitW": [Vector3(-29.6, -2.6, 17.2), Vector3(-29.6, 1.2, 9)],
		"exitTunnel": [Vector3(-18, -2.8, 23.5), Vector3(-29.6, -3, 19)],
	},
}


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var id: String = args[0] if args.size() > 0 else "foundry2"
	var dir := ProjectSettings.globalize_path("res://art/maps/shots/")
	DirAccess.make_dir_recursive_absolute(dir)
	var m: Node3D = load("res://maps/%s.tscn" % id).instantiate()
	root.add_child(m)
	# Two robots at spawns 1/2 provide scale references.
	var sp: Array = m.get_node("SpawnPoints").get_children()
	for i in 2:
		var model := CharacterModel.create_model("assault", [Color(1.0, 0.55, 0.15), Color(0.2, 0.5, 0.95)][i])
		m.add_child(model)
		model.global_transform = sp[i].global_transform
		(model.find_children("*", "AnimationPlayer", true, false)[0] as AnimationPlayer).play("idle")
	var cam := Camera3D.new()
	cam.fov = 75
	cam.far = 600
	m.add_child(cam)
	cam.current = true
	var views: Dictionary = VIEWS[id]
	for name in views:
		var v: Array = views[name]
		cam.global_transform = Transform3D(Basis(), v[0]).looking_at(v[1])
		for i in 10:
			await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("%s%s_%s.png" % [dir, id, name])
		print("Screenshot: art/maps/shots/%s_%s.png" % [id, name])
	quit()
