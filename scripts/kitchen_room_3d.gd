extends "res://scripts/indoor_room_3d.gd"

## 주방. 양쪽 요리 메뉴 사이에 화덕, 솥, 조리대를 둔다.
## 메시 원본: D:/game-art/laden-square-20261227/src/kitchen_hall.py


func _init() -> void:
	super()
	view = Vector3(-3.65, 3.32, 7.29)
	view_angle = Vector3(-14.22, -25.4, 0)
	view_fov = 32.8
	hall = preload("res://assets/production/kitchen_room/kitchen_hall.res")
	stations = {&"Keeper": Vector3(1.54, 0, -1.83)}
	board = [Vector3(-1.85, 1.6, 0.75), Vector3(-0.25, 1.6, 0.75), Vector3(-0.1, 0, 1.6), Vector3(-2.0, 0, 1.6)]
	day_air = Color("b8b4c9")
	glows = [
		[&"Oven", Vector3(-0.49, 1.2, -2.36), Color("ff8f40"), 2.6, 2.9, 5.0],
		[&"Stew", Vector3(-1.05, 0.7, 1.8), Color("ff9040"), 1.5, 1.8, 3.0],
		[&"CounterLeft", Vector3(0.38, 2.31, -0.79), Color("ffcf90"), 1.6, 2.4, 3.8],
		[&"CounterRight", Vector3(2.68, 2.31, -0.79), Color("ffcf90"), 1.6, 2.4, 3.8],
		[&"Shelf", Vector3(-3.5, 2.7, -2.6), Color("ffd9a0"), 1.2, 2.0, 3.4],
	]
