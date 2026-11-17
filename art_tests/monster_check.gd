extends SceneTree

## 몬스터 50종을 실제 main_3d 서쪽 성문 밖 들판에 등급별로 세워 게임 카메라·픽셀 렌더로 촬영한다. 검수용, 커밋하지 않음.

const OUT := "C:/Users/skfnx/AppData/Local/Temp/claude/F--/75c67411-2a94-4371-81ce-923b8ac80d6e/scratchpad/game_check/"
const DIR := "res://assets/production/lowpoly_monsters/"
const ORIGIN := Vector3(-150, 0, -60)
var _main: Node
var _f := 0
var _shots := [["monsters_common", Vector3(0, 0, 0), Vector2(16, 11)], ["monsters_elite", Vector3(0, 0, 26), Vector2(22, 15)],
	["monsters_boss", Vector3(0, 0, 62), Vector2(50, 34)]]


func _initialize() -> void:
	DisplayServer.window_set_size(Vector2i(1600, 900))
	root.size = Vector2i(1600, 900)


func _process(_d: float) -> bool:
	_f += 1
	if _f == 1:
		root.get_node("GameTime").set_auto_advance(false)
		root.get_node("ThreatSystem").set_auto_grow(false)
		_main = (load("res://scenes/main_3d.tscn") as PackedScene).instantiate()
		root.add_child(_main)
		current_scene = _main
	elif _f == 60:
		var names := DirAccess.get_files_at(DIR)
		var ids: Array = []
		for n in names:
			if n.ends_with(".glb"):
				ids.append(n.get_basename())
		var order: Array = []
		for line in FileAccess.get_file_as_string("res://MONSTER_CATALOG.md").split("\n"):
			var m := line.split("`")
			if m.size() >= 3 and ids.has(m[1]):
				order.append(m[1])
		var tiers := {"common": [], "elite": [], "boss": []}
		for i in order.size():
			tiers["common" if i < 25 else ("elite" if i < 40 else "boss")].append(order[i])
		var row_z := {"common": 0.0, "elite": 26.0, "boss": 62.0}
		var gap := {"common": 3.0, "elite": 6.5, "boss": 15.0}
		var per_row := {"common": 9, "elite": 5, "boss": 5}
		for t in tiers:
			var list: Array = tiers[t]
			for i in list.size():
				var node := (load(DIR + list[i] + ".glb") as PackedScene).instantiate() as Node3D
				var col: int = i % int(per_row[t])
				var row: int = i / int(per_row[t])
				node.position = ORIGIN + Vector3((col - (per_row[t] - 1) / 2.0) * gap[t], 0, row_z[t] + row * gap[t] * 0.9)
				_main.get_node("World3D").add_child(node)
				BuildingDressing3D._toon_no_shadow(node)
		_main.get_node("CameraController3D").focus_area(ORIGIN + _shots[0][1], _shots[0][2])
	elif _f >= 160 and (_f - 160) % 80 == 0:
		var k := (_f - 160) / 80
		root.get_viewport().get_texture().get_image().save_png(OUT + _shots[k][0] + ".png")
		print("SHOT ", _shots[k][0])
		if k + 1 >= _shots.size():
			quit(0)
			return true
		_main.get_node("CameraController3D").focus_area(ORIGIN + _shots[k + 1][1], _shots[k + 1][2])
	return false
