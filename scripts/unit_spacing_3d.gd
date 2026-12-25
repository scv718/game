extends Node
class_name UnitSpacing3D

## 유닛 간격(2026-11-19, 사용자: "기본적으로 모든 유닛들이 안겹치게해").
## 용병·적은 서로 충돌하지 않는다(collision_mask에 유닛 층이 없고 길찾기 회피도 끔 — 좁은 성문에서 서로 끼이지 않게).
## 대신 매 물리 프레임 겹친 유닛 쌍을 서로 반씩 밀어낸다. 미는 이동은 move_and_collide라 벽·건물은 뚫지 않는다.
## - 같은 편끼리 SAME_GAP, 다른 편끼리 FOE_GAP(근접 사거리 3.25보다 짧아 붙어 싸울 수 있다).
## - 감시탑 위(높이 0.5 초과)·죽은 유닛은 뺀다. 공간 격자(CELL)로 근처만 본다.

const GROUP := "unit_spacing_3d"
const SAME_GAP := 2.6
const FOE_GAP := 2.2
const PUSH := 0.5  # 프레임마다 겹친 거리의 몇 할을 푸는지(부드럽게)
const MAX_STEP := 0.35  # 한 프레임 최대 밀림
## 아군·적이 겹쳤을 때 적이 떠밀리는 몫(나머지는 아군이 비켜 선다).
const FOE_ENEMY_SHARE := 0.15
const CELL := 3.0
const GROUPS := ["mercenaries_3d", "enemies_3d"]

var enabled := true


static func ensure(tree: SceneTree, parent: Node) -> UnitSpacing3D:
	var existing := tree.get_first_node_in_group(GROUP)
	if existing != null:
		return existing
	var node := UnitSpacing3D.new()
	node.name = "UnitSpacing3D"
	parent.add_child(node)
	return node


func _ready() -> void:
	add_to_group(GROUP)


func _physics_process(_delta: float) -> void:
	# 2026-11-24 성능(동시 200마리 이상): 세 틱에 한 번만 민다(겹침은 한 번에 PUSH만큼만 풀므로 눈에 띄는 차이 없음).
	if enabled and Engine.get_physics_frames() % 3 == 0:
		separate()


## 겹친 쌍을 한 번 밀어낸다. 민 쌍 수를 돌려준다(테스트용).
func separate() -> int:
	var units: Array = []
	var side: Array = []
	for g in GROUPS.size():
		for u in get_tree().get_nodes_in_group(GROUPS[g]):
			if not (u is CharacterBody3D) or not is_instance_valid(u) or not u.is_inside_tree():
				continue
			if u.get("alive") == false or (u as Node3D).global_position.y > 0.5:
				continue
			# 2026-11-24 성능: 한가한 행군 중인 적(둘레 40 안에 용병·닫힌 성문 없음)은 밀지 않는다. 교전 근처에 오면 다시 민다.
			if g == 1 and float(u.get("_calm_left")) > 0.0:
				continue
			# 2026-12-16 검사 기술 동작 중(돌진·관통)인 용병은 적 사이로 파고들어야 하니 밀지 않는다.
			if g == 0 and float(u.get("art_lock")) > 0.0:
				continue
			units.append(u)
			side.append(g)
	var grid := {}
	var spots := PackedVector3Array()
	for i in units.size():
		var p: Vector3 = units[i].global_position
		spots.append(p)
		var key := Vector2i(floori(p.x / CELL), floori(p.z / CELL))
		if not grid.has(key):
			grid[key] = []
		grid[key].append(i)
	var push := {}
	var pairs := 0
	for i in units.size():
		var a := spots[i]
		var ka := Vector2i(floori(a.x / CELL), floori(a.z / CELL))
		for dx in range(-1, 2):
			for dz in range(-1, 2):
				var cell = grid.get(ka + Vector2i(dx, dz))
				if cell == null:
					continue
				for j in cell:
					if j <= i:
						continue
					var b := spots[j]
					if absf(b.x - a.x) > SAME_GAP + 0.01 or absf(b.z - a.z) > SAME_GAP + 0.01:
						continue   # 같은 편 간격보다 멀면 더 볼 것이 없다
					var gap := SAME_GAP if side[i] == side[j] else FOE_GAP
					var d := Vector2(b.x - a.x, b.z - a.z)
					var dist := d.length()
					if dist >= gap:
						continue
					if dist < 0.001:
						# 완전히 같은 자리: id로 정한 방향으로 떼어 낸다
						var ang := float((units[i].get_instance_id() * 7 + units[j].get_instance_id()) % 628) / 100.0
						d = Vector2(cos(ang), sin(ang))
						dist = 0.0
					var n := d / maxf(dist, 0.001) if dist > 0.0 else d
					var amount := (gap - dist) * PUSH
					# 2026-11-21: 아군·적 사이는 아군이 FOE_ENEMY_SHARE를 뺀 나머지만큼 비켜 선다.
					# 반반 밀면 여럿이 둘러싼 적이 떠밀려 다녀서 쫓는 아군이 계속 헛걸음했다.
					var share_i := 0.5
					if side[i] != side[j]:
						share_i = FOE_ENEMY_SHARE if side[i] == 1 else 1.0 - FOE_ENEMY_SHARE
					# 이동 정지나 무게 꺾기가 위치를 정한 동안에는 간격 보정이 같은 몸을 또 밀지 않는다.
					var fixed_i := _fixed(units[i])
					var fixed_j := _fixed(units[j])
					if fixed_i and fixed_j:
						continue
					if fixed_i or fixed_j:
						share_i = 0.0 if fixed_i else 1.0
					if not fixed_i:
						push[i] = (push.get(i, Vector2.ZERO) as Vector2) - n * amount * share_i
					if not fixed_j:
						push[j] = (push.get(j, Vector2.ZERO) as Vector2) + n * amount * (1.0 - share_i)
					pairs += 1
	for i in push:
		var v: Vector2 = (push[i] as Vector2).limit_length(MAX_STEP)
		var body: CharacterBody3D = units[i]
		body.move_and_collide(Vector3(v.x, 0.0, v.y))
	return pairs


static func _fixed(unit: CharacterBody3D) -> bool:
	return unit is EnemyActor3D and (unit.is_eclipse_bound() or is_instance_valid(unit._weight_shift))
