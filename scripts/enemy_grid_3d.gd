extends RefCounted
class_name EnemyGrid3D

## 2026-11-24 성능(동시 300마리 이상): 살아 있는 적(enemies_3d 그룹)을 XZ 격자에 담아 둔다.
## 물리 틱마다 처음 물어볼 때 한 번만 다시 만들고, 그 틱 동안은 같은 격자로 "이 점 둘레 r 안의 적"을 찾는다.
## 전에는 용병·적·감시탑이 저마다 매 틱 적 전체(240~360마리)를 훑었다.
## 같은 틱 안에서 적이 죽으면 격자에 남아 있을 수 있으니, 받은 쪽은 alive를 다시 확인한다(near()가 이미 거른다).

const CELL := 8.0
const GROUP := "enemies_3d"

static var _tick := -1
static var _cells := {}
static var _tree_id := 0


static func _rebuild(tree: SceneTree) -> void:
	var tick := Engine.get_physics_frames()
	if tick == _tick and _tree_id == tree.get_instance_id():
		return
	_tick = tick
	_tree_id = tree.get_instance_id()
	_cells.clear()
	for e in tree.get_nodes_in_group(GROUP):
		if not is_instance_valid(e) or e.get("alive") == false or not (e is Node3D):
			continue
		var p: Vector3 = (e as Node3D).global_position
		var key := Vector2i(floori(p.x / CELL), floori(p.z / CELL))
		var list: Array = _cells.get(key, [])
		if list.is_empty():
			_cells[key] = list
		list.append(e)


## pos 둘레 radius(XZ) 안의 살아 있는 적.
static func near(tree: SceneTree, pos: Vector3, radius: float) -> Array:
	_rebuild(tree)
	var out: Array = []
	var r2 := radius * radius
	var x0 := floori((pos.x - radius) / CELL)
	var x1 := floori((pos.x + radius) / CELL)
	var z0 := floori((pos.z - radius) / CELL)
	var z1 := floori((pos.z + radius) / CELL)
	for cx in range(x0, x1 + 1):
		for cz in range(z0, z1 + 1):
			var list = _cells.get(Vector2i(cx, cz))
			if list == null:
				continue
			for e in list:
				if not is_instance_valid(e) or e.get("alive") == false:
					continue
				var p: Vector3 = (e as Node3D).global_position
				var dx := p.x - pos.x
				var dz := p.z - pos.z
				if dx * dx + dz * dz <= r2:
					out.append(e)
	return out


## 두 원(중심·반지름) 중 하나에라도 드는 적(중복 없이).
static func near_either(tree: SceneTree, a: Vector3, ra: float, b: Vector3, rb: float) -> Array:
	var out := near(tree, a, ra)
	var seen := {}
	for e in out:
		seen[e] = true
	for e in near(tree, b, rb):
		if not seen.has(e):
			out.append(e)
	return out


## 테스트용: 다음 질의에서 격자를 반드시 다시 만든다(같은 틱 안에서 적을 옮긴 뒤).
static func invalidate() -> void:
	_tick = -1
