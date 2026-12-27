extends "res://scripts/market_room_3d.gd"

## 훈련장 마당(2026-12-23). 시장처럼 야외이고, 흰 선 안에 부대가 선다(squad_yard.gd).
## 메시 원본: D:/game-art/shop-rooms-20261223/src/rooms.py (build.sh yard)

## 부대가 설 자리의 가운데. rooms.py의 SQUADS와 같다.
const SQUADS := [Vector3(-7.0, 0, -2.6), Vector3(-2.7, 0, -2.6), Vector3(1.6, 0, -2.6), Vector3(-4.9, 0, 3.4), Vector3(-0.5, 0, 3.4)]
const HALF := Vector2(1.95, 1.05)   # 흰 선의 반폭과 반깊이
const MIDDLE := Vector3(-2.7, 0.0, 0.4)
const SPAN := 13.6   # 다섯 자리의 폭과 여백
const FACING := Vector3(-28.0, 3.0, 0.0)


var _selection: MeshInstance3D


func _init() -> void:
	hall = preload("res://assets/production/yard_room/yard_hall.res")
	stations = {}
	board = []
	view = Vector3(0.7, 10.4, 17.0)
	view_angle = FACING
	view_fov = 33.0


func _ready() -> void:
	super()
	(get_node("Camera") as Camera3D).far = 70.0


func _lighting() -> void:
	super()
	_sun.directional_shadow_max_distance = 48.0
	for lamp in _lamps:
		lamp.free()
	_hearth = _glow(&"Campfire", Vector3(4.4, 1.1, 4.1), Color("ff9040"), 1.0, 6.5)
	_lamps = [
		_hearth,
		_glow(&"BrazierLeft", Vector3(-10.4, 1.9, -5.1), Color("ff9a48"), 1.0, 6.5),
		_glow(&"BrazierMiddle", Vector3(4.7, 1.9, 0.5), Color("ff9a48"), 1.0, 6.0),
		_glow(&"Gate", Vector3(2.85, 2.6, -10.0), Color("ffb867"), 1.0, 6.0),
	]
	_fill.position = Vector3(-2.5, 4.5, 4.5)
	_fill.omni_range = 13.0


## 선택선은 마당에 놓아 병사와 부대장 뒤로 가려지게 한다.
func mark_slot(index: int, color: Color) -> void:
	if index < 0 or index >= SQUADS.size():
		if _selection != null:
			_selection.hide()
		return
	if _selection == null:
		var ink := GradientTexture2D.new()
		ink.width = 256
		ink.height = 128
		ink.fill = GradientTexture2D.FILL_SQUARE
		ink.fill_from = Vector2(0.5, 0.5)
		ink.fill_to = Vector2.ONE
		ink.gradient = Gradient.new()
		ink.gradient.offsets = PackedFloat32Array([0, 0.86, 0.90, 0.931, 0.945, 0.98, 0.988, 1])
		ink.gradient.colors = PackedColorArray([
			Color(color, 0.14), Color(color, 0.24), Color("905228aa"), Color("693514bf"),
			color, color, Color("8f4f22dc"), Color(color, 0.0)
		])
		var paint := StandardMaterial3D.new()
		paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		paint.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		paint.albedo_texture = ink
		var quad := QuadMesh.new()
		quad.size = HALF * 2.06
		quad.orientation = PlaneMesh.FACE_Y
		quad.material = paint
		_selection = MeshInstance3D.new()
		_selection.name = &"SquadMark"
		_selection.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_selection.mesh = quad
		add_child(_selection)
	_selection.position = SQUADS[index] + Vector3.UP * 0.008
	_selection.show()
