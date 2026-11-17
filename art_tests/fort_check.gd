extends SceneTree

## 요새 구역별 촬영(낮 전경·서쪽 전선·묘지/군사 구역·동문 판자촌 + 밤 전경). 검수용, 커밋하지 않음.

const OUT := "C:/Users/skfnx/AppData/Local/Temp/claude/F--/75c67411-2a94-4371-81ce-923b8ac80d6e/scratchpad/game_check/"
const WIN := Vector2i(1600, 900)
const SHOTS := [
	["outer_ring", Vector3(-28, 0, 0), Vector2(320, 210)],
	["fort_overview", Vector3(-3, 0, 2), Vector2(100, 72)],
	["town_west", Vector3(-38, 0, 2), Vector2(34, 24)],
	["town_east", Vector3(38, 0, 2), Vector2(34, 24)],
	["town_south", Vector3(0, 0, 40), Vector2(40, 28)],
	["farm_quarry", Vector3(110, 0, 80), Vector2(90, 60)],
]

var _main: Node
var _frame := 0
var _step := 0
var _wait := 0
var _i := 0


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(OUT)
	DisplayServer.window_set_size(WIN)
	root.size = WIN


func _process(_d: float) -> bool:
	_frame += 1
	if _frame < _wait:
		return false
	var ctrl: Node
	if _main != null:
		ctrl = _main.get_node("CameraController3D")
	match _step:
		0:
			root.get_node("GameTime").set_auto_advance(false)
			root.get_node("ThreatSystem").set_auto_grow(false)
			_main = (load("res://scenes/main_3d.tscn") as PackedScene).instantiate()
			root.add_child(_main)
			current_scene = _main
			# 검수용 전경: 게임 최소 줌보다 더 멀리 본다.
			_main.get_node("CameraController3D").min_zoom = 0.3
			_next(60)
		1:
			if _i < SHOTS.size():
				ctrl.focus_area(SHOTS[_i][1], SHOTS[_i][2])
				_step = 2
				_wait = _frame + 90
				return false
			var gt := root.get_node("GameTime")
			gt.advance(gt.get_phase_duration() - gt.get_phase_elapsed() + 0.5)
			_step = 3
			_wait = _frame + 200
		2:
			_shot(SHOTS[_i][0])
			_i += 1
			_step = 1
		3:
			ctrl.focus_area(Vector3(-3, 0, 2), Vector2(100, 72))
			_next(120)
		4:
			_shot("fort_overview_night")
			_next(1)
		_:
			quit(0)
			return true
	return false


func _next(frames: int) -> void:
	_step += 1
	_wait = _frame + frames


func _shot(name: String) -> void:
	root.get_viewport().get_texture().get_image().save_png(OUT + name + ".png")
	print("SHOT ", name)
