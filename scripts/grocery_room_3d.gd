extends "res://scripts/indoor_room_3d.gd"

## 식료품점(2026-12-23). 들어가면 바로 오른쪽에 거래 판이 펴지므로 점원이 화면 왼쪽 가운데에 선다.
## 메시 원본: D:/game-art/shop-rooms-20261223/src/rooms.py (build.sh grocery)


func _init() -> void:
	super()
	hall = preload("res://assets/production/grocery_room/grocery_hall.res")
	stations = {&"Keeper": Vector3(-0.25, 0, -2.8)}
	board = []
	day_air = Color("ccc8cc")
	glows = [
		[&"LampFar", Vector3(-4.1, 2.3, -1.5), Color("ffcf90"), 1.4, 2.3, 4.0],
		[&"LampLeft", Vector3(-1.75, 2.4, -1.4), Color("ffcf90"), 1.5, 2.4, 3.8],
		[&"LampRight", Vector3(1.25, 2.4, -1.4), Color("ffcf90"), 1.5, 2.4, 3.8],
		[&"ShelfRight", Vector3(3.8, 2.6, -2.2), Color("ffd9a0"), 1.4, 2.2, 4.0],
	]
