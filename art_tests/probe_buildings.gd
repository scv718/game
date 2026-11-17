extends SceneTree

## 검수용: 서쪽 들판(-85,0,4) 근처 큰 3D 노드(건물)의 이름·위치·크기를 출력한다. 커밋하지 않음.

var _f := 0
var _main: Node


func _process(_d: float) -> bool:
	_f += 1
	if _f == 1:
		root.get_node("GameTime").set_auto_advance(false)
		_main = (load("res://scenes/main_3d.tscn") as PackedScene).instantiate()
		root.add_child(_main)
	elif _f == 60:
		_scan(_main)
		quit(0)
		return true
	return false


func _scan(n: Node) -> void:
	if n is Node3D and not (n is MeshInstance3D) and n.get_child_count() > 0:
		var p := (n as Node3D).global_position
		if Vector2(p.x + 85, p.z - 4).length() < 32 and n.scene_file_path != "" and abs(p.x + 85) < 12:
			print("NODE ", n.name, " ", p, " ", n.scene_file_path)
	if n is MeshInstance3D:
		var mi := n as MeshInstance3D
		var bb := mi.global_transform * mi.get_aabb()
		var c := bb.get_center()
		if Vector2(c.x + 85, c.z - 4).length() < 32 and bb.size.y > 2.0 and abs(c.x + 85) < 12:
			print("MESH ", mi.get_path(), " c=", c, " size=", bb.size, " mesh=", mi.mesh.resource_path if mi.mesh else "")
	for c in n.get_children():
		_scan(c)
