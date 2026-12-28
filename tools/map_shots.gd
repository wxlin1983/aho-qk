extends SceneTree
## Capture Foundry player views with orange/blue robots to check player readability against the environment.
##   godot --disable-vsync -s tools/map_shots.gd -- [prefix] -> art/maps/shots/<prefix>_<view>.png.
## Also capture rocket core/smoke frames for before/after material, lighting, and effect comparisons; requires a window.

const MAP := "res://maps/foundry2.tscn"
## Name -> [eye position, look target].
const VIEWS := {
	"ground": [Vector3(-17, 1.6, 26), Vector3(-6, 3, 0)],
	"south": [Vector3(6, 1.9, 24), Vector3(-1.5, 6, -8)],
	"balcony": [Vector3(-14, 7.6, -26), Vector3(6, 1, 10)],
	"corridor": [Vector3(-22, 1.6, -26), Vector3(26, 1.6, -26)],
	"overview": [Vector3(0, 18, 28), Vector3(0, 0, -6)],
}
## Robot positions and colors: seventh player color orange, second blue.
const BOTS := [[Vector3(-12, 0, 20), Color(1.0, 0.55, 0.15)], [Vector3(4, 0, 18), Color(0.2, 0.5, 0.95)],
		[Vector3(-12, 0, -26), Color(1.0, 0.55, 0.15)]]


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var prefix := args[0] if args.size() > 0 else "shot"
	var dir := ProjectSettings.globalize_path("res://art/maps/shots/")
	DirAccess.make_dir_recursive_absolute(dir)
	var m: Node3D = load(MAP).instantiate()
	root.add_child(m)
	for b in BOTS:
		var model := CharacterModel.create_model("assault", b[1])
		m.add_child(model)
		model.position = b[0]
		model.rotation.y = randf() * TAU
		(model.find_children("*", "AnimationPlayer", true, false)[0] as AnimationPlayer).play("idle")
	var cam := Camera3D.new()
	cam.fov = 75
	m.add_child(cam)
	cam.current = true
	for name in VIEWS:
		var v: Array = VIEWS[name]
		cam.global_transform = Transform3D(Basis(), v[0]).looking_at(v[1])
		for i in 10:
			await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("%s%s_%s.png" % [dir, prefix, name])
		print("Screenshot: art/maps/shots/%s_%s.png" % [prefix, name])
	# Rocket ground impact captures at 0.06 s for core and 0.5 s for smoke.
	cam.global_transform = Transform3D(Basis(), Vector3(-10, 2.0, 27)).looking_at(Vector3(-4, 1, 17))
	for i in 5:
		await process_frame
	Fx.explosion(m, Vector3(-5, 0.2, 19), 3.75, WeaponDefs.LIST[WeaponDefs.index_of("rl")].color)
	for t in [0.06, 0.5]:
		await create_timer(t if t < 0.1 else t - 0.06).timeout
		await RenderingServer.frame_post_draw
		var nm := "explosion_%dms" % roundi(t * 1000)
		root.get_texture().get_image().save_png("%s%s_%s.png" % [dir, prefix, nm])
		print("Screenshot: art/maps/shots/%s_%s.png" % [prefix, nm])
	quit()
