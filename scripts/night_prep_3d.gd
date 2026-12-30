extends Node

## 밤 준비(2026-12-24 사용자 승인): 낮에 자원을 넣으면 그날 밤에만 강해진다. 안 넣은 밤은 전과 똑같다.
## - 바리스타 탄: 쏘는 간격이 짧아진다(Ballista3D가 is_loaded로 묻는다). 마력탑 충전: 피해가 커진다(MageTower3D가 is_charged로 묻는다).
## - 함정, 기름, 든든한 식사는 하룻밤에 하나. 해 지기 전에는 바꾸거나 취소하면 낸 것을 모두 돌려받는다.
## - 상태는 날짜(_day)에 묶여 있다. 날이 바뀌면 지난 준비는 "어제처럼"의 기록으로만 남는다.
## 자원은 VillageResources의 거래 함수로만 오간다. SaveGame3D가 to_snapshot으로 저장한다.
## SaveGame3D가 이 파일을 preload하므로 자동 로드는 이름 대신 /root 경로로 찾는다(--script 테스트는 이름이 생기기 전에 읽는다).

signal changed

const Self := preload("res://scripts/night_prep_3d.gd")
const Field := preload("res://scripts/night_field_3d.gd")
const Meals := preload("res://scripts/meal_catalog.gd")
const Rations := preload("res://scripts/night_rations.gd")
const GROUP := "night_prep"

# ── 조정할 숫자 ──────────────────────────────────────────────
const AMMO_COST := {"wood": 10, "stone": 20}   # 바리스타 한 대
const AMMO_INTERVAL := 2.5                     # 탄을 넣은 바리스타가 쏘는 간격(원래 4초)
const CHARGE_COST := {"arcane_dust": 2}        # 마력탑 한 채
const CHARGE_POWER := 2.0                      # 충전한 마력탑의 피해 배율
const FOES_PER_TRAP := 3                       # 적 몇 마리마다 함정 하나. 함정 하나 = 목재 1
const OIL_COST := {"herb": 30}
const PEOPLE_PER_BOWL := 5
const MEAL_DAMAGE_TAKEN := 0.8                 # 식사한 아군이 받는 피해. 공격력은 던전 음식 보너스와 같은 계산
const PICKS := {"trap": "함정", "oil": "기름", "meal": "식사"}
const MEALS := ["meal_mooncap_stew", "meal_hearty_stew", "meal_apple_pie", "meal_carrot_soup", "meal_cooked_meat"]   # 센 것부터

var auto := false:                             # 매일 저절로 채우기
	set(value):
		auto = value
		changed.emit()
var _day := 0
var _ammo := 0                                 # 탄을 넣은 바리스타 수(성문에서 가까운 것부터)
var _charge := 0
var _pick := ""
var _food := ""
var _traps := 0
var _paid := {}                                # "ammo"/"charge"/"pick" → 낸 자원
var _last := {}                                # 지난번 준비 {ammo, charge, pick, food}
var _loaded := {}                              # 오늘 밤 탄이나 충전이 든 것의 instance id. 해 질 때 정해져 밤 동안 그대로다
var _field: Node3D                             # 성문 앞 함정과 기름
var _rations := Rations.new()
var _ration_requested := false
var _review_separate_rations := false


## 장면에 하나. 없으면 만든다(WorldRoads와 같은 방식).
static func service(tree: SceneTree) -> Node:
	var found := tree.get_first_node_in_group(GROUP)
	if found != null and not found.is_queued_for_deletion():
		return found
	var s := Self.new()
	(tree.current_scene if tree.current_scene != null else tree.root).add_child(s)
	return s


func _enter_tree() -> void:
	name = "NightPrep3D"
	add_to_group(GROUP)
	_time().phase_changed.connect(_on_phase_changed)


func _ready() -> void:
	_field = Field.new()
	add_child(_field)
	_day = _time().get_day_number()


func _time() -> Node:
	return get_node("/root/GameTime")


func _res() -> Node:
	return get_node("/root/VillageResources")


func _is_day() -> bool:
	return _time().get_phase() == _time().Phase.DAY


# ── 낮: 무엇을 얼마에 ────────────────────────────────────────

func ballistas() -> Array:
	return _near_gate(Ballista3D.all(get_tree()).filter(func(b): return b.is_active()))


## 마법사가 오른 마력탑.
func towers() -> Array:
	return _near_gate(WatchTower3D.towers(get_tree()).filter(func(t): return t is MageTower3D and t.is_active() and t.get_elite() != null))


func _near_gate(list: Array) -> Array:
	var gate := WallRampart3D.anchor(get_tree())
	list.sort_custom(func(a, b): return WorldCoords3D.distance_xz(a.global_position, gate) < WorldCoords3D.distance_xz(b.global_position, gate))
	return list


func count_of(kind: String) -> int:
	return _ammo if kind == "ammo" else _charge


func total_of(kind: String) -> int:
	return (ballistas() if kind == "ammo" else towers()).size()


func unit_cost(kind: String) -> Dictionary:
	return AMMO_COST if kind == "ammo" else CHARGE_COST


## 오늘 밤 올 적의 수. 밤이 되는 순간에는 웨이브 번호가 이미 하나 올라가 있다.
func foes() -> int:
	var spawner := get_tree().get_first_node_in_group("first_encounter_spawner_3d")
	var waves := get_node("/root/WaveManager")
	if spawner == null or _is_day() and waves.get_nights_until_wave() > 1 or not _is_day() and not waves.is_wave_night():
		return 0
	return spawner.wave_plan(waves.get_wave_index() + (1 if _is_day() else 0)).size()


## 오늘 밤 싸우러 나가는 아군(부대원, 성벽 궁수, 용병). 감시탑과 던전에 있는 용병은 뺀다.
func people() -> int:
	var tree := get_tree()
	var squads := tree.get_first_node_in_group("squad_roster_3d")
	var roster := tree.get_first_node_in_group("mercenary_roster_3d")
	var n: int = squads.squads.reduce(func(sum, s): return sum + int(s.soldiers), squads.garrison.SIZE) if squads != null else 0
	if roster != null:
		var away: Dictionary = roster._members_on_dungeon_run().merged(WatchTower3D.garrisoned_ids(tree))
		n += roster.get_alive().filter(func(m): return m.defense_zone != MercenaryData.DefenseZone.NONE and not away.has(m.id) and SquadRoster3D.deploys(tree, m.id)).size()
	return n


func pick_cost(pick: String, food := "") -> Dictionary:
	match pick:
		"trap":
			return {"wood": ceili(foes() / float(FOES_PER_TRAP))}
		"oil":
			return OIL_COST
		"meal":
			return {food: maxi(1, ceili(people() / float(PEOPLE_PER_BOWL)))}
	return {}


## 지금 인원이 다 먹을 만큼 있는 요리 가운데 가장 센 것. 없으면 "".
func best_food() -> String:
	for food in MEALS:
		if missing(pick_cost("meal", food)).is_empty():
			return food
	return ""


func meal_attack(food: String) -> float:
	return get_node("/root/DungeonManager").food_attack_bonus(_res().get_food_efficiency(food))


## 모자란 자원 {id: 모자란 수}
func missing(cost: Dictionary) -> Dictionary:
	var out := {}
	for id in cost:
		var gap: int = int(cost[id]) - _res().get_amount(id)
		if gap > 0:
			out[id] = gap
	return out


func current_pick() -> String:
	return _pick


func current_food() -> String:
	return _food


func separate_rations() -> bool:
	return _review_separate_rations


func set_separate_rations(value: bool) -> void:
	if _is_day():
		_review_separate_rations = value
		changed.emit()


func rations_requested() -> bool:
	return _ration_requested


func rations_active() -> bool:
	return _ration_requested and (_pick == "" or (_review_separate_rations and _pick != "meal"))


func request_rations(value: bool) -> bool:
	if not _is_day() or (value and foes() == 0):
		return false
	if value and _pick != "" and (not _review_separate_rations or _pick == "meal"):
		if not cancel("pick"):
			return false
	_ration_requested = value
	changed.emit()
	return true


func ration_groups() -> Dictionary:
	var groups := Rations.forecast_groups(get_tree())
	var ordered := {}
	for group in _rations.priority:
		if groups.has(group):
			ordered[group] = groups[group]
	ordered.merge(groups)
	return ordered


func ration_plan(group: String) -> String:
	return str(_rations.plans.get(group, ""))


func set_ration_plan(group: String, food: String) -> void:
	if _is_day() and ration_groups().has(group):
		_rations.set_plan(group, food)
		changed.emit()


func set_all_ration_plans(food: String) -> void:
	if not _is_day():
		return
	for group in ration_groups():
		_rations.set_plan(group, food)
	changed.emit()


func prioritize_ration(group: String) -> void:
	if _is_day() and group in _rations.priority:
		_rations.priority.erase(group)
		_rations.priority.push_front(group)
		changed.emit()


func ration_preview() -> Dictionary:
	return _rations.allocation(ration_groups(), _res())


func reserved_food_count(food: String) -> int:
	if not _is_day() or _day != _time().get_day_number() or not rations_active() or not _rations.plans.values().has(food):
		return 0
	return int(ration_preview().cost.get(food, 0))


func is_set(kind: String) -> bool:
	return _paid.has(kind)


func paid(kind: String) -> Dictionary:
	return _paid.get(kind, {})


# ── 낮: 넣고 돌려받기 ────────────────────────────────────────

## 덜 찬 바리스타(마력탑)를 채운다. 모자라면 되는 만큼만. 이번에 채운 수를 돌려준다.
func fill(kind: String) -> int:
	return _fill(kind) if _is_day() else 0


func _fill(kind: String) -> int:
	var cost := unit_cost(kind)
	var n := total_of(kind) - count_of(kind)
	for id in cost:
		n = mini(n, _res().get_amount(id) / int(cost[id]))
	if n <= 0:
		return 0
	var debits := {}
	for id in cost:
		debits[id] = int(cost[id]) * n
	if not _res().apply_transaction(debits, {}).ok:
		return 0
	var sum: Dictionary = _paid.get(kind, {})
	for id in debits:
		sum[id] = int(sum.get(id, 0)) + debits[id]
	_paid[kind] = sum
	if kind == "ammo":
		_ammo += n
	else:
		_charge += n
	changed.emit()
	return n


## 함정, 기름, 식사 가운데 하나로 바꾼다. 전에 고른 것은 같은 거래에서 돌려받는다.
func choose(pick: String, food := "") -> bool:
	return _is_day() and _choose(pick, food)


func _choose(pick: String, food := "") -> bool:
	if not PICKS.has(pick) or (pick == "meal") != MEALS.has(food) or pick == _pick and food == _food or foes() <= 0:
		return false
	var cost := pick_cost(pick, food)
	if not _res().apply_transaction(cost, _paid.get("pick", {})).ok:
		return false
	_pick = pick
	_food = food
	_traps = int(cost.wood) if pick == "trap" else 0
	_paid["pick"] = cost
	_show()
	return true


## 낸 것을 모두 돌려받는다. kind = "ammo" / "charge" / "pick"
func cancel(kind: String) -> bool:
	if not _is_day() or not _paid.has(kind) or not _res().apply_transaction({}, _paid[kind]).ok:
		return false
	_paid.erase(kind)
	match kind:
		"ammo":
			_ammo = 0
		"charge":
			_charge = 0
		"pick":
			_pick = ""
			_food = ""
			_traps = 0
	_show()
	return true


func has_last() -> bool:
	return not _last.is_empty()


## 지난번과 같은 준비를 아직 안 넣은 것만 넣는다. 못 넣은 것을 글로 돌려준다("" = 모두 넣음).
func repeat_last() -> String:
	return _repeat(_last) if _is_day() else ""


func _repeat(plan: Dictionary) -> String:
	var missed: Array[String] = []
	for entry in [["ammo", "바리스타", "대"], ["charge", "마력탑", "채"]]:
		if plan.get(entry[0], false):
			_fill(entry[0])
			var left := total_of(entry[0]) - count_of(entry[0])
			if left > 0:
				missed.append("%s %d%s" % [entry[1], left, entry[2]])
	var pick := str(plan.get("pick", ""))
	if pick != "" and _pick == "" and foes() > 0:
		var food := str(plan.get("food", ""))
		if pick == "meal" and not missing(pick_cost(pick, food)).is_empty():
			food = best_food()   # 어제 요리가 떨어졌으면 있는 것 가운데 가장 센 것
		if pick == "meal" and _pick == "" and _is_day():
			set_all_ration_plans(food)
			request_rations(true)
		elif pick != "meal" and not _choose(pick, food):
			missed.append(PICKS[pick])
	if plan.has("rations") and _rations.plans.is_empty():
		_rations.restore(plan.rations)
		_ration_requested = bool(plan.get("ration_requested", false))
		changed.emit()
	return "" if missed.is_empty() else "자원이 모자라 못 넣은 것: " + ", ".join(missed)


## 넣은 것을 짧게: "탄, 충전, 함정"
func summary() -> String:
	var parts: Array[String] = []
	if _ammo > 0:
		parts.append("탄")
	if _charge > 0:
		parts.append("충전")
	if _pick != "":
		parts.append(PICKS[_pick])
	if rations_active():
		parts.append("부대 식사")
	return ", ".join(parts)


# ── 밤 ───────────────────────────────────────────────────────

func is_loaded(ballista: Node) -> bool:
	return _loaded.has(ballista.get_instance_id())


func is_charged(tower: Node) -> bool:
	return _loaded.has(tower.get_instance_id())


## 마을에서 싸우는 아군에게만 식사 효과를 준다. 던전 Actor는 부모가 world3d가 아니다. 망령은 다른 클래스이고 merc_data만 물려받는다.
func feed(actor: Node) -> void:
	var in_night_battle: bool = not _is_day() and actor.get_parent() != null and actor.get_parent().is_in_group("world3d")
	var old_meal := in_night_battle and _pick == "meal" and not _food.is_empty()
	actor.meal_attack_multiplier = 1.0 + meal_attack(_food) if old_meal else 1.0
	actor.meal_damage_taken_multiplier = MEAL_DAMAGE_TAKEN if old_meal else 1.0
	actor.meal_effects = {}
	if in_night_battle and actor.merc_data != null:
		actor.meal_effects = Meals.effects(str(_rations.fed.get(actor.merc_data.id, "")))


func _feed_all() -> void:
	for actor in get_tree().get_nodes_in_group("mercenaries_3d"):
		if "meal_attack_multiplier" in actor:
			feed(actor)


func _on_phase_changed(phase: int, _number: int) -> void:
	if phase == _time().Phase.DAY:
		_roll()
		return
	if auto and foes() > 0:
		var missed := _repeat(_last if has_last() else {"ammo": true, "charge": true})
		var hud := get_tree().get_first_node_in_group("command_hud_3d")
		if hud != null and (summary() != "" or missed != ""):
			hud._event("밤 준비를 저절로 넣었습니다: " + summary() if missed == "" else missed, missed != "")
	for b in ballistas().slice(0, _ammo) + towers().slice(0, _charge):
		_loaded[b.get_instance_id()] = true
	_feed_all()
	_settle_rations.call_deferred(_number)
	_field.begin()


func _settle_rations(day: int) -> void:
	if _is_day() or foes() <= 0 or not rations_active() or _rations.settled_day == day:
		return
	if not _rations.settle(day, Rations.deployed_groups(get_tree()), _res()):
		return
	_feed_all()
	var hud := get_tree().get_first_node_in_group("command_hud_3d")
	if hud != null and not _rations.receipt.is_empty():
		var short: Array[String] = []
		var served := 0
		for row in _rations.receipt:
			if int(row.short) > 0:
				short.append("%s %d그릇 부족" % [row.name, row.short])
			elif int(row.paid) > 0:
				served += int(row.people)
		var notice := "부대 식사 · %d명 배급" % served
		if not short.is_empty():
			notice += " · " + ", ".join(short)
		hud._event(notice, not short.is_empty())
	changed.emit()


## 날이 바뀌면 지난 준비를 기록으로 옮기고 비운다. 아침 자동 저장이 이보다 먼저 돌아도 불러올 때 다시 불려 같은 결과가 된다.
func _roll() -> void:
	if _day != _time().get_day_number():
		if summary() != "":
			_last = {"ammo": _ammo > 0, "charge": _charge > 0, "pick": _pick, "food": _food}
			if _ration_requested and not _rations.plans.is_empty():
				_last["rations"] = _rations.snapshot()
				_last["ration_requested"] = rations_active()
		_day = _time().get_day_number()
		_ammo = 0
		_charge = 0
		_pick = ""
		_food = ""
		_traps = 0
		_paid = {}
		_ration_requested = false
		_rations.reset()
	_loaded.clear()
	_feed_all()
	_show()


func _show() -> void:
	_field.show_prep(_pick, _traps)
	changed.emit()


# ── 저장 ─────────────────────────────────────────────────────

func to_snapshot() -> Dictionary:
	return {"day": _day, "ammo": _ammo, "charge": _charge, "pick": _pick, "food": _food, "traps": _traps,
		"paid": _paid.duplicate(true), "last": _last.duplicate(), "auto": auto,
		"rations": _rations.snapshot(), "ration_requested": _ration_requested}


## 예전 저장({})은 아무것도 안 넣은 것으로 읽는다. 낸 자원은 저장된 자원에서 이미 빠져 있으니 여기서 더하거나 빼지 않는다.
func from_snapshot(data: Dictionary) -> void:
	_day = int(data.get("day", 0))
	_ammo = maxi(0, int(data.get("ammo", 0)))
	_charge = maxi(0, int(data.get("charge", 0)))
	_pick = str(data.get("pick", ""))
	_food = str(data.get("food", ""))
	_traps = maxi(0, int(data.get("traps", 0)))
	_paid = (data.get("paid", {}) as Dictionary).duplicate(true)
	_last = (data.get("last", {}) as Dictionary).duplicate()
	_rations.restore(data.get("rations", {}))
	_ration_requested = bool(data.get("ration_requested", false))
	auto = bool(data.get("auto", false))
	_roll()
