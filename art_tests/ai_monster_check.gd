extends SceneTree

## AI 생성 몬스터 3종(일반 구울/정예 살덩이 괴물/보스 대균열의 군주)을 실제 적 액터(enemy_3d)에 입혀
## 서쪽 성문 밖 들판에 용병과 함께 세우고 게임 카메라로 낮/밤 촬영한다. 검수용, 커밋하지 않음.

const OUT := "C:/Users/skfnx/AppData/Local/Temp/claude/F--/75c67411-2a94-4371-81ce-923b8ac80d6e/scratchpad/game_check/"
const DIR := "res://assets/production/ai_monsters/"
const ORIGIN := Vector3(-85, 0, 4)
const UNITS := [["ghoul", Vector3(-7, 0, 0)], ["flesh_abomination", Vector3(-1, 0, 0)], ["rift_sovereign", Vector3(9, 0, -1)]]

var _main: Node
var _f := 0
var _step := 0
var _wait := 0


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(OUT)
	DisplayServer.window_set_size(Vector2i(1600, 900))
	root.size = Vector2i(1600, 900)


func _process(_d: float) -> bool:
	_f += 1
	if _f < _wait:
		return false
	var cam: Node = _main.get_node("CameraController3D") if _main != null else null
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
			for u in UNITS:
				var e := (load("res://scenes/enemy_3d.tscn") as PackedScene).instantiate() as Node3D
				world.add_child(e)
				e.global_position = ORIGIN + u[1]
				e.process_mode = Node.PROCESS_MODE_DISABLED
				var visual := e.get_node("Visual") as Node3D
				var old := visual.get_node_or_null(ActorModel3D.PIVOT_NAME)
				if old != null:
					old.free()
				ActorModel3D.attach(visual, e.get_node("Visual/BodyVisual"), DIR + u[0] + ".glb")
				visual.rotation.y = PI
			for i in 3:
				var m := (load("res://scenes/mercenary_3d.tscn") as PackedScene).instantiate() as Node3D
				world.add_child(m)
				m.global_position = ORIGIN + Vector3(-4 + i * 1.6, 0, 6)
				m.process_mode = Node.PROCESS_MODE_DISABLED
			cam.focus_area(ORIGIN + Vector3(1, 0, 2), Vector2(24, 14))
			_next(120)
		2:
			_shot("ai_day_wide")
			cam.focus_area(ORIGIN + Vector3(-4, 0, 2), Vector2(9, 6))
			_next(100)
		3:
			_shot("ai_day_close")
			var gt := root.get_node("GameTime")
			gt.advance(gt.get_phase_duration() - gt.get_phase_elapsed() + 0.5)
			_next(200)
		4:
			cam.focus_area(ORIGIN + Vector3(1, 0, 2), Vector2(24, 14))
			_next(120)
		5:
			_shot("ai_night_wide")
			_next(1)
		_:
			quit(0)
			return true
	return false


func _next(frames: int) -> void:
	_step += 1
	_wait = _f + frames


func _shot(name: String) -> void:
	root.get_viewport().get_texture().get_image().save_png(OUT + name + ".png")
	print("SHOT ", name)
