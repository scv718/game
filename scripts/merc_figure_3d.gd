extends SubViewportContainer

## 장부에 세우는 용병의 3D 전신. 필드와 같은 무기와 대기 동작을 쓰고, 빛은 주점 손님과 같다.
const Yard := preload("res://scripts/squad_yard.gd")
const LINE := 0.4   # 필드 외곽선은 작은 화면용이라 크게 보면 스티커 같다
const TURN := 0.38   # 무기나 방패가 얼굴 바깥으로 나가는 쪽으로 튼다
const WIDE := 1.13   # 장부 그림 칸의 가로세로 비
const ROOM := Vector2(1.1, 1.42)   # 몸 키의 몇 배까지 담을지: 맨몸, 무기가 길 때

var key := ""
var model: MercModel3D
var _camera := Camera3D.new()


func _init() -> void:
	name = "Figure3D"
	stretch = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	size_flags_vertical = Control.SIZE_EXPAND_FILL


## 트리에 넣은 뒤 부른다. 3D 모델이 없는 외형이면 false.
func setup(look: String, sword: String) -> bool:
	key = look + "/" + sword
	var view := SubViewport.new()
	view.own_world_3d = true
	view.transparent_bg = true
	view.msaa_3d = Viewport.MSAA_4X
	view.gui_disable_input = true
	add_child(view)
	var air := WorldEnvironment.new()   # 주점 방과 같은 색조라야 같은 셰이더가 같은 색을 낸다
	air.environment = Environment.new()
	air.environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	air.environment.tonemap_white = 5.4
	view.add_child(air)
	var place := Node3D.new()
	view.add_child(place)
	model = MercModel3D.attach(place, null, look, sword)
	if model == null:
		return false
	place.rotation.y = PI + (TURN if model.left_handed() else -TURN)
	model.show_close(LINE)
	var spot := Yard.spot()
	spot.scale = Vector3.ONE * MercModel3D.HEIGHT * 0.62
	view.add_child(spot)
	# 필드 카메라처럼 내려다본다. 모델이 그만큼 뒤로 젖혀 있어 화면에서는 바로 선다.
	_camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	_camera.rotation.x = -MercModel3D.TILT
	view.add_child(_camera)
	_camera.make_current()
	# 발밑부터 머리나 무기 끝까지 담는다.
	var tall := MercModel3D.HEIGHT
	var up := _camera.basis.y
	var reach := model.weapon_reach(_camera.basis.x, up)
	_camera.size = clampf(maxf(reach.y, reach.x * 2.0 / WIDE) * 1.08, tall * ROOM.x, tall * ROOM.y)
	_camera.position = up * (_camera.size * 0.5 - tall * 0.05) + _camera.basis.z * tall * 3.0
	return true


func _process(delta: float) -> void:
	model.update(0.0, delta)
