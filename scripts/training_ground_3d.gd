extends RefCounted
class_name TrainingGround3D

## 훈련장(svc_training, 2026-11-18). 사용자 결정: 일반병은 최대 5개 부대, 훈련장을 올리면 부대당 인원이 늘어난다.
## 능력치(공격·체력) 강화는 장비점·잡화점이 맡고, 훈련장은 인원(나중에 병종 훈련)을 맡는다.
## 2026-12-12 사용자 결정: 일반병 상한은 민가 수가 아니라 훈련장 레벨만 따른다(SquadCapacity.soldier_cap).
## - Lv.1~5: 부대당 2/4/6/8/10명(최대 10/20/30/40/50). Lv.1은 예전 시작 민가 6채(12명)와 비슷하게 맞췄다.
## 레벨마다 마당 소품이 늘어 겉모습이 달라진다(refresh_look).
## 레벨은 훈련장 노드(그룹 service_buildings_3d, meta service_type = svc_training)의 meta "upgrade_level".
## 훈련장이 무너져도 이미 올린 인원은 유지(영구), 업그레이드만 멈춘다.

const NAME := "훈련장"
const SERVICE_TYPE := "svc_training"
const META_LEVEL := "upgrade_level"
const MAX_LEVEL := 5
const MAX_SQUADS := 5
const SQUAD_SIZES := {1: 2, 2: 4, 3: 6, 4: 8, 5: 10}
const LEVEL_COSTS := {2: {"gold": 40, "wood": 25}, 3: {"gold": 70, "wood": 35, "stone": 15},
	4: {"gold": 100, "wood": 40, "stone": 30}, 5: {"gold": 150, "wood": 60, "stone": 50}}
const LOOK_NODE := "TrainingLevelLook"
const WOOD := Color(0.45, 0.31, 0.19)
const BANNER := Color(0.62, 0.14, 0.12)
const GOLD := Color(0.95, 0.75, 0.3)


static func find(tree: SceneTree) -> Node3D:
	if tree == null:
		return null
	for node in tree.get_nodes_in_group("service_buildings_3d"):
		if is_instance_valid(node) and str(node.get_meta("service_type", "")) == SERVICE_TYPE:
			return node
	return null


static func is_ground(node: Variant) -> bool:
	return is_instance_valid(node) and node is Node and str((node as Node).get_meta("service_type", "")) == SERVICE_TYPE


static func level_of(node: Node) -> int:
	return int(node.get_meta(META_LEVEL, 1)) if node != null else 1


## 부대당 인원(훈련장이 없는 장면은 Lv.1 = 6명).
static func squad_size(tree: SceneTree) -> int:
	return int(SQUAD_SIZES.get(level_of(find(tree)), SQUAD_SIZES[1]))


## 일반병 최대 수 = 최대 부대 수 × 부대당 인원.
static func soldier_limit(tree: SceneTree) -> int:
	return MAX_SQUADS * squad_size(tree)


static func next_cost(node: Node) -> Dictionary:
	return LEVEL_COSTS.get(level_of(node) + 1, {})


static func upgrade_block(node: Node) -> String:
	if not is_ground(node):
		return "업그레이드 불가"
	if level_of(node) >= MAX_LEVEL:
		return "최고 레벨"
	if SiegeTarget3D.is_destroyed(node):
		return "먼저 고치세요"
	var res := node.get_node_or_null("/root/VillageResources")
	var cost := next_cost(node)
	for k in cost:
		if res == null or res.get_amount(k) < int(cost[k]):
			return "자원 부족"
	return ""


static func upgrade(node: Node) -> bool:
	if upgrade_block(node) != "":
		return false
	var res := node.get_node("/root/VillageResources")
	var cost := next_cost(node)
	for k in cost:
		res.spend(k, int(cost[k]))
	node.set_meta(META_LEVEL, level_of(node) + 1)
	refresh_look(node)
	return true


## 레벨별 마당 소품(누적, 충돌 없음). 좌표는 TrainingDrill3D와 같은 모델 로컬 Blender (x, y) → (x, 높이, -y).
## 연습 병사 자리(가운데 줄)를 비켜 가장자리에만 둔다.
## Lv.2 뒤쪽 깃발 · Lv.3 무기걸이 · Lv.4 옆 울타리와 앞 깃발 · Lv.5 화로와 금빛 지휘 깃발.
static func refresh_look(node: Node) -> void:
	var old := node.get_node_or_null(LOOK_NODE)
	if old != null:
		old.free()
	var level := level_of(node)
	if level <= 1:
		return
	var look := Node3D.new()
	look.name = LOOK_NODE
	node.add_child(look)
	var flags := [Vector2(-8.6, 6.1), Vector2(8.6, 6.1)]
	if level >= 4:
		flags += [Vector2(-8.6, -6.1), Vector2(8.6, -6.1)]
	for p in flags:
		_box(look, p, 0.0, Vector3(0.15, 4.0, 0.15), WOOD)
		_box(look, p + Vector2(0.45, 0.0), 2.6, Vector3(0.8, 1.2, 0.05), BANNER)
		if level >= 5:
			_box(look, p, 4.0, Vector3(0.3, 0.3, 0.3), GOLD)
	if level >= 3:
		for x in [-6.0, -1.0]:
			_box(look, Vector2(x, 6.1), 0.0, Vector3(1.8, 0.12, 0.12), WOOD).position.y = 1.4
			for dx in [-0.8, 0.8]:
				_box(look, Vector2(x + dx, 6.1), 0.0, Vector3(0.12, 1.6, 0.12), WOOD)
			for dx in [-0.5, -0.1, 0.3]:
				_box(look, Vector2(x + dx, 6.0), 0.0, Vector3(0.05, 1.7, 0.05), Color(0.7, 0.7, 0.72))
	if level >= 4:
		for x in [-9.3, 9.3]:
			for i in 7:
				_box(look, Vector2(x, -5.4 + i * 1.8), 0.0, Vector3(0.15, 1.0, 0.15), WOOD)
			_box(look, Vector2(x, 0.0), 0.7, Vector3(0.08, 0.1, 10.8), WOOD)
	if level >= 5:
		for p in [Vector2(-7.4, -6.1), Vector2(7.4, -6.1)]:
			_box(look, p, 0.0, Vector3(0.6, 0.9, 0.6), Color(0.3, 0.3, 0.32))
			_box(look, p, 0.9, Vector3(0.4, 0.4, 0.4), Color(1.0, 0.55, 0.15), true)
		_box(look, Vector2(0.0, 6.3), 0.0, Vector3(0.2, 6.0, 0.2), WOOD)
		_box(look, Vector2(0.7, 6.3), 4.0, Vector3(1.3, 1.8, 0.05), GOLD)


static func _box(parent: Node3D, p: Vector2, y: float, size: Vector3, color: Color, glow := false) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
	mat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	if glow:
		mat.emission_enabled = true
		mat.emission = color
		mat.emission_energy_multiplier = 2.0
	mesh.material = mat
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.position = Vector3(p.x, y + size.y * 0.5, -p.y)
	parent.add_child(mi)
	return mi
