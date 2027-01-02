extends SceneTree

## 성문 길목 지도(2026-12-26): 성문 여닫기·붕괴·수리가 전체 재굽기 없이 길 지도에 반영되는지 실제로 걸어서 본다.
##  1. 열린 세 성문을 용병·일꾼·주민이 양방향으로 지나간다(멈춤·되돌아감 없이). 다리(PassageLink)는 꺼서 지도만으로 본다.
##  2. 닫힌 문은 아무도 못 지나가고, 적은 문을 때린다.
##  3. 부서진 문으로 적이 들어오고, 수리하면 다시 막힌다. 무너진 성벽도 같다(이쪽은 전체 재굽기).
##  4. 전체 재굽기 도중에 여닫은 성문은 마지막 상태를 따른다.

const FAR := 14.0

var checks := 0
var failures := 0
var main: Node
var world: Node3D
var nav: NavigationManager3D
var keep: Vector3
var gates: Array = []
var life: Node


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
	print(("PASS: " if ok else "FAIL: ") + label)


func _frames(n: int) -> void:
	for i in n:
		await physics_frame


## 성문 기준 자리. z < 0 = 성 밖.
func _at(gate: Node3D, x: float, z: float) -> Vector3:
	return WorldCoords3D.flatten(gate.to_global(Vector3(x, 0, z)))


func _z(gate: Node3D, unit: Node3D) -> float:
	return gate.to_local(unit.global_position).z


func _links_off() -> void:
	for g in gates:
		g._nav_link.enabled = false


## 길 지도(비동기 반영)가 바뀔 때까지. 성문 길목은 1초 안쪽, 전체 재굽기는 10초 안팎.
func _until(ok: Callable, seconds: float) -> bool:
	var t0 := Time.get_ticks_msec()
	while not ok.call():
		if Time.get_ticks_msec() - t0 > seconds * 1000.0:
			return false
		await physics_frame
	return true


func _passable(gate: Node3D) -> bool:
	return _direct(_at(gate, 0, FAR), _at(gate, 0, -FAR))


## 다른 문이나 구멍으로 돌아가지 않고 곧장 이어지는가.
func _direct(from: Vector3, to: Vector3) -> bool:
	var path := NavigationServer3D.map_get_path(nav.get_navigation_map(), from, to, true)
	var total := 0.0
	for i in range(1, path.size()):
		total += path[i].distance_to(path[i - 1])
	return not path.is_empty() and WorldCoords3D.distance_xz(path[path.size() - 1], to) < 2.0 and total < FAR * 4.0


func _set_gates(open: bool) -> void:
	for g in gates:
		g.set_open(open)
	_links_off()
	var ok := await _until(func(): return gates.all(func(g): return _passable(g) == open), 10.0)
	_check(ok, "the path map shows every gate %s" % ("open" if open else "closed"))
	await _frames(5)


func _merc(gate: Node3D) -> MercenaryActor3D:
	var a: MercenaryActor3D = load("res://scenes/mercenary_3d.tscn").instantiate()
	a.merc_data = MercenaryData.new("gm_" + gate.get_direction(), "용병 " + gate.get_direction())
	world.add_child(a)
	return a


func _worker() -> Node3D:
	var w: Node3D = load("res://scenes/farmer_3d.tscn").instantiate()
	world.add_child(w)
	return w


func _villager(at: Vector3):
	life._spawn(at)
	return life.villagers.back()


func _send(unit: Dictionary, dest: Vector3) -> void:
	unit.dest = dest
	match unit.kind:
		"용병": unit.node.order_move(dest)
		"일꾼": unit.node.begin_move_to(dest)
		"주민":
			life._route(unit.villager, dest)
			unit.villager.pause = 1.0e9


## 세 성문에서 동시에 건넌다. side = 떠나는 쪽(+1 안, -1 밖).
func _cross(units: Array, side: float) -> void:
	for u in units:
		u.node.global_position = _at(u.gate, u.x, FAR * side)
	await _frames(3)
	for u in units:
		u.merge({"done": 0, "still": 0, "worst": 0, "back": 0.0, "best": INF, "last": u.node.global_position}, true)
		_send(u, _at(u.gate, u.x, -FAR * side))
	for tick in 20 * 60:
		await physics_frame
		var left := 0
		for u in units:
			if u.done > 0:
				continue
			var z: float = _z(u.gate, u.node) * side
			if WorldCoords3D.distance_xz(u.node.global_position, u.dest) < 1.5:
				u.done = tick
				continue
			left += 1
			if absf(z) < FAR - 2.0:
				u.still = u.still + 1 if WorldCoords3D.distance_xz(u.node.global_position, u.last) < 0.005 else 0
				u.worst = maxi(u.worst, u.still)
				u.best = minf(u.best, z)
				u.back = maxf(u.back, z - u.best)
			u.last = u.node.global_position
		if left == 0:
			break
	for u in units:
		_check(u.done > 0 and u.worst <= 30 and u.back < 0.3, "%s %s %s (%.1f초, 가장 오래 멈춤 %d틱, 되돌아감 %.2f)" % [
			u.gate.get_direction(), u.kind, "나감" if side > 0.0 else "들어옴", u.done / 60.0, u.worst, u.back])


## dir가 비면 맡은 성문이 없는 적: 닫힌 문을 부수러 가지 않고 길이 나는 대로 거점에 간다.
func _raider(dir: String, at: Vector3, siege: bool) -> EnemyActor3D:
	var e: EnemyActor3D = load("res://scenes/enemy_3d.tscn").instantiate()
	e.setup("gm_%d" % randi(), "Raider", dir)
	e.records_death = false
	e.siege_enabled = siege
	e.max_hp = 100000
	e.position = at
	world.add_child(e)
	e.set_route([], keep)
	return e


func _run() -> void:
	seed(7)
	root.get_node("GameTime").set_auto_advance(false)
	root.get_node("ThreatSystem").set_auto_grow(false)
	main = load("res://scenes/main_3d.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	await _frames(30)
	world = get_first_node_in_group("world3d")
	nav = get_first_node_in_group("navigation_3d")
	keep = WorldCoords3D.flatten(main.get_node("World3D/Keep").global_position)
	gates = get_nodes_in_group("gates_3d").filter(func(g): return "passage_size" in g)
	life = get_first_node_in_group("villager_life_3d")
	life._check_left = INF
	_check(gates.size() == 3, "three town gates")
	await _until(func(): return not nav._async_bake_active and not nav._rebuild_pending, 40.0)
	_check(gates.all(func(g): return nav._gates.has(g) and nav._gates[g].open.get_polygon_count() > 0 and nav._gates[g].closed.get_polygon_count() > 0), "every gate has its own passage map")
	var bakes := nav.nav_rebuild_count
	for g in gates:
		g.set_open(false)
	await _set_gates(true)

	# ── 1. 열린 문 ──
	var units := []
	for g in gates:
		units.append({"gate": g, "kind": "용병", "node": _merc(g), "x": -1.2})
		units.append({"gate": g, "kind": "일꾼", "node": _worker(), "x": 1.2})
		var v = _villager(_at(g, 0, FAR))
		units.append({"gate": g, "kind": "주민", "node": v.node, "villager": v, "x": 0.0})
	await _cross(units, 1.0)
	await _cross(units, -1.0)

	# ── 2. 닫힌 문 ──
	await _set_gates(false)
	for side in [1.0, -1.0]:
		for u in units:
			u.node.global_position = _at(u.gate, u.x, FAR * side)
		await _frames(3)
		for u in units:
			u.near = INF
			_send(u, _at(u.gate, u.x, -FAR * side))
		for i in 6 * 60:
			await physics_frame
			for u in units:
				u.near = minf(u.near, _z(u.gate, u.node) * side)
		for kind in ["용병", "일꾼", "주민"]:
			var of: Array = units.filter(func(u): return u.kind == kind)
			_check(of.all(func(u): return u.near > 0.4), "닫힌 세 성문을 %s이 %s에서 못 지나간다 (문까지 %s)" % [kind, "안" if side > 0.0 else "밖", of.map(func(u): return snappedf(u.near, 0.1))])
	for u in units:   # 다음 장면에서 싸우지 않게 치운다
		if u.kind == "주민":
			life._remove(u.villager)
		else:
			u.node.queue_free()
	await _frames(3)
	var raiders := gates.map(func(g): return _raider(g.get_direction(), _at(g, 1, -FAR), true))
	var full: Array = gates.map(func(g): return g.current_hp)
	await _frames(8 * 60)
	for i in gates.size():
		_check(gates[i].current_hp < full[i] and _z(gates[i], raiders[i]) < -0.4, "%s: 적이 닫힌 문을 때리고 못 들어온다 (문 %d→%d, 적 z %.1f)" % [
			gates[i].get_direction(), full[i], gates[i].current_hp, _z(gates[i], raiders[i])])

	# ── 3. 부서진 문 ──
	for i in gates.size():
		raiders[i].siege_enabled = false
		gates[i].take_damage(999999)
		raiders[i]._calm_check_left = 0.0   # 부서지는 순간 한가해진 적: 기억해 둔 성문을 버리는지(전에는 문 가운데에 멈춰 섰다)
		raiders[i]._calm_left = 0.0
		raiders[i]._hit_recent = 0.0
	_links_off()
	var entered := await _until(func(): return range(gates.size()).all(func(i): return _z(gates[i], raiders[i]) > 4.0), 12.0)
	_check(gates.all(func(g): return g.is_breached()) and entered, "부서진 세 성문으로 적이 들어온다 (%s)" % str(range(gates.size()).map(func(i): return [snappedf(_z(gates[i], raiders[i]), 0.1), raiders[i].state, raiders[i]._nav_dest.snappedf(0.1), raiders[i].velocity.snappedf(0.1)])))
	for r in raiders:
		r.queue_free()
	for g in gates:
		g.restore(g.max_hp)
	_links_off()
	_check(await _until(func(): return gates.all(func(g): return not _passable(g)), 10.0), "수리한 성문은 길 지도에서 다시 막힌다")
	raiders = gates.map(func(g): return _raider(g.get_direction(), _at(g, 1, -FAR), false))
	await _frames(6 * 60)
	_check(range(gates.size()).all(func(i): return _z(gates[i], raiders[i]) < -0.4), "수리한 성문으로 적이 못 들어온다 (z %s)" % str(range(gates.size()).map(func(i): return snappedf(_z(gates[i], raiders[i]), 0.1))))
	for r in raiders:
		r.queue_free()
	await _frames(3)

	# ── 바뀐 직후(길 지도는 1초쯤 늦다): 열자마자 내보낸 용병은 포기하지 않고, 부서진 문 앞의 적은 열린 다른 문으로 돌아가지 않는다 ──
	for near in [4.0, FAR]:
		var mercs := gates.map(func(g): return _merc(g))
		for i in gates.size():
			mercs[i].global_position = _at(gates[i], 1.5, near)
		await _frames(20)
		for i in gates.size():
			gates[i].set_open(true)
			mercs[i].order_move(_at(gates[i], 0, -FAR))
		_links_off()
		var out := await _until(func(): return range(gates.size()).all(func(i): return _z(gates[i], mercs[i]) < -4.0), 12.0)
		_check(out, "문을 열자마자 내보낸 용병이 나간다 (안쪽 %.0f에서, z %s)" % [near, str(range(gates.size()).map(func(i): return snappedf(_z(gates[i], mercs[i]), 0.1)))])
		for a in mercs:
			a.queue_free()
		await _set_gates(false)
	var side_gate: Node3D = gates[0]
	var broken: Node3D = gates[1]
	side_gate.set_open(true)
	_links_off()
	await _until(func(): return _passable(side_gate), 10.0)
	var straight := _raider(broken.get_direction(), _at(broken, 2, -10), false)
	await _frames(30)
	broken.take_damage(999999)
	_links_off()
	var wide := [0.0]
	var came := await _until(func():
		wide[0] = maxf(wide[0], absf(broken.to_local(straight.global_position).x))
		return _z(broken, straight) > 4.0, 8.0)
	_check(came and wide[0] < 6.0, "부서진 문 앞의 적은 다른 문으로 돌지 않고 곧장 들어온다 (옆으로 %.1f)" % wide[0])
	straight.queue_free()
	broken.restore(broken.max_hp)
	await _set_gates(false)
	_check(nav.nav_rebuild_count == bakes, "여기까지 전체 재굽기가 없다 (%d→%d)" % [bakes, nav.nav_rebuild_count])

	# ── 3·4. 무너진 성벽(전체 재굽기)과 그 도중에 여닫은 성문 ──
	var west: Node3D = gates.filter(func(g): return g.get_direction() == "west")[0]
	var small: Node3D = gates.filter(func(g): return g.get_direction() == "small")[0]
	# 정문과 나란한 성벽 가운데 안팎이 비어 있는(바로 뒤에 집이 없는) 가장 가까운 구간.
	var map: RID = nav.get_navigation_map()
	var bare := func(w: Node3D) -> bool:
		return [-FAR, FAR].all(func(z):
			var p := WorldCoords3D.flatten(w.global_position + west.global_basis.z.normalized() * z)
			return WorldCoords3D.distance_xz(NavigationServer3D.map_get_closest_point(map, p), p) < 0.5)
	var walls := get_nodes_in_group("town_wall_segments_3d").filter(func(w): return absf(w.global_basis.z.normalized().dot(west.global_basis.z.normalized())) > 0.99 and float(w.get_meta("wall_length", 0.0)) > 10.0 and bare.call(w))
	walls.sort_custom(func(a, b): return a.global_position.distance_to(west.global_position) < b.global_position.distance_to(west.global_position))
	print("무너뜨릴 성벽: ", walls[0].global_position)
	var wall: Node3D = walls[0]
	SiegeTarget3D.damage(wall, 999999)
	_check(await _until(func(): return nav._async_bake_active, 5.0), "무너진 성벽은 전체 재굽기를 부른다")
	small.set_open(true)
	_links_off()
	var spot := func(z: float) -> Vector3: return WorldCoords3D.flatten(wall.global_position + west.global_basis.z.normalized() * z)
	var through := func() -> bool: return _direct(spot.call(-FAR), spot.call(FAR))
	_check(await _until(through, 60.0), "무너진 자리로 길이 난다")
	_check(_passable(small), "굽는 도중에 연 작은문은 결과가 놓인 뒤에도 열려 있다")
	_check(not _passable(west), "닫아 둔 서문은 그대로 막혀 있다")
	var r := _raider("", spot.call(-FAR), false)
	_check(await _until(func(): return west.to_local(r.global_position).z > 4.0, 15.0), "무너진 성벽으로 적이 들어온다 (z %.1f)" % west.to_local(r.global_position).z)
	r.queue_free()
	SiegeTarget3D._restore_paid(wall, SiegeTarget3D.max_hp(wall))
	_check(await _until(func(): return nav._async_bake_active, 5.0), "성벽 수리도 전체 재굽기를 부른다")
	small.set_open(false)
	_links_off()
	_check(await _until(func(): return not through.call(), 60.0), "수리한 성벽은 다시 막힌다")
	await _frames(60)
	_check(gates.all(func(g): return not _passable(g)), "굽는 도중에 닫은 작은문까지 모두 막혀 있다")
	r = _raider("", spot.call(-FAR), false)
	var nearest := INF   # 성벽 둘레를 돌아 들어올 수는 있다. 고친 자리만 본다
	for i in 6 * 60:
		await physics_frame
		nearest = minf(nearest, WorldCoords3D.distance_xz(r.global_position, wall.global_position))
	_check(nearest > 5.0, "수리한 성벽 자리로 적이 못 들어온다 (가장 가까이 %.1f)" % nearest)

	print("GATE_MAP checks=%d failures=%d" % [checks, failures])
	print("GATE_MAP_RESULT=" + ("PASS" if failures == 0 else "FAIL"))
	quit(1 if failures > 0 else 0)
