extends "res://scripts/indoor_room_3d.gd"

## 식료품점. 진열대 양편에 빵과 향신료를 배치하고 거래판 사이로 점원을 보여 준다.
## 메시 원본: D:/game-art/laden-square-20261227/src/grocery_hall.py


func _init() -> void:
	super()
	view = Vector3(-1.25, 3.25, 7.06)
	view_angle = Vector3(-14.9, -6.2, 0)
	view_fov = 31.5
	hall = preload("res://assets/production/grocery_room/grocery_hall.res")
	stations = {&"Keeper": Vector3(-0.25, 0, -2.14)}
	board = []
	day_air = Color("b9bccc")
	glows = [
		[&"LampFar", Vector3(-4.1, 2.3, -1.5), Color("ffcf90"), 1.4, 2.3, 4.0],
		[&"LampLeft", Vector3(-1.75, 2.34, -1.1), Color("ffcf90"), 1.5, 2.4, 3.8],
		[&"LampRight", Vector3(1.25, 2.34, -1.1), Color("ffcf90"), 1.5, 2.4, 3.8],
		[&"ShelfRight", Vector3(3.8, 2.6, -2.2), Color("ffd9a0"), 1.4, 2.2, 4.0],
	]
