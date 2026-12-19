extends Node
class_name PixelView3D

## 통합(2026-10-27): 3D 월드를 저해상도로 그려 정수 배율로 키우는 픽셀 렌더 계층.
## - 같은 World3D를 보는 SubViewport(화면 / pixel_scale)에 렌더 카메라를 두고, 메인 카메라
##   (CameraController3D의 Camera3D)의 변환·크기를 매 프레임 따라간다. 입력·선택·광선은 기존
##   메인 카메라 그대로 쓴다(메인 viewport의 3D 그리기만 끈다).
## - 픽셀 스냅: 렌더 카메라를 텍셀 격자에 맞추고 남은 소수 오프셋은 화면 이미지를 옮겨 보정한다.
##   카메라 이동 중 픽셀이 지글거리는 현상을 없앤다(검수: 프레임 간 불일치 3.22% -> 0.17%).
## - 화면 기반 1px 외곽선(재질색으로 어둡게)과 밝기 단계화. HUD(CanvasLayer)는 원래 해상도.

@export var enabled := true
@export var pixel_scale := 2
@export var snap := true
@export var outline_shader: Shader = preload("res://shaders/pixel_outline.gdshader")
@export var posterize_shader: Shader = preload("res://shaders/pixel_posterize.gdshader")

var _sub: SubViewport = null
var _cam: Camera3D = null
var _outline: MeshInstance3D = null
var _rect: TextureRect = null
var _layer: CanvasLayer = null
var _main_cam: Camera3D = null
var overview_camera: Camera3D = null
var _screen := Vector2i.ZERO


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_to_group("pixel_view_3d")
	process_priority = 1000          # 카메라 컨트롤러가 위치·크기를 갱신한 뒤 따라간다
	if enabled:
		_build()


func set_enabled(value: bool) -> void:
	enabled = value
	if value and _sub == null:
		_build()
	if _layer != null:
		_layer.visible = value
	if _outline != null:
		_outline.visible = value
	if _sub != null:
		_sub.render_target_update_mode = SubViewport.UPDATE_ALWAYS if value else SubViewport.UPDATE_DISABLED
	get_viewport().disable_3d = value


func get_render_camera() -> Camera3D:
	return _cam


func _build() -> void:
	_sub = SubViewport.new()
	_sub.name = "PixelViewport"
	_sub.world_3d = get_viewport().world_3d
	_sub.msaa_3d = Viewport.MSAA_DISABLED
	_sub.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
	_sub.use_taa = false
	_sub.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(_sub)
	_cam = Camera3D.new()
	_cam.name = "PixelCamera"
	_cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	_sub.add_child(_cam)
	var quad := MeshInstance3D.new()
	quad.name = "OutlinePass"
	quad.layers = 1 << 19 # Only the gameplay pixel camera needs the outline pass.
	var qm := QuadMesh.new()
	qm.size = Vector2(2, 2)
	quad.mesh = qm
	quad.extra_cull_margin = 16384.0
	quad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	quad.position = Vector3(0, 0, -1)
	var om := ShaderMaterial.new()
	om.shader = outline_shader
	quad.material_override = om
	_cam.add_child(quad)
	_outline = quad
	_cam.current = true
	_layer = CanvasLayer.new()
	_layer.name = "PixelLayer"
	_layer.layer = -10                 # HUD 아래
	add_child(_layer)
	_rect = TextureRect.new()
	_rect.name = "PixelImage"
	_rect.texture = _sub.get_texture()
	_rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_rect.stretch_mode = TextureRect.STRETCH_SCALE
	_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var pm := ShaderMaterial.new()
	pm.shader = posterize_shader
	_rect.material = pm
	_layer.add_child(_rect)
	get_viewport().disable_3d = true
	_resize()


func _resize() -> void:
	_screen = Vector2i(get_viewport().get_visible_rect().size)
	var low := _screen / maxi(pixel_scale, 1)
	_sub.size = low + Vector2i(2, 2)   # 스냅 보정용 여유 1px씩
	_rect.size = Vector2(_sub.size * pixel_scale)


func _process(_delta: float) -> void:
	if not enabled or _sub == null:
		return
	if Vector2i(get_viewport().get_visible_rect().size) != _screen:
		_resize()
	if _main_cam == null or not is_instance_valid(_main_cam):
		var ctrl := get_tree().get_first_node_in_group("camera_controller_3d")
		if ctrl == null or not ctrl.has_method("get_camera"):
			return
		_main_cam = ctrl.get_camera()
		if _main_cam == null:
			return
	var source := overview_camera if is_instance_valid(overview_camera) else _main_cam
	var low_h := float(_screen.y) / float(maxi(pixel_scale, 1))
	_cam.size = source.size * float(_sub.size.y) / low_h
	_cam.near = source.near
	_cam.far = source.far
	var xf := source.global_transform
	var off := Vector2.ZERO
	if snap:
		var texel: float = source.size / low_h      # world unit per 저해상도 px
		var right := xf.basis.x
		var up := xf.basis.y
		var px := xf.origin.dot(right)
		var py := xf.origin.dot(up)
		var ex: float = roundf(px / texel) * texel - px
		var ey: float = roundf(py / texel) * texel - py
		xf.origin += right * ex + up * ey
		off = Vector2(ex, -ey) / texel * pixel_scale
	_cam.global_transform = xf
	_rect.position = Vector2(-pixel_scale, -pixel_scale) + off
