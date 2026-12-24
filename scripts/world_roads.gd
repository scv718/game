extends Node

## 대륙의 길(2026-12-24): 어느 길목까지 이었는지와 나가 있는 상단. 지도와 숫자는 world_roads_data.gd.
## 골드와 자재는 VillageResources의 거래 함수로만 오간다. SaveGame3D가 to_snapshot으로 저장한다.

signal changed

const Data := preload("res://scripts/world_roads_data.gd")
const Self := preload("res://scripts/world_roads.gd")
const GROUP := "world_roads"
const RESOURCE_KO := {"wood": "목재", "stone": "석재", "gold": "골드"}

var _linked := {Data.HOME: true}
## 나가 있는 상단 하나 {from, to, stake, payout, sent, back}. 비어 있으면 마을에 있다.
var caravan := {}
## 이웃 나라 길이 열렸는지. 휴전 규칙이 생기면 여기만 true로 바꾼다. 이미 이은 길은 잠겨 있어도 그대로 쓴다.
var neighbor_open := false:
	set(value):
		neighbor_open = value
		changed.emit()


## 장면에 하나. 없으면 만든다(KingdomLetters와 같은 방식).
static func service(tree: SceneTree) -> Node:
	var found := tree.get_first_node_in_group(GROUP)
	if found != null and not found.is_queued_for_deletion():
		return found
	var s := Self.new()
	(tree.current_scene if tree.current_scene != null else tree.root).add_child(s)
	return s


func _enter_tree() -> void:
	name = "WorldRoads"
	add_to_group(GROUP)
	get_node("/root/GameTime").phase_changed.connect(_on_phase_changed)


func _res() -> Node:
	return get_node("/root/VillageResources")


# ── 길 ───────────────────────────────────────────────────────

func is_linked(id: String) -> bool:
	return _linked.has(id)


func is_locked(id: String) -> bool:
	return id in Data.NEIGHBOR and not neighbor_open and not is_linked(id)


func can_reach(id: String) -> bool:
	return Data.SITES.has(id) and not is_linked(id) and not is_locked(id) and Data.neighbors(id).any(is_linked)


## 못 잇는 이유("" = 지금 이을 수 있음).
func link_block(id: String) -> String:
	if is_linked(id):
		return "이미 이어져 있습니다"
	if is_locked(id):
		return "이웃 나라와 휴전해야 지날 수 있습니다"
	if not can_reach(id):
		return "이웃한 길목부터 이어야 합니다"
	var short := PackedStringArray()
	var cost := Data.cost(id)
	for resource in cost:
		var missing: int = cost[resource] - _res().get_amount(resource)
		if missing > 0:
			short.append("%s %d" % [RESOURCE_KO[resource], missing])
	return "" if short.is_empty() else "%s 부족" % ", ".join(short)


func link(id: String) -> bool:
	if link_block(id) != "" or not _res().apply_transaction(Data.cost(id), {}).ok:
		return false
	_linked[id] = true
	changed.emit()
	return true


# ── 상단 ─────────────────────────────────────────────────────

## from에서 산 특산품을 팔 수 있는 곳 [{to, days, rate}], 이익이 큰 순서.
func markets(from: String) -> Array:
	var out := []
	if is_linked(from) and Data.SPECIALTY.has(from):
		var far := Data.distances(from, is_linked)
		for to in Data.SPECIALTY:
			if to != from and far.has(to):
				out.append({"to": to, "days": 1 + int(far[to] / Data.TRAVEL_PER_DAY), "rate": Data.PROFIT_PER_100 * far[to] / 100.0})
	out.sort_custom(func(a, b): return a.rate > b.rate)
	return out


## 보내기 전에 보여 주는 약속 {days, back, payout}. 갈 수 없으면 {}. 받을 돈은 이대로 지킨다.
func quote(from: String, to: String, stake: int) -> Dictionary:
	for m in markets(from):
		if m.to == to:
			return {"days": m.days, "back": _today() + m.days, "payout": stake + int(stake * m.rate)}
	return {}


func send_block(from: String, to: String, stake: int) -> String:
	if not caravan.is_empty():
		return "상단이 이미 나가 있습니다"
	if quote(from, to, stake).is_empty():
		return "길이 이어진 도시만 갈 수 있습니다"
	var time := get_node("/root/GameTime")
	if time.get_phase() != time.Phase.DAY:
		return "상단은 낮에만 떠납니다"
	if not stake in Data.STAKES:
		return "맡길 수 없는 금액입니다"
	return "" if _res().get_amount("gold") >= stake else "골드 %d 부족" % (stake - _res().get_amount("gold"))


func send(from: String, to: String, stake: int) -> bool:
	if send_block(from, to, stake) != "" or not _res().apply_transaction({"gold": stake}, {}).ok:
		return false
	var deal := quote(from, to, stake)
	caravan = {"from": from, "to": to, "stake": stake, "payout": deal.payout, "sent": _today(), "back": deal.back}
	changed.emit()
	return true


## 돌아올 날 아침에 돈을 넣는다. 자동 저장은 이 신호가 끝난 뒤라 돈과 상단이 함께 바뀐 상태로 남는다.
func _on_phase_changed(phase: int, day: int) -> void:
	if phase != get_node("/root/GameTime").Phase.DAY or caravan.is_empty() or day < int(caravan.back):
		return
	if not _res().apply_transaction({}, {"gold": int(caravan.payout)}).ok:
		return   # 넣지 못하면 다음 날 아침에 다시 온다
	var hud := get_tree().get_first_node_in_group("command_hud_3d")
	if hud != null:
		hud._event("상단이 돌아왔습니다. %d골드를 받았습니다" % int(caravan.payout), false)
	caravan = {}
	changed.emit()


func _today() -> int:
	return get_node("/root/GameTime").get_day_number()


# ── 저장 ─────────────────────────────────────────────────────

func to_snapshot() -> Dictionary:
	return {"linked": _linked.keys(), "caravan": caravan.duplicate(), "neighbor_open": neighbor_open}


## 예전 저장({})은 이은 길도 나간 상단도 없고 이웃 나라가 잠긴 것으로 읽는다. 지금 지도에 없는 길목은 버린다.
func from_snapshot(data: Dictionary) -> void:
	_linked = {Data.HOME: true}
	for id in data.get("linked", []):
		if Data.SITES.has(id):
			_linked[id] = true
	caravan = (data.get("caravan", {}) as Dictionary).duplicate()
	neighbor_open = data.get("neighbor_open", false)   # changed도 함께 나간다
