extends SceneTree

## 실제 밤 습격: NIGHT로 넘긴 뒤 FirstEncounterSpawner3D가 적을 spawn하게 하고(외형 = AI 몬스터,
## 걷기 동작), 카메라가 적 무리를 따라가며 무비 메이커로 녹화한다. 검수용, 커밋하지 않음.

const FRAMES := 360
const START_SHIFT := 95.0

var _main: Node
var _f := 0
var _spawner: Node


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
	elif _f == 20:
		_spawner = _main.get_node("FirstEncounterSpawner3D")
		_spawner.set_count(6)
		var gt := root.get_node("GameTime")
		gt.advance(gt.get_phase_duration() - gt.get_phase_elapsed() + 0.5)
	elif _f == 24:
		if _spawner.get_enemy_count() == 0:
			print("FORCED_SPAWN ", _spawner.spawn_encounter())
		for e in _spawner.get_enemies():
			print("ENEMY ", e.enemy_id, " model=", e.model_id, " pos=", e.global_position)
			# 시험용: 출현 지점(-217)은 길찾기 지도 밖이라 적이 서 있기만 한다(기존 문제). 성문 앞 도로로 옮겨 경로를 다시 준다.
			var world: Node = _main.get_node("World3D")
			var p: Vector3 = e.global_position + Vector3(START_SHIFT, 0, -12)
			e.global_position = p
			e.set_route(_spawner.build_route_waypoints("west", p, world), _spawner.get_village_core(world))
	elif _f > 24:
		var es: Array = _spawner.get_enemies()
		if not es.is_empty():
			var c := Vector3.ZERO
			for e in es:
				c += (e as Node3D).global_position
			c /= es.size()
			_main.get_node("CameraController3D").focus_area(c, Vector2(26, 15))
	if _f % 60 == 0 and _spawner != null:
		for e in _spawner.get_enemies():
			var nm: Node = get_first_node_in_group("navigation_3d")
			var core: Vector3 = _spawner.get_village_core(_main.get_node("World3D"))
			print("T", _f, " ", e.model_id, " state=", e.state, " pos=", e.global_position, " vel=", e.velocity.length(), " core=", core, " reach=", nm.is_target_reachable(e.global_position, core), " closest=", NavigationServer3D.map_get_closest_point(nm.get_navigation_map(), e.global_position), " iter=", NavigationServer3D.map_get_iteration_id(nm.get_navigation_map()), " active=", NavigationServer3D.map_is_active(nm.get_navigation_map()), " same=", nm.get_navigation_map() == root.get_world_3d().navigation_map, " agentmap=", NavigationServer3D.agent_get_map(e.get_node("NavigationAgent3D").get_rid()) == nm.get_navigation_map(), " polys=", nm.get_nav_region().navigation_mesh.get_polygon_count() if nm.get_nav_region().navigation_mesh else -1)
			break
	if _f >= FRAMES:
		quit(0)
		return true
	return false
