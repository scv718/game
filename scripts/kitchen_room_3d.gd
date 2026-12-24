extends "res://scripts/indoor_room_3d.gd"

## 주방(2026-12-23). 들어가면 바로 오른쪽에 요리 판이 펴지므로 솥과 점원을 왼쪽에 모았다.
## 메시 원본: D:/game-art/shop-rooms-20261223/src/rooms.py (build.sh kitchen)


func _init() -> void:
	super()
	hall = preload("res://assets/production/kitchen_room/kitchen_hall.res")
	stations = {&"Keeper": Vector3(1.75, 0, -2.6)}
	board = [Vector3(-1.85, 1.6, 0.75), Vector3(-0.25, 1.6, 0.75), Vector3(-0.1, 0, 1.6), Vector3(-2.0, 0, 1.6)]
	day_air = Color("c8c0cc")
	glows = [
		[&"Oven", Vector3(-3.7, 1.2, -1.9), Color("ff8f40"), 2.6, 2.9, 5.0],
		[&"Stew", Vector3(-1.05, 0.7, 1.8), Color("ff9040"), 1.5, 1.8, 3.0],
		[&"CounterLeft", Vector3(0.75, 2.45, -1.6), Color("ffcf90"), 1.6, 2.4, 3.8],
		[&"CounterRight", Vector3(2.85, 2.45, -1.6), Color("ffcf90"), 1.6, 2.4, 3.8],
		[&"Shelf", Vector3(-0.3, 2.7, -2.6), Color("ffd9a0"), 1.2, 2.0, 3.4],
	]
