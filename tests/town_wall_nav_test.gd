extends SceneTree

## 통합(2026-10-27) 성벽 내비게이션 검증: 지면 + TownWall3D + TownFill3D만 둔 최소 장면에서
## NavigationManager3D로 bake한 뒤, 사방 출현 지점에서 광장까지 경로가 성문을 통해서만 나는지 본다.
## (main_3d 전체 장면의 headless map 동기화 이상과 분리해 성벽 collider 계약만 검사한다.)

## 광장 남쪽 보행 고리(가운데는 분수대 collider가 막는다).
const PLAZA := Vector3(1.5, 0.0, 6.0)
const KEEP_FRONT := Vector3(25.0, 0.0, 5.5)
## 3D 외곽 링(MapLayout3D)으로 옮긴 적 출현 지점: 북·남·동·서
const SPAWNS := [Vector3(-45, 0, -324), Vector3(45, 0, 324), Vector3(324, 0, -45), Vector3(-324, 0, 45)]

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
	box.size = Vector3(760, 1, 760)
	shape.shape = box
	shape.position = Vector3(0, -0.5, 0)
	ground.add_child(shape)
	_world.add_child(ground)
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
	_check(_wall.get_segment_count() > 40, "fortress walls build outer/inner/citadel segments (got %d)" % _wall.get_segment_count())
	_check(_wall.get_gate_centers().size() == 6, "fortress has 4 outer + 1 inner + 1 estate gate (got %d)" % _wall.get_gate_centers().size())
	var expected := MapLayout3D.outer_spawn_candidates()
	_check(WorldCoords3D.to_world_xz(expected["west"]).is_equal_approx(SPAWNS[3]),
		"test spawns match MapLayout3D outer-ring spawn candidates")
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
	# 북쪽 외성벽 바로 바깥 -> 안쪽은 성문을 돌아가야 하므로 직선거리보다 길어야 한다.
	var outside := Vector3(-20, 0, -57)
	var inside := Vector3(-14, 0, -43)
	var p2 := NavigationServer3D.map_get_path(map, outside, inside, true)
	var length := 0.0
	for i in range(1, p2.size()):
		length += p2[i - 1].distance_to(p2[i])
	_check(p2.size() > 0 and length > 30.0, "wall blocks the straight line (detour %.1f > 30)" % length)
	print("TOWN_WALL_NAV_RESULT=%s" % ("PASS" if _fails == 0 else "FAIL"))
	quit(0 if _fails == 0 else 1)
	return true


## 경로 선분이 어떤 성벽 변을 넘는다면 그 지점이 그 고리의 성문 통로 안이어야 한다.
func _crosses_only_gates(path: PackedVector3Array) -> bool:
	for i in range(1, path.size()):
		var a := Vector2(path[i - 1].x, path[i - 1].z)
		var b := Vector2(path[i].x, path[i].z)
		for ring in FortressLayout3D.RINGS:
			var half_open: float = TownWall3D.gate_half_open(ring) + 0.5
			for e in FortressLayout3D.ring_edges(ring):
				var hit = Geometry2D.segment_intersects_segment(a, b, e[0], e[1])
				if hit == null:
					continue
				var through_gate := false
				for g in ring["gates"]:
					if (hit as Vector2).distance_to(g) <= half_open:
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
