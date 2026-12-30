extends Node3D

## 원본 키트의 건물과 수레 위치는 이동·채집 충돌 기준으로 유지한다.
## 2026-11-15: 채석장처럼 누르면 창이 뜨고 벌목꾼을 고용·업그레이드한다(보이지 않는 Lumberyard3D가 붙어 있다).
## 숲 나무는 NaturalWorld3D.in_lumber_camp()로 비우고, 벌목꾼이 벨 나무는 빈터 둘레에 따로 심는다.
const ART := preload("res://assets/production/lumber_camp/lumber_camp_loading.glb")


func _ready() -> void:
	name = "LumberCampSite"
	var model := ART.instantiate() as Node3D
	model.hide()
	add_child(model)
	var blockers := StaticBody3D.new()
	blockers.name = "LumberCampObstacles"
	blockers.collision_layer = CollisionLayers3D.BUILDING
	blockers.collision_mask = 0
	add_child(blockers)
	var solid := model.find_child("Solid_Mesh", true, false) as MeshInstance3D
	if solid != null:
		var shape := solid.mesh.create_trimesh_shape()
		if shape != null:
			shape.backface_collision = true
			var collider := CollisionShape3D.new()
			collider.name = "Buildings"
			collider.shape = shape
			collider.transform = blockers.global_transform.affine_inverse() * solid.global_transform
			blockers.add_child(collider)
	var cart := model.find_child("TimberTransportCart", true, false) as MeshInstance3D
	var cart_box := BoxShape3D.new()
	cart_box.size = Vector3(3.86, 2.12, 3.0)
	var cart_collider := CollisionShape3D.new()
	cart_collider.name = "LoadingCart"
	cart_collider.shape = cart_box
	cart_collider.transform = blockers.global_transform.affine_inverse() * cart.global_transform * Transform3D(Basis.IDENTITY, Vector3(0, 1.05, 0))
	blockers.add_child(cart_collider)
	# The authored planks, saw, mill and stacked logs share a single mesh.
	var mill := BuildingDressing3D.add_detail(self, preload("res://assets/production/capital/sawyer.res"))
	var wagon := BuildingDressing3D.add_detail(self, preload("res://assets/production/capital/lumber_wagon.res"))
	wagon.global_transform = cart.global_transform
	mill.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	wagon.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	_ground.call_deferred()
	_make_workplace.call_deferred()


## 마당은 밟힌 흙, 마을 남문 쪽으로 흙길을 잇는다.
func _ground() -> void:
	var ground := get_tree().get_first_node_in_group("ground_tiles_3d") as GroundTiles3D
	if ground == null:
		ground = get_parent().get_parent().find_child("GroundTiles3D", true, false) as GroundTiles3D
	if ground == null:
		return
	var o := Vector2(global_position.x, global_position.z)
	ground.set_lumber_floor(o)
	ground.add_road(o + Vector2(-15, 2), o + Vector2(16, 2), 11.0, false)
	ground.add_road(o + Vector2(-12, 10), o + Vector2(18, 10), 6.0, false)
	var road := PackedVector2Array([o + Vector2(22, -6), Vector2(-126.3, 193.6), Vector2(-111.6, 163.6), Vector2(-53.0, 146.8), Vector2(-2.0, 140.9)])  # 2026-11-29 마을 넓이 2배로 옮김
	for i in range(road.size() - 1):
		ground.add_road(road[i], road[i + 1], 1.95, false)


const WORKPLACE_SCENE := preload("res://scenes/lumberyard_3d.tscn")
const TREE_SCENE := preload("res://scenes/tree_3d.tscn")
const SITE := preload("res://scripts/medieval_quarry_site_3d.gd")


## 벌목장 작업장(건물 모양 없음)과 벌목꾼이 벨 나무를 만든다. 일꾼 Actor가 붙는 부모는 WorldContent3D.
func _make_workplace() -> void:
	var parent := get_parent().get_parent() as Node3D
	if parent == null:
		parent = get_parent() as Node3D
	var yard := WORKPLACE_SCENE.instantiate() as Lumberyard3D
	yard.name = "SiteLumberyard"
	yard.set_meta("work_site", "lumber")
	yard.set_meta(SITE.META_LEVEL, 1)
	yard.position = parent.to_local(global_position)
	yard.collision_layer = 0
	yard.work_radius = 560.0   # px 단위(= 70유닛): 빈터 둘레 숲까지
	parent.add_child(yard)
	yard.remove_from_group("buildings_3d")
	yard.add_to_group("work_sites_3d")
	(yard.get_node("CollisionShape3D") as CollisionShape3D).disabled = true
	yard.max_workers = SITE.LEVEL_WORKERS[0]
	var meadow := preload("res://scripts/herb_site_3d.gd").new()
	meadow.position = yard.position + Vector3(0, 0, 29)
	parent.add_child(meadow)
	(yard.get_node("SpawnPoint") as Marker3D).position = Vector3(4.0, 0, 5.0)
	(yard.get_node("DepositPoint") as Marker3D).position = Vector3(-2.0, 0, 3.5)
	var box := BoxShape3D.new()
	box.size = Vector3(52.0, 10.0, 40.0)
	var area_shape := yard.get_node("Interact/CollisionShape3D") as CollisionShape3D
	area_shape.shape = box
	area_shape.position = Vector3(0.0, 4.0, 0.0)
	(yard.get_node("Interact") as Interactable3D).prompt = "벌목장 관리"
	# 벨 수 있는 나무(베면 그루터기가 됐다가 다시 자란다): 빈터 북쪽·동쪽·서쪽 둘레
	var rng := RandomNumberGenerator.new()
	rng.seed = 5521
	var world := preload("res://scripts/natural_world_3d.gd")
	for i in 20:
		var a := lerpf(PI * 0.92, PI * 2.12, (i + rng.randf() * 0.6) / 20.0)
		var k := rng.randf_range(1.12, 1.55)
		var p := world.LUMBER_CAMP + Vector2(0.0, 7.0) + Vector2(cos(a) * 37.0, sin(a) * 34.0) * k
		if FortressLayout3D.in_field(p, 6.0) or FortressLayout3D.road_distance(p) < 5.0 or world.in_lumber_camp(p):
			continue
		var tree := TREE_SCENE.instantiate() as Node3D
		tree.position = parent.to_local(Vector3(p.x, 0, p.y))
		parent.add_child(tree)
