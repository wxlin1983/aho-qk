@tool
extends EditorScenePostImport
## Give character and weapon models their baked textures while Godot imports the .glb
## (import_script/path in the .glb.import file). Textures: <folder>/textures/<id>_{a,orm,n}.png from
## tools/blender/hardsurface.py; <id>_gibs.glb shares the textures of <id>.glb.
##
## Surfaces: "body" is fully baked. "team" is neutral worn paint that the game tints (character_model.gd); its bare
## metal comes from a detail layer masked by the wear channel, so chips stay steel under every player color.
## "team_glow" and "glow_<weapon>" are emissive and stay untextured.

const BARE_METAL := Color(0.42, 0.41, 0.39)


func _post_import(scene: Node) -> Object:
	# Dynamic objects take their light from the map's light probes; "static" ones would get flat ambient light.
	for mi: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
		mi.gi_mode = GeometryInstance3D.GI_MODE_DYNAMIC
	var file := get_source_file()
	var base := "%s/textures/%s_" % [file.get_base_dir(), file.get_file().get_basename().trim_suffix("_gibs")]
	if not ResourceLoader.exists(base + "a.png"):
		return scene
	var done := {}
	for mi: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
		for i in mi.mesh.get_surface_count():
			var mat := mi.mesh.surface_get_material(i) as StandardMaterial3D
			if mat and not done.has(mat):
				done[mat] = true
				_dress(mat, base)
	return scene


func _dress(mat: StandardMaterial3D, base: String) -> void:
	if "glow" in mat.resource_name:
		mat.emission_enabled = true
		return
	var orm: Texture2D = load(base + "orm.png")
	mat.albedo_color = Color.WHITE
	mat.albedo_texture = load(base + "a.png")
	mat.metallic = 1.0
	mat.metallic_texture = orm
	mat.metallic_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_BLUE
	mat.roughness = 1.0
	mat.roughness_texture = orm
	mat.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
	mat.normal_enabled = true
	mat.normal_texture = load(base + "n.png")
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	if mat.resource_name == "team":
		var img := Image.create(4, 4, false, Image.FORMAT_RGBA8)
		img.fill(BARE_METAL)
		mat.detail_enabled = true
		mat.detail_mask = orm
		mat.detail_albedo = ImageTexture.create_from_image(img)
		mat.detail_blend_mode = BaseMaterial3D.BLEND_MODE_MIX
