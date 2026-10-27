extends SceneTree

## 통합(2026-10-27) 성벽 내비게이션 검증: 지면 + TownWall3D + TownFill3D만 둔 최소 장면에서
## NavigationManager3D로 bake한 뒤, 사방 출현 지점에서 광장까지 경로가 성문을 통해서만 나는지 본다.
## (main_3d 전체 장면의 headless map 동기화 이상과 분리해 성벽 collider 계약만 검사한다.)

## 광장 남쪽 보행 고리(가운데는 분수대 collider가 막는다).
const PLAZA := Vector3(1.5, 0.0, 6.0)
const SPAWNS := [Vector3(-25, 0, -180), Vector3(25, 0, 180), Vector3(180, 0, -25), Vector3(-180, 0, 25)]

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
	box.size = Vector3(420, 1, 420)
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
	_check(_wall.get_segment_count() == 24, "town wall builds 24 straight/broken segments (got %d)" % _wall.get_segment_count())
	_check(_fill.get_skipped_count() == 0, "town fill places every layout entry off roads/core (skipped %d)" % _fill.get_skipped_count())
	var map: RID = _nav.get_navigation_map()
	for sp in SPAWNS:
		var path := NavigationServer3D.map_get_path(map, sp, PLAZA, true)
		var reached: bool = path.size() > 0 and path[path.size() - 1].distance_to(PLAZA) < 1.0
		_check(reached, "spawn %s reaches the plaza" % sp)
		_check(_crosses_only_gates(path), "path from %s enters the town only through a gate" % sp)
	# 성벽 직선 구간 바로 바깥 -> 안쪽은 성문을 돌아가야 하므로 직선거리보다 길어야 한다.
	var outside := Vector3(-20, 0, -42)
	var inside := Vector3(-20, 0, -26)
	var p2 := NavigationServer3D.map_get_path(map, outside, inside, true)
	var length := 0.0
	for i in range(1, p2.size()):
		length += p2[i - 1].distance_to(p2[i])
	_check(p2.size() > 0 and length > 30.0, "wall blocks the straight line (detour %.1f > 30)" % length)
	print("TOWN_WALL_NAV_RESULT=%s" % ("PASS" if _fails == 0 else "FAIL"))
	quit(0 if _fails == 0 else 1)
	return true


## 경로 선분이 성벽선(|x| 또는 |z| = 36)을 넘는 지점이 모두 성문 통로(축 ±3) 안인지.
func _crosses_only_gates(path: PackedVector3Array) -> bool:
	var half := TownWall3D.HALF
	for i in range(1, path.size()):
		var a := path[i - 1]
		var b := path[i]
		for axis in [0, 2]:
			var other: int = 2 - axis
			for sgn in [-1.0, 1.0]:
				var line: float = sgn * half
				var da: float = a[axis] - line
				var db: float = b[axis] - line
				if da * db < 0.0:
					var t: float = da / (da - db)
					var cross: float = lerpf(a[other], b[other], t)
					# 이 성벽 면 범위 안에서 넘었는데 성문 밖이면 실패
					if absf(cross) <= half and absf(cross) > TownWall3D.GATE_OPEN / 2.0:
						return false
	return true


func _check(ok: bool, msg: String) -> void:
	if ok:
		print("PASS: ", msg)
	else:
		_fails += 1
		print("FAIL: ", msg)
