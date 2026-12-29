extends Node3D
class_name WorldContent3D

## TASK-3D-INT-001-2 3D Main World gameplay content 조립.
## 기존 world.tscn이 scene으로 가지고 있던 자원 content(Tree x60 + StoneDeposit)를
## WorldMap 상수(읽기 전용 참조)에서 결정적으로 생성하는 신규 파일이다.
## 기존 2D world.tscn / tree.tscn / stone_deposit.tscn은 LOCK 12에 따라 무수정.
##
## - 배치 좌표는 전부 기존 world.tscn과 동일 논리 좌표다. 2D world.tscn의 Tree는
##   STARTER_TREES 3그루 + FOREST_CLUSTERS(starter/large/sparse) 57그루 = 60그루이고,
##   StoneDeposit은 STONE_ZONE.deposit_pos다. XZ 해석은 WorldCoords3D.to_world_xz
##   단일 소스만 사용한다(좌표 관례 LOCK).
## - 생성 순서가 결정적이라(RNG 없음) 반복 실행에서 동일한 월드가 만들어진다.
##   개체 비주얼 variation은 각 scene 스크립트(tree_3d.gd의 hash 기반 흔들기) 소유다.
## - spawn 대상은 RES 도메인의 3D scene 그대로다(tree_3d.tscn = Area3D +
##   TrunkBlock, stone_deposit_3d.tscn = Node3D + Block). group("resource_nodes_3d" /
##   "stone_deposits_3d")와 depletion/regrow/occupy 규약은 RES 소유 계약을 무수정
##   소비한다. 장식(decoration/terrain dressing)은 VIS-002 소유로 여기서 만들지 않는다.
## - 핵심 건물 5종/MapLayout은 main_3d.tscn 쪽 wiring(spawner/roster가 world 루트의
##   직접 자식 "Keep"/"MapLayout"을 조회하므로)으로 두고, 이 노드는 수식 content만
##   담당한다.

const TREE_SCENE := preload("res://scenes/tree_3d.tscn")
const STONE_DEPOSIT_SCENE := preload("res://scenes/stone_deposit_3d.tscn")
## 마을 남쪽 광맥(밭 사이 빈 땅, 남문 큰길 동쪽).
const TOWN_ORE_DEPOSIT := Vector3(30.0, 0.0, 175.0)
const VILLAGE_COMPOSITION_SCRIPT := preload("res://scripts/village_composition_3d.gd")

var _spawned := false
@export var grass_only := false


func _ready() -> void:
	# 중복 실행 방지(씬 재진입/테스트에서의 이중 add_child 대비). 멱등.
	if _spawned:
		return
	_spawned = true
	# 실제 런타임에서도 placeholder GroundVisual에 stylized 잔디 톤을 입힌다.
	# (캡처 도구만 톤을 입혀 실제 게임이 흰 필드로 보이던 문제 해결 - VIS-001-5 계약
	# apply_ground_tone 재사용. 이 노드의 parent가 world3d.tscn World3D 루트다.)
	var composition: Node = VILLAGE_COMPOSITION_SCRIPT.new()
	composition.apply_ground_tone(get_parent())
	# 통합(2026-10-27): 원경 포탈을 서쪽 적 출현 지점(서쪽 고개 너머) 바로 뒤로 옮긴다.
	var west_spawn := WorldCoords3D.to_world_xz(MapLayout3D.outer_spawn_candidates()["west"])
	composition.spawn_distant_portal(self, west_spawn + Vector3(-14.0, 0.0, 0.0))
	composition.free()
	var nature := preload("res://scripts/natural_world_3d.gd").new()
	add_child(nature)
	# 통합(2026-10-27): 마을 중심부 지면은 low-poly 잔디 타일로 덮는다(픽셀 렌더 노이즈 완화).
	var ground_tiles := GroundTiles3D.new()
	ground_tiles.name = "GroundTiles3D"
	var compact := not grass_only and SaveGame3D.use_district_layout()
	ground_tiles._gardens.use_district_plan = compact
	add_child(ground_tiles)
	if grass_only:
		return
	# 고개 관문·방벽. nav bake보다 먼저 collider가 있어야 한다.
	var town_wall := TownWall3D.new()
	var districts = preload("res://scripts/district_art/layout.gd").new()
	districts.name = "TownDistricts"
	add_child(districts)
	if compact:
		districts.add_to_group("town_districts_3d")
		town_wall.rings = districts.wall_rings()
	town_wall.name = "TownWall3D"
	add_child(town_wall)
	# 성내 채움(민가·판잣집·천막·소품). 핵심 건물 위치를 읽으므로 성벽 다음에 만든다.
	var town_fill := TownFill3D.new()
	town_fill.name = "TownFill3D"
	add_child(town_fill)
	districts.install(town_fill, ground_tiles)
	_spawn_starter_trees()
	_spawn_forest_clusters()
	_spawn_stone_deposit()


func get_tree_count() -> int:
	var n := 0
	for child in get_children():
		if child is WorldTree3D:
			n += 1
	return n


func get_stone_deposit() -> StoneDeposit3D:
	for child in get_children():
		if child is StoneDeposit3D:
			return child
	return null


## 통합(2026-10-27): 나무·채석장 위치는 MapLayout3D 외곽 링(요새 바깥으로 확장한 값)을 쓴다.
func _spawn_starter_trees() -> void:
	for logical in MapLayout3D.outer_starter_trees():
		_spawn_tree(logical)


func _spawn_forest_clusters() -> void:
	for cluster in MapLayout3D.outer_forest_clusters():
		for logical in cluster.get("trees", []):
			_spawn_tree(logical)


func _spawn_stone_deposit() -> void:
	var deposit := STONE_DEPOSIT_SCENE.instantiate() as StoneDeposit3D
	var logical: Vector2 = MapLayout3D.outer_stone_deposit()
	deposit.position = WorldCoords3D.to_world_xz(logical)
	add_child(deposit)
	var site := preload("res://scripts/medieval_quarry_site_3d.gd").new()
	site.name = "MedievalQuarrySite"
	site.position = deposit.position
	add_child(site)
	# 2026-11-13: 광산 건물을 짓는 대신 채석장을 누르면 창이 뜬다. 작업장은 처음부터 붙어 있다.
	# (마을 남쪽의 두 번째 광맥은 사용자 결정으로 없앴다.)
	site.get_script().make_workplace(self, deposit)
	# The authored quarry covers the resource anchor. Keep the yard clear for workers.
	deposit.hide()
	(deposit.get_node("Block/CollisionShape3D") as CollisionShape3D).disabled = true
	add_child(preload("res://scripts/worker_night_shift_3d.gd").new())


func _spawn_tree(logical: Vector2) -> void:
	var at := WorldCoords3D.to_world_xz(logical)
	if preload("res://scripts/natural_world_3d.gd").in_lumber_camp(Vector2(at.x, at.z)):
		return
	var tree := TREE_SCENE.instantiate() as WorldTree3D
	tree.position = WorldCoords3D.to_world_xz(logical)
	add_child(tree)


