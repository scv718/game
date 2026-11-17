extends SceneTree

## 건설형 작업장(벌목장·채석장·농장)을 실제 main_3d 안에 임시로 세워 촬영한다. 검수용, 커밋하지 않음.

const OUT := "C:/Users/skfnx/AppData/Local/Temp/claude/F--/75c67411-2a94-4371-81ce-923b8ac80d6e/scratchpad/game_check/"
var _main: Node
var _frame := 0


func _initialize() -> void:
	DisplayServer.window_set_size(Vector2i(1600, 900))
	root.size = Vector2i(1600, 900)


func _process(_d: float) -> bool:
	_frame += 1
	if _frame == 1:
		root.get_node("GameTime").set_auto_advance(false)
		root.get_node("ThreatSystem").set_auto_grow(false)
		_main = (load("res://scenes/main_3d.tscn") as PackedScene).instantiate()
		root.add_child(_main)
		current_scene = _main
	elif _frame == 120:
		var world := _main.get_node("World3D")
		for pair in [["res://scenes/lumberyard_3d.tscn", Vector3(84, 0, 40)], ["res://scenes/quarry_3d.tscn", Vector3(98, 0, 52)],
				["res://scenes/farm_3d.tscn", Vector3(84, 0, 60)]]:
			var n := (load(pair[0]) as PackedScene).instantiate() as Node3D
			n.position = pair[1]
			world.add_child(n)
		_main.get_node("CameraController3D").focus_area(Vector3(90, 0, 50), Vector2(24, 17))
	elif _frame == 220:
		root.get_viewport().get_texture().get_image().save_png(OUT + "workplaces.png")
		print("SHOT workplaces")
		quit(0)
		return true
	return false
