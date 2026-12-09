extends SceneTree

## 통합(2026-10-27) 분지 내비게이션 검증: 지면 + TownWall3D + TownFill3D만 둔 최소 장면에서
## NavigationManager3D로 bake한 뒤, 사방 출현 지점에서 광장까지 경로가 성문을 통해서만 나는지 본다.
## (main_3d 전체 장면의 headless map 동기화 이상과 분리해 성벽 collider 계약만 검사한다.)

## 광장 남쪽 보행 고리(가운데는 분수대 collider가 막는다).
const PLAZA := Vector3(0.0, 0.0, 7.8)
const KEEP_FRONT := Vector3(0.0, 0.0, -42.0)
## 3D 분지 배치(MapLayout3D)의 적 출현 지점: 북·남·동·서. 2026-12-10: 마을 넓이 2배(11-29) 뒤 좌표가 바뀌어
## 하드코딩 대신 MapLayout3D.outer_spawn_candidates()에서 읽는다(서쪽이 마지막).
var SPAWNS: Array = []

var _frame := 0
var _fails := 0
var _world: Node3D
var _nav: Node3D
var _wall: Node3D
var _fill: Node3D


func _initialize() -> void:
	_world = Node3D.new()
	root.add_child(_world)
	var ground := StaticBody3D.new()
	ground.collision_layer = CollisionLayers3D.GROUND
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(WorldCoords3D.WORLD_HALF_UNITS * 2.0, 1, WorldCoords3D.WORLD_HALF_UNITS * 2.0)
	shape.shape = box
	shape.position = Vector3(0, -0.5, 0)
	ground.add_child(shape)
	_world.add_child(ground)
	var cands := MapLayout3D.outer_spawn_candidates()
	for dir in ["north", "south", "east", "west"]:
		SPAWNS.append(WorldCoords3D.to_world_xz(cands[dir]))
	_wall = TownWall3D.new()
	_world.add_child(_wall)
	_fill = TownFill3D.new()
	_world.add_child(_fill)
	_nav = (load("res://scripts/navigation_manager_3d.gd") as GDScript).new()
	_nav.set_parse_root(_world)
	_world.add_child(_nav)
	_nav.rebuild_navigation()


func _physics_process(_d: float) -> bool:
	_frame += 1
	# bake 결과가 navigation map에 동기화될 때까지 몇 physics 프레임 기다린다.
	if _frame < 60:
		return false
	_check(_wall.get_segment_count() > 10, "town wall and estate wall build segments (got %d)" % _wall.get_segment_count())
	# 성채 담장 성문은 둘(a287fe1 영주 저택 담장: 서쪽 앞문·동쪽 뒷문).
	_check(_wall.get_gate_centers().size() == FortressLayout3D.TOWN_GATES.size() + FortressLayout3D.ESTATE_GATES.size(),
		"4 town gates + 2 estate gates (got %d)" % _wall.get_gate_centers().size())
	_check(SPAWNS.size() == 4 and SPAWNS.all(func(p): return absf(p.x) < WorldCoords3D.WORLD_HALF_UNITS and absf(p.z) < WorldCoords3D.WORLD_HALF_UNITS),
		"MapLayout3D outer-ring spawn candidates lie inside the world (%s)" % str(SPAWNS))
	_check(_fill.get_skipped_count() == 0, "town fill places every layout entry off roads/core (skipped %d)" % _fill.get_skipped_count())
	var map: RID = _nav.get_navigation_map()
	for sp in SPAWNS:
		var path := NavigationServer3D.map_get_path(map, sp, PLAZA, true)
		var reached: bool = path.size() > 0 and path[path.size() - 1].distance_to(PLAZA) < 1.0
		_check(reached, "spawn %s reaches the plaza" % sp)
		_check(_crosses_only_gates(path), "path from %s crosses walls only through gates" % sp)
	# 거점(성채 안)까지도 성채 문으로만 들어간다.
	var keep_path := NavigationServer3D.map_get_path(map, SPAWNS[3], KEEP_FRONT, true)
	_check(keep_path.size() > 0 and keep_path[keep_path.size() - 1].distance_to(KEEP_FRONT) < 1.0,
		"west spawn reaches the manor front inside the estate wall")
	_check(_crosses_only_gates(keep_path), "manor path passes the inner wall and estate wall only through gates")
	print("TOWN_WALL_NAV_RESULT=%s" % ("PASS" if _fails == 0 else "FAIL"))
	quit(0 if _fails == 0 else 1)
	return true


## 경로 선분이 어떤 성벽 변을 넘는다면 그 지점이 그 고리의 성문 통로 안이어야 한다.
func _crosses_only_gates(path: PackedVector3Array) -> bool:
	for i in range(1, path.size()):
		var a := Vector2(path[i - 1].x, path[i - 1].z)
		var b := Vector2(path[i].x, path[i].z)
		for ring in FortressLayout3D.RINGS:
			for e in FortressLayout3D.ring_edges(ring):
				var hit = Geometry2D.segment_intersects_segment(a, b, e[0], e[1])
				if hit == null:
					continue
				var through_gate := false
				for g in ring["gates"]:
					if (hit as Vector2).distance_to(g) <= TownWall3D.gate_half_open(ring, g) + 0.5:
						through_gate = true
				if not through_gate:
					return false
	return true


func _check(ok: bool, msg: String) -> void:
	if ok:
		print("PASS: ", msg)
	else:
		_fails += 1
		print("FAIL: ", msg)
