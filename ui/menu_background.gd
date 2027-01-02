extends Control
## Main menu backdrop: a still of the dock (ui/menu_background.jpg) with the player's own character
## rendered live in front of it. The still avoids loading a map just to open the menu.
##
## The still and the character share the camera and sun below, so the character stands on the dock floor.
## After changing the camera, the sun or the dock, rerun tools/menu_background.gd.

const CharacterPreview := preload("res://ui/character_preview.gd")
const WeaponManagerScript := preload("res://weapons/weapon_manager.gd")
const STILL := "res://ui/menu_background.jpg"
const ASPECT := 16.0 / 9.0
const CAMERA_POS := Vector3(-14, 1.45, -4.6)
const CAMERA_TARGET := Vector3(-18.98, 5.03, 36.00)
const CAMERA_FOV := 42.0
const STAND := Vector3(-14.97, 0.0, -2.01)          # On the dock floor, right of the menu column.
const TURN := -0.45                                 # Yaw away from facing the camera, toward the menu.
const COLOR := Color(0.2, 0.5, 0.95)                # The blue of NetBody.COLORS.
const WEAPON := "rl"
const SHADE := Color(0.045, 0.055, 0.08)
const PAGE_SHADE := Color(0.11, 0.12, 0.15, 0.88)   # Setup pages: keeps unchecked boxes and field edges readable.

var character := ""
var _frame: Control                 # 16:9 area that covers the screen; keeps the still and the 3D view aligned.
var _view: SubViewport
var _figure: Node3D
var _figure_rect: TextureRect
var _home_shade: TextureRect
var _page_shade: ColorRect


func _init() -> void:
	name = "Background"
	mouse_filter = MOUSE_FILTER_IGNORE
	clip_contents = true
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_frame = Control.new()
	add_child(_frame)
	_picture(_frame, load(STILL))
	_view = SubViewport.new()
	_view.own_world_3d = true
	_view.transparent_bg = true
	_view.msaa_3d = Viewport.MSAA_4X
	add_child(_view)
	_build_view()
	_figure_rect = _picture(_frame, _view.get_texture())
	_home_shade = _picture(self, _side_gradient())
	_page_shade = ColorRect.new()
	_page_shade.color = PAGE_SHADE
	_page_shade.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(_page_shade)
	resized.connect(_fit)


func _ready() -> void:
	get_window().size_changed.connect(_fit)
	_fit()


## Home shows the character; setup pages dim the still and stop rendering 3D.
func show_page(home: bool, id: String) -> void:
	_home_shade.visible = home
	_page_shade.visible = not home
	_figure_rect.visible = home
	_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS if home else SubViewport.UPDATE_DISABLED
	if home and id != character:
		_set_character(id)
	if _figure:
		_figure.process_mode = PROCESS_MODE_INHERIT if home else PROCESS_MODE_DISABLED


func _set_character(id: String) -> void:
	if _figure:
		CharacterPreview.clear_overrides(_figure)
		_figure.queue_free()
	character = id
	_figure = CharacterModel.create_model(id, COLOR)
	_figure.name = "MenuCharacter"
	_view.add_child(_figure)
	_figure.position = STAND
	var to_camera := CAMERA_POS - STAND
	_figure.rotation.y = atan2(-to_camera.x, -to_camera.z) + TURN
	var ap: AnimationPlayer = _figure.find_children("*", "AnimationPlayer", true, false)[0]
	ap.play("idle")
	var weapon := WeaponManagerScript.make_model(WeaponDefs.LIST[WeaponDefs.index_of(WEAPON)])
	Fx.mark_figure(weapon)
	CharacterModel.pose_preview(_figure, WEAPON)
	_figure.find_child("WeaponMount", true, false).add_child(weapon)


## Sun and ambient follow maps/dock2.tscn; the added lamps only shape the character.
func _build_view() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color.BLACK
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.5, 0.52, 0.55)
	env.ambient_light_energy = 0.8
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	# Never drawn: metal and visors need surroundings to reflect.
	var sky := ProceduralSkyMaterial.new()
	sky.sky_top_color = Color(0.62, 0.68, 0.78)
	sky.sky_horizon_color = Color(0.95, 0.72, 0.5)
	sky.ground_horizon_color = Color(0.4, 0.38, 0.38)
	sky.ground_bottom_color = Color(0.12, 0.12, 0.14)
	env.sky = Sky.new()
	env.sky.sky_material = sky
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	var we := WorldEnvironment.new()
	we.environment = env
	_view.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.basis = Basis(Vector3(0.8634, 0, -0.5046), Vector3(-0.2273, 0.8928, -0.3889), Vector3(0.4505, 0.4505, 0.7708))
	sun.light_color = Color(1, 0.93, 0.85)
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.directional_shadow_max_distance = 10.0
	_view.add_child(sun)
	var rim := OmniLight3D.new()
	rim.position = STAND + Vector3(-1.57, 2.2, 1.63)
	rim.light_color = Color(1.0, 0.62, 0.35)
	rim.light_energy = 2.5
	rim.omni_range = 5.0
	_view.add_child(rim)
	# Hall lamps on the camera side; the sun is mostly behind the character.
	var key := OmniLight3D.new()
	key.position = STAND + Vector3(1.36, 2.6, -2.42)
	key.light_color = Color(0.85, 0.92, 1.0)
	key.light_energy = 2.5
	key.omni_range = 7.0
	_view.add_child(key)
	var cam := Camera3D.new()
	cam.fov = CAMERA_FOV
	cam.look_at_from_position(CAMERA_POS, CAMERA_TARGET)
	_view.add_child(cam)
	_view.add_child(_ground_shadow())


## The still cannot receive a real shadow, so a soft dark disc grounds the feet.
func _ground_shadow() -> MeshInstance3D:
	var g := Gradient.new()
	g.colors = PackedColorArray([Color(0, 0, 0, 0.75), Color(0, 0, 0, 0)])
	var tex := GradientTexture2D.new()
	tex.gradient = g
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.0, 0.5)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_texture = tex
	var plane := PlaneMesh.new()
	plane.size = Vector2(1.7, 1.7)
	var mi := MeshInstance3D.new()
	mi.mesh = plane
	mi.material_override = mat
	mi.position = STAND + Vector3(0, 0.01, 0)
	return mi


## Cover the screen with a 16:9 frame, and render the 3D view at physical pixels instead of UI units.
func _fit() -> void:
	if not is_inside_tree():
		return
	var w := maxf(size.x, size.y * ASPECT)
	_frame.size = Vector2(w, w / ASPECT)
	_frame.position = (size - _frame.size) / 2.0
	var pixels := _frame.size * get_viewport().get_screen_transform().get_scale()
	_view.size = Vector2i(pixels.round()).max(Vector2i(2, 2))


func _picture(parent: Control, tex: Texture2D) -> TextureRect:
	var r := TextureRect.new()
	r.texture = tex
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_SCALE
	r.mouse_filter = MOUSE_FILTER_IGNORE
	r.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	parent.add_child(r)
	return r


## Dark behind the menu column, clear over the character.
func _side_gradient() -> GradientTexture2D:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.32, 0.6])
	g.colors = PackedColorArray([Color(SHADE, 0.9), Color(SHADE, 0.75), Color(SHADE, 0.0)])
	var tex := GradientTexture2D.new()
	tex.gradient = g
	tex.width = 512
	tex.height = 1
	return tex


func _exit_tree() -> void:
	if _figure:
		CharacterPreview.clear_overrides(_figure)
