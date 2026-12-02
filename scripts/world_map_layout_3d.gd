extends Node3D
class_name MapLayout3D

## TASK-3D-INT-001-2 3D Main World MapLayout.
## 기존 world.tscn의 MapLayout(world_map.gd + Marker2D 35종)을 3D Runtime용으로
## 연결하는 신규 파일이다. 기존 2D world.tscn / world_map.gd는 LOCK 12에 따라 무수정.
##
## - CMB 도메인(roster/spawner)이 이미 약속한 조회 계약을 그대로 충족한다:
##   world3d 루트의 직접 자식 "MapLayout"이 아래 메서드를 제공하면
##   FirstEncounterSpawner3D / MercenaryRoster3D가 WorldMap 상수 fallback보다
##   우선 조회한다(INTEGRATION_NOTE_CMB "MapLayout/Keep 노드를 나중에 붙여도
##   roster/spawner가 우선 조회한다" 계약).
## - 반환값은 전부 기존 logical 좌표계(Vector2/Rect2/폴리라인 Array)다. XZ 해석은
##   호출자가 WorldCoords3D 단일 소스로 수행한다(좌표 변환 책임 분리 유지).
## - 데이터는 전부 WorldMap 상수의 읽기 전용 alias다(migration map 운영 규칙 2).
##   새로운 값을 정의하지 않으므로 2D/3D layout drift가 구조적으로 없다.
## - const alias는 world_map_overlay.gd의 landmark drawing(_world_map.get("상수"))
##   소비 계약도 동시에 충족한다(Object.get()으로 script const 조회 가능 확인).
## - Marker3D 자식들은 2D world.tscn MapLayout marker와 동일 이름/논리 좌표를
##   XZ 변환해 가진 anchor다. 런타임 로직은 상수 메서드를 우선 사용하며, marker는
##   roster의 RallySpace_<DIR> marker fallback 경로(Node3D cast)와 에디터/디버그
##   식별용으로 유지한다.

## 통합(2026-10-27) 분지 배치: 3D 월드는 산맥에 둘러싸인 분지(FortressLayout3D)다. 예전 작은 마을
## 기준이던 바깥 게임플레이 구역을 분지에 맞게 다시 놓는다.
## - 서쪽·북쪽 적 출현 지점은 각 고개 바로 너머(VALLEY_SPAWNS)라, 적이 약 10초 만에 관문에 닿는다.
##   나머지 방향(동쪽 왕도·남쪽 이벤트, 비활성)은 OUTER_RING_SCALE배 바깥.
## - 벌목 숲 군락은 분지 안 숲 자리(FOREST_CENTERS)로 옮기고 나무 간격은 유지한다.
## - 초반 나무는 마을 동남쪽(VALLEY_STARTER_TREES), 채석장은 개울 건너 동남쪽(외곽 링).
## - WorldMap(2D 공용, LOCK)은 그대로 두고 3D 런타임만 이 값을 쓴다. 위 "drift 없음" 원칙의
##   의도된 예외이며, 바뀐 값은 아래 static 함수 한 곳에서만 계산한다.
## - 정착지 중심·clearing·집결지(RALLY_SPACES)·남쪽 농경지·성문 후보는 그대로다.
const OUTER_RING_SCALE := 3.78
## 2026-10-28 영지 1.4배 확장: 성문 안쪽 방어 집결지도 같은 배율로 옮긴다(WorldMap 2D 값은 LOCK 유지).
const RALLY_SCALE := 2.1
const DEFENSE_PLAINS := Rect2(-800, -550, 1080, 1100)
const WESTERN_RIDGE_X := -850.0
const CORRUPTION_EDGE_X := -850.0
const CORRUPTION_EDGE_Z := -850.0
## 논리 px(1 unit = 8 px). 서쪽 = 서쪽 고개 너머 오염 지대, 북쪽 = 북쪽 고개 너머 균열.
## 2026-11-08 사용자: 서쪽 포탈(= 적 출현)을 바깥 성벽에서 더 멀리, 맵 서쪽 끝 가까이로.
const VALLEY_SPAWNS := {"west": Vector2(-8480.0, 144.0), "north": Vector2(-144.0, -7360.0)}
const FOREST_CENTERS := {"starter": Vector2(-705.0, -975.0), "large": Vector2(-840.0, 1209.0), "sparse": Vector2(1311.0, -975.0)}
## 마을 성벽 동문 밖(성벽과 개울 사이)
const VALLEY_STARTER_TREES := [Vector2(975.0, 471.0), Vector2(1041.0, 336.0), Vector2(907.5, 672.0)]

const SETTLEMENT_CENTER := WorldMap.SETTLEMENT_CENTER
const CLEARING_HALF := WorldMap.CLEARING_HALF
const GATE_ANCHORS := WorldMap.GATE_ANCHORS
const SOUTH_AGRICULTURE_ZONE := WorldMap.SOUTH_AGRICULTURE_ZONE
## world_map_overlay.gd가 Object.get()으로 읽는 이름을 그대로 쓰는 확장 값(인스턴스 변수).
var SPAWN_CANDIDATES: Dictionary = outer_spawn_candidates()
var APPROACH_ROUTES: Dictionary = _outer_polylines(WorldMap.APPROACH_ROUTES)
var MAIN_ROADS: Dictionary = _outer_polylines(WorldMap.MAIN_ROADS)
var FOREST_CLUSTERS: Array = outer_forest_clusters()
var STARTER_TREES: Array = outer_starter_trees()
var STONE_ZONE: Dictionary = {"center": outer(WorldMap.STONE_ZONE["center"]),
	"deposit_pos": outer_stone_deposit()}
var NE_DUNGEON_CANDIDATE: Vector2 = outer(WorldMap.NE_DUNGEON_CANDIDATE)


static func outer(logical: Vector2) -> Vector2:
	return spread_px(WorldMap.SETTLEMENT_CENTER + (logical - WorldMap.SETTLEMENT_CENTER) * OUTER_RING_SCALE)


## 2026-11-29 마을 넓이 2배: 논리 px 좌표에 FortressLayout3D.spread를 적용한다(1 unit = 8 px).
static func spread_px(p: Vector2) -> Vector2:
	return FortressLayout3D.spread(p / 8.0) * 8.0


static func outer_spawn_candidates() -> Dictionary:
	var out := {}
	for dir in WorldMap.SPAWN_CANDIDATES:
		out[dir] = VALLEY_SPAWNS.get(dir, outer(WorldMap.SPAWN_CANDIDATES[dir]))
	return out


static func outer_stone_deposit() -> Vector2:
	return outer(Vector2(WorldMap.STONE_ZONE.get("deposit_pos", Vector2.ZERO)))


static func outer_starter_trees() -> Array:
	return VALLEY_STARTER_TREES.map(func(t): return spread_px(t))


static func outer_forest_clusters() -> Array:
	var out := []
	for cluster in WorldMap.FOREST_CLUSTERS:
		var c: Dictionary = cluster.duplicate(true)
		var target: Vector2 = spread_px(FOREST_CENTERS[cluster["role"]]) if FOREST_CENTERS.has(cluster.get("role", "")) else outer(cluster["center"])
		var shift: Vector2 = target - cluster["center"]
		c["center"] = cluster["center"] + shift
		var trees := []
		for t in cluster.get("trees", []):
			trees.append(t + shift)
		c["trees"] = trees
		out.append(c)
	return out


static func _outer_polylines(src: Dictionary) -> Dictionary:
	var out := {}
	for k in src:
		var line := []
		for p in src[k]:
			line.append(outer(p))
		out[k] = line
	return out


func get_stone_deposit_pos() -> Vector2:
	return STONE_ZONE["deposit_pos"]


func get_spawn_candidates() -> Dictionary:
	return SPAWN_CANDIDATES


func get_spawn_candidate(direction: String) -> Vector2:
	return SPAWN_CANDIDATES.get(direction, SETTLEMENT_CENTER)


func get_main_road(direction: String) -> Array:
	return MAIN_ROADS.get(direction, [])


func get_clearing_rect() -> Rect2:
	return Rect2(SETTLEMENT_CENTER - CLEARING_HALF, CLEARING_HALF * 2.0)


func get_rally_space(direction: String) -> Rect2:
	var r: Rect2 = WorldMap.RALLY_SPACES.get(direction, Rect2())
	if r.size == Vector2.ZERO:
		return r
	return Rect2(FortressLayout3D.spread(r.get_center() * RALLY_SCALE) - r.size / 2.0, r.size)


func get_gate_anchor(direction: String) -> Vector2:
	return GATE_ANCHORS.get(direction, SETTLEMENT_CENTER)
