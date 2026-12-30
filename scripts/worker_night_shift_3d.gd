extends Node

## 2026-11-15: 밤이 되면 채석장·벌목장 일꾼(광부·벌목꾼)이 일을 멈추고 마을 민가로 걸어가 들어간다.
## 아침이 되면 집에서 나와 다시 일터로 간다. 민가가 없으면 마을 광장으로 모인다.
const WORKER_GROUPS := ["miners_3d", "lumberjacks_3d", "herb_gatherers_3d"]


func _ready() -> void:
	name = "WorkerNightShift3D"
	add_to_group("worker_night_shift_3d")
	GameTime.phase_changed.connect(_on_phase_changed)


func _on_phase_changed(phase: int, _day: int) -> void:
	if phase == GameTime.Phase.NIGHT:
		send_home()
	else:
		wake_up()


func workers() -> Array:
	var out: Array = []
	for g in WORKER_GROUPS:
		for w in get_tree().get_nodes_in_group(g):
			if is_instance_valid(w) and w.has_method("go_home"):
				out.append(w)
	return out


func homes() -> Array:
	return get_tree().get_nodes_in_group("houses_3d").filter(func(h):
		return is_instance_valid(h) and h is Node3D and not SiegeTarget3D.is_destroyed(h))


func send_home() -> int:
	var houses := homes()
	var i := 0
	for w in workers():
		var at := Vector3(FortressLayout3D.PLAZA.x, 0, FortressLayout3D.PLAZA.y)
		if not houses.is_empty():
			var house: Node3D = houses[i % houses.size()]
			at = house.global_position + house.global_transform.basis.z.normalized() * 3.0
			# 문 앞에서 길찾기 지도 위의 가장 가까운 점으로(집 충돌 안에 서면 아침에 못 나온다)
			var nav := get_tree().get_first_node_in_group(NavigationPolicy3D.SERVICE_GROUP)
			if nav != null:
				at = NavigationServer3D.map_get_closest_point(nav.get_navigation_map(), at)
				at.y = 0.0
		w.go_home(at)
		i += 1
	return i


func wake_up() -> void:
	for w in workers():
		w.leave_home()
