@tool
extends EditorScenePostImport
## Give the flat materials of a Blender-built map (models/maps/*.glb) their worn-steel textures.
##
## Runs while Godot imports the model (import_script/path in the .glb.import file), so the game loads
## finished materials. The build scripts own color, metallic, and roughness; the textures
## (tools/make_textures.py) only multiply them. Projection is world-space triplanar: models need no UVs
## and seams land on whole meters, which keeps the scale cue of docs/ART_STYLE.md.
## After changing this file, touch the .glb or delete its .godot/imported copy to import again.

const TEXTURES := "res://maps/textures/"
const TEXTURE_METERS := {"hull": 8.0, "bulkhead": 8.0}      # Meters one texture covers; all others 4.
const ALBEDO_MEAN := 0.6       # Linear mean of the *_a textures; keep equal to tools/make_textures.py.

## Surfaces with plate seams. Everything else opaque gets the seamless grain.
const PLATE := ["floor", "deck", "plat"]
const PANEL := ["wall_frame", "wall_panel", "plat_side", "plat_face", "room_wall", "room_ceil", "riser", "roof",
		"slate", "slate_dark", "enamel", "enamel_dark", "steel", "steel_dark", "rust_red", "steel_blue"]
const ROCK := ["rock", "rock_lit", "ore", "ore_vein", "soil"]
## Structural steel: roof ribs, trusses, girders and gantries. They share their materials with walls, whose plate seams
## look like tiles on a beam, so they are told apart by mesh group (meshes are named <group>_<material>).
const BEAM_GROUPS := ["RoofRib", "WindowArch", "Rib", "RibFoot", "DomeRib", "DomeRing", "HoodArch", "HoodBrace",
		"Truss", "CatTruss", "CeilTruss", "BridgeTruss", "BalconyTruss", "BridgeBow", "BridgeStub", "BridgePost",
		"Gantry", "Girder", "BridgeGirder", "Crane", "CanopyBracket", "GalleryBrace", "CrownBrace", "FeedTowerBrace",
		"Ring3Beam", "PlatPergolaBeam", "Pergola", "ShaftMast", "ShaftMastBeam"]
## Painted, lit and rubber parts of the same groups keep their look.
const BEAM_MATERIALS := ["steel", "steel_dark", "enamel", "enamel_dark", "slate", "slate_dark", "truss", "rib",
		"tower", "drill_dark"]
const BEAM_METALLIC := 0.7
## Large steel plates instead of equal squares, which look like tiles (owner's choice). Material -> texture set, with
## exceptions by mesh group. Materials not listed follow the rules above.
const PLATE_SETS := {"floor": "deckplate", "deck": "deckplate", "plat": "deckplate",
		"wall_frame": "bulkhead", "wall_panel": "bulkhead", "plat_side": "bulkhead", "plat_face": "bulkhead",
		"roof": "bulkhead", "steel": "bulkhead", "steel_dark": "bulkhead", "slate": "bulkhead", "slate_dark": "bulkhead",
		"enamel": "hull", "enamel_dark": "hull", "room_wall": "wallplate", "room_ceil": "wallplate", "stair": "hull",
		"riser": "hull", "rust_red": "hull", "steel_blue": "hull", "tower": "hull", "tower_base": "hull"}
const PLATE_GROUPS := {"Crane": "hull", "Loader": "hull", "Console": "hull", "Portico": "hull", "Furniture": "hull",
		"ColRing": "hull", "BankEnd": "hull", "BankRidge": "hull",
		"BaseCornice": "hull", "Buoy": "hull", "Cabinet": "hull", "Cart": "hull", "Hoist": "hull", "HoodPost": "hull",
		"RiserDoor": "hull", "Shutter": "hull", "RingCeil": "wallplate",
		"Tender": "hull", "WallBankBase": "hull", "WallDoor": "hull", "WallEnd": "hull"}
## Maps with large plates and polished girders.
const STEEL_MAPS := ["foundry2", "mineshaft2", "dock2", "reactor2", "hydro2", "radiator2", "tower2", "crusher2",
		"mooring"]
## Structural steel of those maps reflects the lamps of the hall (maps/space_sky.gdshader): these materials everywhere,
## BEAM_GROUPS, and the listed parts that share the material of a wall.
## tests/map_material_test.py finds long parts that are missing.
const GIRDER_MATERIALS := ["rib", "truss"]
const GIRDER_GROUPS := ["CatPylon", "Derrick", "FeedBent", "FeedGalleryPost", "FeedTower", "Headframe", "HoodLintel",
		"HoodSill", "HopperPost", "Mullion", "Pilaster", "Pillar", "PillarLeg", "PumpPortal", "CorridorRib", "RampStrut",
		"Ring3BeamHanger", "RiserPilaster", "StairPortal", "StrutKnee", "WallPilaster", "WallSill", "WindowStrut"]
const GIRDER_METALLIC := 0.92
const GIRDER_COLOR := Color(0.72, 0.74, 0.77)  # The color of a metal is its reflectance: dark steel looks like concrete.
const GIRDER_TINT := 0.35                  # Share of the color that the build script gave the part.
## Open-air maps have no hall to reflect: polished steel mirrors black space and the planet there, so girders keep
## their paint and only shine in the sun.
const OPEN_MAPS := ["radiator2", "mooring"]
const OPEN_GIRDER_METALLIC := 0.5
const OPEN_GIRDER_TINT := 0.75
## Painted steel of those maps. The textures multiply the roughness by about 0.86: lamps leave a sheen, no mirror
## image. What people walk on is duller: the sun must not glare from it.
const PAINT_ROUGHNESS := {"deckplate": 0.62, "hull": 0.58, "bulkhead": 0.4, "wallplate": 0.4}
const PAINT_METALLIC := 0.42
const PAINT_GAIN := 1.25                   # Metal scatters less light; this keeps the brightness of the palette.
const OPEN_PAINT_METALLIC := 0.2
const OPEN_PAINT_GAIN := 1.0
## Warm grays look like concrete, so they move toward the gray of steel. Stronger and other hues are the identity
## of a map.
const WARM_GRAY_SATURATION := 0.2
const STEEL_GRAY := Color(0.96, 1.0, 1.06)  # Linear, luminance 1; more blue turns pale decks lavender.
const STEEL_GRAY_SHARE := 0.75
const METAL_PARTS := 0.3                   # Below this: ceramic, crates and planters, which keep their color.
const COPPER := Color(0.8, 0.54, 0.4)      # The reflectance of copper: the build color looks like brick.
const COPPER_METALLIC := 0.95
const OPEN_COPPER_METALLIC := 0.6
## Large rock faces of those maps: mesh group -> meters that one cliff texture covers. Smaller rocks keep ROCK's texture.
const CLIFFS := {"Asteroid": 36.0, "Rock": 9.0, "WallE": 9.0, "Crust": 9.0, "Canopy": 9.0}
const CLIFF_EVEN := 0.7                    # How far "rock" and "rock_lit" move together: two-tone facets look like paper.
const ROCK_MEAN := Color("#4B443D")
## Crates are painted steel containers; the sand color of the build scripts looks like wood.
const CRATE := Color("#5C6352")
const CRATE_FRAME := Color("#50555A")
const WATER := preload("res://maps/water.gdshader")
## Readability markings (guide strips, signs, hazard stripes, lane paint) and plants stay flat.
const FLAT := ["sign_paint", "hazard", "hazard_dark", "paint_white", "paint_yellow", "paint_num", "orange_line",
		"leaf", "leaf_dark", "leaf_light", "stem", "stalk", "fruit"]


var steel_map := false                         # This map is in STEEL_MAPS.
var open_map := false                          # This map is in OPEN_MAPS.


func _post_import(scene: Node) -> Object:
	var done := {}
	var beams := {}                            # Material -> its structural-steel copy.
	steel_map = get_source_file().get_file().get_basename() in STEEL_MAPS
	open_map = get_source_file().get_file().get_basename() in OPEN_MAPS
	var copies := {}                           # [material, texture set, has UVs] -> copy for girders and large plates.
	for mi: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
		for i in mi.mesh.get_surface_count():
			var mat := mi.mesh.surface_get_material(i) as StandardMaterial3D
			if steel_map and mat:
				var group := String(mi.name).trim_suffix("_" + mat.resource_name)
				if mat.resource_name in ["rock", "rock_lit"] and group in CLIFFS:
					var face := [mat, group]
					if not copies.has(face):
						copies[face] = _cliff(mat, done.has(mat), CLIFFS[group])
					mi.mesh.surface_set_material(i, copies[face])
					continue
				if mat.resource_name == "water":
					if not copies.has(mat):
						copies[mat] = ShaderMaterial.new()
						copies[mat].resource_name = "water"
						copies[mat].shader = WATER
						copies[mat].set_shader_parameter("ripples", _texture("ripples_n"))
					mi.mesh.surface_set_material(i, copies[mat])
					continue
				var set_name: String = PLATE_GROUPS.get(group, PLATE_SETS.get(mat.resource_name, "")) \
						if mat.resource_name in PLATE_SETS else ""
				if mat.resource_name in GIRDER_MATERIALS or (set_name and group in GIRDER_GROUPS) \
						or (mat.resource_name in BEAM_MATERIALS and group in BEAM_GROUPS and group not in PLATE_GROUPS):
					set_name = "girder"
				if set_name:
					var key := [mat, set_name]
					var bent: bool = set_name in ["deckplate", "wallplate"] \
							and bool(mi.mesh.surface_get_format(i) & Mesh.ARRAY_FORMAT_TEX_UV)
					key.append(bent)
					if not copies.has(key):
						copies[key] = _girder(mat, done.has(mat)) if set_name == "girder" \
								else _plate(mat, set_name, done.has(mat))
						if bent:                   # Curved floor or ceiling: ring_deck() of tools/blender/mapkit.py.
							copies[key].uv1_triplanar = false
							copies[key].uv1_scale = Vector3.ONE
					mi.mesh.surface_set_material(i, copies[key])
					continue
			if mat and mat.resource_name in BEAM_MATERIALS \
					and String(mi.name).trim_suffix("_" + mat.resource_name) in BEAM_GROUPS:
				if not beams.has(mat):
					beams[mat] = _beam(mat, done.has(mat))
				mi.mesh.surface_set_material(i, beams[mat])
			elif mat and not done.has(mat):
				done[mat] = true
				_dress(mat)
	return scene


func _dress(mat: StandardMaterial3D) -> void:
	if mat.resource_name in ["glass", "field"]:
		mat.albedo_color.a *= 0.35             # Lit panes in front of the black sky look milky otherwise.
	if mat.emission_enabled or mat.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED or mat.resource_name in FLAT:
		return
	var set_name := "grain"
	if mat.resource_name in PLATE:
		set_name = "plate"
	elif mat.resource_name in PANEL:
		set_name = "panel"
	elif mat.resource_name in ROCK:
		set_name = "rock"
	if steel_map and set_name == "grain":
		set_name = "copper" if mat.resource_name == "copper" else "hull"
	if steel_map and mat.resource_name in ["crate", "crate_frame"]:
		mat.albedo_color = CRATE if mat.resource_name == "crate" else CRATE_FRAME
		mat.metallic = PAINT_METALLIC if not open_map else OPEN_PAINT_METALLIC
		mat.roughness = PAINT_ROUGHNESS.hull
	if set_name == "copper":
		mat.albedo_color = COPPER
		mat.metallic = OPEN_COPPER_METALLIC if open_map else COPPER_METALLIC
	var c := mat.albedo_color.srgb_to_linear()
	if set_name == "hull" and mat.metallic >= METAL_PARTS:
		c = _steel_gray(c, mat.albedo_color)
	mat.albedo_color = Color(c.r / ALBEDO_MEAN, c.g / ALBEDO_MEAN, c.b / ALBEDO_MEAN).linear_to_srgb()
	_set_textures(mat, set_name)


## dressed: mat already went through _dress, so its color is already divided by ALBEDO_MEAN.
func _beam(mat: StandardMaterial3D, dressed: bool) -> StandardMaterial3D:
	var bare := mat.duplicate() as StandardMaterial3D
	if not dressed:
		_dress(bare)
	bare.resource_name = mat.resource_name + "_beam"
	bare.metallic = BEAM_METALLIC
	bare.roughness = 1.0                      # beam_r holds the final roughness.
	_set_textures(bare, "beam")
	return bare


## Copy of a material with one of the large-plate textures; dressed as in _beam.
func _plate(mat: StandardMaterial3D, set_name: String, dressed: bool) -> StandardMaterial3D:
	var plate := mat.duplicate() as StandardMaterial3D
	if not dressed:
		_dress(plate)
	plate.resource_name = "%s_%s" % [mat.resource_name, set_name]
	if set_name != "girder":
		plate.roughness = PAINT_ROUGHNESS[set_name]
		plate.metallic = OPEN_PAINT_METALLIC if open_map else PAINT_METALLIC
		var c := plate.albedo_color.srgb_to_linear()
		if not mat.resource_name.begins_with("room_"):
			c = _steel_gray(c, mat.albedo_color)
		var gain := OPEN_PAINT_GAIN if open_map else PAINT_GAIN
		plate.albedo_color = Color(c.r * gain, c.g * gain, c.b * gain).linear_to_srgb()
	_set_textures(plate, set_name)
	return plate


## Move a linear color toward steel if the painted color is a warm gray: red over green over blue, and little of it.
func _steel_gray(linear: Color, paint: Color) -> Color:
	if paint.s >= WARM_GRAY_SATURATION or paint.r < paint.g or paint.g < paint.b:
		return linear
	var y := linear.get_luminance()
	return linear.lerp(Color(y * STEEL_GRAY.r, y * STEEL_GRAY.g, y * STEEL_GRAY.b), STEEL_GRAY_SHARE)


func _cliff(mat: StandardMaterial3D, dressed: bool, meters: float) -> StandardMaterial3D:
	var rock := mat.duplicate() as StandardMaterial3D
	if not dressed:
		_dress(rock)
	rock.resource_name = mat.resource_name + "_cliff"
	var mean := ROCK_MEAN.srgb_to_linear()
	mean = Color(mean.r / ALBEDO_MEAN, mean.g / ALBEDO_MEAN, mean.b / ALBEDO_MEAN)
	rock.albedo_color = rock.albedo_color.srgb_to_linear().lerp(mean, CLIFF_EVEN).linear_to_srgb()
	_set_textures(rock, "cliff")
	rock.uv1_scale = Vector3.ONE / meters
	return rock


func _girder(mat: StandardMaterial3D, dressed: bool) -> StandardMaterial3D:
	var steel := _plate(mat, "girder", dressed)
	var tint := mat.albedo_color.srgb_to_linear()      # Still divided by ALBEDO_MEAN here only if dressed.
	if not dressed:
		tint = Color(tint.r / ALBEDO_MEAN, tint.g / ALBEDO_MEAN, tint.b / ALBEDO_MEAN)
	var bright := GIRDER_COLOR.srgb_to_linear()
	steel.albedo_color = Color(bright.r / ALBEDO_MEAN, bright.g / ALBEDO_MEAN, bright.b / ALBEDO_MEAN) \
			.lerp(tint, OPEN_GIRDER_TINT if open_map else GIRDER_TINT).linear_to_srgb()
	steel.metallic = OPEN_GIRDER_METALLIC if open_map else GIRDER_METALLIC
	steel.roughness = 1.0                      # girder_r holds the final roughness.
	return steel


func _set_textures(mat: StandardMaterial3D, set_name: String) -> void:
	mat.albedo_texture = _texture(set_name + "_a")
	mat.roughness_texture = _texture(set_name + "_r")
	mat.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
	mat.normal_enabled = true
	mat.normal_texture = _texture(set_name + "_n")
	mat.uv1_triplanar = true
	mat.uv1_world_triplanar = true
	mat.uv1_scale = Vector3.ONE / float(TEXTURE_METERS.get(set_name, 4.0))
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC


func _texture(file: String) -> Texture2D:
	var tex := load(TEXTURES + file + ".png") as Texture2D
	if tex == null:
		push_error("Map texture missing: %s%s.png (run tools/make_textures.py)" % [TEXTURES, file])
	return tex
