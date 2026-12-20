extends Building3D
class_name CoreBuilding3D

## TASK-3D-BLD-001-1 중앙 핵심 마을 건물 3D.
## 기존 core_building.gd(CoreBuilding)의 identity/data 계약을 3D로 이전한 신규 파일이다.
## 기존 2D core_building.gd / core_building.tscn은 LOCK 12에 따라 유지된다.
##
## - 거점/주점/여관/식료품점/장비점 5종은 core_type 하나로 구분되며 scene은 1개를
##   파라미터로 재사용한다(기존 core_building.tscn 구성 동일).
## - core_type/label/level/prompt 형식은 2D CoreBuilding과 동일 값을 유지한다
##   (기존 building identity/data 보존). BuildingPlacement 대상이 아니며
##   업그레이드 효과/비용 시스템은 여전히 없고 level은 1로 유지한다.
## - 2D Sprite2D AtlasTexture 대신 Visual slot 하위의 Quaternius 모듈 조립으로
##   실제 건물 silhouette를 구성한다. collision/interaction은 기존 owner가 유지한다.
## - 상호작용 연결(주점 고용 UI / 여관 Roster UI)은 core_building_interactable_3d.gd가
##   2D core_building_interactable.gd와 동일 그룹 계약으로 수행한다.
## - group은 2D("core_buildings")와 분리된 "core_buildings_3d"를 사용한다.

@export var core_type: String = "tavern"
@export var max_hp := 400
var current_hp := 0
var alive := true
signal health_changed(current: int, maximum: int)
signal defense_failed(core: Node)

## 기존 CoreBuilding.CONFIGS의 label 데이터와 동일 값(identity 보존).
const LABELS := {
	"keep": "거점",
	"tavern": "주점",
	"inn": "여관",
	"grocery": "식료품점",
	"equipment": "장비점",
}

## fallback 식별 색. 실물 visual이 로드되지 않을 때만 사용한다.
const PLACEHOLDER_COLORS := {
	"keep": Color(0.55, 0.58, 0.66),
	"tavern": Color(0.74, 0.52, 0.3),
	"inn": Color(0.5, 0.66, 0.46),
	"grocery": Color(0.82, 0.7, 0.36),
	"equipment": Color(0.62, 0.46, 0.64),
}

@onready var _body_mesh: MeshInstance3D = $Visual/BodyMesh
@onready var _roof_mesh: MeshInstance3D = $Visual/RoofMesh
@onready var _name_label: Label3D = $Visual/NameLabel
@onready var _visual: Node3D = $Visual

## TASK-022-3: 여관 레벨별 prop(장식) 변형 메쉬. 실물 visual 투입 시 VIS가
## placeholder slot을교체하며, 이 변형은 그 위에 얹히는 prop variation일 뿐이다.
const PROP_COLOR := Color(0.42, 0.34, 0.26)
const FLAG_COLOR := Color(0.9, 0.82, 0.5)

## 통합(2026-10-27): 픽셀 렌더용 low-poly 건물(D:\game-art 파이프라인 산출물). 있으면 Quaternius/
## Cuteskull 조립 대신 쓴다. 원점 = 바닥 중앙, 정면 = 로컬 +Z(카메라 쪽).
const LOWPOLY_ART := {
	# 거점 = 변방 영주 저택(붉은 벽돌·대리석). 성 모양 keep.glb 대신 쓴다.
	"keep": "res://assets/production/hearth_village/keep.glb",
	# 통합(2026-10-27): 건물 표준(캐릭터 1.8 기준 문 2.1·석조 1층 2.6·목골 2층 2.4·지붕 ~47도)으로
	# 다시 만든 모델. 바닥 크기는 각 부지(게임 데이터) 안에 맞췄다.
	"tavern": "res://assets/production/lowpoly_hero/hearth_tavern.glb",
	"inn": "res://assets/production/hearth_village/inn.glb",
	"grocery": "res://assets/production/hearth_village/grocery.glb",
	# 장비점 = 완제품 사고팔기(설계 17장). 제작·강화하는 대장간은 마을 시설(TownFill3D)로 따로 선다.
	"equipment": "res://assets/production/hearth_village/equipment.glb",
}

## 업그레이드 외형(2026-12-10, "방법 1": Lv3 크기 땅을 처음부터 잡아 두고 단계마다 덩치가 커진다).
## 레벨별 모델. 표에 없는 레벨은 LOWPOLY_ART. 다른 건물도 여기 경로만 더하면 된다.
## 원본 D:/game-art/building_upgrade_20261210/ (lv1_variants.py 시안 ③ + 간판 A, growth.py Lv3).
const LEVEL_ART := {
	"tavern": {
		1: "res://assets/production/lowpoly_hero/hearth_tavern_lv1.glb",
		2: "res://assets/production/lowpoly_hero/hearth_tavern.glb",
		3: "res://assets/production/lowpoly_hero/hearth_tavern_lv3.glb",
	},
	# 2026-12-11 나머지 건물: Lv1 = 1층만 남긴 좁은 집 + 낮은 새 지붕 + 확장 자리 말뚝, Lv3 = 별채·망루.
	# 원본 D:/game-art/building_upgrade_others_20261211/build.py
	"inn": {1: "res://assets/production/hearth_village/inn_lv1.glb", 3: "res://assets/production/hearth_village/inn_lv3.glb"},
	"grocery": {1: "res://assets/production/hearth_village/grocery_lv1.glb", 3: "res://assets/production/hearth_village/grocery_lv3.glb"},
	"equipment": {1: "res://assets/production/hearth_village/equipment_lv1.glb", 3: "res://assets/production/hearth_village/equipment_lv3.glb"},
	"keep": {1: "res://assets/production/hearth_village/keep_lv1.glb", 3: "res://assets/production/hearth_village/keep_lv3.glb"},
}
## 레벨별 몸체(건물 기준 XZ, 정면 +Z): 충돌 상자·클릭·적이 노리는 범위가 따른다. 첫 칸이 본 충돌 상자.
## 표에 있는 레벨은 모델 모양 충돌을 붙이지 않는다(마당의 울타리·말뚝·탁자 사이를 걸어 다니게).
const LEVEL_BODY := {
	"tavern": {
		1: [Rect2(-5.3, -5.75, 10.6, 7.6)],  # 판잣집
		3: [Rect2(-9.75, -6.15, 19.5, 8.4), Rect2(-23.4, -16.2, 12.3, 21.6), Rect2(-11.6, -6.75, 2.0, 7.5),
			Rect2(2.4, -15.9, 6.0, 6.0), Rect2(-8.7, -16.8, 10.5, 9.3)],  # 본채·왼쪽 별채·통로·망루·헛간
	},
	"inn": {
		1: [Rect2(-6.0, -5.85, 9.0, 8.1)],
		3: [Rect2(-7.5, -5.85, 11.25, 8.1), Rect2(7.95, -5.85, 4.95, 12.75), Rect2(3.75, -0.3, 4.2, 2.1)],  # 본채·오른쪽 별채·아치
	},
	"grocery": {
		1: [Rect2(-4.8, -5.7, 9.84, 8.4)],
		3: [Rect2(-6.0, -5.7, 12.3, 8.4), Rect2(7.5, -9.0, 6.6, 12.0), Rect2(-5.4, -12.15, 4.8, 4.8)],  # 본채·창고·사일로
	},
	"equipment": {
		1: [Rect2(-5.16, -5.85, 8.88, 7.8)],
		3: [Rect2(-6.45, -5.85, 11.1, 7.8), Rect2(7.5, -5.85, 6.0, 12.45), Rect2(13.95, 2.85, 3.9, 3.9)],  # 본채·무기고·망루
	},
	"keep": {
		1: [Rect2(-8.1, -8.1, 16.2, 16.2)],
		3: [Rect2(-10.125, -8.1, 20.25, 16.2), Rect2(10.935, -6.885, 5.265, 10.935), Rect2(-16.2, -6.885, 5.265, 10.935),
			Rect2(12.76, 2.63, 5.27, 5.27), Rect2(-18.03, 2.63, 5.27, 5.27)],  # 본관·양 날개·앞 망루 둘
	},
}
## 처음부터 Lv3 크기만큼 다른 건물 건설을 막는 예약 땅(정면·오른쪽은 지금 경계, 왼쪽·뒤로 넓힘).
## 여관·장비점은 뒤가 길이라 오른쪽·앞으로, 식료품점은 오른쪽·뒤로, 성은 영지 담장 안 양옆으로 넓힌다.
const RESERVED_LOT := {
	"tavern": Rect2(-24.0, -19.0, 34.8, 25.6),
	"inn": Rect2(-7.5, -5.85, 21.0, 14.5),
	"grocery": Rect2(-6.0, -13.0, 21.0, 15.7),
	"equipment": Rect2(-6.45, -5.85, 24.9, 14.0),
	"keep": Rect2(-18.5, -8.1, 37.0, 16.2),
}
## 레벨별 입구 횃불·창 빛 위치(BuildingDressing3D 노드 이름 → 위치). 없으면 기본 위치.
const LEVEL_LIGHTS := {"tavern": {1: {"EntranceTorch": Vector3(-5.6, 0.0, 3.4), "WindowGlow": Vector3(0.0, 1.6, 2.6)}}}

## 모델 배율: 영주 저택은 마을에서 가장 큰 건물이 되도록 키운다(넓어진 영지 담장 안 28 x 28).
const ART_SCALE := {"keep": 1.35}

const CAPITAL := preload("res://scripts/capital_art_3d.gd")
const FACADES := {
	"tavern": [
		preload("res://assets/production/westmarch/tavern1.res"),
		preload("res://assets/production/westmarch/tavern2.res"),
		preload("res://assets/production/westmarch/tavern3.res"),
	],
	"inn": [
		preload("res://assets/production/westmarch/inn1.res"),
		preload("res://assets/production/westmarch/inn2.res"),
		preload("res://assets/production/westmarch/inn3.res"),
	],
	"grocery": [
		preload("res://assets/production/westmarch/grocery1.res"),
		preload("res://assets/production/westmarch/grocery2.res"),
		preload("res://assets/production/westmarch/grocery3.res"),
	],
	"equipment": [
		preload("res://assets/production/westmarch/equipment1.res"),
		preload("res://assets/production/westmarch/equipment2.res"),
		preload("res://assets/production/westmarch/equipment3.res"),
	],
	"keep": [
		preload("res://assets/production/westmarch/keep1.res"),
		preload("res://assets/production/westmarch/keep2.res"),
		preload("res://assets/production/westmarch/keep3.res"),
	],
}

const CUTESKULL_CITY := preload("res://assets/cuteskull-medieval-city/city16.fbx")
const CUTESKULL_BUILDINGS := {
	"keep": ["Church_2", "Castle_Tower_3", "Castle_Tower_1", "Castle_Tower_2"],
	"tavern": ["House_3_1"],
	"inn": ["House_7_1"],
	"grocery": ["House_4_1"],
	"equipment": ["House_5_1"],
}

## Quaternius building part mapping per core_type. 각 type은 wall/roof와 모듈 수를
## 달리해 generic house 복제를 피한다.
const BUILDING_PARTS := {
	"keep": {
		"wall": "bld/wall_brick_straight",
		"door": "bld/wall_brick_door_flat",
		"window": "bld/wall_brick_window_wide",
		"floor": "bld/floor_brick",
		"roof": "bld/roof_roundtiles_6x6",
		"cells": 3,
		"visual_scale": 0.72,
		"roof_scale": 0.82,
	},
	"tavern": {
		"wall": "bld/wall_plaster_woodgrid",
		"door": "bld/wall_plaster_door_flat",
		"window": "bld/wall_plaster_window_wide",
		"floor": "bld/floor_wood_light",
		"roof": "bld/roof_roundtiles_6x6",
		"cells": 2,
		"visual_scale": 0.78,
		"roof_scale": 0.65,
	},
	"inn": {
		"wall": "bld/wall_brick_window_wide",
		"door": "bld/wall_brick_door_flat",
		"window": "bld/wall_brick_window_wide",
		"floor": "bld/floor_brick",
		"roof": "bld/roof_roundtiles_6x6",
		"cells": 2,
		"visual_scale": 0.76,
		"roof_scale": 0.62,
	},
	"grocery": {
		"wall": "bld/wall_plaster_straight",
		"door": "bld/wall_plaster_door_flat",
		"window": "bld/wall_plaster_window_wide",
		"floor": "bld/floor_wood_light",
		"roof": "bld/overhang_roof_plaster",
		"cells": 2,
		"visual_scale": 0.7,
		"roof_scale": 0.76,
	},
	"equipment": {
		"wall": "bld/wall_brick_straight",
		"door": "bld/wall_brick_door_flat",
		"window": "bld/wall_brick_window_wide",
		"floor": "bld/floor_brick",
		"roof": "bld/roof_wooden_2x1",
		"cells": 2,
		"visual_scale": 0.72,
		"roof_scale": 0.68,
	},
}

var _quaternius_models: Array = []
var _lowpoly_art: Node3D = null

## 업그레이드 레벨 변화를 visual에 반영하기 위한 레벨 시그널 연결.
var _props_root: Node3D = null


func _ready() -> void:
	super._ready()
	current_hp = max_hp
	add_to_group("core_buildings_3d")
	if core_type == "inn" and InnCapacity != null:
		InnCapacity.level_changed.connect(_on_inn_level_changed)
	_apply_config()


## 기존 _apply_config(Sprite2D texture/scale/offset)의 3D판. Visual slot 하위
## placeholder 표현만 건드리며logic/collision에는 손대지 않는다.
func _apply_config() -> void:
	var color: Color = PLACEHOLDER_COLORS.get(core_type, PLACEHOLDER_COLORS["tavern"])
	var body_material := StandardMaterial3D.new()
	body_material.albedo_color = color
	body_material.roughness = 1.0
	_body_mesh.material_override = body_material
	var roof_material := StandardMaterial3D.new()
	roof_material.albedo_color = color.darkened(0.35)
	roof_material.roughness = 1.0
	_roof_mesh.material_override = roof_material
	_name_label.text = get_building_label()
	if not _replace_with_lowpoly():
		_replace_with_quaternius()
	if core_type == "inn" and InnCapacity != null:
		_update_inn_visual(InnCapacity.get_level())


## low-poly 건물로 placeholder를 교체한다. 재질은 단계형 명암(toon)으로 바꿔 픽셀 렌더와 맞춘다.
func _replace_with_lowpoly() -> bool:
	if _lowpoly_art != null and is_instance_valid(_lowpoly_art):
		return true
	if not _spawn_lowpoly(_art_path()):
		return false
	_body_mesh.visible = false
	_roof_mesh.visible = false
	_name_label.visible = false
	# 바닥 패드 + 밤 조명(입구 횃불·창문 빛)
	CAPITAL.doorway(BuildingDressing3D.attach(_visual, core_type))
	_fit_collision_to_body()
	_add_reserved_lot()
	return true


func _spawn_lowpoly(path: String) -> bool:
	if path == "" or not ResourceLoader.exists(path):
		return false
	var packed := load(path) as PackedScene
	if packed == null:
		return false
	_lowpoly_art = packed.instantiate() as Node3D
	_lowpoly_art.name = "LowpolyBuilding"
	_lowpoly_art.scale = Vector3.ONE * float(ART_SCALE.get(core_type, 1.0)) * FortressLayout3D.BUILDING_SCALE
	_visual.add_child(_lowpoly_art)
	_apply_toon(_lowpoly_art)
	if not _level_bodied():
		BuildingDressing3D.attach_solid_collision(_lowpoly_art)
	if FACADES.has(core_type):
		var level := _level() if path != LOWPOLY_ART[core_type] else 2
		BuildingDressing3D.add_detail(_lowpoly_art, FACADES[core_type][clampi(level, 1, 3) - 1])
		CAPITAL.core_facade(_lowpoly_art, core_type, level)
	return true


func _level() -> int:
	return get_level() if core_type == "inn" else int(get_meta("upgrade_level", 1))


func _art_path() -> String:
	var path: String = LEVEL_ART.get(core_type, {}).get(_level(), "")
	return path if path != "" and ResourceLoader.exists(path) else LOWPOLY_ART.get(core_type, "")


func _level_bodied() -> bool:
	return LEVEL_BODY.get(core_type, {}).has(_level())


## 지금 레벨의 몸체 칸들. 표에 없으면 BuildingDressing3D.BODY 한 칸(없으면 빈 배열).
func _level_bodies() -> Array:
	if _level_bodied():
		return LEVEL_BODY[core_type][_level()]
	var body: Rect2 = BuildingDressing3D.BODY.get(core_type, Rect2())
	return [] if body.size == Vector2.ZERO else [body]


## 업그레이드·불러오기 공통: 레벨을 기록하고, 레벨 모델이 다르면 갈아 끼우고 몸체·조명·길찾기를 맞춘다.
func set_upgrade_level(level: int, effect := false) -> void:
	set_meta("upgrade_level", level)
	if _lowpoly_art == null or not is_instance_valid(_lowpoly_art):
		return  # 아직 _ready 전: _ready가 meta를 보고 맞는 모델을 고른다
	var path := _art_path()
	if _lowpoly_art.scene_file_path == path:
		return
	_lowpoly_art.free()  # 같은 이름 노드가 한 프레임 남지 않게 바로 지운다(_clear_props와 같은 이유)
	_spawn_lowpoly(path)
	_fit_collision_to_body()
	SiegeTarget3D.forget_bounds(self)
	var nav := get_tree().get_first_node_in_group(NavigationPolicy3D.SERVICE_GROUP)
	if nav != null:
		nav.rebuild_navigation_debounced()
	if effect:
		_play_upgrade_burst()


## 예약 땅: 건설 검사(MASK_PLACEMENT_BLOCKERS)에만 걸리는 낮은 상자. 농장 경작지와 같은 방식으로
## 걷기·전투(MASK_ACTOR_SOLID)와 길찾기 굽기·건물 파내기(높이 1.5 미만)에는 잡히지 않는다.
func _add_reserved_lot() -> void:
	var lot: Rect2 = RESERVED_LOT.get(core_type, Rect2())
	if lot.size == Vector2.ZERO or has_node("ReservedLot"):
		return
	var body := StaticBody3D.new()
	body.name = "ReservedLot"
	body.collision_layer = CollisionLayers3D.RESERVED_LOT
	body.collision_mask = 0
	var shape := BoxShape3D.new()
	shape.size = Vector3(lot.size.x, 1.0, lot.size.y)
	var cs := CollisionShape3D.new()
	cs.name = "CollisionShape3D"
	cs.shape = shape
	cs.position = Vector3(lot.get_center().x, 0.5, lot.get_center().y)
	body.add_child(cs)
	add_child(body)


## 예약 땅 안에 다른 건물·벽·문·경작지가 있는지(옛 저장 호환: 지우지 않고 마지막 업그레이드만 막는다).
func lot_blocked() -> bool:
	var lot := get_node_or_null("ReservedLot/CollisionShape3D") as CollisionShape3D
	if lot == null or not is_inside_tree():
		return false
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = lot.shape
	query.transform = lot.global_transform
	query.collision_mask = CollisionLayers3D.BUILDING | CollisionLayers3D.WALL | CollisionLayers3D.GATE | CollisionLayers3D.FARM_PLOT
	var own: Array[RID] = [get_rid()]
	for n in find_children("*", "CollisionObject3D", true, false):
		own.append((n as CollisionObject3D).get_rid())
	query.exclude = own
	return not get_world_3d().direct_space_state.intersect_shape(query, 1).is_empty()


## 업그레이드 순간 먼지 한 번 + 금빛 반짝임. 2초 뒤 스스로 사라진다.
func _play_upgrade_burst() -> void:
	var size: Rect2 = _level_rect() if _level_rect().size != Vector2.ZERO else Rect2(-4, -4, 8, 8)
	for spec in [[Color(0.62, 0.52, 0.4, 0.7), 60, 0.9, 2.5, 1.4], [Color(1.0, 0.85, 0.4), 40, 0.25, 6.0, 1.0]]:
		var p := CPUParticles3D.new()
		p.name = "UpgradeBurst"
		p.one_shot = true
		p.explosiveness = 0.85
		p.amount = spec[1]
		p.lifetime = spec[4]
		p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
		p.emission_box_extents = Vector3(size.size.x * 0.5, 1.0, size.size.y * 0.5)
		p.position = Vector3(size.get_center().x, 1.0, size.get_center().y)
		p.direction = Vector3.UP
		p.spread = 60.0
		p.initial_velocity_min = spec[3] * 0.5
		p.initial_velocity_max = spec[3]
		p.gravity = Vector3(0, -1.5, 0)
		var mesh := QuadMesh.new()
		mesh.size = Vector2.ONE * spec[2]
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.albedo_color = spec[0]
		mat.vertex_color_use_as_albedo = true
		mesh.material = mat
		p.mesh = mesh
		p.color_ramp = Gradient.new()
		p.color_ramp.set_color(1, Color(1, 1, 1, 0))
		_visual.add_child(p)
		p.emitting = true
		get_tree().create_timer(2.0).timeout.connect(p.queue_free)


## 몸체 칸들을 하나로 감싼 범위(클릭·먼지 효과용).
func _level_rect() -> Rect2:
	var bodies := _level_bodies()
	var r: Rect2 = bodies[0] if not bodies.is_empty() else Rect2()
	for b in bodies:
		r = r.merge(b)
	return r


## 커진 가게 모델에 맞춰 충돌 상자를 몸체 범위로 맞춘다(공유 shape는 복제해서 바꾼다).
## 레벨 몸체가 여러 칸이면 둘째 칸부터 LevelBody 상자를 더하고, 클릭 범위도 몸체를 감싸게 넓힌다.
func _fit_collision_to_body() -> void:
	var bodies := _level_bodies()
	var cs := get_node_or_null("CollisionShape3D") as CollisionShape3D
	if bodies.is_empty() or cs == null or not cs.shape is BoxShape3D:
		return
	for old in get_children():
		if old is CollisionShape3D and String(old.name).begins_with("LevelBody"):
			old.free()
	for i in bodies.size():
		var body: Rect2 = bodies[i]
		var target := cs
		if i > 0:
			target = cs.duplicate() as CollisionShape3D
			target.name = "LevelBody%d" % i
			add_child(target)
		var shape := (cs.shape as BoxShape3D).duplicate() as BoxShape3D
		shape.size = Vector3(body.size.x, shape.size.y, body.size.y)
		target.shape = shape
		target.position = Vector3(body.get_center().x, cs.position.y, body.get_center().y)
	var interact := get_node_or_null("Interact/CollisionShape3D") as CollisionShape3D
	if interact != null and LEVEL_BODY.has(core_type):
		var r := _level_rect()
		var box := BoxShape3D.new()
		box.size = Vector3(r.size.x, 6.0, r.size.y)
		interact.shape = box
		interact.position = Vector3(r.get_center().x, 3.0, r.get_center().y)
	_place_level_lights()


## 레벨별 입구 횃불·창 빛 위치. 기본 위치는 처음 한 번 meta에 기억해 두고 표에 없는 레벨에서 되돌린다.
func _place_level_lights() -> void:
	var dressing := _visual.get_node_or_null("BuildingDressing")
	if dressing == null or not LEVEL_LIGHTS.has(core_type):
		return
	var spots: Dictionary = LEVEL_LIGHTS[core_type].get(_level(), {})
	for node_name in ["EntranceTorch", "WindowGlow", "TorchLight"]:
		var n := dressing.get_node_or_null(node_name) as Node3D
		if n == null:
			continue
		if not n.has_meta("default_pos"):
			n.set_meta("default_pos", n.position)
		n.position = n.get_meta("default_pos")
	for node_name in spots:
		var n := dressing.get_node_or_null(node_name) as Node3D
		if n != null:
			n.position = spots[node_name]
	var torch := dressing.get_node_or_null("EntranceTorch") as Node3D
	var torch_light := dressing.get_node_or_null("TorchLight") as Node3D
	if torch != null and torch_light != null:
		torch_light.position = torch.position + Vector3(0.0, 2.3, 0.0)


static func _apply_toon(node: Node) -> void:
	if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
		var mi := node as MeshInstance3D
		for s in mi.mesh.get_surface_count():
			var base := mi.mesh.surface_get_material(s)
			var mat := (base.duplicate() if base is StandardMaterial3D else StandardMaterial3D.new()) as StandardMaterial3D
			mat.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
			mat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
			mat.roughness = 1.0
			mi.set_surface_override_material(s, mat)
	for child in node.get_children():
		_apply_toon(child)


## Replace placeholder BoxMesh with a complete Quaternius modular building.
func _replace_with_quaternius() -> void:
	# Clear previous replacement root and hide primitive placeholders.
	for m in _quaternius_models:
		if is_instance_valid(m):
			m.free()
	_quaternius_models.clear()
	var parts: Dictionary = BUILDING_PARTS.get(core_type, {})
	if parts.is_empty():
		return
	_body_mesh.visible = false
	_roof_mesh.visible = false
	var replacement := Node3D.new()
	replacement.name = "ReplacementBuildingRoot"
	_visual.add_child(replacement)
	_quaternius_models.append(replacement)
	if _replace_with_cuteskull(replacement):
		return
	_assemble_modular_room(replacement, parts)


func _replace_with_cuteskull(root: Node3D) -> bool:
	var names: Array = CUTESKULL_BUILDINGS.get(core_type, [])
	if names.is_empty():
		return false
	var source_root := CUTESKULL_CITY.instantiate()
	var placed := 0
	for source_name in names:
		var source := source_root.get_node_or_null("88edabdafae14a9ca65722f3a709ce8a_fbx/RootNode2/" + source_name) as Node3D
		if source == null:
			continue
		var model := source.duplicate() as Node3D
		model.name = "Cuteskull_%s" % source_name
		var local_yaw := 0.0
		if core_type == "keep":
			if source_name == "Church_2":
				model.position = Vector3.ZERO
			elif source_name == "Castle_Tower_3":
				model.position = Vector3(-3.4, 0.0, -2.6)
			elif source_name == "Castle_Tower_1":
				model.position = Vector3(3.6, 0.0, -2.0)
			else:
				model.position = Vector3(3.2, 0.0, 3.0)
		else:
			model.position = Vector3.ZERO
		var model_scale := 0.145
		if source_name == "Castle_Tower_3":
			model_scale = 0.076
		elif source_name == "Castle_Tower_1":
			model_scale = 0.082
		elif source_name == "Castle_Tower_2":
			model_scale = 0.095
		elif source_name == "Castle_Wall":
			model_scale = 0.09
		elif core_type != "keep":
			model_scale = 0.17
		model.scale = Vector3.ONE * model_scale
		_normalize_cuteskull_model(model)
		_orient_cuteskull_model(model, local_yaw)
		model.set_meta("asset_source", "Cuteskull city16.fbx")
		model.set_meta("source_node", source_name)
		model.set_meta("kind", "core_building_visual")
		root.add_child(model)
		placed += 1
	source_root.free()
	return placed > 0


func _normalize_cuteskull_model(model: Node) -> void:
	for child in model.get_children():
		if child is MeshInstance3D and (child as MeshInstance3D).mesh:
			var aabb := (child as MeshInstance3D).mesh.get_aabb()
			# Source FBX is Z-up: center its XY footprint and put its minimum Z
			# on the source ground before applying the Y-up parent rotation.
			child.position = Vector3(-aabb.position.x - aabb.size.x * 0.5,
				-aabb.position.y - aabb.size.y * 0.5, -aabb.position.z)
			return


func _orient_cuteskull_model(model: Node3D, yaw_deg: float) -> void:
	var authored_scale := model.scale
	model.basis = Basis(Vector3.UP, deg_to_rad(yaw_deg)) \
		* Basis(Vector3.RIGHT, deg_to_rad(-90.0))
	model.scale = authored_scale


func _assemble_modular_room(root: Node3D, parts: Dictionary) -> void:
	var cells: int = int(parts.get("cells", 2))
	var visual_scale: float = float(parts.get("visual_scale", 0.72))
	var roof_scale: float = float(parts.get("roof_scale", 0.65))
	var wall_key: String = String(parts.get("wall", ""))
	var door_key: String = String(parts.get("door", wall_key))
	var window_key: String = String(parts.get("window", wall_key))
	var floor_key: String = String(parts.get("floor", "bld/floor_brick"))
	var half := float(cells)
	# Floor tiles create an explicit footprint, while the outer wall ring keeps
	# the entrance readable from the fixed top-down camera.
	for x in range(cells):
		for z in range(cells):
			_add_building_model(root, floor_key,
				Vector3(-half + 1.0 + x * 2.0, 0.0,
					half - 1.0 - z * 2.0), 0.0, visual_scale)
	for i in range(cells):
		var offset := -half + 1.0 + i * 2.0
		_add_building_model(root, wall_key, Vector3(offset, 0.0, -half),
			0.0, visual_scale)
		_add_building_model(root, wall_key, Vector3(-half, 0.0, offset),
			90.0, visual_scale)
		_add_building_model(root, wall_key, Vector3(half, 0.0, offset),
			90.0, visual_scale)
		# South side: centered door, windows on the remaining modules.
		var front_key := door_key if i == cells / 2 else window_key
		_add_building_model(root, front_key, Vector3(offset, 0.0, half),
			180.0, visual_scale)
	var roof := _add_building_model(root, String(parts.get("roof", "")),
		Vector3(0.0, 3.75, 0.0), 0.0, roof_scale)
	if roof != null:
		root.set_meta("roof_asset", parts.get("roof", ""))
	if core_type == "keep":
		_add_building_model(root, "bld/stairs_exterior_straight",
			Vector3(0.0, 0.0, half + 1.1), 180.0, visual_scale * 0.8)
		_add_building_model(root, "prop/torch_metal",
			Vector3(-half - 0.8, 0.0, half - 0.5), 0.0, 0.75)
		_add_building_model(root, "prop/torch_metal",
			Vector3(half + 0.8, 0.0, half - 0.5), 0.0, 0.75)
		# Four short stone piers give the Keep a compact defensive silhouette
		# without changing the gameplay footprint or adding collision owners.
		for corner in [Vector3(-2.5, 0.0, -2.5), Vector3(2.5, 0.0, -2.5),
				Vector3(-2.5, 0.0, 2.5), Vector3(2.5, 0.0, 2.5)]:
			_add_building_model(root, "bld/wall_brick_straight", corner,
				90.0, visual_scale * 0.82)
			_add_building_model(root, "bld/roof_roundtiles_6x6",
				corner + Vector3(0.0, 3.35, 0.0), 0.0, 0.34)
	elif core_type == "tavern":
		_add_building_model(root, "bld/chimney", Vector3(1.0, 0.0, -0.6),
			0.0, visual_scale)
		_add_building_model(root, "prop/lantern_wall",
			Vector3(half + 0.25, 1.6, half - 0.5), 90.0, 0.72)
	elif core_type == "inn":
		_add_building_model(root, "bld/chimney", Vector3(-1.0, 0.0, -0.6),
			0.0, visual_scale)
		_add_building_model(root, "bld/shutters_wide_open",
			Vector3(half + 0.2, 1.1, -0.1), 90.0, visual_scale * 0.8)
	elif core_type == "equipment":
		_add_building_model(root, "bld/chimney", Vector3(0.8, 0.0, -0.7),
			0.0, visual_scale)
		_add_building_model(root, "tool/anvil", Vector3(half + 0.65, 0.0, 0.7),
			15.0, visual_scale * 0.72)
		_add_building_model(root, "tool/workbench",
			Vector3(-half - 0.65, 0.0, 0.7), -15.0, visual_scale * 0.72)
	elif core_type == "grocery":
		_add_building_model(root, "prop/stall_empty",
			Vector3(0.0, 0.0, half + 1.0), 180.0, visual_scale * 0.82)


func _add_building_model(root: Node3D, key: String, pos: Vector3,
		yaw_deg: float, uniform_scale: float) -> Node3D:
	if key.is_empty():
		return null
	var model := VisualAssetCatalog3D.instantiate_model(key)
	if model == null:
		push_error("CoreBuilding3D: replacement model failed '%s'" % key)
		return null
	model.position = pos
	model.rotation.y = deg_to_rad(yaw_deg)
	model.scale = Vector3.ONE * uniform_scale
	model.visible = true
	model.set_meta("catalog_key", key)
	model.set_meta("kind", "core_building_visual")
	root.add_child(model)
	_enable_model_meshes(model)
	_apply_role_tone(model, key)
	return model


func _enable_model_meshes(node: Node) -> void:
	for child in node.get_children():
		if child is GeometryInstance3D:
			(child as GeometryInstance3D).visible = true
		_enable_model_meshes(child)


func _apply_role_tone(node: Node, key: String) -> void:
	var tone := Color(0.42, 0.42, 0.42)
	if core_type == "keep":
		# Keep stone is cool gray; its roof is charcoal slate.
		tone = Color(0.31, 0.34, 0.37) if key.begins_with("bld/roof") \
			else Color(0.52, 0.54, 0.55)
	elif key.begins_with("bld/roof"):
		tone = {
			"tavern": Color(0.30, 0.27, 0.23),
			"inn": Color(0.29, 0.30, 0.29),
			"grocery": Color(0.34, 0.29, 0.23),
			"equipment": Color(0.27, 0.28, 0.29),
		}.get(core_type, Color(0.32, 0.29, 0.25))
	else:
		tone = {
			"tavern": Color(0.52, 0.43, 0.34),
			"inn": Color(0.47, 0.46, 0.42),
			"grocery": Color(0.55, 0.48, 0.34),
			"equipment": Color(0.42, 0.43, 0.43),
		}.get(core_type, Color(0.45, 0.45, 0.45))
	var material := StandardMaterial3D.new()
	material.albedo_color = tone
	material.roughness = 0.92
	for child in node.get_children():
		if child is GeometryInstance3D:
			(child as GeometryInstance3D).material_override = material
		_apply_tone_to_children(child, material)


func _apply_tone_to_children(node: Node, material: StandardMaterial3D) -> void:
	for child in node.get_children():
		if child is GeometryInstance3D:
			(child as GeometryInstance3D).material_override = material
		_apply_tone_to_children(child, material)


func get_core_type() -> String:
	return core_type

func is_defense_target() -> bool:
	return core_type == "keep" and alive and current_hp > 0

func get_defense_bounds() -> AABB:
	var shape := get_node_or_null("CollisionShape3D") as CollisionShape3D
	var bounds := AABB(global_position, Vector3.ZERO)
	if shape != null and shape.shape is BoxShape3D:
		bounds = shape.global_transform * AABB(-(shape.shape as BoxShape3D).size / 2, (shape.shape as BoxShape3D).size)
	# 레벨 몸체가 정해진 단계는 몸체 상자만(판잣집의 넓은 공사 마당을 건물로 치지 않게)
	if _level_bodied():
		for extra in get_children():
			if extra is CollisionShape3D and String(extra.name).begins_with("LevelBody"):
				var s: Vector3 = (extra.shape as BoxShape3D).size
				bounds = bounds.merge(extra.global_transform * AABB(-s / 2, s))
		return bounds
	if is_instance_valid(_lowpoly_art):
		for mesh in _lowpoly_art.find_children("*", "MeshInstance3D", true, false):
			if mesh.mesh != null:
				bounds = bounds.merge(mesh.global_transform * mesh.mesh.get_aabb())
	return bounds

func get_defense_distance(point: Vector3) -> float:
	var bounds := get_defense_bounds()
	var nearest := Vector3(clampf(point.x, bounds.position.x, bounds.end.x), point.y, clampf(point.z, bounds.position.z, bounds.end.z))
	return WorldCoords3D.distance_xz(point, nearest)

func get_defense_attack_point(point: Vector3) -> Vector3:
	var bounds := get_defense_bounds().grow(NavigationPolicy3D.NAV_BAKE_RADIUS_UNITS + 0.25)
	return Vector3(clampf(point.x, bounds.position.x, bounds.end.x), WorldCoords3D.GROUND_Y, clampf(point.z, bounds.position.z, bounds.end.z))

func take_damage(amount: int) -> void:
	if not is_defense_target() or amount <= 0:
		return
	current_hp = maxi(0, current_hp - amount)
	set_visual_integrity(float(current_hp) / maxf(max_hp, 1))
	health_changed.emit(current_hp, max_hp)
	if current_hp == 0:
		alive = false
		for shape in find_children("*", "CollisionShape3D", true, false):
			if shape.get_parent() is StaticBody3D:
				shape.get_parent().remove_child(shape)
				shape.queue_free()
		NavigationPolicy3D.request_rebuild_debounced(get_tree())
		GameTime.set_time_scale(GameTime.TIME_SCALE_PAUSE)
		defense_failed.emit(self)


## TASK-022-2: 여관은 InnCapacity(데이터 기반 업그레이드 레벨)를 레벨 소스로 사용한다.
## 그 외 핵심 건물은 여전히 업그레이드 미구현이므로 1을 유지한다(2D와 동일 계약).
func get_level() -> int:
	if core_type == "inn":
		return InnCapacity.get_level()
	return 1


func get_building_label() -> String:
	return String(LABELS.get(core_type, LABELS["tavern"]))


func get_interact_prompt() -> String:
	return "%s (Lv.%d)" % [get_building_label(), get_level()]


## TASK-022-3: 여관 레벨에 따른 placeholder prop/visual variation.
## 기존 Body/Roof placeholder는 유지하고, 레벨이 오를수록 장식 prop을 추가해
## "업그레이드가 시각적으로 드러난다"를 표현한다. logic/collision은 건드리지 않는다.
## 레벨 1: 변화 없음(기본). 레벨 2: 출입구 옆 확장 박스 + 깃발. 레벨 3: 추가 확장 + 지붕 마감.
func _update_inn_visual(level: int) -> void:
	_clear_props()
	if level >= 2:
		_add_prop_box(Vector3(2.2, 0.9, 1.0), Vector3(1.0, 1.0, 1.0), PROP_COLOR)
		_add_prop_box(Vector3(-2.2, 1.2, -1.2), Vector3(0.8, 0.8, 0.8), PROP_COLOR.darkened(0.2))
		_add_flag(Vector3(0.0, 4.6, 0.0))
	if level >= 3:
		_add_prop_box(Vector3(0.0, 4.5, 0.0), Vector3(4.6, 0.4, 4.6),
			PLACEHOLDER_COLORS["inn"].darkened(0.45))
		_add_prop_box(Vector3(-2.6, 0.9, 0.0), Vector3(0.6, 1.4, 0.6), PROP_COLOR.darkened(0.3))
	# 레벨 prop은 placeholder 상자라 low-poly 건물 위에서는 숨긴다(노드·레벨 계약은 유지).
	if _lowpoly_art != null and _props_root != null:
		_props_root.visible = false


## prop 루트를 한 번만 생성하고 재사용한다. queue_free로 루트를 갈아엎으면
## 같은 이름("InnProps")의 freed 노드가 같은 프레임에 남아 get_node가 오래된
## 빈 노드를 반환하는 문제가 있어, 루트는 유지하고 자식 prop만 비운다.
func _ensure_props_root() -> Node3D:
	if _props_root == null or not is_instance_valid(_props_root):
		_props_root = Node3D.new()
		_props_root.name = "InnProps"
		_visual.add_child(_props_root)
	return _props_root


func _clear_props() -> void:
	var root := _ensure_props_root()
	for child in root.get_children():
		child.free()


func _add_prop_box(pos: Vector3, size: Vector3, color: Color) -> void:
	var mi := MeshInstance3D.new()
	mi.name = "PropBox"
	mi.mesh = BoxMesh.new()
	(mi.mesh as BoxMesh).size = size
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 1.0
	mi.material_override = mat
	mi.position = pos
	_ensure_props_root().add_child(mi)


func _add_flag(pos: Vector3) -> void:
	var pole := MeshInstance3D.new()
	pole.name = "FlagPole"
	pole.mesh = CylinderMesh.new()
	(pole.mesh as CylinderMesh).top_radius = 0.04
	(pole.mesh as CylinderMesh).bottom_radius = 0.04
	(pole.mesh as CylinderMesh).height = 1.6
	var pole_mat := StandardMaterial3D.new()
	pole_mat.albedo_color = Color(0.4, 0.36, 0.3)
	pole.material_override = pole_mat
	pole.position = pos
	_ensure_props_root().add_child(pole)
	var banner := MeshInstance3D.new()
	banner.name = "FlagBanner"
	banner.mesh = BoxMesh.new()
	(banner.mesh as BoxMesh).size = Vector3(0.8, 0.45, 0.05)
	var banner_mat := StandardMaterial3D.new()
	banner_mat.albedo_color = FLAG_COLOR
	banner.material_override = banner_mat
	banner.position = pos + Vector3(0.4, 0.4, 0.0)
	_ensure_props_root().add_child(banner)


func _on_inn_level_changed(level: int, _worker_capacity: int, _mercenary_capacity: int) -> void:
	if core_type != "inn":
		return
	_update_inn_visual(level)
	_name_label.text = get_building_label()
	set_upgrade_level(level)  # 여관 레벨은 InnCapacity가 갖는다(업그레이드·불러오기 모두 이 신호)
