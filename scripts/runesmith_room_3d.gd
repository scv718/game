extends "res://scripts/indoor_room_3d.gd"

## 룬 공방. 수정 주위의 금속 고리와 바닥 문양을 제단 한가운데에 맞춘다.
## 메시 원본: D:/game-art/laden-square-20261227/src/runesmith_hall.py


func _init() -> void:
	super()
	view = Vector3(-1.79, 3.58, 8.57)
	view_angle = Vector3(-14.91, -11.25, 0)
	view_fov = 31.5
	hall = preload("res://assets/production/runesmith_room/runesmith_hall.res")
	stations = {&"Keeper": Vector3(3.28, 0, -1.99)}
	board = [Vector3(-1.02, 2.44, 0.55), Vector3(0.75, 2.44, 0.55), Vector3(1.26, 0.2, 1.7), Vector3(-1.54, 0.2, 1.7)]
	board_reach = 5.8
	day_air = Color("909fcf")
	night_air = Color("606cb8")
	glows = [
		[&"Candle", Vector3(-3.6, 1.6, -1.2), Color("ffb866"), 1.3, 1.8, 3.2],
		[&"Altar", Vector3(-0.13, 1.8, 1.41), Color("aa7aff"), 1.65, 2.16, 4.6],
		[&"CounterLeft", Vector3(2.03, 2.35, -0.95), Color("ffd094"), 1.7, 2.3, 3.8],
		[&"CounterRight", Vector3(4.63, 2.35, -0.95), Color("ffd094"), 1.7, 2.3, 3.8],
		[&"PillarsLeft", Vector3(-3.4, 2.2, -2.9), Color("7cc8ff"), 1.4, 2.0, 4.2],
		[&"PillarsMiddle", Vector3(0.2, 2.2, -2.9), Color("9cb0ff"), 1.4, 2.0, 4.2],
	]
