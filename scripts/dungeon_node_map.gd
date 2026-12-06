extends RefCounted
class_name DungeonNodeMap

## 던전 노드 지도 (2026-11-23 사용자 결정: "노드 지도로 하고 낮의 일부로하자").
## - LAYERS층 갈래 길. 층마다 2~4개 노드, 마지막 층은 보스 하나.
## - 노드는 다음 층 노드 1~2개와 이어진다. 다음 층의 모든 노드는 들어오는 길이 하나 이상 있다.
## - 첫 층은 전투, 가운데 층에는 쉼터가 하나 이상 있다.
## - 같은 seed면 같은 지도(저장·테스트용).

const LAYERS := 7
const RUINS_FORK_LAYER := 3

const BATTLE := "battle"
const ELITE := "elite"
const TREASURE := "treasure"
const REST := "rest"
const GHOST := "ghost"
const BOSS := "boss"

const TYPE_NAMES := {
	BATTLE: "전투", ELITE: "정예", TREASURE: "보물", REST: "쉼터", GHOST: "망령 흔적", BOSS: "보스",
}
## 지도 아이콘(글자). 폰트에 이모지가 없을 수 있어 한 글자 한글/기호로 쓴다.
const TYPE_MARKS := {
	BATTLE: "⚔", ELITE: "☠", TREASURE: "◆", REST: "✚", GHOST: "◌", BOSS: "♛",
}
const TYPE_COLORS := {
	BATTLE: Color("c9b28a"), ELITE: Color("e8907a"), TREASURE: Color("e0c060"),
	REST: Color("8fd18b"), GHOST: Color("b59cf0"), BOSS: Color("e86a5a"),
}
const TYPE_HINTS := {
	BATTLE: "적 무리와 싸운다 · 골드와 재료",
	ELITE: "강한 적 · 피해가 크다 · 룬이나 귀한 재료",
	TREASURE: "싸움 없이 전리품 · 가끔 함정",
	REST: "싸움 없음 · 원정대 체력 35% 회복",
	GHOST: "유령 정수 · 망령이 덮칠 수 있다",
	BOSS: "던전의 주인 · 처치하면 큰 보상과 위협 감소",
}

const WEIGHTS := {BATTLE: 45, ELITE: 14, TREASURE: 15, REST: 10, GHOST: 16}

## nodes[i] = {id, layer, slot, count, type, links: Array[int]}
var nodes: Array = []
var seed_value := 0
var _ruins_fork := false


static func generate(p_seed: int, ruins_fork: bool = false) -> DungeonNodeMap:
	var map := DungeonNodeMap.new()
	map.seed_value = p_seed
	map._ruins_fork = ruins_fork
	map._build()
	return map


func _build() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	nodes.clear()
	var layers: Array = []
	for layer in LAYERS:
		var count := 1 if layer == LAYERS - 1 else (2 if layer == 0 else rng.randi_range(2, 4))
		if _ruins_fork and layer == RUINS_FORK_LAYER:
			count = 2
		var ids: Array = []
		for slot in count:
			var id := nodes.size()
			nodes.append({"id": id, "layer": layer, "slot": slot, "count": count, "type": "", "links": []})
			ids.append(id)
		layers.append(ids)
	# 길 잇기: 위치(0~1)가 가까운 다음 층 노드로 1~2개.
	for layer in LAYERS - 1:
		var here: Array = layers[layer]
		var there: Array = layers[layer + 1]
		for id in here:
			if _ruins_fork and layer + 1 == RUINS_FORK_LAYER:
				for destination in there:
					_link(id, destination)
				continue
			var pos := _pos(id)
			var sorted := there.duplicate()
			sorted.sort_custom(func(a, b): return absf(_pos(a) - pos) < absf(_pos(b) - pos))
			var n := 1 if there.size() == 1 else rng.randi_range(1, 2)
			for k in n:
				_link(id, int(sorted[k]))
		for id in there:
			if _incoming(id).is_empty():
				var pos := _pos(id)
				var best: int = here[0]
				for h in here:
					if absf(_pos(h) - pos) < absf(_pos(best) - pos):
						best = h
				_link(best, id)
	# 종류 정하기.
	for node in nodes:
		var layer: int = node.layer
		if layer == LAYERS - 1:
			node.type = BOSS
		elif layer == 0:
			node.type = BATTLE
		else:
			node.type = _roll(rng, layer)
	if _ruins_fork:
		var fork: Array = layers[RUINS_FORK_LAYER]
		nodes[fork[0]].type = REST
		nodes[fork[1]].type = ELITE
	else:
		_ensure(layers[3], REST, rng)
	_ensure(layers[LAYERS - 2], REST if rng.randf() < 0.5 else TREASURE, rng)


func _roll(rng: RandomNumberGenerator, layer: int) -> String:
	var total := 0
	for t in WEIGHTS:
		if t == ELITE and layer < 2:
			continue
		total += int(WEIGHTS[t])
	var pick := rng.randi_range(1, total)
	for t in WEIGHTS:
		if t == ELITE and layer < 2:
			continue
		pick -= int(WEIGHTS[t])
		if pick <= 0:
			return t
	return BATTLE


func _ensure(ids: Array, kind: String, rng: RandomNumberGenerator) -> void:
	for id in ids:
		if nodes[id].type == kind:
			return
	nodes[ids[rng.randi_range(0, ids.size() - 1)]].type = kind


func _link(a: int, b: int) -> void:
	if not b in nodes[a].links:
		nodes[a].links.append(b)


func _incoming(id: int) -> Array:
	var out: Array = []
	for node in nodes:
		if id in node.links:
			out.append(node.id)
	return out


## 층 안에서의 세로 위치 0~1.
func _pos(id: int) -> float:
	var node: Dictionary = nodes[id]
	return (float(node.slot) + 0.5) / float(node.count)


# ── 조회 ─────────────────────────────────────────────────────

func get_node_data(id: int) -> Dictionary:
	return nodes[id] if id >= 0 and id < nodes.size() else {}


func node_type(id: int) -> String:
	return str(get_node_data(id).get("type", ""))


func layer_of(id: int) -> int:
	return int(get_node_data(id).get("layer", -1))


## 지도 위 위치(0~1, 0~1). x = 층, y = 층 안 위치.
func map_position(id: int) -> Vector2:
	var node := get_node_data(id)
	if node.is_empty():
		return Vector2.ZERO
	return Vector2((float(node.layer) + 0.5) / float(LAYERS), _pos(id))


func layer_nodes(layer: int) -> Array:
	return nodes.filter(func(n): return int(n.layer) == layer).map(func(n): return int(n.id))


## 지금 위치에서 갈 수 있는 노드. current = -1이면 입구(첫 층).
func next_of(current: int) -> Array:
	if current < 0:
		return layer_nodes(0)
	return (get_node_data(current).get("links", []) as Array).duplicate()


## 종류가 보이는가: 다음 한 칸(지금 층 + 1)까지와 보스만 보인다.
func is_revealed(id: int, current_layer: int) -> bool:
	return node_type(id) == BOSS or layer_of(id) <= current_layer + 1


func to_snapshot() -> Dictionary:
	return {"seed": seed_value, "ruins_fork": _ruins_fork}


static func from_snapshot(data: Dictionary) -> DungeonNodeMap:
	return generate(int(data.get("seed", 0)), bool(data.get("ruins_fork", false)))
