extends "res://scripts/indoor_room_3d.gd"

## 연금술 길드(2026-12-23). 가운데 대형 플라스크가 작업대다.
## 메시 원본: D:/game-art/shop-rooms-20261223/src/rooms.py (build.sh alchemy)


func _init() -> void:
	super()
	hall = preload("res://assets/production/alchemy_room/alchemy_hall.res")
	stations = {&"Keeper": Vector3(3.6, 0, -2.75)}
	board = [Vector3(-0.75, 2.95, 0.6), Vector3(1.55, 2.95, 0.6), Vector3(1.55, 0, 0.9), Vector3(-0.75, 0, 1.2)]
	board_reach = 7.2
	day_air = Color("a9bfb8")
	night_air = Color("6d86a8")
	glows = [
		[&"CauldronFire", Vector3(-3.6, 0.7, 1.35), Color("ff8a3a"), 1.6, 1.9, 3.4],
		[&"Brew", Vector3(0.1, 1.4, 1.75), Color("8aff5c"), 1.7, 2.3, 3.8],
		[&"CounterLeft", Vector3(2.35, 2.35, -1.7), Color("ffc478"), 1.5, 2.3, 3.8],
		[&"CounterRight", Vector3(4.95, 2.35, -1.7), Color("ffc478"), 1.5, 2.3, 3.8],
		[&"Shelf", Vector3(-0.3, 2.7, -2.7), Color("ffd9a0"), 1.6, 2.2, 3.8],
		[&"Bench", Vector3(-4.3, 2.0, -2.2), Color("ffc478"), 1.6, 2.4, 3.6],
	]
