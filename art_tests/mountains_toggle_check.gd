extends SceneTree

## 산맥(Mountains3D)을 켠 화면과 끈 화면을 같은 카메라로 찍어 비교한다. 검수용, 커밋하지 않음.
## 보이기만 끈다(충돌·길찾기는 그대로).

const OUT := "D:/game-art/mountains_check/final_"
# [이름, 중심, 반폭]
const VIEWS := [
	["west_gate", Vector3(-100, 0, 0), Vector2(45, 26)],
	["village", Vector3(-30, 0, -20), Vector2(80, 46)],
	["north", Vector3(0, 0, -110), Vector2(70, 40)],
]

var _main: Node
var _f := 0
var _wait := 0
var _i := 0


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(OUT)
	DisplayServer.window_set_size(Vector2i(1600, 900))
	root.size = Vector2i(1600, 900)


func _process(_d: float) -> bool:
	_f += 1
	if _f < _wait:
		return false
	if _main == null:
		root.get_node("GameTime").set_auto_advance(false)
		root.get_node("ThreatSystem").set_auto_grow(false)
		_main = (load("res://scenes/main_3d.tscn") as PackedScene).instantiate()
		root.add_child(_main)
		current_scene = _main
		_wait = _f + 60
		return false
	# 짝수 단계: 산 켜고 카메라 이동, 홀수 단계: 산 켠 화면 찍고 끄기, 그다음 끈 화면 찍기
	var step := _i % 3
	var v: Array = VIEWS[_i / 3] if _i / 3 < VIEWS.size() else []
	if v.is_empty():
		quit(0)
		return true
	var mountains := _main.get_node_or_null("World3D/WorldContent3D/Mountains3D") as Node3D
	if mountains == null:
		mountains = Node3D.new()
	match step:
		0:
			mountains.visible = true
			_main.get_node("CameraController3D").focus_area(v[1], v[2])
			_wait = _f + 120
		1:
			_shot(v[0] + "_on")
			mountains.visible = false
			_wait = _f + 30
		2:
			_shot(v[0] + "_off")
			_wait = _f + 1
	_i += 1
	return false


func _shot(name: String) -> void:
	root.get_viewport().get_texture().get_image().save_png(OUT + name + ".png")
	print("SHOT ", name)
