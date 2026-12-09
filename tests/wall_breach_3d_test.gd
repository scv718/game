extends SceneTree

## 2026-11-17 성벽 구간 체력 + 적의 "우회 vs 부수기" 판단.
## - 성벽 구간은 부서지고(충돌이 빠져 지나갈 수 있음), 수리하면 다시 막힌다.
## - 짧은 벽: 혼자인 적은 부수는 것보다 돌아가는 게 빨라 돌아간다.
## - 긴 벽(미로): 무리는 돌아가는 것보다 부수는 게 빨라 벽을 부수고 직진한다.

var checks := 0
var failures := 0
var world: Node3D
var map: RID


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


func _path_len(a: Vector3, b: Vector3) -> float:
	var p := NavigationServer3D.map_get_path(map, a, b, true)
	if p.is_empty() or WorldCoords3D.distance_xz(p[p.size() - 1], b) > 3.0:
		return INF
	var total := 0.0
	for k in p.size() - 1:
		total += WorldCoords3D.distance_xz(p[k], p[k + 1])
	return total


## x = wall_x 에 z 방향으로 count개 성벽 구간(각 12유닛)을 세운다.
func _wall_line(wall_x: float, center_z: float, count: int) -> Array:
	var out: Array = []
	for i in count:
		var seg := TownWall3D.make_segment("fortress", FortressLayout3D.BUILDING_SCALE, TownBuilder3D.WALL_LENGTH)
		world.add_child(seg)
		var z := center_z + (i - (count - 1) / 2.0) * TownBuilder3D.WALL_LENGTH
		seg.global_transform = Transform3D(Basis(Vector3.UP, PI / 2.0), Vector3(wall_x, 0, z))
		out.append(seg)
	return out


## 재굽기(비동기, 이 맵에서 약 8~10초)와 그 뒤 길찾기 맵 반영(물리 프레임 100여 번)을 실제 시간으로 기다린다.
## 2026-12-10: 예전엔 1500프레임만 기다려, 느릴 때 긴 벽 구간이 앞 단계 짧은 벽의 길(86)로 재여 실패했다.
const NAV_WAIT_MS := 60000

func _wait_nav(a: Vector3, b: Vector3, min_len: float) -> void:
	NavigationPolicy3D.request_rebuild_debounced(self)
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < NAV_WAIT_MS:
		await physics_frame
		if _path_len(a, b) > min_len:
			print("nav ready in %d ms (path %.0f)" % [Time.get_ticks_msec() - t0, _path_len(a, b)])
			return
	print("nav not ready after %d ms (path %.0f)" % [NAV_WAIT_MS, _path_len(a, b)])


func _spawn(pos: Vector3, dest: Vector3, damage: int) -> EnemyActor3D:
	var e: EnemyActor3D = load("res://scenes/enemy_3d.tscn").instantiate()
	e.setup("breach_%d" % randi(), "Breacher", "west")
	e.records_death = false
	e.attack_damage = damage
	e.attack_interval = 1.0
	e.position = pos
	world.add_child(e)
	e.set_route([], dest)
	return e


func _run() -> void:
	root.get_node("GameTime").set_auto_advance(false)
	var main: Node = load("res://scenes/main_3d.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	await _frames(400)
	world = get_first_node_in_group("world3d")
	map = get_first_node_in_group("navigation_3d").get_navigation_map()
	for m in get_nodes_in_group("mercenaries_3d"):
		m.set_physics_process(false)

	# ── 성벽 구간 체력·무너짐·수리 ──
	# 2026-11-30: 마을 넓이 2배·서쪽 성벽 연장으로 x -136에 진짜 서벽이 생겨 시험 구역을 x -50 옮김.
	var a := Vector3(-215, 0, 60)
	var b := Vector3(-165, 0, 60)
	var short_wall := _wall_line(-190, 60, 5)
	await _wait_nav(a, b, 55.0)
	var seg: Node3D = short_wall[2]
	_check(SiegeTarget3D.max_hp(seg) == SiegeTarget3D.WALL_SEGMENT_HP, "a wall segment has %d HP" % SiegeTarget3D.WALL_SEGMENT_HP)
	# 플레이어가 지은 성벽은 기본 성벽보다 약하다(건설 모드로 실제 짓기).
	var res0 := root.get_node("VillageResources")
	res0.add("wood", 100)
	var builder: TownBuilder3D = get_first_node_in_group("town_builder_3d")
	builder.begin("town_wall")
	var built: Node3D = null
	for p in [Vector3(-150, 0, 20), Vector3(-160, 0, -20), Vector3(-130, 0, -40)]:
		builder.update_preview(p)
		if builder._valid and builder.click_at(p):
			built = get_nodes_in_group(SiegeTarget3D.WALL_SEGMENT_GROUP).filter(func(n): return n.get_meta(SiegeTarget3D.META_PLAYER_WALL, false)).back()
			break
	builder.cancel()
	_check(built != null and SiegeTarget3D.max_hp(built) == SiegeTarget3D.PLAYER_WALL_HP and SiegeTarget3D.PLAYER_WALL_HP < SiegeTarget3D.WALL_SEGMENT_HP, "a player-built wall is weaker (%d) than the base wall (%d)" % [SiegeTarget3D.max_hp(built) if built else -1, SiegeTarget3D.WALL_SEGMENT_HP])
	var base_walls := get_nodes_in_group(SiegeTarget3D.WALL_SEGMENT_GROUP).filter(func(n): return n.name != "PlayerWallSegment" and not short_wall.has(n))
	_check(not base_walls.is_empty() and SiegeTarget3D.max_hp(base_walls[0]) == SiegeTarget3D.WALL_SEGMENT_HP, "the starting town wall uses the base HP")
	# 목책 → 돌 성벽 업그레이드
	_check(built != null and SiegeTarget3D.can_upgrade_wall(built) and str(built.get_meta("wall_style")) == "palisade", "the player builds a wooden palisade")
	_check(built != null and not SiegeTarget3D.can_upgrade_wall(base_walls[0]), "the base stone wall has no upgrade")
	if built != null:
		var hud := get_first_node_in_group("command_hud_3d")
		hud.selected_building = built
		hud._refresh_context()
		var up: Button = hud.context.find_child("WallUpgradeButton", true, false)
		_check(up != null, "the palisade window offers the stone upgrade (%s)" % (up.text if up else "none"))
		var works := EngineerWorks3D.find(self)
		_check(works != null and SiegeTarget3D.wall_upgrade_block(built) == "건축 길드 Lv.3 필요", "the stone upgrade is locked until the builders' guild is Lv.3")
		works.set_meta(EngineerWorks3D.META_LEVEL, 3)
		res0.add("gold", 100)
		EngineerWorks3D.QUARRY_SITE.hire(get_nodes_in_group("site_quarry_3d").front())
		res0.spend("stone", res0.get_amount("stone"))
		_check(SiegeTarget3D.wall_upgrade_block(built) == "자원 부족" and not SiegeTarget3D.upgrade_wall(built), "the upgrade needs stone")
		res0.add("stone", 80)
		SiegeTarget3D.damage(built, 50)
		_check(SiegeTarget3D.upgrade_wall(built), "the palisade is upgraded with stone")
		_check(str(built.get_meta("wall_style")) == "fortress" and SiegeTarget3D.max_hp(built) == SiegeTarget3D.WALL_SEGMENT_HP, "it becomes a stone wall with the base HP (%d)" % SiegeTarget3D.max_hp(built))
		_check(SiegeTarget3D.current_hp(built) == SiegeTarget3D.WALL_SEGMENT_HP - 50, "damage taken before the upgrade remains (%d)" % SiegeTarget3D.current_hp(built))
		_check(built.find_children("*", "CollisionShape3D", false, false).size() == 1, "the upgraded wall has exactly one collision shape")
		built.queue_free()
	_check(not SiegeTarget3D.candidates(self).has(seg), "wall segments are not in the ordinary siege scan (enemies don't chip walls in passing)")
	var detour_short := _path_len(a, b)
	_check(detour_short > 50.0 + 5.0, "a short wall forces a detour (%.0f vs 50)" % detour_short)

	# ── 혼자인 적: 돌아간다 ──
	var lone := _spawn(a, b, 8)
	var reached := false
	for i in 1500:
		await process_frame
		if not is_instance_valid(lone):
			break
		if WorldCoords3D.distance_xz(lone.global_position, b) < 4.0:
			reached = true
			break
	_check(reached, "a lone enemy walks around the short wall and arrives")
	_check(short_wall.all(func(s): return SiegeTarget3D.current_hp(s) == SiegeTarget3D.WALL_SEGMENT_HP), "the lone enemy did not waste time breaking the wall")
	if is_instance_valid(lone):
		lone.queue_free()
	for s in short_wall:
		s.queue_free()
	await _frames(2)

	# ── 긴 벽(미로): 무리는 부순다 ──
	var long_wall := _wall_line(-190, 60, 21)
	await _wait_nav(a, b, 200.0)
	var detour_long := _path_len(a, b)
	_check(detour_long > 200.0, "a long wall makes a huge detour (%.0f)" % detour_long)
	var horde: Array = []
	for k in 12:
		horde.append(_spawn(a + Vector3(randf_range(-3, 3), 0, randf_range(-3, 3)), b, 8))
	var broken := false
	var through := 0
	for i in 4500:
		await process_frame
		if not broken and long_wall.any(func(s): return SiegeTarget3D.is_destroyed(s)):
			broken = true
		through = horde.filter(func(e): return is_instance_valid(e) and WorldCoords3D.distance_xz(e.global_position, b) < 6.0).size()
		if i % 300 == 0 and OS.get_cmdline_user_args().has("debug"):
			var st := ""
			for e in horde.slice(0, 4):
				if is_instance_valid(e):
					st += "[%s %s tgt=%s] " % [str(e.global_position.snapped(Vector3.ONE)), EnemyActor3D.EnemyState.keys()[e.state], str(e._structure_target.global_position.snapped(Vector3.ONE)) if is_instance_valid(e._structure_target) else "-"]
			print("DBG ", i, " broken=", long_wall.filter(func(s): return SiegeTarget3D.is_destroyed(s)).map(func(s): return s.global_position.z), " ", st)
		if through >= 6:
			break
	_check(broken, "the horde breaks a wall segment instead of walking the maze")
	var breached: Array = long_wall.filter(func(s): return SiegeTarget3D.is_destroyed(s))
	_check(breached.size() >= 1 and breached.all(func(s): return absf(s.global_position.z - 60.0) < 20.0), "the breach is on the straight line, not at the far end")
	_check(breached.all(func(s): return s.find_children("*", "CollisionShape3D", false, false).is_empty()), "a broken segment has no collision (passable)")
	_check(through >= 6, "the horde goes straight through the breach (%d/12 arrived)" % through)

	# ── 수리하면 다시 막힌다 ──
	for e in horde:
		if is_instance_valid(e):
			e.queue_free()
	var res := root.get_node("VillageResources")
	res.add("wood", 200)
	res.add("stone", 200)
	var piece: Node3D = breached[0]
	_check(SiegeTarget3D.repair(piece) and not SiegeTarget3D.is_destroyed(piece), "a broken segment can be rebuilt")
	_check(not piece.find_children("*", "CollisionShape3D", false, false).is_empty(), "the rebuilt segment blocks again")
	print("WALL_BREACH_ASSERTIONS=%d/%d" % [checks - failures, checks])
	print("WALL_BREACH_RESULT=" + ("PASS" if failures == 0 else "FAIL"))
	quit(0 if failures == 0 else 1)
