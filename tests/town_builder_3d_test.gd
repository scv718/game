extends SceneTree

## 2026-11-04 마을 건설: 시작 민가 6채(집터 없음), 원하는 곳에 민가 짓기(목재 20 → 일반병 +2), 성 포함 건물 옮기기,
## 성벽 구간 옮기기·짓기, 흙길·돌길 깔기, 밤 제한, 공성으로 무너진 민가의 상한 제외.

var checks := 0
var failures := 0
var main: Node
var builder: TownBuilder3D


func _initialize() -> void:
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
	print(("PASS: " if condition else "FAIL: ") + message)


func _frames(n: int) -> void:
	for i in n:
		await process_frame


## 들고 있는 건물/성벽 고스트가 놓일 수 있는 지면 지점을 찾는다.
func _find_valid(center: Vector3, radius: float) -> Vector3:
	for r in range(0, int(radius), 3):
		for k in 16:
			var a := TAU * k / 16.0
			var p := center + Vector3(cos(a), 0, sin(a)) * float(r)
			builder.update_preview(p)
			if builder._valid:
				return p
	return Vector3.INF


func _run() -> void:
	var time := root.get_node("GameTime")
	time.set_auto_advance(false)
	var resources := root.get_node("VillageResources")
	main = load("res://scenes/main_3d.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	await _frames(40)
	builder = get_first_node_in_group("town_builder_3d")
	_check(builder != null, "town builder is part of the main scene")
	_check(SquadCapacity.house_count(self) == 6, "new game starts with six houses (%d)" % SquadCapacity.house_count(self))
	_check(SquadCapacity.soldier_cap(self) == 12, "six houses give a soldier cap of 12")
	_check(get_nodes_in_group("house_plots_3d").is_empty(), "no house plots: empty lots stay grass")
	var hud := get_first_node_in_group("command_hud_3d")
	hud._refresh()
	_check(hud.squad_label.text.ends_with("/ 12"), "HUD shows the soldier cap (%s)" % hud.squad_label.text)  # UI v0.2: 현재 / 상한

	# 민가 짓기
	resources.add("wood", 100)
	var wood: int = resources.get_amount("wood")
	_check(builder.begin("house"), "house mode starts by day")
	var well := Vector3(FortressLayout3D.PLAZA.x, 0, FortressLayout3D.PLAZA.y)
	builder.update_preview(well)
	_check(not builder._valid and not builder.click_at(well), "cannot build a house on the fountain plaza props")
	# 2026-11-21 미리보기(청사진): 파란/빨간 줄무늬 모델 + 발자국 격자
	var pv: Dictionary = builder.preview_state()
	_check(pv.visible and pv.model and pv.grid and not pv.valid and (pv.tint as Color).is_equal_approx(TownBuilder3D.INVALID), "blocked house shows a red blueprint (striped model + footprint grid) (%s)" % pv)
	var house_spot := _find_valid(Vector3(-60, 0, 60), 40)
	_check(house_spot.is_finite() and builder.click_at(house_spot), "house is built at a free spot of the player's choice")
	await _frames(2)
	_check(resources.get_amount("wood") == wood - 20, "house costs 20 wood")
	_check(SquadCapacity.house_count(self) == 7 and SquadCapacity.soldier_cap(self) == 14, "new house raises the soldier cap by 2")
	var kind_before := builder.house_kind()
	house_spot = _find_valid(Vector3(60, 0, 60), 40)
	_check(house_spot.is_finite() and builder.click_at(house_spot) and SquadCapacity.house_count(self) == 8, "a second house can be built")
	_check(builder.house_kind() != kind_before, "house shape varies between builds")
	builder.cancel()

	# 여관 옮기기
	var inn: Node3D = null
	for core in get_nodes_in_group("core_buildings_3d"):
		if core.get_core_type() == "inn":
			inn = core
	var inn_before := inn.global_position
	builder.begin("move")
	_check(TownBuilder3D.movable_root(inn.get_children().filter(func(n): return n is CollisionShape3D)[0]) == inn, "inn is movable")
	builder.lift(inn)
	# 성 안은 그려 둔 길바닥이라 마당 흙빛은 성 밖에 놓은 건물에만 생긴다(2027-01-02).
	var spot := _find_valid(Vector3(-60, 0, 270), 40)
	_check(spot.is_finite(), "found a free spot for the inn")
	_check(builder.drop(), "inn is dropped at the new spot")
	_check(inn.global_position.distance_to(inn_before) > 5.0 and inn.is_inside_tree(), "inn actually moved")
	var ground_marks: Array = main.find_child("GroundTiles3D", true, false)._apron_cache
	_check(ground_marks.any(func(r): return r.has_point(Vector2(inn.global_position.x, inn.global_position.z))), "ground mark appears under the moved inn")
	_check(not ground_marks.any(func(r): return r.has_point(Vector2(inn_before.x, inn_before.z))), "no ground mark left where the inn was")
	var yard_house: Node3D = get_nodes_in_group("houses_3d").filter(func(h): return h.get_child_count() > 3).front() if get_nodes_in_group("houses_3d").any(func(h): return h.get_child_count() > 3) else null
	if yard_house != null:
		var yard_before := yard_house.global_position
		builder.lift(yard_house)
		_check(_find_valid(yard_before + Vector3(0, 0, 25), 40).is_finite() and builder.drop(), "a house with yard props can be moved")
		ground_marks = main.find_child("GroundTiles3D", true, false)._apron_cache
		_check(not ground_marks.any(func(r): return r.has_point(Vector2(yard_before.x, yard_before.z))), "no ground mark left where the house was")

	# 겹치는 자리에 놓기 거부, 취소하면 원위치
	var tavern: Node3D = null
	for core in get_nodes_in_group("core_buildings_3d"):
		if core.get_core_type() == "tavern":
			tavern = core
	var tavern_before := tavern.global_transform
	# 옮긴 여관의 충돌체가 물리 서버에 반영되도록 기다린다(2026-11-29: 넓힌 배치에선 빈터라 이전엔 우연히 통과).
	await _frames(2)
	builder.lift(tavern)
	builder.update_preview(inn.global_position)
	_check(not builder._valid and not builder.drop(), "cannot drop a building on top of another")
	builder.cancel()
	_check(tavern.global_transform.is_equal_approx(tavern_before), "cancel returns the building to where it was")

	# 2027-01-02: 거점(영주 저택)은 도시 그림의 한가운데라 옮기지 않는다.
	var keep: Node3D = main.get_node("World3D/Keep")
	_check(TownBuilder3D.movable_root(keep.get_children().filter(func(n): return n is CollisionShape3D)[0]) == null and keep.is_defense_target(), "manor cannot be moved")

	# 둘레 성벽 구간 옮기기
	var segments := get_nodes_in_group("town_wall_segments_3d")
	_check(segments.size() > 20, "town wall is split into movable segments (%d)" % segments.size())
	var seg: Node3D = segments[0]
	var seg_before := seg.global_position
	builder.begin("move")
	builder.lift(seg)
	spot = _find_valid(seg_before + Vector3(0, 0, 20), 30)
	_check(spot.is_finite() and builder.drop(), "a wall segment can be moved")
	_check(seg.global_position.distance_to(seg_before) > 3.0, "wall segment actually moved")
	builder.cancel()
	# 2026-11-21: 꺾인 곳(비스듬한 구간)도 빼냈다가 제자리에 다시 붙일 수 있다(모퉁이 탑·이웃 구간과 맞닿아도 됨)
	var stuck := []
	for s in get_nodes_in_group("town_wall_segments_3d"):
		builder.begin("move")
		builder.lift(s)
		builder.update_preview(s.global_position)
		if not builder._valid:
			stuck.append("%.0f°" % rad_to_deg(s.global_rotation.y))
		builder.cancel()
	_check(stuck.is_empty(), "every town wall segment, including the bends, can be put back in place (stuck: %s)" % [stuck])
	var bend: Node3D = null
	for s in get_nodes_in_group("town_wall_segments_3d"):
		var yaw := fposmod(rad_to_deg(s.global_rotation.y), 90.0)
		if s != seg and yaw > 20.0 and yaw < 70.0:
			bend = s
			break
	if bend != null:
		var bend_xf := bend.global_transform
		builder.begin("move")
		builder.lift(bend)
		spot = _find_valid(bend_xf.origin + Vector3(0, 0, 25), 30)
		var moved_off := spot.is_finite() and builder.drop()
		builder.begin("move")
		builder.lift(bend)
		bend.global_transform = bend_xf
		builder.update_preview(bend_xf.origin + Vector3(1.6, 0, -1.1))
		_check(builder.preview_state().snapped and Vector2(bend.global_position.x - bend_xf.origin.x, bend.global_position.z - bend_xf.origin.z).length() < 0.1, "dragging a wall piece roughly back snaps it into its old bend (%.2f off)" % Vector2(bend.global_position.x - bend_xf.origin.x, bend.global_position.z - bend_xf.origin.z).length())
		bend.global_transform = bend_xf
		builder.update_preview(bend_xf.origin)
		var back := builder._valid and builder.drop()
		_check(moved_off and back and bend.global_position.distance_to(bend_xf.origin) < 0.6, "a diagonal wall piece moved away can be re-attached at its bend")
		builder.cancel()
	else:
		_check(false, "found a diagonal wall piece")

	# 성벽 구간 짓기
	var seg_count := get_nodes_in_group("town_wall_segments_3d").size()
	wood = resources.get_amount("wood")
	builder.begin("town_wall")
	spot = _find_valid(Vector3(-150, 0, 125), 40)
	pv = builder.preview_state()
	_check(pv.visible and pv.valid and pv.model and pv.grid and (pv.tint as Color).is_equal_approx(TownBuilder3D.VALID) and is_equal_approx(pv.size.x, TownBuilder3D.WALL_LENGTH), "a free wall spot shows a blue blueprint of the palisade")
	_check(spot.is_finite() and builder.click_at(spot), "player builds a town wall segment")
	_check(get_nodes_in_group("town_wall_segments_3d").size() == seg_count + 1 and resources.get_amount("wood") == wood - 10, "new wall segment exists and cost 10 wood")
	# 2026-11-21 성벽 자석: 방금 지은 목책 끝 근처를 가리키면 끝끼리 딱 붙고 같은 줄로 맞춰진다
	var first: Node3D = get_nodes_in_group("town_wall_segments_3d").back()
	var fdir := Vector3(first.global_transform.basis.x.x, 0, first.global_transform.basis.x.z).normalized()
	var far_end := first.global_position + fdir * TownBuilder3D.WALL_LENGTH / 2.0
	builder._rotation = first.global_rotation.y + deg_to_rad(10.0)
	var aim := far_end + fdir * (TownBuilder3D.WALL_LENGTH / 2.0 + 1.5) + fdir.cross(Vector3.UP) * 1.2
	builder.update_preview(aim)
	var pv2: Dictionary = builder.preview_state()
	var next_start: Vector3 = builder._wall_xf.origin - Vector3(cos(builder._wall_xf.basis.get_euler().y), 0, -sin(builder._wall_xf.basis.get_euler().y)) * TownBuilder3D.WALL_LENGTH / 2.0
	_check(pv2.snapped and Vector2(next_start.x - far_end.x, next_start.z - far_end.z).length() < 0.2 and absf(wrapf(builder._wall_xf.basis.get_euler().y - first.global_rotation.y, -PI, PI)) < 0.01, "a new wall near an existing end snaps end-to-end in line (gap %.2f)" % Vector2(next_start.x - far_end.x, next_start.z - far_end.z).length())
	_check(builder.click_at(aim) and get_nodes_in_group("town_wall_segments_3d").back().global_transform.origin.distance_to(builder._wall_xf.origin) < 0.01, "the snapped wall is built exactly where the preview showed")
	# 2026-11-29 사용자: 목책 끝에 꺾어(90°) 붙이면 안 지어졌다(모서리 두께 겹침을 겹침으로 침).
	var near_end := first.global_position - fdir * TownBuilder3D.WALL_LENGTH / 2.0
	builder._rotation = first.global_rotation.y + PI / 2.0
	var corner_ok := false
	for side_sign in [1.0, -1.0]:
		var corner_aim: Vector3 = near_end + fdir.cross(Vector3.UP) * side_sign * TownBuilder3D.WALL_LENGTH / 2.0
		builder.update_preview(corner_aim)
		var pv3: Dictionary = builder.preview_state()
		if pv3.snapped and pv3.valid:
			corner_ok = builder.click_at(corner_aim)
			break
	_check(corner_ok, "a wall can be built bent 90° at another wall's end (L corner)")
	builder.update_preview(far_end + Vector3(0, 0, 40))
	_check(not builder.preview_state().snapped, "far from any wall end there is no snapping")
	builder.cancel()

	# 흙길·돌길
	var ground := main.find_child("GroundTiles3D", true, false)
	var roads: int = ground.get_road_count()
	builder.begin("road_dirt")
	builder.click_at(FortressLayout3D.spread3(Vector3(-60, 0, 120)))
	_check(builder.click_at(Vector3(-30, 0, 120)), "dirt road is laid with two clicks")
	_check(ground.get_road_count() == roads + 1, "dirt road reaches the ground shader")
	builder.cancel()
	resources.spend("stone", resources.get_amount("stone"))
	builder.begin("road_stone")
	builder.click_at(Vector3(-60, 0, 130))
	_check(not builder.click_at(Vector3(-40, 0, 130)), "stone road needs stone")
	resources.add("stone", 10)
	_check(builder.click_at(Vector3(-40, 0, 130)) and resources.get_amount("stone") == 5, "20u stone road costs 5 stone")
	_check(ground.get_road_count() == roads + 2, "stone road reaches the ground shader")
	builder.cancel()

	# 공성으로 무너진 민가는 상한에서 빠진다
	var house: Node3D = get_nodes_in_group("houses_3d")[0]
	var cap: int = SquadCapacity.soldier_cap(self)
	SiegeTarget3D.damage(house, 9999)
	_check(SquadCapacity.soldier_cap(self) == cap - 2, "a destroyed house no longer counts")

	# 밤에는 건설 불가
	time.advance(time.get_phase_duration() + 0.1)
	await _frames(3)
	_check(not builder.begin("house") and not builder.is_active(), "town builder is day-only")
	print("TOWN_BUILDER_ASSERTIONS=%d/%d" % [checks - failures, checks])
	print("TOWN_BUILDER_RESULT=" + ("PASS" if failures == 0 else "FAIL"))
	quit(0 if failures == 0 else 1)
