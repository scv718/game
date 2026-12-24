extends "res://scripts/indoor_room_3d.gd"

## 룬 공방(2026-12-23). 가운데 룬 제단이 작업대다.
## 메시 원본: D:/game-art/shop-rooms-20261223/src/rooms.py (build.sh runesmith)


func _init() -> void:
	super()
	hall = preload("res://assets/production/runesmith_room/runesmith_hall.res")
	stations = {&"Keeper": Vector3(3.6, 0, -2.75)}
	board = [Vector3(-0.8, 2.3, 0.55), Vector3(1.0, 2.3, 0.55), Vector3(1.5, 0.2, 1.7), Vector3(-1.3, 0.2, 1.7)]
	board_reach = 5.8
	day_air = Color("a4b2e4")
	night_air = Color("7080cc")
	glows = [
		[&"Candle", Vector3(-3.6, 1.6, -1.2), Color("ffb866"), 1.3, 1.8, 3.2],
		[&"Altar", Vector3(0.1, 1.9, 1.3), Color("b98cff"), 2.2, 2.8, 4.6],
		[&"CounterLeft", Vector3(2.35, 2.45, -1.7), Color("ffd094"), 1.7, 2.3, 3.8],
		[&"CounterRight", Vector3(4.95, 2.45, -1.7), Color("ffd094"), 1.7, 2.3, 3.8],
		[&"PillarsLeft", Vector3(-3.4, 2.2, -2.9), Color("7cc8ff"), 1.4, 2.0, 4.2],
		[&"PillarsMiddle", Vector3(0.2, 2.2, -2.9), Color("9cb0ff"), 1.4, 2.0, 4.2],
	]
