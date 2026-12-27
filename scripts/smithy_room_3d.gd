extends "res://scripts/indoor_room_3d.gd"

## 대장간. 화덕, 모루, 점원을 따라 세 깊이로 배치한다.
## 메시 원본: D:/game-art/laden-square-20261227/src/smithy_hall.py


func _init() -> void:
	super()
	view = Vector3(-2.07, 3.33, 8.12)
	view_angle = Vector3(-14.1, -12.3, 0)
	view_fov = 32.8
	hall = preload("res://assets/production/smithy_room/smithy_hall.res")
	stations = {&"Keeper": Vector3(3.22, 0, -1.95)}
	# 작업대를 감싸는 칸(왼쪽 위부터 시계 방향).
	board = [Vector3(-1.29, 1.41, 0.84), Vector3(1.09, 1.41, 0.84), Vector3(0.58, 0, 1.29), Vector3(-0.67, 0, 1.29)]
	glows = [
		[&"Forge", Vector3(-3.4, 1.65, -1.55), Color("ff8333"), 2.77, 2.91, 6.4],
		[&"HotIron", Vector3(-0.045, 1.41, 1.17), Color("ff9a4a"), 0.91, 1.05, 2.2],
		[&"CounterLeft", Vector3(1.97, 2.35, -0.95), Color("ffc478"), 1.5, 2.3, 3.8],
		[&"CounterRight", Vector3(4.57, 2.35, -0.95), Color("ffc478"), 1.5, 2.3, 3.8],
		[&"RackLamp", Vector3(-0.2, 2.9, -2.5), Color("ffcf90"), 1.5, 2.3, 3.6],
	]
