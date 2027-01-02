@tool
extends EditorPlugin
## Bake the LightmapGI of one map without a person at the editor: tools/bake_lightmap.sh <id> [key=value...]
##
## Godot has no scripting call for baking, so this presses the editor's own "Bake Lightmaps" button.
## It runs only in the throwaway project copy made by bake_lightmap.sh, never in the real project.
##
## Before baking, the open scene (in memory only) gets light sources the game never pays for:
##   - one light in front of every lamp strip (tiny emitters alone bake as blotches),
##   - high-bay and room fill lights, because an enclosed hall receives no environment light,
##   - brighter molten and guide surfaces, so that fire lights its surroundings.

const WARM := Color(1.0, 0.86, 0.68)
const AMBER := Color(1.0, 0.76, 0.5)
const COOL := Color(0.82, 0.9, 1.0)
const WHITE := Color(1.0, 0.97, 0.92)

## Bake settings per map; missing keys use DEFAULTS. key=value arguments override numbers for look tests.
##   lamps: extra lamp materials besides "lamp": {material: [light color, energy]}.
##   bays / fills: positions of large hall lights and of small room lights.
const DEFAULTS := {
	"molten": 0.0, "guide": 1.5, "lamp": 1.2, "bay": 1.8, "bounce": 1.2, "sky": 0.6, "lamp_reach": 9.0,
	"molten_color": Color(1.0, 0.52, 0.2),            # Firelight is more orange than the surface itself.
	"lamp_color": WARM, "lamps": {}, "bay_color": COOL, "bays": [], "fill": 0.9, "fills": [],
}
const MAPS := {
	"foundry2": {
		"molten": 12.0,
		"bay_color": Color(0.86, 0.9, 1.0),           # Cool fill, so the fire reads as warm.
		"bays": [Vector3(-18, 13, -16), Vector3(18, 13, -16), Vector3(-18, 13, 16), Vector3(18, 13, 16)],
		# Casting room: keeps the sides facing away from the melt readable.
		# Last two: the balcony's corners beside the glazing.
		"fills": [Vector3(-9, 3.6, 37.5), Vector3(0, 3.6, 37.5), Vector3(9, 3.6, 37.5), Vector3(-27, 10.2, -26.5), Vector3(27, 10.2, -26.5)],
	},
	"mineshaft2": {
		"lamps": {"sodium": [AMBER, 1.3]}, "bay": 1.5, "bay_color": Color(1.0, 0.92, 0.82),
		"bays": [Vector3(12, 16, 12), Vector3(-12, 16, 12), Vector3(-12, 16, -12), Vector3(12, 16, -12)],
		# Around the drill in the sump, the lower ring, the stairwell.
		"fills": [Vector3(5.7, -1.4, 5.7), Vector3(-5.7, -1.4, 5.7), Vector3(-5.7, -1.4, -5.7), Vector3(5.7, -1.4, -5.7),
				Vector3(18.0, -1.2, 0.0), Vector3(9.0, -1.2, 15.6), Vector3(-9.0, -1.2, 15.6), Vector3(-18.0, -1.2, 0.0), Vector3(-9.0, -1.2, -15.6), Vector3(9.0, -1.2, -15.6),
				Vector3(29.2, 1.0, -11.8), Vector3(22.7, 7.0, -21.9)],
	},
	"dock2": {
		"lamp_color": Color(0.92, 0.95, 1.0), "lamps": {"flood": [COOL, 1.6]}, "bay": 1.9,
		"bays": [Vector3(-27, 11, -4), Vector3(-9, 12, -4), Vector3(9, 12, -4), Vector3(27, 11, -4)],
	},
	"reactor2": {
		"lamps": {"teal": [Color(0.4, 0.85, 0.92), 0.9]}, "bay": 1.6, "bay_color": Color(0.95, 0.95, 0.95),
		"bays": [Vector3(13, 15, 13), Vector3(-13, 15, 13), Vector3(-13, 15, -13), Vector3(13, 15, -13)],
		# Maintenance band, between the bridges.
		"fills": [Vector3(13.9, -1.0, 8.0), Vector3(0.0, -1.0, 16.0), Vector3(-13.9, -1.0, 8.0),
				Vector3(-13.9, -1.0, -8.0), Vector3(-0.0, -1.0, -16.0), Vector3(13.9, -1.0, -8.0),
				# Ring corridor.
				Vector3(32.8, 6.0, 8.8), Vector3(24.0, 6.0, 24.0), Vector3(8.8, 6.0, 32.8), Vector3(-8.8, 6.0, 32.8), Vector3(-24.0, 6.0, 24.0), Vector3(-32.8, 6.0, 8.8),
				Vector3(-32.8, 6.0, -8.8), Vector3(-24.0, 6.0, -24.0), Vector3(-8.8, 6.0, -32.8), Vector3(8.8, 6.0, -32.8), Vector3(24.0, 6.0, -24.0), Vector3(32.8, 6.0, -8.8)],
	},
	"hydro2": {
		"lamp_color": Color(0.95, 1.0, 0.92), "lamps": {"tube": [WHITE, 1.3], "grow": [Color(0.95, 0.5, 0.78), 0.5]},
		"bay": 1.2, "bay_color": WHITE, "bays": [Vector3(-14, 13, 20), Vector3(8, 13, 20), Vector3(-14, 17, -14), Vector3(10, 17, -14)],
		# Pump room (the last two of its five reach the far sides of the pumps), control room, tunnel.
		"fill": 1.8, "fills": [Vector3(-5, 3.5, -12.5), Vector3(5, 3.5, -12), Vector3(0, 3.5, -16), Vector3(-8.2, 2.6, -17.5), Vector3(7.8, 2.6, -8.2),
				Vector3(14.5, 7.2, -22), Vector3(22, 7.2, -24), Vector3(2, 1.5, 6)],
	},
	"radiator2": {
		"sky": 1.0, "fill": 2.0, "fills": [Vector3(-12, -1.4, -16), Vector3(12, -1.4, -16), Vector3(-12, -1.4, 16),
				Vector3(12, -1.4, 16), Vector3(0, -1.4, -6), Vector3(0, -1.4, 6)],
	},
	"tower2": {
		"lamp_color": Color(1.0, 0.93, 0.82), "lamp": 1.8, "bay": 1.2, "fill": 2.4, "bay_color": Color(0.95, 0.9, 1.0),
		"bays": [Vector3(6, 19, 6), Vector3(-6, 19, 6), Vector3(-6, 19, -6), Vector3(6, 19, -6)],
		"fills": [Vector3(20, 3, 6), Vector3(20, 7, -6), Vector3(20, 11, 6),
				Vector3(16.4, 3, 11.5), Vector3(16.4, 7, 11.5), Vector3(16.4, 11, 11.5),       # East end of the rooms A.
				# North light well, two per storey: bright enough to read the ramps.
				Vector3(-1.5, 2.8, -20.5), Vector3(5.6, 2.8, -20.5), Vector3(-1.5, 6.8, -20.5), Vector3(5.6, 6.8, -20.5),
				Vector3(-1.6, 11.2, -22.5), Vector3(5.8, 11.2, -22.3),
				# Each floor: rooms A-D, then the ring corridor.
				Vector3(9.2, 3, 17.2), Vector3(-12.5, 3, 14.9), Vector3(-17.4, 3, -8.9), Vector3(8.2, 3, -17.7),
				Vector3(8.3, 3, 8.3), Vector3(-8.3, 3, 8.3), Vector3(-8.3, 3, -8.3), Vector3(8.3, 3, -8.3),
				Vector3(9.2, 7, 17.2), Vector3(-12.5, 7, 14.9), Vector3(-17.4, 7, -8.9), Vector3(8.2, 7, -17.7),
				Vector3(8.3, 7, 8.3), Vector3(-8.3, 7, 8.3), Vector3(-8.3, 7, -8.3), Vector3(8.3, 7, -8.3),
				Vector3(9.2, 11, 17.2), Vector3(-12.5, 11, 14.9), Vector3(-17.4, 11, -8.9), Vector3(8.2, 11, -17.7),
				Vector3(8.3, 11, 8.3), Vector3(-8.3, 11, 8.3), Vector3(-8.3, 11, -8.3), Vector3(8.3, 11, -8.3)],
	},
	"mooring": {
		"sky": 0.8, "lamp_color": Color(0.9, 0.95, 1.0), "lamp": 1.4,
		"bays": [Vector3(0, 14, 15), Vector3(-19, 12, -18), Vector3(18, 9, -14), Vector3(-34, 9, 13), Vector3(0, 10, -21)],
		# Cover the aft/east hold beside the return ramp; keep deck lighting and fill energy unchanged.
		"fills": [Vector3(-8, -1.2, 16.5), Vector3(7, -1.2, 12.5),
				Vector3(10, -1.2, 18), Vector3(0, -1.2, 20.5), Vector3(0, -1.2, 2)],
	},
	"crusher2": {
		"lamps": {"work_lamp": [Color(1.0, 0.62, 0.32), 1.0]}, "bay": 1.5, "bay_color": Color(0.95, 0.94, 0.9),
		"bays": [Vector3(-17, 12, -4), Vector3(17, 12, -4), Vector3(-14, 12, 15), Vector3(14, 12, 15)],
		# Both bases: 1F, then 2F.
		"fill": 1.3, "fills": [Vector3(-26, 3.2, -16), Vector3(-26, 3.2, 1), Vector3(-26, 3.2, 13),
				Vector3(-26, 7.2, -19), Vector3(-26, 7.2, -8), Vector3(-26, 7.2, 3), Vector3(-26, 7.2, 13),
				Vector3(26, 3.2, -16), Vector3(26, 3.2, 1), Vector3(26, 3.2, 13),
				Vector3(26, 7.2, -19), Vector3(26, 7.2, -8), Vector3(26, 7.2, 3), Vector3(26, 7.2, 13)],
	},
	"training": {
		"lamp": 2.0, "lamp_reach": 13.0, "bay": 2.6, "bay_color": Color(0.92, 0.95, 1.0), "fill": 1.2,
		"bays": [Vector3(0, 8, 0), Vector3(0, 7, -24), Vector3(0, 7, -52), Vector3(26, 20, 0), Vector3(26, 9, 0), Vector3(-26, 7, 0), Vector3(0, 13, 27),
				# One per tube bay, so every bay looks the same.
				Vector3(300, 8.5, 0), Vector3(300, 8.5, -40), Vector3(300, 8.5, -80), Vector3(300, 8.5, -120), Vector3(300, 8.5, -160),
				Vector3(300, 8.5, -200), Vector3(300, 8.5, -240), Vector3(300, 8.5, -280), Vector3(300, 8.5, -320)],
		"fills": [Vector3(-32, 1.1, 2.75), Vector3(5, -0.6, -48)],                           # Crouch duct, pit.
	},
	"gunrange": {
		"lamp": 2.0, "lamp_reach": 13.0, "bay": 2.8, "bay_color": Color(1.0, 0.96, 0.9), "fill": 1.3,
		"bays": [Vector3(0, 9.5, 4), Vector3(0, 9.5, -18), Vector3(0, 9.5, -40), Vector3(0, 9.5, -58), Vector3(34, 8, -10), Vector3(-34, 10, -24)],
		"fills": [Vector3(-40, 4.6, 2), Vector3(-29, 4.6, 2)],                               # Under the balcony.
	},
}
const LAMP_SPACING := 3.0      # Meters between lights along one strip.


func _enter_tree() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty() or not MAPS.has(args[0]):
		printerr("BAKE ERROR: unknown or missing map id")
		get_tree().quit(1)
		return
	var id := args[0]
	var cfg: Dictionary = DEFAULTS.merged(MAPS[id], true)
	for a in args.slice(1):
		var key := a.get_slice("=", 0)
		var value := a.get_slice("=", 1)
		if a.count("=") != 1 or not cfg.has(key) or not value.is_valid_float() or not (typeof(cfg[key]) in [TYPE_FLOAT, TYPE_INT]):
			printerr("BAKE ERROR: invalid numeric override: ", a)
			get_tree().quit(1)
			return
		cfg[key] = float(value)
	await get_tree().create_timer(1.0).timeout
	while EditorInterface.get_resource_filesystem().is_scanning():
		await get_tree().process_frame
	var path := "res://maps/%s.tscn" % id
	var map: Node3D = null
	for i in 20:                                     # A busy editor can ignore the first request.
		EditorInterface.open_scene_from_path(path)
		await get_tree().create_timer(1.5).timeout
		map = EditorInterface.get_edited_scene_root() as Node3D
		if map and map.scene_file_path == path:
			break
		map = null
	if map == null:
		printerr("BAKE ERROR: could not open ", path)
		get_tree().quit(1)
		return
	var lm := map.get_node_or_null("Lightmap") as LightmapGI
	if lm == null:
		printerr("BAKE ERROR: map has no LightmapGI: ", id)
		get_tree().quit(1)
		return
	lm.quality = LightmapGI.BAKE_QUALITY_HIGH
	lm.bounces = 4
	lm.bounce_indirect_energy = cfg.bounce
	lm.environment_mode = LightmapGI.ENVIRONMENT_MODE_CUSTOM_COLOR
	lm.environment_custom_color = Color(0.52, 0.5, 0.52)
	lm.environment_custom_energy = cfg.sky
	lm.generate_probes_subdiv = LightmapGI.GENERATE_PROBES_SUBDIV_32     # About 2.5 m apart, so characters pick up nearby light.
	_boost_emission(map, cfg)
	for p: Vector3 in cfg.bays:
		_light(map, p, cfg.bay_color, cfg.bay, 45.0, 1.5, 0.7)
	for p: Vector3 in cfg.fills:
		_light(map, p, cfg.lamp_color, cfg.fill, 12.0, 0.5)
	var lamps := _light_lamps(map, cfg)
	print("BAKE %s: start, %d lamp lights" % [id, lamps])
	EditorInterface.get_selection().clear()
	EditorInterface.get_selection().add_node(lm)
	EditorInterface.edit_node(lm)
	await get_tree().create_timer(0.5).timeout
	for b: Button in EditorInterface.get_base_control().find_children("*", "Button", true, false):
		if b.is_visible_in_tree() and "Bake Lightmaps" in b.text:
			var start := Time.get_ticks_msec()
			b.pressed.emit()
			var users := lm.light_data.get_user_count() if lm.light_data != null else 0
			print("BAKE %s: %d meshes, %d lamp lights, %.1f s" % [id, users, lamps, (Time.get_ticks_msec() - start) / 1000.0])
			for d: AcceptDialog in EditorInterface.get_base_control().find_children("*", "AcceptDialog", true, false):
				if d.visible:
					printerr("BAKE dialog: ", d.dialog_text)
			if users > 0:
				print("BAKE %s: SUCCESS" % id)
			get_tree().quit(0 if users > 0 else 1)
			return
	printerr("BAKE failed: button not found")
	get_tree().quit(1)


func _boost_emission(map: Node3D, cfg: Dictionary) -> void:
	var made := {}
	for mi: MeshInstance3D in map.find_children("*", "MeshInstance3D", true, false):
		# PlanetLightning has no mesh until the map script builds it at runtime.
		if mi.mesh == null:
			continue
		for i in mi.mesh.get_surface_count():
			var mat := mi.mesh.surface_get_material(i) as StandardMaterial3D
			if mat == null or mat.resource_name not in ["molten", "guide"]:
				continue
			if not made.has(mat):
				made[mat] = mat.duplicate()
				made[mat].emission_energy_multiplier = cfg[mat.resource_name]
				if mat.resource_name == "molten":
					made[mat].emission = cfg.molten_color
			mi.set_surface_override_material(i, made[mat])


func _light(map: Node3D, pos: Vector3, color: Color, energy: float, reach: float, size: float, attenuation := 1.0) -> void:
	var o := OmniLight3D.new()
	o.position = pos
	o.light_color = color
	o.light_energy = energy
	o.omni_range = reach
	o.omni_attenuation = attenuation
	o.light_size = size
	o.shadow_enabled = true
	o.light_bake_mode = Light3D.BAKE_STATIC
	map.add_child(o)
	o.owner = map


## Place lights in front of each connected piece of every lamp material; return how many.
func _light_lamps(map: Node3D, cfg: Dictionary) -> int:
	var kinds: Dictionary = {"lamp": [cfg.lamp_color, cfg.lamp]}.merged(cfg.lamps)
	var solids: Array[Array] = []
	var strips: Array[Array] = []                    # [bounds, face centers, light color, energy].
	for mi: MeshInstance3D in map.find_children("*", "MeshInstance3D", true, false):
		if mi.mesh == null:
			continue
		var is_lamp := false
		for i in mi.mesh.get_surface_count():
			var mat := mi.mesh.surface_get_material(i)
			if mat and kinds.has(mat.resource_name):
				is_lamp = true
				for b in _pieces(mi.mesh.surface_get_arrays(i), mi.global_transform):
					strips.append(b + kinds[mat.resource_name])
		if not is_lamp:
			solids.append([mi.global_transform, mi.mesh.generate_triangle_mesh()])
	var n := 0
	for strip in strips:
		var b: AABB = strip[0]
		var thin := b.size.min_axis_index()
		var long := b.size.max_axis_index()
		var spots := PackedVector3Array()
		if b.size[3 - thin - long] < 1.5:                # Straight strip (or a small panel).
			var count := maxi(1, roundi(b.size[long] / LAMP_SPACING))
			for c in count:
				spots.append(b.get_center())
				spots[c][long] += b.size[long] * ((c + 0.5) / count - 0.5)
		else:                                            # Curved strip: follow its faces.
			for p: Vector3 in strip[1]:
				if not Array(spots).any(func(q: Vector3) -> bool: return q.distance_to(p) < LAMP_SPACING):
					spots.append(p)
		var normal := Vector3.ZERO
		var best := -1.0
		for side: float in [-1.0, 1.0]:                  # The open side is where a ray travels farther.
			var dir := Vector3.ZERO
			dir[thin] = side
			var from := spots[0]
			from[thin] = b.get_center()[thin] + side * (b.size[thin] / 2.0 + 0.03)
			var free := 50.0
			for s in solids:
				var inv: Transform3D = s[0].affine_inverse()
				var hit: Dictionary = s[1].intersect_ray(inv * from, (inv.basis * dir).normalized())
				if hit:
					free = minf(free, (s[0] * hit.position).distance_to(from))
			if free > best:
				best = free
				normal = dir
		for at in spots:
			at[thin] = b.get_center()[thin] + normal[thin] * (b.size[thin] / 2.0 + 0.3)
			_light(map, at, strip[2], strip[3], cfg.lamp_reach, 0.15)
			n += 1
	return n


## Connected pieces of one surface: [[bounds, face centers], ...].
static func _pieces(arrays: Array, xf: Transform3D) -> Array[Array]:
	var v: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var ix: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var left: Array[AABB] = []
	for t in range(0, ix.size(), 3):
		left.append(AABB(xf * v[ix[t]], Vector3.ZERO).expand(xf * v[ix[t + 1]]).expand(xf * v[ix[t + 2]]).grow(0.01))
	var out: Array[Array] = []
	while left.size():
		var todo: Array[AABB] = [left.pop_back()]
		var b := todo[0]
		var centers := PackedVector3Array()
		while todo.size():                               # Flood from face to touching face.
			var f: AABB = todo.pop_back()
			centers.append(f.get_center())
			b = b.merge(f)
			for k in range(left.size() - 1, -1, -1):
				if f.intersects(left[k]):
					todo.append(left[k])
					left.remove_at(k)
		out.append([b, centers])
	return out
