extends Node3D
class_name TownFill3D

## 두 문의 도시의 시설·민가(2027-01-02). 자리는 FortressLayout3D(FACILITIES·HOMES), 모델은 CityArt3D.
## - 시설·민가는 한 채가 한 물체(StaticBody3D)다: 누르고, 부서지고, 건설 모드에서 옮긴다.
## - 핵심 건물 다섯(거점·주점·여관·식료품점·장비점)은 main_3d.tscn의 CoreBuilding3D가 세운다.
## - 민가 71채 가운데 WORKER_HOMES만 일꾼 자리를 준다(houses_3d). 나머지는 풍경 민가(town_homes_3d)라
##   일꾼 자리·마을 규모에 세지 않는다. 플레이어가 지은 민가는 houses_3d다.
## - 감시탑·마력탑은 플레이어가 짓고, 정문·작은 문 앞 양 끝에 둘이 처음부터 서 있다.
## - 바깥 숲(FOREST_BELTS)·덤불·길가 돌: 도시 그림 범위 밖에만 MultiMesh로 심는다(시각 전용).
## WorldContent3D 아래에서 TownWall3D 다음에 생성되어 첫 nav bake 전에 존재한다.

const RIDGES := preload("res://scripts/northern_terrain_3d.gd")
const NATURAL := preload("res://scripts/natural_world_3d.gd")
const ENV := "res://assets/production/lowpoly_env/"
## 탑: [glb 경로, footprint(x, z)]. 배율은 WatchTower3D.MODEL_SCALE.
const TOWERS := {
	"watchtower": ["res://assets/production/damage_states/watchtower_100.glb", Vector2(7.0, 7.0)],
	"mage_tower": ["res://assets/production/damage_states/mage_tower_100.glb", Vector2(7.0, 7.0)],
}
const START_TOWERS := [Vector3(-186, 0, -98), Vector3(-186, 0, 98)]
## 플레이어가 짓는 민가: 종류 → [[모델, 가로 배율, 깊이 배율, 지붕 색], …]. 같은 종류를 또 지으면 다음 모양.
const HOUSE_KINDS := ["house", "stonehouse", "shack", "longhouse"]
const HOUSE_MODELS := {
	"house": [["Weavers0", 0.9652, 1.0029, 2], ["HoistHouse0", 1.045, 1.034, 0], ["Jetty2", 1.045, 1.0193, 3], ["Weavers1", 0.9652, 1.0029, 1]],
	"stonehouse": [["Rubble4", 1.0112, 1.0337, 0], ["Rubble0", 0.991, 0.8962, 1]],
	"shack": [["Croft1", 1.045, 1.034, 2], ["Croft2", 1.045, 1.034, 0]],
	"longhouse": [["Longhouse0", 0.9221, 1.034, 2], ["Longhouse2", 0.9221, 1.034, 1]],
}
const HOUSE_LOTS := {"house": Vector2(13.5, 9.5), "stonehouse": Vector2(13.5, 9.5), "shack": Vector2(11.22, 9.08), "longhouse": Vector2(13.5, 8.93)}
## 모델 이름 앞부분 → 종류(저장·이름표용)
const MODEL_KINDS := {"Croft": "shack", "Rubble": "stonehouse", "Longhouse": "longhouse", "Ell": "longhouse"}
## 이름표만 있는 건물(기능은 나중에 정한다)
const LABEL_ONLY := ["barracks_1", "barracks_2", "barracks_3", "guild_fighters", "guild_mages", "guild_hunters", "guild_shadows"]
const CORE_KINDS := ["keep", "tavern", "inn", "grocery", "equipment"]
## 숲 띠: [사각형, 개수, 활엽수 비율]. 길·밭·개울·마을·산 몸통·건물은 비운다(시각 전용).
const FOREST_BELTS := [
	[Rect2(-201.0, -238.8, 132.7, 84.4), 264, 0.2], [Rect2(105.2, -238.8, 184.0, 130.5), 408, 0.25],
	[Rect2(226.2, -105.2, 126.0, 204.2), 288, 0.35], [Rect2(-205.2, 135.9, 112.3, 132.2), 264, 0.3],
	[Rect2(167.4, 86.7, 126.0, 84.9), 120, 0.4], [Rect2(-192.6, 276.6, 406.1, 84.0), 336, 0.3],
	[Rect2(205.2, 226.2, 147.0, 105.0), 144, 0.4], [Rect2(-80.6, -238.8, 55.4, 63.0), 72, 0.2],
	[Rect2(25.2, -238.8, 61.5, 63.0), 72, 0.2],
]
const VILLAGE_OAKS := 40
const SEED := 7349
## 어둠 속 사거리 판정용 불빛 반지름: 시설·민가 입구, 감시탑
const DOOR_LIGHT := 4.5
const TOWER_LIGHT := 7.0

var _night_lights: Array = []
var _placed := 0
var _forest_trees := 0
var _trees: Array[Vector2] = []
var _grove_centers: Array[Vector2] = []
var _clutter_count := 0
var _night_on := false


func _ready() -> void:
	for t in MapLayout3D.outer_starter_trees():
		_trees.append(t * WorldCoords3D.PX_TO_UNIT)
	for cluster in MapLayout3D.outer_forest_clusters():
		for t in cluster.get("trees", []):
			_trees.append(t * WorldCoords3D.PX_TO_UNIT)
	for kind in FortressLayout3D.FACILITIES:
		if not kind in CORE_KINDS:
			_place_facility(kind)
	for i in FortressLayout3D.HOMES.size():
		var h: Array = FortressLayout3D.HOMES[i]
		var body := _place_home(_kind_of_model(h[0]), [h[0], h[4], h[5], h[6]], Vector2(h[7], h[8]), Vector3(h[1], 0.0, h[2]), h[3] + PI / 2.0)
		body.add_to_group("houses_3d" if i in FortressLayout3D.WORKER_HOMES else "town_homes_3d")
	for at in START_TOWERS:
		_place_tower("watchtower", at, PI / 2.0)
	_plant_forests()
	_scatter_clutter()
	refresh_aprons()
	var clock := get_node_or_null("/root/GameTime")
	if clock != null:
		clock.phase_changed.connect(_on_phase_changed)
		_set_night(clock.get_phase() == clock.Phase.NIGHT)


func get_placed_count() -> int:
	return _placed


## 장식 숲 나무 수(띠 + 마을 둘레 활엽수).
func get_district_house_count() -> int:
	return _forest_trees


func get_clutter_count() -> int:
	return _clutter_count


static func _kind_of_model(model: String) -> String:
	for prefix in MODEL_KINDS:
		if model.begins_with(prefix):
			return MODEL_KINDS[prefix]
	return "house"


## 옮길 수 있는 건물의 뿌리(자기 충돌체를 가진 StaticBody). lot = 정면 가로 x 깊이.
func _root(kind: String, pos: Vector3, yaw: float, lot: Vector2) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = "%s_%d" % [kind, _placed]
	body.collision_layer = CollisionLayers3D.BUILDING
	body.collision_mask = 0
	body.position = Vector3(pos.x, 0.0, pos.z)
	body.rotation.y = yaw
	body.add_to_group("movable_3d")
	body.add_to_group("town_buildings_3d")
	body.set_meta("town_kind", kind)
	body.set_meta("lot", lot)
	add_child(body)
	_placed += 1
	return body


func _place_facility(kind: String) -> void:
	var f: Array = FortressLayout3D.FACILITIES[kind]
	var lot: Vector2 = f[3]
	var body := _root(kind, Vector3(f[1].x, 0.0, f[1].y), f[2], lot)
	CityArt3D.boxes(body, kind)
	var node := Node3D.new()
	node.name = "Building"
	body.add_child(node)
	CityArt3D.facility(node, kind)
	# 시설 등록: 호버 설명(BuildingHoverInfo)용 그룹·메타와 클릭 영역(INTERACTABLE).
	node.add_to_group("service_buildings_3d")
	node.set_meta("service_type", kind)
	node.set_meta("footprint", lot)
	if ServiceInteractable3D.has_target(kind):
		var area := ServiceInteractable3D.new()
		area.name = "Interact"
		area.service_type = kind
		area.collision_layer = CollisionLayers3D.INTERACTABLE
		area.collision_mask = 0
		CityArt3D.box(area, Vector3(0, 3.0, 0), Vector3(lot.x * 0.8, 6.0, lot.y * 0.8))
		node.add_child(area)
	if _placed % 2 == 1:
		_mark(body, Vector3(0, 1.3, lot.y / 2.0 + 0.6), DOOR_LIGHT)


## look = [모델, 가로 배율, 깊이 배율, 지붕 색]
func _place_home(kind: String, look: Array, lot: Vector2, pos: Vector3, yaw: float) -> StaticBody3D:
	var body := _root(kind, pos, yaw, lot)
	CityArt3D.home(body, look[0], Vector2(look[1], look[2]), look[3])
	CityArt3D.box(body, Vector3(0, 2.0, 0), Vector3(lot.x - 0.4, 4.0, lot.y - 0.4))
	if _placed % 3 == 0:
		_mark(body, Vector3(0, 1.3, lot.y / 2.0 + 0.6), DOOR_LIGHT)
	return body


func _place_tower(kind: String, pos: Vector3, yaw: float) -> Node3D:
	var spec: Array = TOWERS[kind]
	var body := _root(kind, pos, yaw, spec[1])
	# 일반병·원거리 정예(감시탑)나 마법사(마력탑)를 올려 밤에 쏜다.
	body.add_child(WatchTower3D.new() if kind == "watchtower" else MageTower3D.new())
	var node := (load(String(spec[0])) as PackedScene).instantiate() as Node3D
	node.scale = Vector3.ONE * WatchTower3D.MODEL_SCALE
	body.add_child(node)
	BuildingDressing3D._toon_no_shadow(node)
	BuildingDressing3D.attach_solid_collision(node)
	CityArt3D.dress(node, kind + "_100")
	if kind == "watchtower":
		_mark(body, Vector3(0, 7.8, 0), TOWER_LIGHT)
	CityArt3D.box(body, Vector3(0, 1.2, 0), Vector3(spec[1].x - 0.4, 2.4, spec[1].y - 0.4))
	return body


## 숲 띠와 마을 안 활엽수를 MultiMesh로 심는다(결정적 난수).
func _plant_forests() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED
	var pines: Array[Transform3D] = []
	var oaks: Array[Transform3D] = []
	_grove_centers.clear()
	for belt in FOREST_BELTS:
		var area: Rect2 = belt[0]
		# 군락 중심을 먼저 뽑고 나무는 그 둘레에 정규분포로 모은다(숲 사이 빈터).
		var centers: Array[Vector2] = []
		# 2026-11-13: 듬성듬성한 작은 나무 → 군락을 크게, 나무를 3배로, 키도 키워 숲답게
		for k in maxi(2, int(belt[1]) / 30):
			centers.append(area.position + Vector2(rng.randf() * area.size.x, rng.randf() * area.size.y))
		_grove_centers.append_array(centers)
		for i in int(belt[1]) * 3:
			var c: Vector2 = centers[rng.randi() % centers.size()]
			var p := c + Vector2(rng.randfn(0.0, 12.0), rng.randfn(0.0, 9.5))
			var s := rng.randf_range(2.4, 3.8)
			var yaw := rng.randf() * TAU
			var is_oak := rng.randf() < float(belt[2])
			if not _tree_ok(p, 2.5):
				continue
			var xf := Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3(s, s, s)), Vector3(p.x, 0, p.y))
			if is_oak:
				oaks.append(xf)
			else:
				pines.append(xf)
	var vill := FortressLayout3D.VILLAGE
	for i in VILLAGE_OAKS:
		var a := rng.randf() * TAU
		var r := sqrt(rng.randf()) * vill.z
		var p := Vector2(vill.x, vill.y) + Vector2(cos(a), sin(a)) * r
		var s := rng.randf_range(1.1, 1.6)
		if not _tree_ok(p, 3.0):
			continue
		var basis := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, s, s))
		if not FortressLayout3D.inside_town(p):
			oaks.append(Transform3D(basis, Vector3(p.x, 0, p.y)))
	const PIXEL_TREE := preload("res://scripts/pixel_tree_visual_3d.gd")
	var batches := [[], [], [], [], [], []]
	for trees in [pines, oaks]:
		for xf: Transform3D in trees:
			var point := Vector2(xf.origin.x, xf.origin.z)
			if NATURAL.in_lumber_camp(point) or not NATURAL.clear_for_foliage(point, 6.5):
				continue
			var rise := RIDGES.village_height(point)
			if rise > 6.0:
				continue
			xf.origin.y = rise
			var species := PIXEL_TREE.species_at(xf.origin.z)
			if FortressLayout3D.inside_town(point):
				species = 3
			var size := posmod(hash(xf.origin), 3)
			var height := xf.basis.x.length() * (2.7 + size * 0.55)
			batches[species + size].append(Transform3D(Basis.from_scale(Vector3.ONE * height), xf.origin))
	_forest_trees = 0
	for variant in batches.size():
		PIXEL_TREE.add_batch(self, batches[variant], variant)
		_forest_trees += batches[variant].size()


## 덤불(숲 가장자리)과 작은 돌(길가·풀밭)을 MultiMesh로 흩는다.
func _scatter_clutter() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED + 23
	var bushes: Array[Transform3D] = []
	var rocks: Array[Transform3D] = []
	for c in _grove_centers:
		for i in 7:
			var a := rng.randf() * TAU
			_add_clutter(bushes, c + Vector2(cos(a), sin(a)) * rng.randf_range(8.0, 12.0), rng.randf_range(0.7, 1.3), rng)
	for r in FortressLayout3D.ROADS:
		var a: Vector2 = r[0]
		var b: Vector2 = r[1]
		var length := a.distance_to(b)
		var dir := (b - a) / maxf(length, 0.001)
		var side := Vector2(-dir.y, dir.x)
		var t := rng.randf_range(2.0, 6.0)
		while t < length:
			_add_clutter(rocks, a + dir * t + side * (float(r[2]) + rng.randf_range(0.5, 1.2)) * (1.0 if rng.randf() < 0.5 else -1.0), rng.randf_range(0.3, 0.55), rng)
			t += rng.randf_range(7.0, 14.0)
	_multimesh(ENV + "env_bush.glb", bushes, "Bushes")
	_multimesh(ENV + "env_rock.glb", rocks, "Pebbles")
	_clutter_count = bushes.size() + rocks.size()


func _add_clutter(out: Array[Transform3D], p: Vector2, s: float, rng: RandomNumberGenerator) -> void:
	var yaw := rng.randf() * TAU
	if not NATURAL.clear_for_foliage(p, 1.2) or RIDGES.village_height(p) > .15:
		return
	if FortressLayout3D.road_distance(p) < 0.3 or FortressLayout3D.in_field(p, 0.3) \
			or FortressLayout3D.in_stream(p, 0.8) or FortressLayout3D.in_mountain(p) \
			or FortressLayout3D.wall_distance(p) < 2.5:
		return
	out.append(Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3(s, s, s)), Vector3(p.x, 0, p.y)))


func _tree_ok(p: Vector2, road_clear: float) -> bool:
	if FortressLayout3D.road_distance(p) < road_clear or FortressLayout3D.in_field(p, 1.0) \
			or (road_clear < 3.0 and FortressLayout3D.inside_town(p)) \
			or FortressLayout3D.in_stream(p, 2.0) or FortressLayout3D.in_mountain(p) \
			or FortressLayout3D.wall_distance(p) < 4.0:
		return false
	# 동쪽 큰 강(NaturalWorld3D) 물 위와 둑에도 심지 않는다. 다리 어귀(강가 길 둘레)는 다리를 가리지 않게 더 비운다.
	var river_gap := absf(p.x - NATURAL.river_x(p.y)) - NATURAL.river_width(p.y) * 0.5
	if river_gap < 6.0 or (river_gap < 16.0 and FortressLayout3D.road_distance(p) < 12.0):
		return false
	for t in _trees:
		if p.distance_to(t) < 1.5:
			return false
	return true


## GLB의 메시(여러 조각)를 조각마다 MultiMesh 하나로 그린다.
func _multimesh(path: String, xfs: Array[Transform3D], node_name: String) -> void:
	if xfs.is_empty():
		return
	var src := (load(path) as PackedScene).instantiate() as Node3D
	var holder := Node3D.new()
	holder.name = node_name
	add_child(holder)
	_mm_build(src, Transform3D.IDENTITY, xfs, holder)
	src.free()


func _mm_build(node: Node, parent_xf: Transform3D, xfs: Array[Transform3D], holder: Node3D) -> void:
	var xf := parent_xf
	if node is Node3D:
		xf = parent_xf * (node as Node3D).transform
	if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
		var mesh := ((node as MeshInstance3D).mesh as Mesh).duplicate() as Mesh
		for s in mesh.get_surface_count():
			var base := mesh.surface_get_material(s)
			var mat := (base.duplicate() if base is StandardMaterial3D else StandardMaterial3D.new()) as StandardMaterial3D
			mat.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
			mat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
			mat.roughness = 1.0
			mesh.surface_set_material(s, mat)
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = mesh
		mm.instance_count = xfs.size()
		for i in xfs.size():
			mm.set_instance_transform(i, xfs[i] * xf)
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		holder.add_child(mmi)
	for c in node.get_children():
		_mm_build(c, xf, xfs, holder)


func _mark(body: Node3D, at: Vector3, radius: float) -> void:
	var l := CityArt3D.night_mark(body, at, radius)
	l.visible = _night_on
	_night_lights.append(l)


func _on_phase_changed(phase: int, _day_number: int) -> void:
	_set_night(phase == get_node("/root/GameTime").Phase.NIGHT)


func _set_night(on: bool) -> void:
	_night_on = on
	_night_lights = _night_lights.filter(func(l): return is_instance_valid(l))
	for l in _night_lights:
		l.visible = on and not l.has_meta(SiegeTarget3D.META_DOWN)


## 같은 종류로 이미 지어진 집 수에 따라 모양이 바뀐다.
static func next_look(tree: SceneTree, kind: String) -> Array:
	var count := 0
	for house in tree.get_nodes_in_group("houses_3d"):
		if house.get_meta("town_kind", "") == kind and not house.is_queued_for_deletion():
			count += 1
	return HOUSE_MODELS[kind][count % HOUSE_MODELS[kind].size()]


## 민가 한 채를 짓는다(위치·겹침 검사와 비용은 호출자). 1채 = 시설 일꾼 자리 +2(SquadCapacity).
func build_house_at(kind: String, pos: Vector3, yaw: float) -> Node3D:
	if not kind in HOUSE_KINDS:
		return null
	var house := _place_home(kind, next_look(get_tree(), kind), HOUSE_LOTS[kind], pos, yaw)
	house.add_to_group("houses_3d")
	refresh_aprons()
	NavigationPolicy3D.request_rebuild_debounced(get_tree())
	return house


## 감시탑(또는 마력탑 kind "mage_tower") 한 채를 짓는다(위치·비용 검사는 호출자). 만든 탑 뿌리를 돌려준다.
func build_tower_at(pos: Vector3, yaw: float, kind := "watchtower") -> Node3D:
	var tower := _place_tower(kind, pos, yaw)
	NavigationPolicy3D.request_rebuild_debounced(get_tree())
	return tower


static func house_footprint(kind: String) -> Vector2:
	return TOWERS[kind][1] if TOWERS.has(kind) else HOUSE_LOTS[kind]


## 건물을 옮긴 뒤: 성 밖 건물의 마당 흙빛과 집 앞 소품을 지금 자리로 맞춘다.
func refresh_aprons() -> void:
	var aprons: Array[Rect2] = []
	for node: Node3D in get_tree().get_nodes_in_group("town_buildings_3d") + get_tree().get_nodes_in_group("core_buildings_3d"):
		var at := Vector2(node.global_position.x, node.global_position.z)
		if FortressLayout3D.inside_town(at) or TOWERS.has(node.get_meta("town_kind", "")):
			continue
		var lot: Vector2 = node.get_meta("lot")
		var size := Vector2(lot.y, lot.x) if absf(sin(node.global_rotation.y)) > 0.5 else lot
		aprons.append(Rect2(at - size / 2.0, size).grow(0.8))
	var ground := get_parent().get_node_or_null("GroundTiles3D")
	if ground != null:
		ground.set_aprons(aprons)
	var art := get_tree().get_first_node_in_group("city_art_3d")
	if art != null:
		art.refresh_wares()
