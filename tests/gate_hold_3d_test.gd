extends SceneTree

## 2026-12-26 밤 자리: 예전에는 문에서 38~62 뒤에 서서 적을 두고 구경만 했다.
## 앞줄·뒷줄·예비가 제자리에 서고 문길을 비우는지, 가까운 아군을 돕는지, 문밖 멀리 쫓지 않고 돌아오는지,
## 나를 때리는 적과 플레이어의 명령은 예전대로인지 본다.

var checks := 0
var failures := 0
var world: Node
var gate: Gate3D


func _initialize() -> void:
	call_deferred("_run")


func _check(value: bool, message: String) -> void:
	checks += 1
	if not value:
		failures += 1
	print(("PASS: " if value else "FAIL: ") + message)


func _physics(n: int) -> void:
	for i in n:
		await physics_frame


## 성문 기준 자리: z > 0 안쪽.
func _at(x: float, z: float) -> Vector3:
	return WorldCoords3D.flatten(gate.to_global(Vector3(x, 0, z)))


func _foe(id: String, pos: Vector3) -> EnemyActor3D:
	var f: EnemyActor3D = load("res://scenes/enemy_3d.tscn").instantiate()
	f.setup(id, id, "west")
	f.records_death = false
	world.add_child(f)
	f.global_position = pos
	f.max_hp = 100000
	f.current_hp = 100000
	f.set_physics_process(false)
	return f


func _gone(foes: Array) -> void:
	for f in foes:
		f.queue_free()
	await _physics(3)


func _run() -> void:
	seed(7)
	var time := root.get_node("GameTime")
	time.set_auto_advance(false)
	root.get_node("ThreatSystem").set_auto_grow(false)
	var main: Node = load("res://scenes/main_3d.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	await _physics(40)
	world = get_first_node_in_group("world3d")
	var mercs := root.get_node("MercenaryRoster")
	for k in 3:
		var m := MercenaryData.new("gh_%d" % k, "용병%d" % k, [MercenaryData.MercClass.SWORDSMAN, MercenaryData.MercClass.ARCHER, MercenaryData.MercClass.MAGE][k])
		m.set_defense_zone(MercenaryData.DefenseZone.WEST)
		mercs.add_mercenary(m)
	var squads := get_first_node_in_group("squad_roster_3d")
	squads.muster()
	for s in squads.squads:
		s.soldiers = 6
		squads.set_post(s.id, "west_gate")
	main.get_node("FirstEncounterSpawner3D").set_count(0)
	time.advance(time.get_phase_duration() + 0.1)
	await _physics(5)
	gate = DefensePosts3D.gate_of(self, "west_gate")
	_check(gate != null and gate.is_closed(), "the west gate is closed at night")
	await _physics(170)   # 닫힌 문이 길에 반영될 때까지

	# ── 1. 자리 ──
	var roster := get_first_node_in_group("mercenary_roster_3d")
	var units: Array = get_nodes_in_group("mercenaries_3d").filter(func(u): return not u.on_wall)
	var spare := units.filter(func(u): return u.reserve)
	var line := units.filter(func(u): return not u.reserve)
	_check(squads.squads.size() > 0 and line.size() == squads.squads.size() * 4 + 3 and spare.size() == squads.squads.size() * 2,
		"two of six soldiers per squad stay back, everyone else holds the gate (%d/%d)" % [line.size(), spare.size()])
	var bad := []
	for u in units:
		var p := gate.to_local(u.defense_point)
		var melee: bool = not u.merc_data.is_ranged()
		var fine: bool = p.z > 35.0 if u.reserve else (absf(p.x) >= 3.0 and p.z >= 5.0 and p.z <= (13.5 if melee else 20.5))
		if not u.reserve and not melee:   # 어두워도 문 앞(문에서 4 바깥)에 닿는다. 한 걸음(HOLD_STEP)은 나와도 된다
			fine = fine and u.defense_point.distance_to(_at(0, -4)) <= u._attack_range() * NightLight3D.DARK_RANGE + u.HOLD_STEP
		if not fine or u._in_gateway():
			bad.append([u.merc_data.id, p])
	_check(bad.is_empty(), "melee stand just inside, ranged reach the ground outside, the gateway stays clear %s" % str(bad))
	var closest := INF
	for i in units.size():
		for j in i:
			closest = minf(closest, units[i].defense_point.distance_to(units[j].defense_point))
	_check(closest > 1.5, "every unit has its own place (closest pair %.1f)" % closest)

	for post in ["west_gate", "north_gate", "east_gate", "south_gate"]:   # 네 성문 모두 건물에 걸려 겹치지 않는다
		var g := DefensePosts3D.gate_of(self, post)
		var places := []
		for row in [[0, 12], [1, 4], [2, 8]]:
			for k in row[1]:
				places.append(g.to_local(DefensePosts3D.hold_spot(self, g, DefensePosts3D.zone_of(post), row[0], k)))
		var apart := INF
		for i in places.size():
			for j in i:
				apart = minf(apart, places[i].distance_to(places[j]))
		_check(apart > 1.2 and places.all(func(p): return p.z > 4.5), "%s has separate places on the inner side (%.1f)" % [post, apart])
	var small := [0, 0]
	for k in 5:   # 병사 둘뿐인 부대 다섯: 그래도 예비가 있다
		for n in 2:
			small[int(squads.hold_place(squads.squads[k].id, n, 2, MercenaryData.MercClass.SWORDSMAN, "west_gate") == Vector3.INF)] += 1
	_check(small == [7, 3], "five squads of two still leave three soldiers in reserve %s" % str(small))

	# ── 2. 추격 제한 ──
	var sword: MercenaryActor3D = roster.get_actor("gh_0")
	var out := _foe("gh_out", _at(0, -5))
	await _physics(60)
	_check(line.all(func(u): return u.merc_data.is_ranged() or u.get_target() == null), "melee do not run at a foe behind the closed gate")
	_check(line.any(func(u): return u.merc_data.is_ranged() and u.get_target() == out), "archers shoot the foe outside the gate")
	gate.set_open(true)
	var t := 0
	while sword.get_target() != out and t < 600:
		await physics_frame
		t += 1
	_check(sword.get_target() == out, "an open gate lets the front row meet a foe at the threshold")
	_check(spare.all(func(u): return u.get_target() == null), "the reserve does not run out through the gate")
	out.global_position = _at(6, -15)
	for u in line:
		u._target = null
		u._state_to(u.MercState.IDLE)
	EnemyGrid3D.invalidate()
	var mate: MercenaryActor3D = line.filter(func(u): return u != sword and not u.merc_data.is_ranged())[0]
	_check(sword._resolve_priority_target() == null, "a foe 15 outside that fights nobody is left alone")
	out._target = mate
	_check(sword._resolve_priority_target() == out, "a foe shooting my neighbour from there is met together")
	out._target = null
	out.global_position = _at(0, -40)
	await _physics(420)
	_check(line.all(func(u): return gate.to_local(u.global_position).z > 0.0) and not sword._in_gateway(), "nobody chases it far outside; the front row is back inside")
	out._target = sword   # 멀리서 나를 때리는 적
	out.global_position = _at(0, -18)
	await _physics(30)
	_check(sword.get_target() == out, "a foe that is hitting me is still answered beyond the gate limit")
	await _gone([out])
	line[1].global_position = _at(0.5, 9)   # 문길 한가운데 멈춰 섰다
	await _physics(420)
	var blocking := line.filter(func(u): return u._in_gateway()).map(func(u): return [u.merc_data.id, gate.to_local(u.global_position)])
	_check(blocking.is_empty(), "nobody keeps standing in the gateway after a fight %s" % str(blocking))
	gate.set_open(false)
	await _physics(240)

	# ── 3. 돕기와 예비 ──
	var helper: MercenaryActor3D = spare[0]
	var home := helper.defense_point
	var front: Vector3 = home - _at(0, 0)
	var ally: MercenaryActor3D = line[0]
	ally.set_physics_process(false)
	var spot := home + Vector3(0, 0, 30.0 if front.z <= 0.0 else -30.0)
	ally.global_position = spot + Vector3(0, 0, 8.0 if spot.z < home.z else -8.0)
	helper.hold_at(null)
	helper.global_position = home
	helper._target = null
	var hit := _foe("gh_hit", spot)
	EnemyGrid3D.invalidate()
	_check(helper._resolve_priority_target() == null, "a foe 30 away that fights nobody is left alone")
	hit._target = ally
	_check(helper._resolve_priority_target() == hit, "a foe hitting an ally nearby is helped against")
	hit.global_position = home + (spot - home).normalized() * 40.0
	ally.global_position = hit.global_position
	EnemyGrid3D.invalidate()
	_check(helper._resolve_priority_target() == null, "help stops at a distance from my own place")
	hit.global_position = spot
	hit._target = null
	helper.hold_at(gate, true)
	EnemyGrid3D.invalidate()
	_check(helper._resolve_priority_target() == hit, "the reserve goes after a foe that got past the front row")

	hit._target = null
	sword.global_position = spot + Vector3(5, 0, 0)
	sword._target = null
	EnemyGrid3D.invalidate()
	_check(sword._resolve_priority_target() == hit, "a gate holder far from the gate still fights a foe right next to it")

	# ── 4. 플레이어의 명령이 먼저다 ──
	hit._target = ally
	helper.move_to_point(home)
	helper._target = null
	_check(helper.hold_gate == null and helper._resolve_priority_target() == null, "a unit the player sent to a point stays there")
	await _gone([hit])
	ally.set_physics_process(true)
	DefensePosts3D.assign_merc(self, "gh_0", "square")
	_check(sword.hold_gate == null and sword.defense_point.distance_to(DefensePosts3D.point_of(self, "square")) < 30.0, "a unit posted to the square goes to the square")
	DefensePosts3D.assign_merc(self, "gh_0", "north_gate")
	_check(sword.hold_gate != null and sword.hold_gate.get_direction() == "north" and sword.hold_gate.to_local(sword.defense_point).z > 3.0,
		"another gate gets the same places, on its inner side")
	print("RESULT checks=%d failures=%d" % [checks, failures])
	quit(1 if failures > 0 else 0)
