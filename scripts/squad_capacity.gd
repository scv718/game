extends RefCounted
class_name SquadCapacity

## 민가 수 → 시설 일꾼 자리, 훈련장 레벨 → 일반병 상한.
## 2026-11-04 사용자 결정: 민가는 업그레이드 없이 여러 채 짓는다(1채당 2명, 목재 20).
## 2026-12-12 사용자 결정: 일반병(부대·감시탑) 수는 민가가 아니라 훈련장 레벨로 정한다. 민가는 일꾼 자리·세금·마을 규모만 맡는다.

const RESIDENTS_PER_HOUSE := 2


## 서 있는(공성으로 무너지지 않은) 민가 수.
static func house_count(tree: SceneTree) -> int:
	var n := 0
	for house in tree.get_nodes_in_group("houses_3d"):
		if is_instance_valid(house) and not SiegeTarget3D.is_destroyed(house):
			n += 1
	return n


## 채석장·벌목장에서 고용한 일꾼 수(id가 site_로 시작). 2026-11-15: 일꾼도 민가 자리를 쓴다.
static func site_worker_count(tree: SceneTree) -> int:
	var roster := tree.root.get_node_or_null("WorkerRoster")
	if roster == null:
		return 0
	var n := 0
	for w in roster.get_workers():
		if String(w.id).begins_with("site_"):
			n += 1
	return n


## 시설 일꾼이 더 쓸 수 있는 민가 자리 = 민가 자리 − 시설 일꾼.
static func spare_housing(tree: SceneTree) -> int:
	return maxi(0, house_count(tree) * RESIDENTS_PER_HOUSE - site_worker_count(tree))


## 일반병(부대 + 감시탑) 상한 = 훈련장 레벨의 최대 부대 수 × 부대당 인원.
static func soldier_cap(tree: SceneTree) -> int:
	return TrainingGround3D.soldier_limit(tree)
