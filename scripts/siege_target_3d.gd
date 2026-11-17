extends RefCounted
class_name SiegeTarget3D

## 밤 습격 적이 진격로 옆 건물을 차례로 부수게 하는 공성 대상 규약(전투 도메인).
## 마을·생산 건물 스크립트는 수정하지 않는다. 체력은 대상 노드의 meta로만 들고,
## 자체 체력이 있는 Wall3D만 원래 take_damage를 쓴다. 거점(keep)과 성문은 기존
## CORE_ATTACK / GATE_ATTACK 경로가 맡으므로 여기서 제외한다.
##
## 한계: 일반 건물이 무너져도 생산 중단·수리 규칙은 없다(마을 도메인 미구현). 무너진
## 건물은 파손 외형(있으면) 또는 주저앉은 외형으로만 표시하고, 충돌은 그대로 둔다.

## houses_3d: 민가도 부순다(무너진 민가는 부대 인원 상한에서 빠진다, SquadCapacity).
const GROUPS := ["buildings_3d", "service_buildings_3d", "walls_3d", "houses_3d"]
const DEFAULT_HP := 150
const CORE_HP := 300
const META_HP := "siege_hp"
const META_MAX := "siege_max_hp"
const META_BOUNDS := "siege_bounds"
const META_DOWN := "siege_destroyed"
const VFX = preload("res://scripts/vfx_player_3d.gd")


## 2026-11-16 성능: 적 100마리 이상이 같은 프레임에 이 목록을 각자 만들면 5ms씩 튀었다.
## 같은 물리 프레임 안에서는 한 번 만든 목록을 함께 쓴다(무너진 대상은 호출 측 is_target/skip이 거른다).
static var _cache: Array[Node3D] = []
static var _cache_frame := -1


static func candidates(tree: SceneTree) -> Array[Node3D]:
	var frame := Engine.get_physics_frames()
	if frame == _cache_frame:
		return _cache.filter(func(n): return is_instance_valid(n))
	_cache = _build_candidates(tree)
	_cache_frame = frame
	return _cache


static func _build_candidates(tree: SceneTree) -> Array[Node3D]:
	var out: Array[Node3D] = []
	var seen := {}
	for group in GROUPS:
		for node in tree.get_nodes_in_group(group):
			if seen.has(node):
				continue
			seen[node] = true
			if is_target(node):
				out.append(node)
	return out


static func is_target(node: Node) -> bool:
	if not (node is Node3D) or not is_instance_valid(node) or not node.is_inside_tree():
		return false
	if node is Gate3D:
		return false
	if node.has_method("get_core_type") and node.get_core_type() == "keep":
		return false
	return not is_destroyed(node)


static func is_destroyed(node: Node) -> bool:
	if node is Wall3D:
		return (node as Wall3D).current_hp <= 0
	return bool(node.get_meta(META_DOWN, false))


static func max_hp(node: Node) -> int:
	if node is Wall3D:
		return (node as Wall3D).max_hp
	if not node.has_meta(META_MAX):
		node.set_meta(META_MAX, CORE_HP if node.has_method("get_core_type") else DEFAULT_HP)
	return int(node.get_meta(META_MAX))


static func current_hp(node: Node) -> int:
	if node is Wall3D:
		return (node as Wall3D).current_hp
	return int(node.get_meta(META_HP, max_hp(node)))


## 대상 외곽(XZ)까지 거리. 메쉬 경계는 처음 조회할 때 한 번 계산해 둔다.
static func distance(node: Node3D, point: Vector3) -> float:
	var b := bounds(node)
	var nearest := Vector3(clampf(point.x, b.position.x, b.end.x), point.y, clampf(point.z, b.position.z, b.end.z))
	return WorldCoords3D.distance_xz(point, nearest)


## 대상 외곽 바로 바깥의 공격 위치.
static func attack_point(node: Node3D, point: Vector3) -> Vector3:
	var b := bounds(node).grow(NavigationPolicy3D.NAV_BAKE_RADIUS_UNITS + 0.25)
	return Vector3(clampf(point.x, b.position.x, b.end.x), WorldCoords3D.GROUND_Y, clampf(point.z, b.position.z, b.end.z))


static func bounds(node: Node3D) -> AABB:
	if node.has_meta(META_BOUNDS):
		return node.get_meta(META_BOUNDS)
	var b := AABB(node.global_position, Vector3.ZERO)
	var found := false
	for child in node.find_children("*", "VisualInstance3D", true, false):
		var vi := child as VisualInstance3D
		if not vi.is_visible_in_tree() or vi is Light3D or vi is GPUParticles3D:
			continue
		var box := vi.global_transform * vi.get_aabb()
		if box.size.length_squared() <= 0.0001:
			continue
		b = box if not found else b.merge(box)
		found = true
	if node.has_meta("footprint") and not found:
		var f: Vector2 = node.get_meta("footprint")
		b = AABB(node.global_position - Vector3(f.x, 0, f.y) / 2.0, Vector3(f.x, 4.0, f.y))
	node.set_meta(META_BOUNDS, b)
	return b


## 피해를 준다. 이번 피해로 무너졌으면 true.
static func damage(node: Node3D, amount: int) -> bool:
	if amount <= 0 or not is_target(node):
		return false
	if node is Wall3D:
		(node as Wall3D).take_damage(amount)
		return (node as Wall3D).current_hp <= 0
	var hp := maxi(0, current_hp(node) - amount)
	node.set_meta(META_HP, hp)
	var ratio := float(hp) / maxf(max_hp(node), 1)
	var has_states := node.has_method("set_visual_integrity") and node.get_node_or_null("DamagePresentation") != null
	if has_states:
		node.set_visual_integrity(ratio)
	if hp > 0:
		return false
	node.set_meta(META_DOWN, true)
	if not has_states:
		# 파손 모델이 없는 시설: 주저앉은 외형으로 남긴다(수리하면 되돌린다).
		node.set_meta("siege_scale_y", node.scale.y)
		node.scale.y *= 0.35
	VFX.play("critical_burst", node.global_position + Vector3.UP * 2.0, node.get_parent())
	return true


## 낮이 오면 공성 피해를 원래대로 되돌리지 않는다(수리 규칙 미구현). 테스트용 초기화만 제공.
static func reset(node: Node) -> void:
	for key in [META_HP, META_MAX, META_BOUNDS, META_DOWN]:
		if node.has_meta(key):
			node.remove_meta(key)


## 건물을 옮긴 뒤 캐시된 외곽(bounds)을 지운다(뿌리와 그 아래 공성 대상 모두).
static func forget_bounds(root: Node) -> void:
	for node in [root] + root.find_children("*", "Node3D", true, false):
		if node.has_meta(META_BOUNDS):
			node.remove_meta(META_BOUNDS)


## ── 수리 (2026-11-05) ─────────────────────────────────────
const REPAIR_COST := {"wood": 15}


static func is_damaged(node: Node) -> bool:
	return node != null and is_instance_valid(node) and (is_destroyed(node) or current_hp(node) < max_hp(node))


## 낮에 목재 15로 다 고친다. 무너진 건물은 다시 서고 생산이 돌아간다.
static func repair(node: Node3D) -> bool:
	if not is_damaged(node):
		return false
	var res := node.get_node("/root/VillageResources")
	if res.get_amount("wood") < int(REPAIR_COST["wood"]):
		return false
	res.spend("wood", int(REPAIR_COST["wood"]))
	if node is Wall3D:
		var wall := node as Wall3D
		wall.current_hp = wall.max_hp
		wall.get_node("DamagePresentation").set_integrity(1.0)
		return true
	if node.has_meta("siege_scale_y"):
		node.scale.y = float(node.get_meta("siege_scale_y"))
		node.remove_meta("siege_scale_y")
	node.set_meta(META_HP, max_hp(node))
	node.set_meta(META_DOWN, false)
	if node.has_method("set_visual_integrity"):
		node.set_visual_integrity(1.0)
	return true