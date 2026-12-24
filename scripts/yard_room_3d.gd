extends "res://scripts/market_room_3d.gd"

## 훈련장 마당(2026-12-23). 시장처럼 야외이고, 흰 선 안에 부대가 선다(squad_yard.gd).
## 메시 원본: D:/game-art/shop-rooms-20261223/src/rooms.py (build.sh yard)

## 부대가 설 자리의 가운데. rooms.py의 SQUADS와 같다.
const SQUADS := [Vector3(-7.0, 0, -2.6), Vector3(-2.7, 0, -2.6), Vector3(1.6, 0, -2.6), Vector3(-4.9, 0, 3.4), Vector3(-0.5, 0, 3.4)]
const MIDDLE := Vector3(-2.7, 0.0, 0.4)
const SPAN := 13.6   # 다섯 자리의 폭과 여백
const FACING := Vector3(-28.0, 3.0, 0.0)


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
