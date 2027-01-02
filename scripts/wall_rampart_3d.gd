extends RefCounted
class_name WallRampart3D

## 성벽 위 배치(2026-11-21 사용자 결정: 방향 B "성벽 수비", 첫 단계).
## - 돌 성벽(fortress 모양) 구간 위에 SLOT_SPACING 간격으로 자리가 있다. 목책·정원 담은 오를 수 없다.
## - 진지 "west_wall"(서쪽 성벽)에 놓인 병력은 밤에 서문 둘레 성벽 위 자리에 오른다.
##   원거리는 성 밖을 쏘고, 근접은 성벽을 기어오른 적(WallClimber3D)을 막는다. 성문 수비는 진지 "west_gate".
## - 성벽 위 유닛은 높이 덕에 사거리 +RANGE_BONUS. 근접 적은 닿지 못하고(사다리병은 나중), 적 원거리는 쏠 수 있다.
## - 발 딛는 높이 = 충돌 상자 꼭대기(wall_h × 배율). 성가퀴(총안)는 그 위로 솟아 있다.
## - 오른 구간이 무너지면 안쪽 땅으로 내려온다(MercenaryActor3D._tick_wall).

const POST := "west_wall"
const STYLE := "fortress"
const SLOT_SPACING := 3.0
## 구간 양 끝(모퉁이 탑에 파묻히는 부분)은 비운다.
const END_MARGIN := 1.6
## 성벽 두께 가운데에서 안쪽으로 얼마나 물러서는가(두께 비율). 바깥 성가퀴 뒤에 선다.
const INNER_SHIFT := 0.18
const RANGE_BONUS := 4.0
## 성문에서 이 거리 안의 구간만 쓴다(서쪽 성벽).
const NEAR_RADIUS := 70.0
const GROUP := "on_wall_3d"


static func can_climb(segment: Node) -> bool:
	return segment != null and is_instance_valid(segment) and str(segment.get_meta("wall_style", "")) == STYLE \
		and not SiegeTarget3D.is_destroyed(segment)


static func top_y(segment: Node3D) -> float:
	var st: Dictionary = TownWall3D.STYLES[STYLE]
	return segment.global_position.y + float(st["wall_h"]) * float(segment.get_meta("wall_scale", FortressLayout3D.BUILDING_SCALE))


## 한 구간 위의 자리들(월드 좌표, 발 높이).
static func slots_of(segment: Node3D) -> Array:
	var out := []
	if not can_climb(segment):
		return out
	var st: Dictionary = TownWall3D.STYLES[STYLE]
	var s := float(segment.get_meta("wall_scale", FortressLayout3D.BUILDING_SCALE))
	var length := float(segment.get_meta("wall_length", 12.0))
	var usable := length - END_MARGIN * 2.0
	if usable <= 0.0:
		return out
	var n := maxi(1, int(floor(usable / SLOT_SPACING)) + 1)
	var step := usable / float(maxi(1, n - 1)) if n > 1 else 0.0
	var inner := float(st["thick"]) * s * INNER_SHIFT
	var y := top_y(segment)
	for i in n:
		var x := -usable / 2.0 + step * i if n > 1 else 0.0
		var p := segment.global_transform * Vector3(x, 0, inner)
		out.append(Vector3(p.x, y, p.z))
	return out


## 서문(서쪽 성문). 없으면 서쪽 집결 지점.
static func anchor(tree: SceneTree) -> Vector3:
	var best: Node3D = null
	for g in tree.get_nodes_in_group("gates_3d"):
		var n := g as Node3D
		if n != null and n.is_inside_tree() and (best == null or n.global_position.x < best.global_position.x):
			best = n
	if best != null:
		return best.front() if best.has_method("front") else best.global_position
	return DefensePosts3D.point_of(tree, "west_gate")


## near 둘레의 빈 성벽 자리 count개(가까운 순). [{pos, segment}]
static func free_slots(tree: SceneTree, near: Vector3, count: int, ignore: Node = null) -> Array:
	var taken: Array = []
	for u in tree.get_nodes_in_group(GROUP):
		if u != ignore and is_instance_valid(u):
			taken.append((u as Node3D).global_position)
	var cands := []
	for seg in tree.get_nodes_in_group("town_wall_segments_3d"):
		var n := seg as Node3D
		if n == null or not n.is_inside_tree() or not can_climb(n):
			continue
		if WorldCoords3D.distance_xz(n.global_position, near) > NEAR_RADIUS:
			continue
		var orb := n.get_node_or_null("GravityOrb")
		for p in slots_of(n):
			if orb != null and orb.elite_id != "" and WorldCoords3D.distance_xz(orb.station, p) < SLOT_SPACING * 0.5:
				continue
			if taken.any(func(t): return WorldCoords3D.distance_xz(t, p) < SLOT_SPACING * 0.5):
				continue
			cands.append({"pos": p, "segment": n, "d": WorldCoords3D.distance_xz(p, near)})
	cands.sort_custom(func(a, b): return a.d < b.d)
	return cands.slice(0, count)


## 성벽 수비대 자리: 적이 오는 두 문(정문·작은 문) 둘레에 번갈아 고르게 선다.
static func garrison_slots(tree: SceneTree, count: int) -> Array:
	var near := [anchor(tree)]
	for g in tree.get_nodes_in_group("gates_3d"):
		if g.has_method("front") and g.gate_id == "small" and g.is_inside_tree():
			near.append(g.front())
	var lists := near.map(func(p): return free_slots(tree, p, count))
	var out := []
	for i in count:
		for list in lists:
			if out.size() < count and i < list.size() and not out.any(func(s): return s.pos == list[i].pos):
				out.append(list[i])
	return out


static func is_ranged(actor: Node) -> bool:
	var data = actor.get("merc_data")
	return data != null and data.is_ranged()


## 진지 "서쪽 성벽"에 놓인 유닛들을 성벽 위 자리로 올린다(원거리·근접 모두, 자리가 모자라면 남은 인원은 성문 안쪽).
## 성벽 위로 올린 수를 돌려준다.
static func deploy(tree: SceneTree, actors: Array) -> int:
	var near := anchor(tree)
	var mounted := 0
	for a in actors:
		if a == null or not is_instance_valid(a) or a.get("alive") == false or not a.is_inside_tree():
			continue
		if a.get("on_wall") == true:
			mounted += 1
			continue
		var slot := free_slots(tree, near, 1, a)
		if slot.is_empty():
			break
		a.mount_wall(slot[0].pos, slot[0].segment)
		mounted += 1
	return mounted


## 성벽 위에서 모두 내려오게 한다(진지를 옮길 때).
static func recall(actors: Array) -> void:
	for a in actors:
		if a != null and is_instance_valid(a) and a.get("on_wall") == true:
			a.leave_wall()
