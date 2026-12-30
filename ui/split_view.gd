extends Node
## Two local seats on a host or joining client: 1P left, 2P right when rules.split=true.
##
## Rendering arrangement:
##   Two SubViewports share the game's World3D and follow separate players; disable root 3D,
##   then display their textures in left/right TextureRects.
##   Player cameras remain for aiming; follow cameras copy their views using interpolated body positions each frame.
##   Reparent each player's HUD/GameHud and NetHud into that player's SubViewport.
##
## Visibility isolation:
##   First-person weapons follow their own camera on VIEW_LAYER, hidden from the other camera.
##   Character models use BODY_LAYER, hidden from their owner but visible to the other player.
##
## The menu scales canvas_items from 1600x900; use logical size_2d_override for HUDs,
## and actual window pixels for sharp 3D while preserving normal HUD size.

const VIEW_LAYER := 11             # 1P view weapon uses layer 11, 2P layer 12.
const BODY_LAYER := 13             # 1P body uses layer 13, 2P layer 14.
const DIVIDER := 4.0               # Divider width in logical pixels.

var game: Node
var players: Array = []
var _vps: Array[SubViewport] = []
var _cams: Array[Camera3D] = []
var _rects: Array[TextureRect] = []
var _divider: ColorRect
var _root_audio := true


## Create viewports in player order, 1P then 2P.
func setup(list: Array) -> void:
	players = list
	var root := get_tree().root
	var layer := CanvasLayer.new()
	layer.layer = -10                  # Draw below HUDs and menus.
	add_child(layer)
	for i in list.size():
		var p: Node = list[i]
		var vp := SubViewport.new()
		vp.name = "View%d" % (i + 1)
		vp.world_3d = root.world_3d
		vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		vp.audio_listener_enable_3d = true          # Both cameras listen to positional audio.
		vp.msaa_3d = root.msaa_3d
		vp.screen_space_aa = root.screen_space_aa
		vp.use_debanding = root.use_debanding
		vp.positional_shadow_atlas_size = root.positional_shadow_atlas_size
		vp.positional_shadow_atlas_16_bits = root.positional_shadow_atlas_16_bits
		vp.size_2d_override_stretch = true
		add_child(vp)
		var cam := Camera3D.new()
		cam.name = "Camera"
		cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF   # Set positions explicitly each render frame.
		cam.near = p.camera.near
		cam.far = p.camera.far
		cam.cull_mask = _mask_for(i)
		vp.add_child(cam)
		cam.current = true
		# Move this player's HUD into its viewport.
		p.get_node("HUD").reparent(vp, false)
		vp.add_child(game.make_hud(game.id_of(p)))
		p.get_node("Weapons").attach_viewmodel(cam, 1 << (VIEW_LAYER + i - 1))
		p.get_node("Net").ensure_model(1 << (BODY_LAYER + i - 1))
		var rect := TextureRect.new()
		rect.texture = vp.get_texture()
		rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		rect.stretch_mode = TextureRect.STRETCH_SCALE
		rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		layer.add_child(rect)
		_vps.append(vp)
		_cams.append(cam)
		_rects.append(rect)
	_divider = ColorRect.new()
	_divider.color = Color(0.04, 0.045, 0.06)
	_divider.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(_divider)
	root.disable_3d = true             # Disable root 3D to avoid an extra full-window render.
	_root_audio = root.audio_listener_enable_3d
	root.audio_listener_enable_3d = false              # Use both viewport cameras as audio listeners.
	root.size_changed.connect(_layout)
	_layout()
	_follow()
	Log.info("net", "Split screen enabled: players=%s" % ", ".join(list.map(func(p): return "%s (%s)" % [p.display_name,
			"keyboard/mouse" if p.pad_device == -2 else ("any gamepad" if p.pad_device == -1 else "gamepad %d" % p.pad_device)])))


func _exit_tree() -> void:
	var root := get_tree().root
	root.disable_3d = false
	root.audio_listener_enable_3d = _root_audio
	if root.size_changed.is_connected(_layout):
		root.size_changed.disconnect(_layout)


## Show every layer except the other player's view weapon and this player's own body.
func _mask_for(i: int) -> int:
	var mask := (1 << 20) - 1
	for k in players.size():
		if k != i:
			mask &= ~(1 << (VIEW_LAYER + k - 1))
	mask &= ~(1 << (BODY_LAYER + i - 1))
	return mask


## On resize, split the physical window pixels evenly between SubViewports.
func _layout() -> void:
	var root := get_tree().root
	var vis := root.get_visible_rect().size                 # Logical canvas_items dimensions.
	var px := Vector2(root.size)                            # Physical pixels.
	var scale := Vector2(px.x / vis.x, px.y / vis.y) if vis.x > 0.0 and vis.y > 0.0 else Vector2.ONE
	var n := _vps.size()
	# Preserve the physical divider and render-target sizes when only the interface is enlarged.
	var divider := DIVIDER / root.content_scale_factor
	var w := (vis.x - divider * (n - 1)) / n
	for i in n:
		_rects[i].position = Vector2(i * (w + divider), 0)
		_rects[i].size = Vector2(w, vis.y)
		_vps[i].size = Vector2i(maxi(roundi(w * scale.x), 16), maxi(roundi(vis.y * scale.y), 16))
		_vps[i].size_2d_override = Vector2i(roundi(w), roundi(vis.y))
	_divider.position = Vector2(w, 0)
	_divider.size = Vector2(divider, vis.y)


func _process(_delta: float) -> void:
	_follow()


## Follow interpolated body position plus Head/Camera rotations, independent of render/physics rate alignment.
func _follow() -> void:
	for vp in _vps:
		vp.scaling_3d_scale = get_tree().root.scaling_3d_scale         # The resolution can change in the pause menu.
	for i in _cams.size():
		var p: Node = players[i]
		if not is_instance_valid(p):
			continue
		_cams[i].global_transform = p.get_global_transform_interpolated() * p.head.transform * p.camera.transform
		_cams[i].fov = p.camera.fov
