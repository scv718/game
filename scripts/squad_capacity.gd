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


static func soldier_cap(tree: SceneTree) -> int:
	return house_count(tree) * SOLDIERS_PER_HOUSE
