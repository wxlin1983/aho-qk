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
const TEXTURE_METERS := 4.0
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
## Readability markings (guide strips, signs, hazard stripes, lane paint) and plants stay flat.
const FLAT := ["sign_paint", "hazard", "hazard_dark", "paint_white", "paint_yellow", "paint_num", "orange_line",
		"leaf", "leaf_dark", "leaf_light", "stem", "stalk", "fruit"]


func _post_import(scene: Node) -> Object:
	var done := {}
	var beams := {}                            # Material -> its structural-steel copy.
	for mi: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
		for i in mi.mesh.get_surface_count():
			var mat := mi.mesh.surface_get_material(i) as StandardMaterial3D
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
	var c := mat.albedo_color.srgb_to_linear()
	mat.albedo_color = Color(c.r / ALBEDO_MEAN, c.g / ALBEDO_MEAN, c.b / ALBEDO_MEAN).linear_to_srgb()
	_set_textures(mat, set_name)


## dressed: mat already went through _dress, so its color is already divided by ALBEDO_MEAN.
func _beam(mat: StandardMaterial3D, dressed: bool) -> StandardMaterial3D:
	var steel := mat.duplicate() as StandardMaterial3D
	if not dressed:
		_dress(steel)
	steel.resource_name = mat.resource_name + "_beam"
	steel.metallic = BEAM_METALLIC
	steel.roughness = 1.0                      # beam_r holds the final roughness.
	_set_textures(steel, "beam")
	return steel


func _set_textures(mat: StandardMaterial3D, set_name: String) -> void:
	mat.albedo_texture = _texture(set_name + "_a")
	mat.roughness_texture = _texture(set_name + "_r")
	mat.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
	mat.normal_enabled = true
	mat.normal_texture = _texture(set_name + "_n")
	mat.uv1_triplanar = true
	mat.uv1_world_triplanar = true
	mat.uv1_scale = Vector3.ONE / TEXTURE_METERS
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC


func _texture(file: String) -> Texture2D:
	var tex := load(TEXTURES + file + ".png") as Texture2D
	if tex == null:
		push_error("Map texture missing: %s%s.png (run tools/make_textures.py)" % [TEXTURES, file])
	return tex
