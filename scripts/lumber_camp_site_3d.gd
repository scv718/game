extends Node3D

## Shared equipment anchors. The building faces and cart transform are stored
## separately from their art so no collision guide scene is instantiated.
const Shapes := preload("res://assets/production/countryside/footprints.res")
const Trees := preload("res://scripts/pixel_tree_visual_3d.gd")
const WORKPLACE_SCENE := preload("res://scenes/lumberyard_3d.tscn")
const TREE_SCENE := preload("res://scenes/tree_3d.tscn")
const SITE := preload("res://scripts/medieval_quarry_site_3d.gd")


func _ready() -> void:
	name = "LumberCampSite"
	var blockers := StaticBody3D.new()
	blockers.name = "LumberCampObstacles"
	blockers.collision_layer = CollisionLayers3D.BUILDING
	blockers.collision_mask = 0
	add_child(blockers)
	var parts: Array = Shapes.get_meta("buildings")
	var solid := ConcavePolygonShape3D.new()
	solid.backface_collision = true
	solid.set_faces(parts[0][1])
	var buildings := CollisionShape3D.new()
	buildings.name = "Buildings"
	buildings.shape = solid
	buildings.transform = parts[0][0]
	blockers.add_child(buildings)
	var box := BoxShape3D.new()
	box.size = parts[1][1]
	var cart := CollisionShape3D.new()
	cart.name = "LoadingCart"
	cart.shape = box
	cart.transform = parts[1][0]
	blockers.add_child(cart)
	Trees.palette(self).install(self, "worksites", "lumber")
	_make_workplace.call_deferred()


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
	# All twenty seeded anchors are work trees. Regrading the camp path must not remove one.
	for i in 20:
		var a := lerpf(PI * 0.92, PI * 2.12, (i + rng.randf() * 0.6) / 20.0)
		var k := rng.randf_range(1.12, 1.55)
		var p := world.LUMBER_CAMP + Vector2(0.0, 7.0) + Vector2(cos(a) * 37.0, sin(a) * 34.0) * k
		var tree := TREE_SCENE.instantiate() as Node3D
		tree.position = parent.to_local(Vector3(p.x, 0, p.y))
		parent.add_child(tree)
