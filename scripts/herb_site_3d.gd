extends Workplace3D

## 벌목장 남쪽 빈터. 충돌체와 건설 칸을 추가하지 않는다.
const HERB := preload("res://scenes/wild_herb_3d.tscn")
const BUNCH := 3
var work_radius := 112.0
var patches: Array[WildHerb3D] = []


func _init() -> void:
	name = "HerbMeadow"
	set_meta("work_site", "wild_herb")
	collision_layer = 0
	collision_mask = 0
	var visual := Node3D.new()
	visual.name = "Visual"
	add_child(visual)
	var deposit := Marker3D.new()
	deposit.name = "DepositPoint"
	deposit.position = Vector3(0, 0, -4)
	add_child(deposit)
	var area := Interactable3D.new()
	area.name = "Interact"
	area.collision_layer = 256
	area.collision_mask = 0
	area.prompt = "약초 채집"
	var hit := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(14, 2, 6)
	hit.shape = box
	area.add_child(hit)
	add_child(area)


func _ready() -> void:
	add_to_group("work_sites_3d")
	for x in [-5, 5]:
		var plant := HERB.instantiate() as WildHerb3D
		plant.position = Vector3(x, 0, 0)
		plant.max_amount = BUNCH
		plant.current_amount = BUNCH
		plant.daily_regrowth = true
		patches.append(plant)
		add_child(plant)
		_dress(plant)
	get_node("/root/GameTime").phase_changed.connect(_on_phase)


func _dress(plant: WildHerb3D) -> void:
	var leaves := plant.get_node("Visual/GrownVisual") as MeshInstance3D
	var leaf := SphereMesh.new()
	leaf.radial_segments = 8
	leaf.rings = 4
	leaf.material = leaves.mesh.material
	leaves.mesh = leaf
	leaves.scale = Vector3(0.6, 1.3, 0.6)
	var bloom := SphereMesh.new()
	bloom.radial_segments = 6
	bloom.rings = 3
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color("ffdc88")
	bloom.material = mat
	for i in 9:
		var angle := i * TAU / 9.0
		var sprig := MeshInstance3D.new()
		sprig.mesh = leaf
		sprig.rotation.z = -0.85
		sprig.rotate_y(angle)
		sprig.position = Vector3.RIGHT.rotated(Vector3.UP, angle) * 1.35
		sprig.scale = Vector3(1.1, 0.9, 0.8)
		leaves.add_child(sprig)
		if i % 3 == 0:
			var flower := MeshInstance3D.new()
			flower.mesh = bloom
			flower.scale = Vector3(0.85, 0.32, 0.85)
			flower.position = sprig.position * 0.6 + Vector3.UP * 0.55
			leaves.add_child(flower)


func _on_phase(phase: int, _day: int) -> void:
	if phase == get_node("/root/GameTime").Phase.DAY:
		for plant in patches:
			plant.restore_amount(BUNCH)


func remaining() -> int:
	return patches[0].current_amount + patches[1].current_amount


func snapshot() -> Dictionary:
	var loads := 0
	for actor in get_tree().get_nodes_in_group("herb_gatherers_3d"):
		if actor.workplace == self:
			loads += actor.carried_amount
	return {"day": get_node("/root/GameTime").get_day_number(), "left": patches.map(func(p): return p.current_amount), "in_transit": loads}


func restore(data: Dictionary) -> void:
	if int(data.get("day", -1)) != get_node("/root/GameTime").get_day_number():
		return
	var left: Array = data.get("left", [])
	if left.size() != patches.size():
		return
	for i in patches.size():
		patches[i].restore_amount(int(left[i]))
	# 불러오면 일꾼은 반납 지점에서 다시 출발한다. 배치 변경 중이던 짐도 한 번만 입고한다.
	var loads := clampi(int(data.get("in_transit", 0)), 0, BUNCH * patches.size() - remaining())
	if loads > 0:
		get_node("/root/VillageResources").add("herb", loads)


func spawn_worker_actor(worker: WorkerData) -> Node:
	var actor := HerbGatherer3D.new()
	actor.worker_data = worker
	actor.carry_capacity = BUNCH
	actor.position = position + $DepositPoint.position
	get_parent().add_child(actor)
	if not assign_worker(actor):
		actor.queue_free()
		return null
	return actor


func get_worker_group() -> String:
	return "herb_gatherers_3d"


func get_worker_label() -> String:
	return "채집꾼"
