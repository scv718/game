extends "res://scripts/indoor_room_3d.gd"

## 연금술 길드. 조합용 증류기와 길드 상점을 앞뒤로 분리한다.
## 메시 원본: D:/game-art/laden-square-20261227/src/alchemy_hall.py


func _init() -> void:
	super()
	view = Vector3(-1.65, 3.39, 8.52)
	view_angle = Vector3(-13.1, -10.3, 0)
	view_fov = 33.0
	hall = preload("res://assets/production/alchemy_room/alchemy_hall.res")
	stations = {&"Keeper": Vector3(3.28, 0, -1.99)}
	board = [Vector3(-1.12, 2.95, 0.6), Vector3(1.26, 2.95, 0.6), Vector3(1.24, 0, 0.9), Vector3(-1.12, 0, 1.2)]
	board_reach = 7.2
	day_air = Color("9babbf")
	night_air = Color("58749a")
	glows = [
		[&"CauldronFire", Vector3(-3.31, 0.7, 1.35), Color("ff8a3a"), 1.6, 1.9, 3.4],
		[&"Brew", Vector3(-0.27, 1.16, 1.75), Color("61eab7"), 0.94, 1.32, 3.8],
		[&"CounterLeft", Vector3(2.03, 2.35, -0.95), Color("ffc478"), 1.5, 2.3, 3.8],
		[&"CounterRight", Vector3(4.63, 2.35, -0.95), Color("ffc478"), 1.5, 2.3, 3.8],
		[&"Shelf", Vector3(-0.3, 2.7, -2.7), Color("ffd9a0"), 1.6, 2.2, 3.8],
		[&"Bench", Vector3(-4.3, 2.0, -2.2), Color("ffc478"), 1.6, 2.4, 3.6],
	]
