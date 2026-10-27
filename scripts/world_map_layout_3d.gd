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

## 통합(2026-10-27) 외곽 링 확장: 마을이 최전선 요새(FortressLayout3D, 외성벽 반경 ~65 + 해자)로
## 커지면서, 예전 작은 마을 기준이던 요새 바깥 게임플레이 구역(적 출현 지점, 벌목 숲, 채석장,
## 초반 나무, 접근로, 던전 후보)을 OUTER_RING_SCALE배로 바깥에 다시 놓는다.
## - WorldMap(2D 공용, LOCK)은 그대로 두고 3D 런타임만 이 값을 쓴다. 위 "drift 없음" 원칙의
##   의도된 예외이며, 바뀐 값은 아래 static 함수 한 곳에서만 계산한다.
## - 숲은 군락 중심만 바깥으로 옮기고 나무 간격은 유지한다(군락이 성기게 퍼지지 않게).
## - 정착지 중심·clearing·집결지(RALLY_SPACES)·남쪽 농경지·성문 후보는 그대로다.
const OUTER_RING_SCALE := 1.8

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
	return WorldMap.SETTLEMENT_CENTER + (logical - WorldMap.SETTLEMENT_CENTER) * OUTER_RING_SCALE


static func outer_spawn_candidates() -> Dictionary:
	var out := {}
	for dir in WorldMap.SPAWN_CANDIDATES:
		out[dir] = outer(WorldMap.SPAWN_CANDIDATES[dir])
	return out


static func outer_stone_deposit() -> Vector2:
	return outer(Vector2(WorldMap.STONE_ZONE.get("deposit_pos", Vector2.ZERO)))


static func outer_starter_trees() -> Array:
	var out := []
	for t in WorldMap.STARTER_TREES:
		out.append(outer(t))
	return out


static func outer_forest_clusters() -> Array:
	var out := []
	for cluster in WorldMap.FOREST_CLUSTERS:
		var c: Dictionary = cluster.duplicate(true)
		var shift: Vector2 = outer(cluster["center"]) - cluster["center"]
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
	return WorldMap.RALLY_SPACES.get(direction, Rect2())


func get_gate_anchor(direction: String) -> Vector2:
	return GATE_ANCHORS.get(direction, SETTLEMENT_CENTER)
