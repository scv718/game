extends SceneTree

## 끊김 측정(2026-11-08 사용자: "성문이나 캐릭터 죽으면 엄청나게 끊긴다").
## 실제 창(렌더러 켜짐)에서 밤 전투를 띄우고 몬스터·용병 사망, 성문 파괴를 일으킨 뒤
## 호출 자체 시간과 그 뒤 프레임 시간을 잰다. 사용: godot --path . -s res://tools/profile_death_stutter.gd

var _last := 0
var _frames: Array = []   # [usec per frame]
var _marks: Array = []    # [frame_index, label, call_usec]


func _initialize() -> void:
	call_deferred("_run")


func _tick() -> void:
	var now := Time.get_ticks_usec()
	if _last != 0:
		_frames.append(now - _last)
	_last = now


func _wait(n: int) -> void:
	for i in n:
		await process_frame
		_tick()


func _mark(label: String, fn: Callable) -> void:
	var t0 := Time.get_ticks_usec()
	fn.call()
	var dt := Time.get_ticks_usec() - t0
	_marks.append([_frames.size(), label, dt])


func _run() -> void:
	root.size = Vector2i(1600, 900)
	DisplayServer.window_set_size(root.size)
	var time := root.get_node("GameTime")
	time.set_auto_advance(false)
	root.get_node("ThreatSystem").set_auto_grow(false)
	var main: Node = load("res://scenes/main_3d.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	await _wait(60)
	var mercs := root.get_node("MercenaryRoster")
	for i in 4:
		var m := MercenaryData.new("pf_%d" % i, "검사 %d" % i)
		m.set_defense_zone(MercenaryData.DefenseZone.WEST)
		mercs.add_mercenary(m)
	main.get_node("MercenaryHireSync3D")._sync()
	var spawner := main.get_node("FirstEncounterSpawner3D")
	spawner.force_wave_scaling = true
	time.advance(time.get_phase_duration() + 0.1)
	await _wait(30)
	var enemies: Array = get_nodes_in_group("enemies_3d").filter(func(e): return is_instance_valid(e))
	var cam := get_first_node_in_group("camera_controller_3d")
	var west: Node3D = null
	for g in get_nodes_in_group("gates_3d"):
		if g.has_method("get_direction") and g.get_direction() == "west" and g.has_method("take_damage"):
			west = g
	if west != null:
		cam.focus_area(west.global_position, Vector2(40, 22))
	# 적을 성문 앞에 모아 화면 안에서 죽게 한다.
	for i in enemies.size():
		enemies[i].global_position = (west.global_position if west != null else Vector3.ZERO) + Vector3(-8 - (i % 5) * 1.5, 0, -6 + (i / 5) * 1.5)
		enemies[i].set_physics_process(false)
	await _wait(120)
	var baseline := _frames.size()
	print("PROFILE enemies=", enemies.size(), " base_avg_ms=%.2f" % (_avg(0, baseline) / 1000.0))
	# 1) 몬스터 사망 6번
	for i in mini(6, enemies.size()):
		var e = enemies[i]
		_mark("enemy_die_%d" % i, func(): e.die())
		await _wait(45)
	# 2) 한 프레임에 여러 마리
	_mark("enemy_die_x5", func():
		for k in range(6, mini(11, enemies.size())):
			enemies[k].die())
	await _wait(45)
	# 3) 용병 사망
	var roster := get_first_node_in_group("mercenary_roster_3d")
	for i in 2:
		var a = roster.get_actor("pf_%d" % i)
		if a != null:
			_mark("merc_die_%d" % i, func(): a.die())
			await _wait(45)
	# 4) 성문 파괴
	if west != null:
		_mark("gate_breach", func(): west.take_damage(99999))
		await _wait(90)
	_report()
	quit(0)


func _avg(a: int, b: int) -> float:
	var s := 0.0
	for i in range(a, b):
		s += _frames[i]
	return s / maxf(1.0, b - a)


func _report() -> void:
	for m in _marks:
		var idx: int = m[0]
		var worst := 0
		var worst_at := 0
		for k in range(idx, mini(idx + 40, _frames.size())):
			if _frames[k] > worst:
				worst = _frames[k]
				worst_at = k - idx
		print("PROFILE %-14s call=%6.2fms  worst_frame=%6.2fms (+%d)  next3=%s" % [m[1], m[2] / 1000.0, worst / 1000.0, worst_at,
			_frames.slice(idx, idx + 3).map(func(x): return snappedf(x / 1000.0, 0.1))])
