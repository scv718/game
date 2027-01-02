extends Node3D
class_name VillagerLife3D

## 낮에는 일반병 수에 맞춰 주민 여섯 외형을 순환한다. 밤에는 귀가한 뒤 사라진다.
## 3D 몸체와 대기·보행을 먼저 사용하고, 자산이 빠진 외형은 기존 도트 시트로 표시한다.
## 주민은 충돌체가 없으며 전투와 클릭에 참여하지 않는다.
## 가게 NPC·낮 성문 경비는 TownNpcs3D(이 노드의 자식)가 맡는다.

const MAX_COUNT := 40
const WALK_SPEED := 4.5
const PAUSE_MIN := 1.5
const PAUSE_MAX := 5.0
const ARRIVE_DIST := 0.6
const CHECK_INTERVAL := 3.0
## 밤에 집까지 못 가도 이 시간이 지나면 사라진다.
const HOME_TIMEOUT := 12.0
const PLAZA_SPREAD := 9.0
const RESIDENT_LOOKS := ["resident_farmer", "resident_housewife", "resident_elder", "resident_porter", "resident_redhair", "resident_granny"]

var villagers: Array = []
var _rng := RandomNumberGenerator.new()
var _check_left := 0.5
var _night := false
var _night_elapsed := 0.0


class Villager:
	var node: Node3D
	var visual: Node3D
	var sprite: AnimatedSprite3D
	var model: VillageBody3D
	var home: Vector3
	var goal: Vector3
	var path := PackedVector3Array()
	var path_i := 0
	var pause := 0.0
	var facing := Vector3.BACK
	var going_home := false


func _ready() -> void:
	add_to_group("villager_life_3d")
	add_child(TownNpcs3D.new())
	_rng.randomize()
	var time := get_node_or_null("/root/GameTime")
	if time != null:
		time.phase_changed.connect(_on_phase_changed)
		_night = time.get_phase() == time.Phase.NIGHT


func _on_phase_changed(phase: int, _day: int) -> void:
	var time := get_node_or_null("/root/GameTime")
	_night = time != null and phase == time.Phase.NIGHT
	_night_elapsed = 0.0
	if _night:
		for v in villagers:
			v.going_home = true
			v.pause = 0.0
			# 도시가 넓어 낮에 멀리 간 주민은 가장 가까운 집으로 들어간다.
			for house: Node3D in _homes():
				if WorldCoords3D.distance_xz(house.global_position, v.node.global_position) < WorldCoords3D.distance_xz(v.home, v.node.global_position):
					v.home = _ground_point(house.global_position)
			_route(v, v.home)
	else:
		_check_left = 0.0


func target_count() -> int:
	var roster := get_tree().get_first_node_in_group("squad_roster_3d")
	if roster == null:
		return 0
	return mini(int(roster.total_soldiers()), MAX_COUNT)


func _process(delta: float) -> void:
	if _night:
		_night_elapsed += delta
	else:
		_check_left -= delta
		if _check_left <= 0.0:
			_check_left = CHECK_INTERVAL
			_fill()
	for v in villagers.duplicate():
		_step(v, delta)


func _fill() -> void:
	var houses := _homes()
	if houses.is_empty() or not _nav_ready():
		return
	var want := target_count()
	while villagers.size() > want:
		_remove(villagers.back())
	while villagers.size() < want:
		var house: Node3D = houses[int(fposmod(villagers.size() * 0.618034, 1.0) * houses.size())]   # 온 도시에 고루
		_spawn(_ground_point(house.global_position))


## 일꾼 자리를 주는 민가와 풍경 민가 모두에 주민이 산다.
func _homes() -> Array:
	return (get_tree().get_nodes_in_group("houses_3d") + get_tree().get_nodes_in_group("town_homes_3d")).filter(func(h): return not SiegeTarget3D.is_destroyed(h))


func _spawn(home: Vector3) -> void:
	var v := Villager.new()
	v.home = home
	v.goal = home
	v.node = Node3D.new()
	v.node.name = "Villager%d" % villagers.size()
	v.node.add_to_group("villagers_3d")
	add_child(v.node)
	v.node.global_position = home
	v.visual = Node3D.new()
	v.visual.name = "Visual"
	v.node.add_child(v.visual)
	var look := resident_look(villagers.size())
	v.model = VillageBody3D.resident(v.visual, look, villagers.size())
	if v.model == null:
		v.sprite = MercSprite3D.attach(v.visual, null, look)
	v.pause = _rng.randf_range(0.0, PAUSE_MAX)
	villagers.append(v)


## i번째 주민 외형. 3D 모델이나 시트가 있는 주민 외형만 돌아가며 쓰고, 없으면 병사 차림.
static func resident_look(i: int) -> String:
	var looks := RESIDENT_LOOKS.filter(func(l): return VillageBody3D.has_model(l) or ResourceLoader.exists(MercSprite3D.sheet_path(l)))
	if looks.is_empty():
		return SquadRoster3D.soldier_look(SquadRoster3D.is_archer_slot(i))
	return looks[i % looks.size()]


func _step(v: Villager, delta: float) -> void:
	if v.going_home and _night_elapsed > HOME_TIMEOUT:
		_remove(v)
		return
	if v.path_i >= v.path.size():
		if v.going_home:
			_remove(v)
			return
		_animate(v, 0.0, delta)
		v.pause -= delta
		if v.pause <= 0.0:
			_route(v, _next_destination(v))
			v.pause = _rng.randf_range(PAUSE_MIN, PAUSE_MAX)
		return
	var pos := v.node.global_position
	var goal := WorldCoords3D.flatten(v.path[v.path_i])
	var to := goal - pos
	to.y = 0.0
	if to.length() <= ARRIVE_DIST:
		v.path_i += 1
		return
	var dir := to.normalized()
	v.facing = dir
	v.node.global_position = WorldCoords3D.flatten(pos + dir * minf(WALK_SPEED * delta, to.length()))
	_animate(v, WALK_SPEED, delta)


func _animate(v: Villager, speed: float, delta: float) -> void:
	if v.model != null:
		v.model.step(v.facing, speed, delta)
	else:
		MercSprite3D.update(v.sprite, v.facing, speed)


func _route(v: Villager, dest: Vector3) -> void:
	var map := _nav_map()
	if map == RID():
		v.path = PackedVector3Array([dest])
	else:
		v.path = NavigationServer3D.map_get_path(map, v.node.global_position, dest, true)
	v.path_i = 0


## 후보 셋 가운데 다른 주민들의 목적지에서 가장 먼 곳. 한 골목에 몰리지 않게 한다.
func _next_destination(v: Villager) -> Vector3:
	var best := v.home
	var room := -1.0
	for i in 3:
		var at := _somewhere()
		var gap := INF
		for other: Villager in villagers:
			if other != v:
				gap = minf(gap, WorldCoords3D.distance_xz(other.goal, at))
		if gap > room:
			room = gap
			best = at
	v.goal = best
	return _ground_point(best)


## 장터 광장, 성 안 길, 시설 마당, 대저택 앞, 집 앞 가운데 한 곳.
func _somewhere() -> Vector3:
	var roll := _rng.randf()
	if roll < 0.2:
		return _around(Vector2(FortressLayout3D.PLAZA.x, FortressLayout3D.PLAZA.y), PLAZA_SPREAD)
	if roll < 0.65:
		return _on_street()
	if roll < 0.75:
		return _around(FortressLayout3D.POST_POINTS.manor, PLAZA_SPREAD)
	var nodes := _homes() if roll > 0.9 else get_tree().get_nodes_in_group("core_buildings_3d") + get_tree().get_nodes_in_group("service_buildings_3d")
	return _on_street() if nodes.is_empty() else (nodes[_rng.randi() % nodes.size()] as Node3D).global_position


func _around(at: Vector2, spread: float) -> Vector3:
	return Vector3(at.x + _rng.randf_range(-spread, spread), 0.0, at.y + _rng.randf_range(-spread, spread))


## 성 안 길 위의 한 점(긴 길일수록 자주).
func _on_street() -> Vector3:
	var streets := FortressLayout3D.ROADS.filter(func(r): return FortressLayout3D.inside_town(r[0].lerp(r[1], 0.1)) and FortressLayout3D.inside_town(r[0].lerp(r[1], 0.9)))
	var left := _rng.randf() * float(streets.reduce(func(sum, r): return sum + r[0].distance_to(r[1]), 0.0))
	for r in streets:
		var span: float = r[0].distance_to(r[1])
		if left <= span:
			var side: Vector2 = (r[1] - r[0]).normalized().orthogonal() * _rng.randf_range(-0.8, 0.8) * float(r[2])
			return _around(r[0].lerp(r[1], left / span) + side, 0.0)
		left -= span
	return _around(Vector2(FortressLayout3D.PLAZA.x, FortressLayout3D.PLAZA.y), PLAZA_SPREAD)


## 건물 위치에서 가장 가까운 걸을 수 있는 땅(건물 앞 길가). 길찾기 면은 지붕 위에도 있으므로
## 건물 둘레를 돌며 지면 높이(GROUND_MAX_Y 이하)로 붙는 점만 쓴다.
const GROUND_MAX_Y := 1.0
const RING_RADII := [0.0, 4.0, 6.0, 8.0, 11.0, 14.0]

func _ground_point(p: Vector3) -> Vector3:
	var map := _nav_map()
	var base := WorldCoords3D.flatten(p)
	if map == RID():
		return base
	for r in RING_RADII:
		var radius := float(r)
		var steps := 1 if radius == 0.0 else 12
		var start := _rng.randi() % steps
		for k in steps:
			var a := TAU * float((start + k) % steps) / steps
			var probe: Vector3 = base + Vector3(cos(a), 0.0, sin(a)) * radius
			var hit := NavigationServer3D.map_get_closest_point(map, probe)
			if hit != Vector3.ZERO and hit.y <= GROUND_MAX_Y and WorldCoords3D.distance_xz(hit, probe) < 1.5:
				return WorldCoords3D.flatten(hit)
	return base


## 길찾기 면이 다 구워졌는지(처음 몇 프레임은 비어 있어 원점만 돌려준다).
func _nav_ready() -> bool:
	var map := _nav_map()
	return map != RID() and NavigationServer3D.map_get_closest_point(map, Vector3(FortressLayout3D.PLAZA.x, 0.0, FortressLayout3D.PLAZA.y)) != Vector3.ZERO


func _nav_map() -> RID:
	var nav := get_tree().get_first_node_in_group(NavigationPolicy3D.SERVICE_GROUP)
	if nav == null or not nav.has_method("get_navigation_map"):
		return RID()
	return nav.get_navigation_map()


func _remove(v: Villager) -> void:
	villagers.erase(v)
	if is_instance_valid(v.node):
		v.node.queue_free()
