extends RefCounted
class_name SquadCapacity

## 민가 수 → 일반병(부대 병사) 상한. 2026-11-04 사용자 결정: 민가는 업그레이드 없이 여러 채 짓는다.
## 1채당 일반병 2명, 민가 짓는 비용 목재 20(조정 가능한 프로토타입 값).
## 부대 편성·일반병 고용 backend는 아직 없으므로 지금은 상한 계산·표시까지만이다. 보충 기능은 넣지 않는다.

const SOLDIERS_PER_HOUSE := 2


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


## 일반병이 쓸 수 있는 상한 = 민가 자리 − 시설 일꾼.
static func soldier_cap(tree: SceneTree) -> int:
	return maxi(0, house_count(tree) * SOLDIERS_PER_HOUSE - site_worker_count(tree))
