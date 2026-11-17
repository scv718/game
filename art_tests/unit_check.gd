extends SceneTree

## 새 캐릭터 모델 근접 확인: 주점 앞에 용병/적을 세워 두고 최대 줌으로 낮/밤 촬영. 검수용, 커밋하지 않음.

const OUT := "C:/Users/skfnx/AppData/Local/Temp/claude/F--/75c67411-2a94-4371-81ce-923b8ac80d6e/scratchpad/game_check/"
const WIN := Vector2i(1600, 900)
const SPOT := Vector3(-4.0, 0.0, -3.0)

var _main: Node
var _frame := 0
var _step := 0
var _wait := 0


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(OUT)
	DisplayServer.window_set_size(WIN)
	root.size = WIN


func _process(_d: float) -> bool:
	_frame += 1
	if _frame < _wait:
		return false
	match _step:
		0:
			root.get_node("GameTime").set_auto_advance(false)
			root.get_node("ThreatSystem").set_auto_grow(false)
			_main = (load("res://scenes/main_3d.tscn") as PackedScene).instantiate()
			root.add_child(_main)
			current_scene = _main
			_next(60)
		1:
			var world: Node3D = _main.get_node("World3D")
			for i in 3:
				_place(world, "res://scenes/mercenary_3d.tscn", SPOT + Vector3(-2.0 + i * 1.6, 0, 0), 0.0)
				_place(world, "res://scenes/enemy_3d.tscn", SPOT + Vector3(-2.0 + i * 1.6, 0, 3.0), PI)
			_main.get_node("CameraController3D").focus_area(SPOT + Vector3(0, 0, 1.5), Vector2(4, 3))
			_next(120)
		2:
			_shot("units_day")
			var gt := root.get_node("GameTime")
			gt.advance(gt.get_phase_duration() - gt.get_phase_elapsed() + 0.5)
			_next(200)
		3:
			_main.get_node("CameraController3D").focus_area(SPOT + Vector3(0, 0, 1.5), Vector2(4, 3))
			_next(120)
		4:
			_shot("units_night_close")
			_next(1)
		_:
			quit(0)
			return true
	return false


func _place(world: Node3D, path: String, pos: Vector3, yaw: float) -> void:
	var a := (load(path) as PackedScene).instantiate() as Node3D
	world.add_child(a)
	a.global_position = pos
	a.process_mode = Node.PROCESS_MODE_DISABLED
	a.get_node("Visual").rotation.y = yaw


func _next(frames: int) -> void:
	_step += 1
	_wait = _frame + frames


func _shot(name: String) -> void:
	root.get_viewport().get_texture().get_image().save_png(OUT + name + ".png")
	print("SHOT ", name)
