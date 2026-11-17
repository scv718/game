extends SceneTree

## 목표 품질 검증용 같은 자리 촬영: 서쪽 방벽 + 마을 가장자리, 일반 플레이 배율(day_zoom).
## 카메라 pitch 후보별로 찍는다. 검수용, 커밋하지 않음.
## 실행 인자: -- <접두어> [pitch...]   예) -- after -40

const OUT := "C:/Users/skfnx/AppData/Local/Temp/claude/F--/75c67411-2a94-4371-81ce-923b8ac80d6e/scratchpad/target/"
const WIN := Vector2i(1600, 900)
const SPOTS := [["west", Vector3(-46, 0, 2)], ["village", Vector3(-8, 0, 4)], ["town", Vector3(-6, 0, 2)]]

var _main: Node
var _frame := 0
var _wait := 0
var _queue: Array = []
var _prefix := "shot"


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(OUT)
	DisplayServer.window_set_size(WIN)
	root.size = WIN
	var args := OS.get_cmdline_user_args()
	var pitches: Array = [-55.0, -45.0, -40.0, -35.0]
	if args.size() > 0:
		_prefix = args[0]
	if args.size() > 1:
		pitches = []
		for i in range(1, args.size()):
			pitches.append(float(args[i]))
	for p in pitches:
		for s in SPOTS:
			_queue.append([p, s])


func _process(_d: float) -> bool:
	_frame += 1
	if _frame < _wait:
		return false
	if _main == null:
		root.get_node("GameTime").set_auto_advance(false)
		root.get_node("ThreatSystem").set_auto_grow(false)
		_main = (load("res://scenes/main_3d.tscn") as PackedScene).instantiate()
		root.add_child(_main)
		current_scene = _main
		_wait = _frame + 60
		return false
	var ctrl: Node = _main.get_node("CameraController3D")
	if _queue.is_empty():
		quit(0)
		return true
	var item: Array = _queue[0]
	if not item.has("set"):
		var pitch: float = item[0]
		ctrl.day_pitch_degrees = pitch
		ctrl.pitch_degrees = pitch
		ctrl.set("_pitch_target", pitch)
		ctrl._apply_fixed_orientation()
		ctrl.min_zoom = 0.5
		if item[1][0] == "town":
			ctrl.focus_area(item[1][1], Vector2(52, 34))
		else:
			ctrl.focus_area(item[1][1], Vector2(22, 12))
			ctrl.set("_zoom_target", ctrl.day_zoom)
		item.append("set")
		_wait = _frame + 90
		return false
	var name := "%s_%s_p%d" % [_prefix, item[1][0], int(absf(item[0]))]
	root.get_viewport().get_texture().get_image().save_png(OUT + name + ".png")
	print("SHOT ", name)
	_queue.pop_front()
	return false
