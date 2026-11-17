extends SceneTree

## HUD·미니맵·건물 이름표(호버 포함)를 실제 main_3d에서 촬영한다. 검수용, 커밋하지 않음.

const OUT := "C:/Users/skfnx/AppData/Local/Temp/claude/F--/75c67411-2a94-4371-81ce-923b8ac80d6e/scratchpad/game_check/"
const WIN := Vector2i(1600, 900)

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
			_next(150)
		1:
			_shot("hud_day")
			_hover("tavern")
			_next(6)
		2:
			var plates := root.find_child("BuildingHoverInfo", true, false)
			print("HOVER tavern -> %s" % (plates.get_hovered_building().get("core_type") if plates.get_hovered_building() else "none"))
			_shot("hud_hover")
			_hover("")
			var gt := root.get_node("GameTime")
			gt.advance(gt.get_phase_duration() - gt.get_phase_elapsed() + 0.5)
			_next(300)
		3:
			print("NIGHT enemies=%d" % get_nodes_in_group("enemies_3d").size())
			_shot("hud_night")
			_next(1)
		_:
			quit(0)
			return true
	return false


func _hover(core_type: String) -> void:
	var ev := InputEventMouseMotion.new()
	ev.position = Vector2(-1000, -1000)
	for b in get_nodes_in_group("core_buildings_3d"):
		if b.get("core_type") == core_type:
			var cam := root.get_camera_3d()
			ev.position = cam.unproject_position((b as Node3D).global_position + Vector3(0, 3, 0))
	ev.global_position = ev.position
	root.push_input(ev)


func _next(n: int) -> void:
	_step += 1
	_wait = _frame + n


func _shot(name: String) -> void:
	root.get_viewport().get_texture().get_image().save_png(OUT + name + ".png")
	print("SHOT ", name)
