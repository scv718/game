extends SceneTree

## 교역소·연금술 공방 클릭 화면과 시설 호버를 촬영한다. 검수용, 커밋하지 않음.

const OUT := "C:/Users/skfnx/AppData/Local/Temp/claude/F--/75c67411-2a94-4371-81ce-923b8ac80d6e/scratchpad/game_check/"
var _main: Node
var _f := 0


func _initialize() -> void:
	DisplayServer.window_set_size(Vector2i(1600, 900))
	root.size = Vector2i(1600, 900)


func _svc(kind: String) -> Node3D:
	for n in get_nodes_in_group("service_buildings_3d"):
		if n.get_meta("service_type", "") == kind:
			return n
	return null


func _process(_d: float) -> bool:
	_f += 1
	if _f == 1:
		root.get_node("GameTime").set_auto_advance(false)
		root.get_node("ThreatSystem").set_auto_grow(false)
		_main = (load("res://scenes/main_3d.tscn") as PackedScene).instantiate()
		root.add_child(_main)
		current_scene = _main
	elif _f == 100:
		root.get_node("VillageResources").add("wood", 30)
		root.get_node("VillageResources").add("herb", 6)
		var alch := _svc("svc_alchemy")
		_main.get_node("CameraController3D").focus_area(alch.global_position, Vector2(20, 14))
	elif _f == 160:
		var alch := _svc("svc_alchemy")
		var ev := InputEventMouseMotion.new()
		ev.position = root.get_camera_3d().unproject_position(alch.global_position + Vector3(0, 3, 0))
		root.push_input(ev)
	elif _f == 166:
		root.get_viewport().get_texture().get_image().save_png(OUT + "facility_hover.png")
		(_svc("svc_trading").get_node("Interact") as Interactable3D).interact(null)
	elif _f == 172:
		root.get_viewport().get_texture().get_image().save_png(OUT + "facility_trade.png")
		get_first_node_in_group("village_supply_ui").close()
		(_svc("svc_alchemy").get_node("Interact") as Interactable3D).interact(null)
	elif _f == 178:
		root.get_viewport().get_texture().get_image().save_png(OUT + "facility_alchemy.png")
		print("SHOT facility")
		quit(0)
		return true
	return false
