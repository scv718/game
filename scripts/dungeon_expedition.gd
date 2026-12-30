extends Node

const Meals := preload("res://scripts/meal_catalog.gd")
var _food_opened := false

## 던전 원정 (autoload DungeonExpedition, 2026-11-23 재개발).
## 사용자 결정:
## - "노드 지도로 하고 낮의 일부로하자": 원정은 낮(180초) 안에서 가는 길 → 노드들 → 귀환.
## - "계속 탐험할지 돌아올지는 플레이어가 고르는걸로": 노드가 끝날 때마다 계속/귀환을 고른다.
## - 노드 전투는 "패널 요약"(DungeonPanelBattle): 마을 화면은 그대로 돌아간다.
## - 원정 용병도 밤 방어에 나간다. 대신 패널티 1+2+3:
##   1) 체력 이어짐: 돌아온 체력 그대로 밤을 맞는다(MercCare3D 부상 체력, 2026-11-24부터 다음 날로도 이어지고 치료소에서 낫는다).
##   2) 피로: 탐험한 노드 FATIGUE_FREE개까지는 없고, 그 뒤 노드당 그날 밤 공격·이동 속도 -5%(meta FATIGUE, 목욕탕에서 풀린다).
##   3) 늦은 귀환: 해 질 녘까지 못 돌아오면 들고 있던 전리품 절반을 잃고, 밤이 시작되고 LATE_DELAY초 뒤 도착.
## - 전리품은 마을에 돌아와야 내 것. 던전에서 쓰러진 용병은 영구 사망(사망 기록부 → 망령).

enum State { IDLE, OUTBOUND, CHOOSING, IN_NODE, NODE_DONE, RETURNING, LATE }

const STATE_NAMES := {
	State.IDLE: "대기", State.OUTBOUND: "가는 길", State.CHOOSING: "갈림길", State.IN_NODE: "진행 중",
	State.NODE_DONE: "선택 대기", State.RETURNING: "귀환 중", State.LATE: "밤길 철수",
}

const TRAVEL := 20.0
const NODE_TIME := 18.0
const EVENT_TIME := 8.0
const AUTO_DECISION_TIME := 4.0
const LATE_DELAY := 30.0
const MAX_PARTY := 4
const MAX_FRONT := 2
const POTION_SLOTS := 2
var _packed_regular := {}
const FATIGUE_FREE := 3
const FATIGUE_STEP := 0.05
const FATIGUE_MIN := 0.6
const REST_HEAL := 0.35
const TRAP_DAMAGE := 0.12
const RETREAT_CHOICES := [0.0, 0.3, 0.4, 0.5]

const NIGHT_HP := MercCare3D.WOUND_HP
const FATIGUE := "night_fatigue"

const DUNGEON_IDS := ["ne_ruins", "ne_crypt"]
const DUNGEON_NAMES := {"ne_ruins": "무너진 북동 유적", "ne_crypt": "유적 지하 묘실"}
const LOOT_NAMES := {
	"gold": "골드", "arcane_dust": "비전 가루", "ghost_essence": "유령 정수", "mooncap": "달빛버섯",
	"herb": "약초", "stone": "석재", "wood": "목재", "runebloom": "룬꽃", "mana_crystal": "마력 결정",
	MercCandidates.TRAITS.TEAR: MercCandidates.TRAITS.TEAR_NAME,
}

## 적 원형. hp/dmg는 층·던전 등급으로 늘어난다.
## special = 예고(windup초) 뒤 터지는 특수 행동, guard = 몇 초마다 동료 대신 맞기. 규칙은 DungeonPanelBattle.
const ENEMY_TYPES := {
	"skeleton": {"name": "석상 파수병", "hp": 46, "dmg": 6, "interval": 1.3, "ranged": false},
	"shield": {"name": "태양 방패지기", "hp": 78, "dmg": 6, "interval": 1.6, "ranged": false, "guard": 2.5},
	"archer": {"name": "빛의 눈", "hp": 34, "dmg": 7, "interval": 1.7, "ranged": true,
		"special": {"spell": true, "name": "타는 눈빛", "element": "fire", "cooldown": 5.0, "first": 1.5, "windup": 0.5, "power": 0.8, "burn": [0.25, 3.0]}},
	"wraith": {"name": "가면 사제", "hp": 40, "dmg": 8, "interval": 1.4, "ranged": false,
		"special": {"spell": true, "name": "생명 빨기", "element": "void", "cooldown": 4.0, "first": 1.5, "windup": 0.5, "power": 1.1, "drain": 1.0}},
	"knight": {"name": "짐승머리 처형자", "hp": 170, "dmg": 12, "interval": 1.5, "ranged": false,
		"special": {"name": "처형 내려찍기", "element": "earth", "cooldown": 6.0, "first": 2.0, "windup": 0.9, "power": 1.6, "stun": 1.2}},
	"warden": {"name": "날개 태양의 거상", "hp": 360, "dmg": 15, "interval": 1.6, "ranged": false,
		"special": {"spell": true, "name": "태양 심판", "element": "fire", "cooldown": 7.0, "first": 2.5, "windup": 1.1, "power": 0.6, "all": true}},
}
## 묘실의 우두머리는 거상 대신 대신관이 나온다(능력치는 같고 특수 행동이 다르다).
const CRYPT_WARDEN := {"name": "종을 인 대신관",
	"special": {"spell": true, "name": "속박의 종", "element": "ice", "cooldown": 6.0, "first": 2.5, "windup": 1.0, "power": 0.4, "all": true, "slow": [0.6, 2.5]}}

signal changed
signal node_started(node_id: int)
signal node_finished(node_id: int, summary: Dictionary)
signal expedition_ended(summary: Dictionary)

var state: State = State.IDLE
var dungeon_id := ""
## 원정대: [{id, front, food, potions:Array, hp, max_hp, alive}]
var party: Array = []
var map: DungeonNodeMap = null
var current_node := -1
var visited: Array = []
var nodes_cleared := 0
var loot: Dictionary = {}
## 지금 단계에 남은 시간(가는 길·이벤트 노드·귀환·밤길).
var timer := 0.0
var battle: DungeonPanelBattle = null
var node_loot: Dictionary = {}
var node_log: Array = []
var boss_cleared := false
var retreat_ratio := 0.4
var auto_returned := false
var auto_explore := true
var last_summary: Dictionary = {}
## 출발 전 편성(UI가 고친다): {dungeon_id, members:[{id, front, food, potions}], retreat_ratio}
var draft: Dictionary = {"dungeon_id": "", "members": []}
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE
	var time := _time()
	if time != null:
		time.phase_changed.connect(_on_phase_changed)


func _time() -> Node:
	return get_node_or_null("/root/GameTime")


func _roster() -> Node:
	return get_node_or_null("/root/MercenaryRoster")


func _process(delta: float) -> void:
	if state == State.IDLE:
		return
	var time := _time()
	var scale: float = time.get_time_scale() if time != null else 1.0
	step(delta / maxf(Engine.time_scale, 0.0001) * scale)


# ── 조회 ─────────────────────────────────────────────────────

func is_active() -> bool:
	return state != State.IDLE


func state_name() -> String:
	return STATE_NAMES.get(state, "")


func party_ids() -> Array:
	return party.map(func(p): return str(p.id))


## 마을에 없는 용병 id → "expedition"(던전) 또는 "road"(길 위). 밤 방어·감시탑·부대 편성에서 뺀다.
func away_ids() -> Dictionary:
	var out := {}
	for roads in get_tree().get_nodes_in_group("world_roads"):   # 길 잇는 일행의 호위(WorldRoads)
		out.merge(roads.away_ids())
	if state == State.IDLE:
		return out
	for p in party:
		if p.alive:
			out[str(p.id)] = "expedition"
	return out


func current_layer() -> int:
	return map.layer_of(current_node) if map != null and current_node >= 0 else -1


func choices() -> Array:
	if map == null or state != State.CHOOSING:
		return []
	return map.next_of(current_node)


func can_return() -> bool:
	return state in [State.CHOOSING, State.NODE_DONE, State.OUTBOUND]


func projected_return_seconds(node_id: int = -1) -> float:
	if not can_return():
		return -1.0
	if node_id == -1:
		return TRAVEL - timer if state == State.OUTBOUND else TRAVEL
	if state != State.CHOOSING or map == null or not node_id in map.next_of(current_node):
		return -1.0
	var kind := map.node_type(node_id)
	var duration := EVENT_TIME if kind in [DungeonNodeMap.REST, DungeonNodeMap.TREASURE] else _battle_target(kind)
	return duration + TRAVEL


func can_continue() -> bool:
	return state == State.NODE_DONE and not boss_cleared and map != null and not map.next_of(current_node).is_empty()


## 해 질 녘까지 남은 초(낮이 아니면 0).
func time_to_sunset() -> float:
	var time := _time()
	if time == null or time.get_phase() != time.Phase.DAY:
		return 0.0
	return maxf(0.0, time.get_phase_duration() - time.get_phase_elapsed())


## 지금 떠나면(또는 지금부터) 해 질 녘 전에 귀환까지 마칠 수 있는 노드 수.
func nodes_before_sunset(from_start: bool = true) -> int:
	var left := time_to_sunset() - TRAVEL - (TRAVEL if from_start else 0.0)
	return maxi(0, floori(left / NODE_TIME))


func party_hp_ratio() -> float:
	var hp := 0
	var total := 0
	for p in party:
		total += int(p.max_hp)
		if p.alive:
			hp += int(p.hp)
	return float(hp) / float(maxi(1, total))


func potions_left() -> int:
	var n := 0
	for p in party:
		if p.alive:
			n += (p.potions as Array).size()
	return n


func dungeon_name(id: String = "") -> String:
	var key := id if id != "" else dungeon_id
	return str(DUNGEON_NAMES.get(key, key))


static func loot_name(id: String) -> String:
	if Runes3D.is_rune(id.trim_prefix("rune_")) and id.begins_with("rune_"):
		return Runes3D.name_of(id.trim_prefix("rune_"))
	return str(LOOT_NAMES.get(id, id))


## 들어갈 수 있는 던전(발견했고 오늘 보스를 잡지 않은 곳).
func available_dungeons() -> Array:
	var exploration := get_node_or_null("/root/ExplorationManager")
	if exploration != null and exploration.has_method("register_discovered_ruins"):
		exploration.register_discovered_ruins()
	var out: Array = []
	var dm := get_node_or_null("/root/DungeonManager")
	if dm == null:
		return out
	for id in DUNGEON_IDS:
		if dm.get_dungeon(id) != null:
			out.append(id)
	return out


func dungeon_tier(id: String = "") -> int:
	var dm := get_node_or_null("/root/DungeonManager")
	var d: DungeonDefinition = dm.get_dungeon(id if id != "" else dungeon_id) if dm != null else null
	return d.tier if d != null else 1


# ── 편성(출발 전) ────────────────────────────────────────────

func begin_draft(id: String) -> void:
	if draft.get("dungeon_id", "") != id:
		draft = {"dungeon_id": id, "members": [], "retreat_ratio": retreat_ratio}
	changed.emit()


func draft_members() -> Array:
	return draft.get("members", [])


func draft_has(merc_id: String) -> bool:
	return draft_members().any(func(m): return str(m.id) == merc_id)


## 원정에 보낼 수 있는 용병(살아 있고, 감시탑·다른 원정에 없는).
func idle_mercenaries() -> Array:
	var roster := _roster()
	if roster == null:
		return []
	var tower := WatchTower3D.garrisoned_ids(get_tree())
	var away := away_ids()
	return roster.get_alive().filter(func(m): return not tower.has(m.id) and not away.has(m.id) and not WatchTower3D.on_field(get_tree(), m.id))


func merc_block_reason(merc_id: String) -> String:
	var roster := _roster()
	var m: MercenaryData = roster.get_mercenary(merc_id) if roster != null else null
	if m == null or not m.alive:
		return "없는 용병입니다"
	if WatchTower3D.garrisoned_ids(get_tree()).has(merc_id):
		return "감시탑에 올라가 있습니다"
	if away_ids().has(merc_id):
		return "원정 중입니다"
	if WatchTower3D.on_field(get_tree(), merc_id):
		return "지상에서 교전 중입니다. 전투가 끝나면 출발할 수 있습니다."
	return MercCare3D.busy_reason(m)


func draft_add(merc_id: String) -> String:
	var reason := merc_block_reason(merc_id)
	if reason != "":
		return reason
	if draft_has(merc_id):
		return "이미 편성했습니다"
	var members := draft_members()
	if members.size() >= MAX_PARTY:
		return "원정대는 %d명까지입니다" % MAX_PARTY
	var m: MercenaryData = _roster().get_mercenary(merc_id)
	var fronts := members.filter(func(x): return x.front).size()
	var front := not m.is_ranged() and fronts < MAX_FRONT
	if m.is_ranged() and members.size() - fronts >= MAX_PARTY - MAX_FRONT:
		front = true
	members.append({"id": merc_id, "front": front, "food": "", "potions": []})
	draft["members"] = members
	changed.emit()
	return ""


func draft_remove(merc_id: String) -> void:
	draft["members"] = draft_members().filter(func(x): return str(x.id) != merc_id)
	changed.emit()


func draft_toggle_row(merc_id: String) -> void:
	for x in draft_members():
		if str(x.id) == merc_id:
			x.front = not x.front
	changed.emit()


func _draft_member(merc_id: String) -> Dictionary:
	for x in draft_members():
		if str(x.id) == merc_id:
			return x
	return {}


## 편성 전체에서 이 물건을 몇 개 쓰는지.
func draft_use(item_id: String) -> int:
	var n := 0
	for x in draft_members():
		if str(x.food) == item_id:
			n += 1
		for p in x.potions:
			if str(p) == item_id:
				n += 1
	return n


func food_stock(food_id: String) -> int:
	return VillageResources.get_food_count(food_id)


func potion_stock(potion_id: String) -> int:
	return VillageResources.get_amount(PotionCraftService.STOCK_PREFIX + potion_id)


## 창고에 있는 음식 id(효율 높은 순).
func available_foods() -> Array:
	var ids: Array = VillageResources.food_ids().filter(func(f): return food_stock(f) > 0)
	ids.sort_custom(func(a, b): return VillageResources.get_food_efficiency(a) > VillageResources.get_food_efficiency(b))
	return ids


func available_potions() -> Array:
	return PotionData.combat_ids().filter(func(p): return potion_stock(p) > 0)


## 음식 칸을 다음 음식으로 돌린다(없음 → 가진 음식들 → 없음).
func draft_cycle_food(merc_id: String) -> void:
	var x := _draft_member(merc_id)
	if x.is_empty():
		return
	var options: Array = [""] + available_foods()
	var i := options.find(str(x.food))
	for k in options.size():
		var next: String = options[(i + 1 + k) % options.size()]
		if next == "" or food_stock(next) - draft_use(next) + (1 if str(x.food) == next else 0) > 0:
			x.food = next
			break
	changed.emit()


## 포션 칸(0..1)을 다음 포션으로 돌린다.
func draft_cycle_potion(merc_id: String, slot: int) -> void:
	var x := _draft_member(merc_id)
	if x.is_empty() or slot < 0 or slot >= POTION_SLOTS:
		return
	var pots: Array = x.potions
	while pots.size() <= slot:
		pots.append("")
	var current: String = str(pots[slot])
	var member: MercenaryData = _roster().get_mercenary(merc_id)
	var options: Array = [""] + available_potions().filter(func(id): return member != null and PotionData.can_equip(id, member.merc_class == MercenaryData.MercClass.MAGE))
	var i := options.find(current)
	for k in options.size():
		var next: String = options[(i + 1 + k) % options.size()]
		if next == "" or potion_stock(next) - draft_use(next) + (1 if current == next else 0) > 0:
			pots[slot] = next
			break
	x.potions = pots
	changed.emit()


func set_retreat_ratio(value: float) -> void:
	retreat_ratio = value
	draft["retreat_ratio"] = value
	changed.emit()


func depart_block_reason() -> String:
	var time := _time()
	if state != State.IDLE:
		return "이미 원정 중입니다"
	if time != null and time.get_phase() != time.Phase.DAY:
		return "원정은 낮에만 떠납니다"
	var id := str(draft.get("dungeon_id", ""))
	if id == "" or not id in available_dungeons():
		return "갈 던전을 고르세요"
	if draft_members().is_empty():
		return "용병을 한 명 이상 편성하세요"
	for x in draft_members():
		var reason := merc_block_reason(str(x.id))
		if reason != "":
			return reason
		if x.potions.size() > POTION_SLOTS:
			return "물약 휴대 한도 초과"
		var member: MercenaryData = _roster().get_mercenary(str(x.id))
		for pid in x.potions:
			if pid != "" and not PotionData.can_equip(pid, member.merc_class == MercenaryData.MercClass.MAGE):
				return "착용할 수 없는 물약입니다"
	for item in _draft_needs():
		var have := potion_stock(item) if PotionData.is_known(item) else food_stock(item)
		if have < int(_draft_needs()[item]):
			return "보급품이 모자랍니다"
	if time_to_sunset() < TRAVEL * 2.0 + EVENT_TIME:
		return "해 질 녘이 너무 가깝습니다"
	return ""


func _draft_needs() -> Dictionary:
	var needs := {}
	for x in draft_members():
		if str(x.food) != "":
			needs[str(x.food)] = int(needs.get(str(x.food), 0)) + 1
		for p in x.potions:
			if str(p) != "":
				needs[str(p)] = int(needs.get(str(p), 0)) + 1
	return needs


# ── 진행 ─────────────────────────────────────────────────────

func depart() -> String:
	var reason := depart_block_reason()
	if reason != "":
		return reason
	_packed_regular = PotionCraftService.packed_regular(VillageResources, _draft_needs())
	var debits := {}
	for item in _draft_needs():
		var n := int(_draft_needs()[item])
		var id := PotionCraftService.STOCK_PREFIX + str(item) if PotionData.is_known(item) else str(item)
		debits[id] = n
	if not VillageResources.apply_transaction(debits, {}).ok:
		return "보급품이 모자랍니다"
	_food_opened = false
	dungeon_id = str(draft.dungeon_id)
	retreat_ratio = float(draft.get("retreat_ratio", retreat_ratio))
	party.clear()
	for x in draft_members():
		var m: MercenaryData = _roster().get_mercenary(str(x.id))
		var hp := MercCare3D.hp(m)
		party.append({
			"id": m.id, "front": bool(x.front), "food": str(x.food),
			"potions": (x.potions as Array).filter(func(p): return str(p) != ""),
			"hp": hp, "max_hp": m.max_hp, "alive": true,
		})
	var time := _time()
	var day: int = time.get_day_number() if time != null else 1
	_rng.seed = hash("%s:%d:%d" % [dungeon_id, day, Time.get_ticks_usec()])
	map = DungeonNodeMap.generate(_rng.randi(), dungeon_id == "ne_ruins")
	current_node = -1
	visited.clear()
	nodes_cleared = 0
	loot.clear()
	boss_cleared = false
	auto_returned = false
	battle = null
	node_loot = {}
	node_log = []
	last_summary = {}
	timer = TRAVEL
	state = State.OUTBOUND
	draft = {"dungeon_id": dungeon_id, "members": [], "retreat_ratio": retreat_ratio}
	changed.emit()
	return ""


## 시간을 seconds만큼 흘린다(_process가 부르고, 테스트가 직접 부른다).
func step(seconds: float) -> void:
	if seconds <= 0.0:
		return
	match state:
		State.OUTBOUND:
			timer -= seconds
			if timer <= 0.0:
				timer = AUTO_DECISION_TIME
				state = State.CHOOSING
				changed.emit()
		State.CHOOSING, State.NODE_DONE:
			if auto_explore:
				timer = maxf(0.0, timer - seconds)
				if timer <= 0.0 or time_to_sunset() <= TRAVEL + timer + 1.0:
					_auto_decide()
		State.IN_NODE:
			if battle != null:
				battle.step(seconds * battle.pace)
				_sync_battle()
				if battle.is_over():
					_finish_battle()
			else:
				timer -= seconds
				if timer <= 0.0:
					_finish_event()
		State.RETURNING:
			timer -= seconds
			if timer <= 0.0:
				_arrive(false)
		State.LATE:
			timer -= seconds
			if timer <= 0.0:
				_arrive(true)


func set_auto_explore(enabled: bool) -> void:
	auto_explore = enabled
	if state in [State.CHOOSING, State.NODE_DONE]:
		timer = AUTO_DECISION_TIME


func _auto_decide() -> void:
	if state == State.NODE_DONE and not continue_on():
		return_home()
		return
	var preference := [DungeonNodeMap.TREASURE, DungeonNodeMap.REST, DungeonNodeMap.BATTLE,
		DungeonNodeMap.GHOST, DungeonNodeMap.ELITE, DungeonNodeMap.BOSS]
	if party_hp_ratio() < 0.75:
		preference.erase(DungeonNodeMap.REST)
		preference.push_front(DungeonNodeMap.REST)
	var daylight := time_to_sunset()
	var next := -1
	var best := preference.size()
	for id in choices():
		var rank := preference.find(map.node_type(id))
		if rank >= 0 and rank < best and projected_return_seconds(id) + 1.0 < daylight:
			best = rank
			next = id
	if next >= 0:
		enter_node(next)
	else:
		auto_returned = true
		return_home()


func enter_node(node_id: int) -> bool:
	if state != State.CHOOSING or not node_id in choices():
		return false
	current_node = node_id
	visited.append(node_id)
	node_loot = {}
	node_log = []
	var kind := map.node_type(node_id)
	battle = null
	match kind:
		DungeonNodeMap.BATTLE, DungeonNodeMap.ELITE, DungeonNodeMap.BOSS:
			_start_battle(_enemies_for(kind))
		DungeonNodeMap.GHOST:
			if _rng.randf() < 0.5:
				node_log.append(_line("가면 사제가 덮쳐 온다!", "end"))
				_start_battle(_enemies_for(kind))
			else:
				timer = EVENT_TIME
		_:
			timer = EVENT_TIME
	state = State.IN_NODE
	node_started.emit(node_id)
	changed.emit()
	return true


## 계속: 갈림길로 돌아가 다음 노드를 고른다.
func continue_on() -> bool:
	if not can_continue():
		return false
	state = State.CHOOSING
	timer = AUTO_DECISION_TIME
	changed.emit()
	return true


func return_home() -> bool:
	if not can_return():
		return false
	# 가는 길에 돌아서면 이미 걸은 만큼만 되돌아간다.
	timer = projected_return_seconds()
	state = State.RETURNING
	battle = null
	changed.emit()
	return true


func retreat_from_battle() -> bool:
	if state != State.IN_NODE or battle == null or battle.is_over():
		return false
	_sync_battle()
	_record_battle_losses()
	state = State.NODE_DONE
	return return_home()


func _alive_party() -> Array:
	return party.filter(func(p): return p.alive)


func _start_battle(enemy_units: Array) -> void:
	var units: Array = []
	var roster := _roster()
	for p in _alive_party():
		var m: MercenaryData = roster.get_mercenary(str(p.id))
		if m == null:
			continue
		var food_id := str(p.food) if not _food_opened else ""
		var effects := Meals.effects(food_id)
		if effects.is_empty() and not food_id.is_empty():
			effects["attack"] = DungeonManager.food_attack_bonus(VillageResources.get_food_efficiency(food_id))
		units.append({
			"merc_id": m.id, "name": m.display_name, "hp": int(p.hp), "max_hp": int(p.max_hp),
			"dmg": m.attack_damage, "interval": m.attack_interval * MercCandidates.TRAITS.wait(MercCandidates.TRAITS.set_of(m)), "traits": MercCandidates.TRAITS.set_of(m),
			"ranged": m.is_ranged(), "healer": m.merc_class == MercenaryData.MercClass.HEALER,
			"physical_ranged": m.merc_class == MercenaryData.MercClass.ARCHER,
			"spellcaster": m.merc_class == MercenaryData.MercClass.MAGE,
			"meal_effects": effects, "fatigue": float(m.get_meta("night_fatigue", 1.0)),
			"front": bool(p.front), "potions": (p.potions as Array).duplicate(), "runes": Runes3D.active(get_tree(), m),
			"skills": DungeonPanelBattle.skills_of(m),
		})
	if not units.is_empty() and not enemy_units.is_empty():
		_food_opened = true
	var battle_seed := _rng.randi()
	battle = DungeonPanelBattle.new()
	battle.setup(units, enemy_units, battle_seed)
	var encounter_id := Crypto.new().generate_random_bytes(16).hex_encode()
	for enemy in battle.enemies:
		enemy["source_uid"] = "dungeon:%s:%s:%d" % [dungeon_id, encounter_id, int(enemy.slot)]
	# 노드 길이 맞추기: 같은 seed로 끝까지 미리 돌려 전투 길이를 재고,
	# 화면에서는 노드당 약 NODE_TIME초(정예·보스는 더 길게)가 걸리도록 속도를 맞춘다.
	var twin := DungeonPanelBattle.new()
	twin.setup(units, enemy_units, battle_seed)
	twin.step(DungeonPanelBattle.MAX_TIME)
	battle.pace = maxf(0.05, twin.elapsed) / _battle_target(map.node_type(current_node))


func _battle_target(kind: String) -> float:
	match kind:
		DungeonNodeMap.ELITE:
			return NODE_TIME * 1.25
		DungeonNodeMap.BOSS:
			return NODE_TIME * 1.5
		DungeonNodeMap.GHOST:
			return NODE_TIME * 0.7
	return NODE_TIME


func _enemies_for(kind: String) -> Array:
	var layer := current_layer()
	var scale := (1.0 + 0.12 * layer) * (1.0 + 0.35 * (dungeon_tier() - 1))
	var keys: Array = []
	match kind:
		DungeonNodeMap.ELITE:
			keys = ["knight", "skeleton"]
		DungeonNodeMap.BOSS:
			keys = ["warden", "skeleton", "archer"]
		DungeonNodeMap.GHOST:
			keys = ["wraith", "wraith"]
		_:
			var pool := ["skeleton", "skeleton", "shield", "archer"]
			var n := 2 + (1 if layer >= 2 else 0) + (1 if layer >= 4 and _rng.randf() < 0.5 else 0)
			for i in n:
				keys.append(pool[_rng.randi_range(0, pool.size() - 1)])
	# 현재 7층 지도에는 depth가 없다. 빗살 수문 일반전의 첫 자리만 기존 근접병 수치를 쓴다.
	if kind == DungeonNodeMap.BATTLE and map != null and int(map.get_node_data(current_node).get("depth", 0)) == 12:
		keys[0] = "sluice_claw"
	var out: Array = []
	for k in keys:
		var t: Dictionary = ENEMY_TYPES["skeleton" if k == "sluice_claw" else k].duplicate()
		if k == "sluice_claw":
			t.name = "수로 집게꾼"
		if k == "warden" and dungeon_id == "ne_crypt":
			t.merge(CRYPT_WARDEN, true)
		t.merge({
			"hp": roundi(float(t.hp) * scale), "dmg": roundi(float(t.dmg) * sqrt(scale)),
			"kind": k, "elite": kind == DungeonNodeMap.ELITE and k == "knight", "must_defeat": k == "warden",
		}, true)
		out.append(t)
	return out


func _sync_battle() -> void:
	for p in party:
		if not p.alive:
			continue
		for u in battle.party:
			if str(u.merc_id) == str(p.id):
				p.hp = int(u.hp)
				p.potions = (u.potions as Array).duplicate()


func _finish_battle() -> void:
	var result := battle.result
	_record_battle_losses()
	node_log = node_log + battle.log_lines
	if _alive_party().is_empty():
		_wipe()
		return
	if result == DungeonPanelBattle.Result.RETREAT:
		auto_returned = true
		state = State.NODE_DONE
		return_home()
		return
	if result == DungeonPanelBattle.Result.VICTORY:
		_roll_loot(map.node_type(current_node))
	_node_done()


func _record_battle_losses() -> void:
	MercCandidates.TRAITS.panel_notes(battle.party, _roster())
	for merc_id in battle.fallen:
		_kill(str(merc_id))
	var ledger := get_node_or_null("/root/DeathLedger")
	if ledger == null:
		return
	for enemy in battle.enemies:
		if enemy.alive or enemy.kind == "wraith":
			continue
		var record := DeathRecord.new()
		record.source_uid = str(enemy.source_uid)
		record.source_kind = DeathRecord.SourceKind.ENEMY
		record.display_name = str(enemy.name)
		record.class_or_type = str(enemy.kind)
		record.max_hp = int(enemy.max_hp)
		record.attack_damage = int(enemy.dmg)
		record.attack_interval = float(enemy.interval)
		record.death_day = _time().get_day_number()
		record.death_phase = DeathRecord.DeathPhase.DAY
		if bool(enemy.ranged):
			record.set_metadata({"ranged": true, "attack_range": RangedSkills3D.range_for(MercenaryData.MercClass.ARCHER),
				"shot_color": RangedSkills3D.SHOT_COLORS[MercenaryData.MercClass.ARCHER].to_html()})
		ledger.record_death(record.to_snapshot())


func _finish_event() -> void:
	var kind := map.node_type(current_node)
	match kind:
		DungeonNodeMap.REST:
			for p in _alive_party():
				var before: int = p.hp
				p.hp = mini(int(p.max_hp), int(p.hp) + roundi(float(p.max_hp) * REST_HEAL))
				if p.hp > before:
					node_log.append(_line("%s 체력 +%d" % [_name(str(p.id)), int(p.hp) - before], "heal"))
			node_log.append(_line("쉼터에서 숨을 돌렸다", "end"))
		DungeonNodeMap.TREASURE:
			if _rng.randf() < 0.25:
				for p in _alive_party():
					p.hp = maxi(1, int(p.hp) - roundi(float(p.max_hp) * TRAP_DAMAGE))
				node_log.append(_line("함정! 원정대 모두 체력 -%d%%" % roundi(TRAP_DAMAGE * 100), "death"))
			_roll_loot(kind)
			node_log.append(_line("보물 상자를 열었다", "end"))
		DungeonNodeMap.GHOST:
			_roll_loot(kind)
			node_log.append(_line("망령의 흔적에서 정수를 거뒀다", "end"))
	_node_done()


func _node_done() -> void:
	nodes_cleared += 1
	battle = null
	if map.node_type(current_node) == DungeonNodeMap.BOSS:
		boss_cleared = true
	for k in node_loot:
		loot[k] = int(loot.get(k, 0)) + int(node_loot[k])
	state = State.NODE_DONE
	timer = AUTO_DECISION_TIME
	var summary := {"node": current_node, "type": map.node_type(current_node), "loot": node_loot.duplicate(), "log": node_log.duplicate()}
	node_finished.emit(current_node, summary)
	# 철수 규칙: 원정대 체력 합이 기준 아래면 스스로 귀환한다. 보스를 잡으면 더 갈 곳이 없다.
	if boss_cleared or (retreat_ratio > 0.0 and party_hp_ratio() <= retreat_ratio):
		auto_returned = not boss_cleared
		return_home()
	changed.emit()


## 던전에서 얻는 룬의 양(2026-12-23 룬 재기획). 되돌리려면 차례로 0.45, 1, false로 바꾼다(그전 값).
const ELITE_RUNE_CHANCE := 1.0
const BOSS_RUNES := 2
const LATE_KEEPS_RUNES := true
## 정예의 망령 정수 확률은 그대로 55%다.
const ELITE_ESSENCE_FROM := 0.45


## 서로 다른 기본 룬 count개.
func _add_runes(count: int) -> void:
	var pool := Runes3D.BASE.duplicate()
	for i in count:
		_add_loot(Runes3D.res_key(pool.pop_at(_rng.randi_range(0, pool.size() - 1))), 1)


func _roll_loot(kind: String) -> void:
	var layer := maxi(0, current_layer())
	var tier := dungeon_tier()
	match kind:
		DungeonNodeMap.BATTLE:
			_add_loot("gold", _rng.randi_range(8, 14) + layer * 2)
			if _rng.randf() < 0.5:
				_add_loot("arcane_dust", 1)
			if _rng.randf() < 0.3:
				_add_loot("herb", _rng.randi_range(1, 2))
		DungeonNodeMap.ELITE:
			_add_loot("gold", 25 + layer * 3)
			_add_loot("arcane_dust", 2)
			var luck := _rng.randf()
			if luck < ELITE_RUNE_CHANCE:
				_add_runes(1)
			if luck >= ELITE_ESSENCE_FROM:
				_add_loot("ghost_essence", 1)
			if _rng.randf() < 0.35:  # 룬 재료(임시 확률)
				_add_loot("mana_crystal", 1)
		DungeonNodeMap.TREASURE:
			_add_loot("gold", _rng.randi_range(30, 50) + layer * 3)
			_add_loot("mooncap", _rng.randi_range(1, 2))
			if _rng.randf() < 0.4:
				_add_loot("herb", 2)
			if _rng.randf() < 0.5:  # 룬 재료(임시 확률)
				_add_loot("runebloom", _rng.randi_range(1, 2))
		DungeonNodeMap.GHOST:
			_add_loot("ghost_essence", _rng.randi_range(1, 2))
		DungeonNodeMap.BOSS:
			var table: DungeonRewardTable = DungeonManager.get_reward_table_for_dungeon(dungeon_id)
			if table != null:
				for entry in table.get_entries():
					_add_loot(str(entry.get("id", "")), int(entry.get("amount", 0)))
			_add_loot("gold", 60 * tier)
			_add_runes(BOSS_RUNES)
			_add_loot("mana_crystal", 1)  # 룬 재료(임시 수량)
			if MercCandidates.TRAITS.drops_tear(dungeon_id, _time().get_day_number()):
				_add_loot(MercCandidates.TRAITS.TEAR, 1)


func _add_loot(id: String, amount: int) -> void:
	if id == "" or amount <= 0:
		return
	node_loot[id] = int(node_loot.get(id, 0)) + amount
	node_log.append(_line("%s ×%d 얻음" % [loot_name(id), amount], "loot"))


func _line(text: String, kind: String) -> Dictionary:
	var t := int(battle.shown_elapsed()) if battle != null else 0
	return {"time": "%d:%02d" % [t / 60, t % 60], "text": text, "kind": kind}


func _name(merc_id: String) -> String:
	var m: MercenaryData = _roster().get_mercenary(merc_id) if _roster() != null else null
	return m.display_name if m != null else merc_id


## 던전에서 쓰러진 용병: 영구 사망, 사망 기록부(→ 망령).
func _kill(merc_id: String) -> void:
	for p in party:
		if str(p.id) == merc_id:
			p.alive = false
			p.hp = 0
	var m: MercenaryData = _roster().get_mercenary(merc_id) if _roster() != null else null
	if m == null or not m.alive:
		return
	m.alive = false
	var record := DeathRecord.new("")
	record.source_uid = m.id
	record.source_kind = DeathRecord.SourceKind.MERCENARY
	record.display_name = m.display_name
	record.class_or_type = m.get_class_name()
	record.level = m.level
	record.max_hp = m.max_hp
	record.attack_damage = m.attack_damage
	record.attack_interval = m.attack_interval
	record.move_speed = m.move_speed
	var time := _time()
	record.death_day = time.get_day_number() if time != null else 1
	record.death_phase = DeathRecord.DeathPhase.DAY
	record.death_position = Vector2.ZERO
	record.set_metadata({
		"sprite_look": MercSprite3D.look_for(m.id),
		"ranged": m.is_ranged(),
		"attack_range": RangedSkills3D.range_for(m.merc_class) if m.is_ranged() else 0.0,
		"shot_color": (RangedSkills3D.SHOT_COLORS.get(m.merc_class, Color.WHITE) as Color).to_html(),
		"active_runes": ",".join(PackedStringArray(Runes3D.active(get_tree(), m))),
		"runes": ",".join(PackedStringArray(Runes3D.strip(m))),
		"traits": MercCandidates.TRAITS.raw_of(m),
		"died_in": dungeon_id,
	})
	var ledger := get_node_or_null("/root/DeathLedger")
	if ledger != null:
		ledger.record_death(record.to_snapshot())
	var roster := _roster()
	if roster != null and roster.has_signal("mercenaries_changed"):
		roster.mercenaries_changed.emit()


## 전멸: 들고 있던 전리품은 모두 잃는다.
func _wipe() -> void:
	battle = null
	var summary := _summary(false, false)
	summary["wiped"] = true
	summary["lost"] = loot.duplicate()
	summary["loot"] = {}
	loot.clear()
	_end(summary)


func _arrive(late: bool) -> void:
	if state == State.IDLE:
		return
	var haul: Dictionary = MercCandidates.TRAITS.pocket(get_tree(), _alive_party().map(func(p): return _roster().get_mercenary(str(p.id))), loot, _time().get_day_number())
	var credits := haul.duplicate()
	if not _food_opened:
		for member in party:
			var food := str(member.food)
			if not food.is_empty():
				credits[food] = int(credits.get(food, 0)) + 1
	var bottles := []
	for p in party:
		bottles.append_array(p.potions)
	PotionCraftService.add_returns(credits, bottles, _packed_regular)
	if not VillageResources.apply_transaction({}, credits).ok:
		return
	loot = haul
	if boss_cleared:
		_record_clear()
	var summary := _summary(true, late)
	_apply_penalties()
	_end(summary)
	if late:
		# 밤이 시작된 뒤 도착: 이제 마을 방어에 나선다.
		var roster3d := get_tree().get_first_node_in_group("mercenary_roster_3d")
		if roster3d == null:
			roster3d = get_node_or_null("/root/MercenaryRoster")
		if roster3d != null and roster3d.has_method("spawn_night_actors"):
			roster3d.spawn_night_actors()


func _record_clear() -> void:
	var dm := get_node_or_null("/root/DungeonManager")
	if dm == null or dm.get_dungeon(dungeon_id) == null:
		return
	var d: DungeonDefinition = dm.get_dungeon(dungeon_id)
	if d.get_state() != DungeonDefinition.DungeonState.READY:
		dm.set_dungeon_state(dungeon_id, DungeonDefinition.DungeonState.READY)
	dm.set_dungeon_state(dungeon_id, DungeonDefinition.DungeonState.IN_PROGRESS)
	dm.complete_run(dungeon_id)
	var waves := get_node_or_null("/root/WaveManager")
	if waves != null and waves.has_method("report_dungeon_result"):
		var time := _time()
		var run_id := "%s:day%d" % [dungeon_id, time.get_day_number() if time != null else 0]
		waves.report_dungeon_result(waves.DUNGEON_CLEARED, run_id, dm.get_threat_reward(dungeon_id), 0)


## 패널티 1(체력 이어짐)과 2(피로)를 용병에 남긴다. 다음 아침에 지운다.
func _apply_penalties() -> void:
	var factor := fatigue_factor(nodes_cleared)
	for p in party:
		var m: MercenaryData = _roster().get_mercenary(str(p.id)) if _roster() != null else null
		if m == null or not m.alive:
			continue
		MercCare3D.set_hp(m, int(p.hp))
		if factor < 1.0:
			m.set_meta(FATIGUE, factor)


static func fatigue_factor(nodes: int) -> float:
	return maxf(FATIGUE_MIN, 1.0 - FATIGUE_STEP * maxi(0, nodes - FATIGUE_FREE))


func _summary(returned: bool, late: bool) -> Dictionary:
	return {
		"dungeon_id": dungeon_id, "returned": returned, "late": late, "nodes": nodes_cleared,
		"boss": boss_cleared, "loot": loot.duplicate(), "auto": auto_returned,
		"fallen": party.filter(func(p): return not p.alive).map(func(p): return str(p.id)),
		"survivors": party.filter(func(p): return p.alive).map(func(p): return str(p.id)),
		"fatigue": fatigue_factor(nodes_cleared),
	}


func _end(summary: Dictionary) -> void:
	last_summary = summary
	state = State.IDLE
	map = null
	current_node = -1
	party.clear()
	loot.clear()
	expedition_ended.emit(summary)
	changed.emit()


## 해 질 녘(밤 시작)에 아직 던전이면 패널티 3: 전리품 절반을 잃고 LATE_DELAY초 뒤 도착.
## 아침이 되면 체력·피로 패널티를 지운다.
func _on_phase_changed(phase: int, _day: int) -> void:
	var time := _time()
	if time != null and phase == time.Phase.NIGHT:
		if state != State.IDLE and state != State.LATE:
			if battle != null:
				_record_battle_losses()
			var lost := {}
			var kept := {}
			for k in loot:
				# 절반(홀수면 올림)을 잃는다. 룬은 잃지 않는다.
				var half := 0 if LATE_KEEPS_RUNES and (k == MercCandidates.TRAITS.TEAR or Runes3D.is_rune(str(k).trim_prefix("rune_"))) else (int(loot[k]) + 1) / 2
				if half > 0:
					lost[k] = half
				if int(loot[k]) - half > 0:
					kept[k] = int(loot[k]) - half
			loot = kept
			battle = null
			state = State.LATE
			timer = LATE_DELAY
			last_summary = {"late_lost": lost}
			changed.emit()
	elif time != null and phase == time.Phase.DAY:
		var roster := _roster()
		if roster != null:
			for m in roster.get_mercenaries():
				# 다친 체력은 이어진다(아침 회복·치료소는 VillageCare). 피로는 그 밤으로 끝.
				if m.has_meta(FATIGUE):
					m.remove_meta(FATIGUE)
		if state == State.LATE:
			_arrive(true)


# ── 저장 ─────────────────────────────────────────────────────

func to_snapshot() -> Dictionary:
	if state == State.IDLE:
		return {}
	return {
		"packed_regular": _packed_regular.duplicate(),
		"state": int(state), "dungeon_id": dungeon_id, "party": party.duplicate(true),
		"map": map.to_snapshot() if map != null else {}, "current_node": current_node,
		"visited": visited.duplicate(), "nodes_cleared": nodes_cleared, "loot": loot.duplicate(),
		"timer": timer, "boss_cleared": boss_cleared, "retreat_ratio": retreat_ratio, "auto_explore": auto_explore,
		"food_opened": _food_opened,
	}


func from_snapshot(data: Dictionary) -> void:
	_packed_regular = (data.get("packed_regular", {}) as Dictionary).duplicate()
	if data.is_empty():
		state = State.IDLE
		_food_opened = false
		return
	dungeon_id = str(data.get("dungeon_id", ""))
	party = (data.get("party", []) as Array).duplicate(true)
	map = DungeonNodeMap.from_snapshot(data.get("map", {}))
	current_node = int(data.get("current_node", -1))
	visited = (data.get("visited", []) as Array).duplicate()
	nodes_cleared = int(data.get("nodes_cleared", 0))
	_food_opened = bool(data.get("food_opened", nodes_cleared > 0 or int(data.get("state", State.IDLE)) == State.IN_NODE))
	loot = (data.get("loot", {}) as Dictionary).duplicate()
	timer = float(data.get("timer", 0.0))
	boss_cleared = bool(data.get("boss_cleared", false))
	retreat_ratio = float(data.get("retreat_ratio", 0.4))
	auto_explore = bool(data.get("auto_explore", true))
	state = int(data.get("state", State.IDLE)) as State
	# 노드 진행 중에 저장된 경우(저장은 원정 중 막히지만 안전하게) 갈림길로 되돌린다.
	if state == State.IN_NODE:
		state = State.NODE_DONE
	battle = null
	changed.emit()


## 테스트용 초기화.
func reset() -> void:
	state = State.IDLE
	_food_opened = false
	party.clear()
	map = null
	current_node = -1
	visited.clear()
	loot.clear()
	battle = null
	draft = {"dungeon_id": "", "members": []}
	last_summary = {}
