extends "res://scripts/indoor_room_3d.gd"

## 대장간(2026-12-23). 화덕이 주된 빛이고, 가운데 모루가 작업대다.
## 메시 원본: D:/game-art/smithy-room-20261223/src/smithy.py (build.sh install)


func _init() -> void:
	super()
	hall = preload("res://assets/production/smithy_room/smithy_hall.res")
	stations = {&"Keeper": Vector3(3.6, 0, -2.75)}
	# 작업대를 감싸는 칸(왼쪽 위부터 시계 방향).
	board = [Vector3(-0.95, 1.3, 0.6), Vector3(1.05, 1.3, 0.6), Vector3(0.62, 0, 0.95), Vector3(-0.42, 0, 0.95)]
	glows = [
		[&"Forge", Vector3(-3.4, 1.65, -1.55), Color("ff8a3a"), 3.1, 3.1, 6.4],
		[&"HotIron", Vector3(0.1, 1.35, 0.95), Color("ff9a4a"), 1.1, 1.1, 2.2],
		[&"CounterLeft", Vector3(2.35, 2.35, -1.7), Color("ffc478"), 1.5, 2.3, 3.8],
		[&"CounterRight", Vector3(4.95, 2.35, -1.7), Color("ffc478"), 1.5, 2.3, 3.8],
		[&"RackLamp", Vector3(-0.2, 2.9, -2.5), Color("ffcf90"), 1.5, 2.3, 3.6],
	]
