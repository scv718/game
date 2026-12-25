extends Node3D
class_name NavigationManager3D

## TASK-3D-001-5 Navigation3D 런타임 소유 노드.
## 기존 world.gd(Node2D + NavigationRegion2D + rebuild API)의 3D판 최소 구조다.
## NavigationPolicy3D가 규칙 단일 소스, 이 노드가 NavigationRegion3D/bake 실행 소유.
##
## - NavigationRegion3D를 자식으로 직접 생성하므로 scene 수정 없이
##   World3D Root(또는 테스트 런타임)에 add_child만으로 연결된다.
## - bake: parse root 하위의 static collider를 PARSED_GEOMETRY_STATIC_COLLIDERS로
##   파싱해 NavigationMesh를 만들고 region에 할당한다. mask/agent 치수는
##   NavigationPolicy3D 단일 소스만 사용한다.
## - rebuild API는 world.gd와 동등한 시그니처(rebuild_navigation,
##   rebuild_navigation_debounced)로 확정했다. BLD/RES 도메인 전환 태스크는
##   기존 world.rebuild_navigation 호출부를 이 매니저(그룹 navigation_3d)로 교체한다.
## - bake는 동기(synchronous) 수행한다. 현재 Godot 버전에서 안정적인 최소 구조 우선이며
##   비동기 bake/동적 navmesh 부분 갱신은 선행 구현하지 않는다(001-5 중요 항목).
## - region 할당 후 실제 map 반영은 다음 physics sync 때 일어나므로,
##   rebuild 직후 path query는 최소 1 physics frame 대기 후 수행한다.
## - group "navigation_3d"는 NavigationPolicy3D.request_rebuild_debounced 유입구다.
##
## TASK-3D-INT-002-2 성능 병목 최소 개선(측정 기록: tests/task3dint0022_test.gd
## 헤더와 test_results/task3dint0022_perf_report.txt):
##   - 실측 결과 이 월드(±192 unit, nav cell 0.125)의 동기 bake 1회가 약 3.9초로,
##     Tree 고갈/regrow마다 debounced rebake가 메인 스레드를 수 초간 막아
##     게임플레이가 명백히 불가능한 수준이었다. cell 해상도는 Foundation LOCK
##     (표면 정렬 요건)이라 완화할 수 없으므로, 런타임 churn 경로의 raster bake만
##     워커 스레드로 옮기는 것이 최소 개선이다.
##   - rebuild_navigation()은 동기 계약을 그대로 유지한다(테스트/초기 bake가
##     결정적 map 신선도를 요구). rebuild_navigation_async()는 parse를 동기으로
##     스냅샷한 뒤 bake만 비동기로 수행하고, 완료 콜백에서 region에 할당한다.
##   - rebuild_navigation_debounced() 유입구(트리 depletion/regrow, gate 상태,
##     placement 등 runtime churn)는 async 경로를 사용한다. 즉 debounce 경로의
##     nav 갱신은 eventually-consistent가 된다(지연 상한 = bake 소요 시간).
##     동기 경로와의 순서 보호를 위해 발행 단위 generation을 부여하고, 콜백 시점에
##     최신 발행이 아니면 폐기한다(오래된 스냅샷이 새 map을 덮어쓰지 않음).
##   - nav_rebuild_count는 "발행된 rebake 수" 의미로 두 계약 모두 발행 시 증가한다.

signal navigation_baked

## 기존 world.gd debounce 간격과 동일값.
const DEBOUNCE_INTERVAL := 0.1

## is_target_reachable 종점 일치 허용 오차. 도달 가능 경로의 마지막 점은
## 요청 target 그 자체(거리 0)이므로 소수 오차만 흡수하면 충분하고,
## unreachable 부분 경로는 장애물 직전 최근점에서 끝나므로 이 값보다 크게 어긋난다.
const REACHABLE_END_TOLERANCE_UNITS := 0.5

var nav_rebuild_count := 0

## 마지막으로 발행된 rebake 세대. 완료 순서가 뒤바킨 비동기 결과가 최신 map을
## 덮어쓰지 않도록 하는 단조 카운터다(동기/비동기 발행 모두 증가).
var _bake_generation := 0

## 비동기 bake 진행 중 플래그. bake가 워커 스레드에서 수 초~수백 ms 걸리는 동안
## 요청이 몰려도 대기 열이 쌓이지 않도록 동시 발행을 1건으로 제한한다
## (TASK-3D-INT-002-2: 완료 시 region 재할당 비용이 커서 대기열 전부가
## 프레임 히치로 연속 착지하는 것을 구조적으로 방지).
var _async_bake_active := false
## 진행 중인 bake가 있어 발행을 건너뛴 경우 완료 후 1회 재발행 플래그.
var _async_bake_respin := false

var _region: NavigationRegion3D = null
var _parse_root_override: Node = null
var _rebuild_pending := false
var _rebuild_timer: SceneTreeTimer = null
@export var isolated_map := false
var _private_map := RID()


func _ready() -> void:
	if not isolated_map:
		add_to_group(NavigationPolicy3D.SERVICE_GROUP)
	_region = NavigationRegion3D.new()
	_region.name = "NavigationRegion"
	add_child(_region)
	if isolated_map:
		_private_map = NavigationServer3D.map_create()
		NavigationServer3D.map_set_active(_private_map, true)
		_region.set_navigation_map(_private_map)
	NavigationServer3D.region_set_use_async_iterations(_region.get_rid(), not isolated_map)
	# map raster도 navmesh와 동일 해상도로 맞춘다(불일치 시 런타임 경고 + edge 오차).
	var map := _region.get_navigation_map()
	NavigationServer3D.map_set_use_async_iterations(map, not isolated_map)
	NavigationServer3D.map_set_cell_size(map, NavigationPolicy3D.NAV_CELL_SIZE_UNITS)
	NavigationServer3D.map_set_cell_height(map, NavigationPolicy3D.NAV_CELL_HEIGHT_UNITS)
	rebuild_navigation()


func _exit_tree() -> void:
	_join_cut()
	_free_gates()
	if _private_map.is_valid():
		NavigationServer3D.free_rid(_private_map)
		_private_map = RID()


func set_parse_root(node: Node) -> void:
	_parse_root_override = node


func get_nav_region() -> NavigationRegion3D:
	return _region


func get_navigation_map() -> RID:
	return _region.get_navigation_map()


## from -> to 지면 경로 존재 여부.
## 주의: NavigationServer3D.map_get_path는 to가 도달 불가여도 비어 있지 않은
## "부분 경로"(to의 최근 도달점까지)를 반환한다. 따라서 path.size()만으로는
## 판정할 수 없고, 마지막 점이 요청 target과 일치할 때만 reachable로 본다.
## (영구 stall 방지 원칙상 도달 불가 판정은 이동 시작 전에도 질의 가능해야 한다.)
func is_target_reachable(from: Vector3, to: Vector3) -> bool:
	if _region == null or not _region.is_inside_tree():
		return false
	var path := NavigationServer3D.map_get_path(get_navigation_map(), from, to, true)
	if path.is_empty():
		return false
	return path[path.size() - 1].distance_to(to) <= REACHABLE_END_TOLERANCE_UNITS


## 기존 world.gd.rebuild_navigation_debounced와 동일 규약.
## 연속 요청을 DEBOUNCE_INTERVAL 안에서 1회 rebake로 coalesce한다.
## flush는 비동기 bake 경로를 사용한다(위 병목 개선 참고).
func rebuild_navigation_debounced() -> void:
	if not is_inside_tree():
		return
	_rebuild_pending = true
	if _rebuild_timer != null:
		return
	_rebuild_timer = get_tree().create_timer(DEBOUNCE_INTERVAL)
	_rebuild_timer.timeout.connect(_flush_nav_rebuild)


func _flush_nav_rebuild() -> void:
	_rebuild_timer = null
	if not is_inside_tree() or not _rebuild_pending:
		return
	_rebuild_pending = false
	rebuild_navigation_async()


## 동기 parse + bake + region 할당. 성공 시 counter 증가 + navigation_baked emit.
func rebuild_navigation() -> void:
	var root_node := _resolve_parse_root()
	if root_node == null or not root_node.is_inside_tree():
		return
	var nav_mesh := _make_nav_mesh()
	var source_geometry := _parse_world(nav_mesh, root_node)
	_bake_generation += 1
	nav_rebuild_count += 1
	NavigationServer3D.bake_from_source_geometry_data(nav_mesh, source_geometry)
	var gates := _town_gates()
	_assign(nav_mesh, gates, GATE_CUT.cut(nav_mesh, _gate_boxes(gates)))


## 런타임 churn용 비동기 rebuild. parse는 동기로 최신 정적 collider 스냅샷을 만들고,
## 비용이 큰 raster bake만 워커 스레드에서 수행한다(메인 프레임 비차단).
## counter는 발행 시 증가하고, 완료 콜백에서 region 할당 + navigation_baked emit.
## 완료 시점에 세대가 최신이 아니면(그 사이 더 새로운 발행) 결과를 폐기한다.
## bake 진행 중 재요청은 큐에 쌓지 않고 완료 후 최신 상태로 1회 재발행한다
## (연속 착지 히치 방지 - eventually-consistent 유지).
func rebuild_navigation_async() -> void:
	if not is_inside_tree():
		return
	if _async_bake_active:
		_async_bake_respin = true
		return
	var root_node := _resolve_parse_root()
	if root_node == null or not root_node.is_inside_tree():
		return
	var nav_mesh := _make_nav_mesh()
	var source_geometry := _parse_world(nav_mesh, root_node)
	_bake_generation += 1
	nav_rebuild_count += 1
	_async_bake_active = true
	NavigationServer3D.bake_from_source_geometry_data_async(
		nav_mesh, source_geometry, _on_async_bake_finished.bind(
			nav_mesh, _bake_generation))


func _on_async_bake_finished(nav_mesh: NavigationMesh, generation: int) -> void:
	if not is_inside_tree():
		_async_bake_active = false
		return
	# 성문 길목 자르기는 다각형 수만 개를 훑으므로 이어서 일꾼 스레드에서 한다.
	var gates := _town_gates()
	var boxes := _gate_boxes(gates)
	_cut_task = WorkerThreadPool.add_task(func():
		_on_gates_cut.call_deferred(nav_mesh, generation, gates, GATE_CUT.cut(nav_mesh, boxes)))


func _on_gates_cut(nav_mesh: NavigationMesh, generation: int, gates: Array, cuts: Array) -> void:
	_join_cut()
	_async_bake_active = false
	if generation == _bake_generation and is_inside_tree() \
			and _region != null and is_instance_valid(_region):
		_assign(nav_mesh, gates, cuts)
	if _async_bake_respin:
		_async_bake_respin = false
		rebuild_navigation_async()


## 일꾼 일은 꼭 거둬야 한다(거두지 않으면 게임을 끌 때 튕긴다).
var _cut_task := -1

func _join_cut() -> void:
	if _cut_task >= 0:
		WorkerThreadPool.wait_for_task_completion(_cut_task)
	_cut_task = -1


## ── 성문 길목(2026-12-26) ──
## 마을 성문은 굽기에서 빼고(늘 열린 것처럼 굽는다), 구운 지도에서 성문 자리에 걸친 다각형을 떼어 성문마다
## 작은 region 하나로 두고 열림용·닫힘용 지도를 갈아 끼운다. 그래서 여닫기·붕괴·수리에는 전체 재굽기(수 초)가 없다.
## (region 두 개를 켜고 끄면 안 된다: 엔진이 꺼 둔 region의 변까지 이음새로 세어 열린 길이 끊긴다.)
## NavigationRegion3D 노드는 월드에 하나라는 약속(baseline_3d_health_test)을 지키려고 길목은 노드 없이 서버 RID로 둔다.
## 굽는 도중에 바뀐 성문은 결과를 놓는 순간의 상태를 따른다. 들판에 따로 세우는 Gate3D는 전처럼 함께 굽는다.
const GATE_CUT := preload("res://scripts/gate_nav_cut_3d.gd")
var _gates := {}   # 성문 → {region, open, closed}


## 성문의 지금 상태를 길 지도에 반영한다. 떼어 둔 길목이 없는 성문이면 false(재굽기가 필요하다).
func update_gate(gate: Gate3D) -> bool:
	var part: Dictionary = _gates.get(gate, {})
	if part.is_empty():
		return false
	NavigationServer3D.region_set_navigation_mesh(part.region, part.open if gate.is_open() else part.closed)
	return true


func _town_gates() -> Array:
	var root_node := _resolve_parse_root()
	return get_tree().get_nodes_in_group("gates_3d").filter(func(g): return g is Gate3D and "passage_size" in g and root_node.is_ancestor_of(g))


## 닫힌 성문이 길을 막는 자리 = 충돌 상자 + 굽기 여유 + 반 칸(성문까지 구웠을 때 칸 단위로 뚫리던 구멍의 평균 크기).
## 바깥쪽(-Z)이 GATE_LEAN만큼 가깝다: 앞뒤가 똑같으면 성문을 목표로 온 적이 성 안쪽 면을 고르고, 갈 수 없어 옆으로 샌다.
const GATE_LEAN := 0.1

func _gate_boxes(gates: Array) -> Array:
	var to_map := _region.global_transform.affine_inverse()
	var margin := NavigationPolicy3D.NAV_BAKE_RADIUS_UNITS + NavigationPolicy3D.NAV_CELL_SIZE_UNITS * 0.5
	return gates.map(func(g: Gate3D): return {"xf": to_map * g.global_transform.translated_local(Vector3(0, 0, GATE_LEAN)),
		"half": g.get_footprint_size() * 0.5 * WorldCoords3D.PX_TO_UNIT + Vector2.ONE * margin})


func _assign(nav_mesh: NavigationMesh, gates: Array, cuts: Array) -> void:
	var big := _region.get_rid()
	var seen := NavigationServer3D.region_get_iteration_id(big)
	_region.navigation_mesh = nav_mesh
	navigation_baked.emit()
	# 엔진은 큰 지도를 뒤에서 몇 프레임 걸려 바꾼다. 길목을 먼저 바꾸면 전체 지도를 한 번 더 짓느라
	# 새 건물이 길에 1초쯤 늦게 실린다. 그래서 큰 지도가 바뀐 뒤에 길목을 바꾼다(그동안은 전 길목을 쓴다).
	while not _gates.is_empty() and NavigationServer3D.region_get_iteration_id(big) == seen:
		await get_tree().physics_frame
		if not is_inside_tree() or _region.navigation_mesh != nav_mesh:
			return
	_free_gates()
	for i in gates.size():
		if not is_instance_valid(gates[i]):
			continue
		var region := NavigationServer3D.region_create()
		NavigationServer3D.region_set_use_async_iterations(region, false)
		NavigationServer3D.region_set_transform(region, _region.global_transform)
		NavigationServer3D.region_set_map(region, get_navigation_map())
		_gates[gates[i]] = {"region": region, "open": cuts[i][0], "closed": cuts[i][1]}
		update_gate(gates[i])


func _free_gates() -> void:
	for part in _gates.values():
		NavigationServer3D.free_rid(part.region)
	_gates = {}


## 고정 지형(NaturalWorld3D: 숲 줄기·바위·산맥·강 충돌 약 5천 개) 파싱 캐시(2026-11-08 끊김 수정).
## 재굽기마다 전체 월드를 메인 스레드에서 파싱하는 데 약 52ms가 걸렸고 그중 39ms가 런타임에 바뀌지 않는
## 지형이었다(성문 여닫기·건물 배치 때마다 한 프레임 멈춤). 지형은 처음 한 번만 파싱해 두고 합친다.
var _static_node: Node = null
var _static_cache: NavigationMeshSourceGeometryData3D = null


const DYNAMIC_PARSE_GROUP := "nav_parse_dynamic"


func _parse_world(nav_mesh: NavigationMesh, root_node: Node) -> NavigationMeshSourceGeometryData3D:
	# 성문은 굽지 않는다(위 성문 길목). 파싱은 충돌 층으로 거르므로 그동안만 층을 비운다.
	var gates := _town_gates()
	var layers := gates.map(func(g): return g.collision_layer)
	for g in gates:
		g.collision_layer = 0
	var out := _parse_solid(nav_mesh, root_node)
	for i in gates.size():
		gates[i].collision_layer = layers[i]
	return out


func _parse_solid(nav_mesh: NavigationMesh, root_node: Node) -> NavigationMeshSourceGeometryData3D:
	var out := NavigationMeshSourceGeometryData3D.new()
	if _static_node == null or not is_instance_valid(_static_node):
		_static_node = root_node.find_child("NaturalWorld3D", true, false)
		_static_cache = null
		# 건물 자리를 비우며 지형 소품·충돌을 지우는 등 지형 아래 충돌체가 바뀌면 캐시를 버린다.
		if not get_tree().node_removed.is_connected(_on_tree_node_changed):
			get_tree().node_removed.connect(_on_tree_node_changed)
			get_tree().node_added.connect(_on_tree_node_changed)
	# 파싱은 기준 노드 좌표계로 저장되므로, 지형이 월드 기준과 같은 좌표계일 때만 캐시를 쓴다.
	if _static_node == null or not _static_node.is_node_ready() or not root_node.is_ancestor_of(_static_node) 			or not (_static_node as Node3D).global_transform.is_equal_approx((root_node as Node3D).global_transform):
		NavigationServer3D.parse_source_geometry_data(nav_mesh, out, root_node)
		_carve_buildings(out, root_node)
		return out
	if _static_cache == null:
		_static_cache = NavigationMeshSourceGeometryData3D.new()
		NavigationServer3D.parse_source_geometry_data(nav_mesh, _static_cache, _static_node)
	# 지형 가지를 뺀 나머지를 그룹으로 묶어, 월드 기준(root_node) 좌표계로 한 번에 파싱한다.
	_mark_dynamic(root_node, _static_node)
	var dynamic_mesh := nav_mesh.duplicate() as NavigationMesh
	dynamic_mesh.geometry_source_geometry_mode = NavigationMesh.SOURCE_GEOMETRY_GROUPS_WITH_CHILDREN
	dynamic_mesh.geometry_source_group_name = DYNAMIC_PARSE_GROUP
	NavigationServer3D.parse_source_geometry_data(dynamic_mesh, out, root_node)
	out.merge(_static_cache)
	_carve_buildings(out, root_node)
	return out


## 2026-11-22 사용자: "건물을 뚫고 NPC들이 지나간다 → 건물 자체를 못 지나가게".
## 일부 시설(훈련장·시장·대장간·장비점)은 충돌 상자가 있어도 길찾기 면이 바닥에 남아 길이 건물을 가로질렀다.
## 건물(마을 건물·핵심 건물·시설)의 충돌 상자 발자국을 길찾기 면에서 확실히 도려낸다(물리 충돌과 같은 크기).
const CARVE_GROUPS := ["town_buildings_3d", "core_buildings_3d", "service_buildings_3d", "terrain_footprints_3d"]
## 길·마당처럼 걸어 다녀야 하는 낮은 것은 도려내지 않는다(이 높이보다 낮은 상자는 건너뜀).
const CARVE_MIN_HEIGHT := 1.5


func _carve_buildings(out: NavigationMeshSourceGeometryData3D, root_node: Node) -> void:
	if not out.has_method("add_projected_obstruction") or root_node == null or not root_node.is_inside_tree():
		return
	var to_local := (root_node as Node3D).global_transform.affine_inverse() if root_node is Node3D else Transform3D.IDENTITY
	var seen := {}
	for group in CARVE_GROUPS:
		for b in get_tree().get_nodes_in_group(group):
			if not b is Node3D or (b != root_node and not root_node.is_ancestor_of(b)) or seen.has(b) or not (b as Node3D).is_inside_tree():
				continue
			seen[b] = true
			for child in (b as Node).find_children("*", "CollisionShape3D", true, false):
				var cs := child as CollisionShape3D
				if cs.disabled or not cs.shape is BoxShape3D or not cs.get_parent() is StaticBody3D:
					continue
				var size: Vector3 = (cs.shape as BoxShape3D).size * cs.global_transform.basis.get_scale()
				if size.y < CARVE_MIN_HEIGHT:
					continue
				var xf := to_local * Transform3D(cs.global_transform.basis.orthonormalized(), cs.global_transform.origin)
				var hx := size.x / 2.0
				var hz := size.z / 2.0
				var pts := PackedVector3Array()
				for c in [Vector3(-hx, 0, -hz), Vector3(hx, 0, -hz), Vector3(hx, 0, hz), Vector3(-hx, 0, hz)]:
					var w: Vector3 = xf * c
					pts.append(Vector3(w.x, 0.0, w.z))
				out.add_projected_obstruction(pts, -1.0, size.y + 2.0, true)


func _on_tree_node_changed(node: Node) -> void:
	if _static_cache != null and node is CollisionObject3D and is_instance_valid(_static_node) 			and _static_node.is_ancestor_of(node):
		_static_cache = null


## skip 가지를 뺀 node의 자식들을 파싱 그룹에 넣는다(skip의 조상은 그 아래로 내려간다). 매번 다시 표시해
## 새로 지은 건물도 포함된다. 그룹에서 skip 가지는 뺀다.
func _mark_dynamic(node: Node, skip: Node) -> void:
	for child in node.get_children():
		if child == skip:
			if child.is_in_group(DYNAMIC_PARSE_GROUP):
				child.remove_from_group(DYNAMIC_PARSE_GROUP)
			continue
		if child.is_ancestor_of(skip):
			if child.is_in_group(DYNAMIC_PARSE_GROUP):
				child.remove_from_group(DYNAMIC_PARSE_GROUP)
			_mark_dynamic(child, skip)
		elif not child.is_in_group(DYNAMIC_PARSE_GROUP):
			child.add_to_group(DYNAMIC_PARSE_GROUP)


## NavigationMesh 공통 설정(policy 단일 소스 소비). 동기/비동기 경로 공유.
func _make_nav_mesh() -> NavigationMesh:
	var nav_mesh := NavigationMesh.new()
	nav_mesh.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
	nav_mesh.geometry_collision_mask = NavigationPolicy3D.BAKE_MASK
	nav_mesh.agent_radius = NavigationPolicy3D.NAV_BAKE_RADIUS_UNITS
	nav_mesh.agent_height = NavigationPolicy3D.ACTOR_HEIGHT_UNITS
	nav_mesh.cell_size = NavigationPolicy3D.NAV_CELL_SIZE_UNITS
	nav_mesh.cell_height = NavigationPolicy3D.NAV_CELL_HEIGHT_UNITS
	return nav_mesh


## bake 대상 subtree. 명시 지정 > parent(World Root에 붙였을 때 기본) > self.
func _resolve_parse_root() -> Node:
	if _parse_root_override != null and is_instance_valid(_parse_root_override):
		return _parse_root_override
	var parent := get_parent()
	return parent if parent != null else self
