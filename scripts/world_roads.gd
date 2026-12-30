extends Node

## 대륙의 길(2026-12-24): 어느 길목까지 이었는지, 길 잇는 일행, 나가 있는 상단. 지도와 숫자는 world_roads_data.gd.
## 일행: 떠날 때 짐을 모두 싣고, 해 지기 전에는 취소하면 전부 돌려받는다. 해가 지면 도적과 이벤트가 정해지고
## 아침마다 지나간 길목이 이어진다. 도적과의 싸움은 던전 전투 계산으로 끝까지 돌린다. 아무도 죽지 않는다.
## 운은 게임 씨앗, 여행 번호, 떠난 날로만 정해져서 같은 저장을 다시 불러와도 같은 일이 생긴다.
## 골드와 자재는 VillageResources의 거래 함수로만 오간다. SaveGame3D가 to_snapshot으로 저장한다.

signal changed

const Data := preload("res://scripts/world_roads_data.gd")
const Self := preload("res://scripts/world_roads.gd")
const Events := preload("res://scripts/road_events.gd")
const Herbs := preload("res://scripts/regional_herbs_data.gd")
const SHADELEAF_STOCK := PotionCraftService.STOCK_PREFIX + "shadeleaf_draught"
const GROUP := "world_roads"

var _linked := {Data.HOME: true}
## 나가 있는 상단 하나 {from, to, stake, payout, sent, back, risk}. 비어 있으면 마을에 있다.
## 해가 지면 risk가 robbed(도적을 만났는지)로 바뀐다. 둘 다 없는 예전 상단은 약속한 돈을 그대로 받는다.
var caravan := {}
## 길 잇는 일행 [{id, to, route 마을부터의 길목들, clock 길목마다 닿는 때(날), new 아직 안 이은 길목, cost, sent, nights, late,
## risk, foes, escorts, trip 해 질 때 붙는 여행 번호(0 = 아직 취소할 수 있음), hit 도적을 만나는 아침(떠난 날부터 센 날, 0 = 없음),
## ask_on 이벤트가 오는 아침, ask 지금 묻는 이벤트, tired, bag 돌아올 때 들어올 것, news 지난밤 소식}]
var parties: Array = []
var _serial := 0      # 일행 id
var _trips := 0       # 해가 져서 정말 떠난 일행 수
var _caravans := 0
var _herb_ready_day := {}
var _seen: Array = []   # 본 이벤트. 그 땅의 것을 다 보면 다시 나온다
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


func _day_now() -> bool:
	var time := get_node("/root/GameTime")
	return time.get_phase() == time.Phase.DAY


# ── 일행: 떠나기 전 ──────────────────────────────────────────

## to까지 길을 잇는 계획 {route, clock, new, cost, risk, foes, nights, lands}. 갈 수 없으면 {}.
## 이어진 길에서 가장 가까운 길로 가고, 지나는 새 길목을 모두 잇는다. 잠긴 이웃 나라는 지나지 않는다.
func plan(to: String, harvest := false, shade_segment := "") -> Dictionary:
	if not Data.SITES.has(to) or is_locked(to) or (is_linked(to) and not harvest):
		return {}
	if harvest and (to == Data.HOME or not Herbs.SITES.has(to)):
		return {}
	# 이은 길은 거의 무게가 없다: 새 길이 가장 짧은 쪽을 고르고, 같으면 덜 걷는 쪽.
	var legs: Array = Data.legs(Data.HOME, to, func(road, next):
		return INF if is_locked(next) else road.length * (0.001 if is_linked(road.a) and is_linked(road.b) else 1.0))
	if legs.is_empty():
		return {}
	var out := {"route": [Data.HOME], "clock": [0.0], "new": [], "cost": {}, "risk": 0.0, "lands": {}, "risk_segments": {}}
	var t := 0.0
	for leg in legs:
		var fresh := not (is_linked(leg.a) and is_linked(leg.b))
		t = _tidy(t + leg.road.length / (Data.NEW_PER_DAY if fresh else Data.LINKED_PER_DAY))
		out.route.append(leg.b)
		out.clock.append(t)
		var risk := Data.road_risk(leg.road, fresh)
		var land := Data.land(leg.road)
		out.risk += risk
		out.risk_segments[leg.b] = risk
		out.lands[land] = out.lands.get(land, 0.0) + risk
		if not is_linked(leg.b):
			out.new.append(leg.b)
			var cost := Data.cost(leg.b)
			for resource in cost:
				out.cost[resource] = out.cost.get(resource, 0) + cost[resource]
	if _first_trip():
		out.risk_segments.clear()
		out.risk = 0.0
	var base_risk := minf(out.risk, Data.RISK_MAX)
	var reduced_risk := minf(out.risk - float(out.risk_segments.get(shade_segment, 0.0)) * 0.25, Data.RISK_MAX)
	if _tidy(reduced_risk) < _tidy(base_risk):
		out.cost[SHADELEAF_STOCK] = 1
		out.shade_segment = shade_segment
		out.risk = reduced_risk
	out.risk = _tidy(minf(out.risk, Data.RISK_MAX))
	if harvest:
		out.cost["gold"] = int(out.cost.get("gold", 0)) + Herbs.SITES[to].fee
		out.harvest = Herbs.SITES[to].stock.duplicate()
	out.nights = ceili(t + minf(t / 2.0, 1.0))
	out.foes = Data.BANDIT_COUNTS.filter(func(row): return Data.home_distance(to) < row[0])[0][1]
	return out


## 처음 보내는 일행은 도적을 만나지 않는다.
func _first_trip() -> bool:
	return _trips == 0 and not parties.any(func(p): return p.trip == 0)


## 이 길목을 잇고 있는 일행. 없으면 {}.
func party_on(id: String) -> Dictionary:
	for p in parties:
		if id in p.new:
			return p
	return {}


func party(id: int) -> Dictionary:
	for p in parties:
		if p.id == id:
			return p
	return {}


## 현재 수확량과 예약·재생 상태를 함께 읽는다.
func harvest_status(site: String) -> Dictionary:
	if not Herbs.SITES.has(site):
		return {}
	var entry: Dictionary = Herbs.SITES[site]
	var ready := int(_herb_ready_day.get(site, _today()))
	var active := harvest_party_on(site)
	return {"stock": entry.stock.duplicate(), "ready": ready, "days": maxi(0, ready - _today()),
		"party": active.get("id", 0), "fee": entry.fee, "regrow": entry.regrow}


func harvest_party_on(site: String) -> Dictionary:
	for p in parties:
		if p.to == site and p.has("harvest"):
			return p
	return {}


## 못 보내는 이유("" = 보낼 수 있음).
func party_block(to: String, escorts: Array = [], harvest := false, shade_segment := "") -> String:
	if is_linked(to) and not harvest:
		return "이미 이어져 있습니다"
	if is_locked(to):
		return "이웃 나라와 휴전해야 지날 수 있습니다"
	if harvest:
		var status := harvest_status(to)
		if status.is_empty() or to == Data.HOME:
			return "채집 일행을 보낼 수 없는 곳입니다"
		if status.party != 0:
			return "이미 채집 일행이 예약했습니다"
		if status.days > 0:
			return "%d일차 아침에 다시 자랍니다" % status.ready
	var way := plan(to, harvest, shade_segment)
	if way.is_empty():
		return "갈 수 있는 길이 없습니다"
	if way.new.any(func(id): return not party_on(id).is_empty()):
		return "다른 일행이 그 길을 잇고 있습니다"
	if parties.size() >= Data.PARTY_MAX:
		return "일행이 모두 나가 있습니다"
	if not _day_now():
		return "일행은 낮에만 떠납니다"
	for i in escorts.size():
		var why := escort_block(escorts[i], escorts.slice(0, i))
		if why != "":
			return why
	return _short_of(way.cost)


func _short_of(cost: Dictionary) -> String:
	var short := PackedStringArray()
	for resource in cost:
		var missing: int = cost[resource] - _res().get_amount(resource)
		if missing > 0:
			short.append("%s %d" % [Events.NAMES.get(resource, "그늘잎 물약" if resource == SHADELEAF_STOCK else resource), missing])
	return "" if short.is_empty() else "%s 부족" % ", ".join(short)


func send_party(to: String, escorts: Array = [], harvest := false, shade_segment := "") -> bool:
	if party_block(to, escorts, harvest, shade_segment) != "":
		return false
	var p := plan(to, harvest, shade_segment)
	p.erase("lands")
	p.erase("risk_segments")
	p.merge({"id": _serial + 1, "to": to, "sent": _today(), "late": 0, "escorts": escorts.duplicate(), "trip": 0,
		"hit": 0, "ask_on": 0, "ask": "", "tired": 0, "bag": {}, "news": ""})
	var registered: Dictionary = _res().apply_transaction(p.cost, {}, "", func() -> bool:
		_serial = int(p.id)
		parties.append(p)
		return true)
	if not registered.ok:
		return false
	changed.emit()
	return true


## 떠난 날 해가 지기 전에만 되돌릴 수 있다.
func can_cancel(p: Dictionary) -> bool:
	return not p.is_empty() and p.trip == 0 and _day_now()


func cancel_party(id: int) -> bool:
	var p := party(id)
	if not can_cancel(p):
		return false
	var cancelled: Dictionary = _res().apply_transaction({}, p.cost, "", func() -> bool:
		parties.erase(p)
		return true)
	if not cancelled.ok:
		return false
	changed.emit()
	return true


func back_day(p: Dictionary) -> int:
	return p.sent + p.nights + p.late


func arrive_day(p: Dictionary, id: String) -> int:
	return p.sent + ceili(p.clock[p.route.find(id)]) + p.late


# ── 호위 ─────────────────────────────────────────────────────

func _merc(id: String) -> MercenaryData:
	return get_node("/root/MercenaryRoster").get_mercenary(id)


## 길 위에 있는 용병 {id: "road"}. DungeonExpedition.away_ids가 함께 돌려주어 밤 방어, 감시탑, 병상, 던전, 검 바꾸기에서 빠진다.
func away_ids() -> Dictionary:
	var out := {}
	for p in parties:
		for id in p.escorts:
			out[id] = "road"
	return out


## 일행의 호위 가운데 지금도 우리 용병인 사람.
func escorts_of(p: Dictionary) -> Array:
	return p.escorts.map(_merc).filter(func(m): return m != null and m.alive)


## 오늘 밤 마을에서 싸울 용병인지. 자리가 없어 쉬는 용병은 아니다.
func _fights(m: MercenaryData) -> bool:
	return m.defense_zone != MercenaryData.DefenseZone.NONE and SquadRoster3D.deploys(get_tree(), m.id)


func _fighters() -> Array:
	var gone: Dictionary = get_node("/root/DungeonPreparationManager").get_unavailable_member_ids().merged(WatchTower3D.garrisoned_ids(get_tree()))
	return get_node("/root/MercenaryRoster").get_alive().filter(func(m): return not gone.has(m.id) and _fights(m))


## chosen에 이 용병을 더할 수 없는 이유. 밤에 싸울 용병은 절반까지만 나간다. 쉬는 용병은 그 셈에서 뺀다.
func escort_block(id: String, chosen: Array = []) -> String:
	var why: String = get_node("/root/DungeonExpedition").merc_block_reason(id)
	if why != "":
		return why
	if id in chosen:
		return "이미 골랐습니다"
	if chosen.size() >= Data.ESCORT_MAX:
		return "호위는 %d명까지입니다" % Data.ESCORT_MAX
	var home := _fighters().map(func(m): return m.id)
	if id in home and chosen.filter(func(c): return c in home).size() + 1 > home.size() / 2:
		return "밤을 지킬 용병이 모자랍니다"
	return ""


## 이 호위가 빠지면 밤 공격력이 얼마나 줄어드는지(0~1). 용병 기술은 셈에 넣지 않은 어림이다.
func night_share(escorts: Array) -> float:
	var squads := get_tree().get_first_node_in_group("squad_roster_3d")
	var total := 0.0
	var lost := 0.0
	if squads != null:
		total += WallGarrison3D.SIZE * 10.0
		for s in squads.squads:
			total += int(s.soldiers) * float(squads.soldier_stats_for(s).attack_damage)
			if s.elite_id in escorts:
				lost += int(s.soldiers) * float(squads.leader_bonus(s).attack)
	for m in _fighters():
		total += m.attack_damage
		if m.id in escorts:
			lost += m.attack_damage
	return lost / maxf(1.0, total)


# ── 도적 ─────────────────────────────────────────────────────

## 던전 전투와 같은 계산을 화면 없이 끝까지 돌린다. {won, hp: {용병 id: 남은 체력}}
func _battle(mercs: Array, foes: int, battle_seed: int) -> Dictionary:
	if mercs.is_empty():
		return {"won": false, "hp": {}}
	var units := mercs.map(func(m): return {"merc_id": m.id, "name": m.display_name, "hp": MercCare3D.hp(m), "max_hp": m.max_hp,
		"dmg": m.attack_damage, "interval": m.attack_interval, "ranged": m.is_ranged(), "healer": m.merc_class == MercenaryData.MercClass.HEALER,
		"front": not m.is_ranged(), "potions": [], "runes": Runes3D.active(get_tree(), m), "skills": DungeonPanelBattle.skills_of(m)})
	var enemies := []
	for i in foes:
		enemies.append(Data.BANDIT)
	var battle := DungeonPanelBattle.new()
	battle.setup(units, enemies, battle_seed)
	battle.step(DungeonPanelBattle.MAX_TIME)
	var won := battle.result == DungeonPanelBattle.Result.VICTORY
	var hp := {}
	for u in battle.party:
		hp[u.merc_id] = int(u.hp) if won and u.alive else mini(MercCare3D.hp(_merc(u.merc_id)), ceili(u.max_hp * Data.DOWN_HP))
	return {"won": won, "hp": hp}


## 떠나기 전 예상 {sure: 늘 이김, never: 늘 짐, hp: 이겼을 때 남는 체력 비율}. 진짜 싸움의 씨앗은 쓰지 않는다.
func forecast(escorts: Array, foes: int) -> Dictionary:
	var mercs := escorts.map(_merc)
	var most := 0.0
	for m in mercs:
		most += m.max_hp
	var wins := 0
	var left := 0.0
	for turn in 3:
		var end := _battle(mercs, foes, turn)
		if end.won:
			wins += 1
			left += end.hp.values().reduce(func(sum, v): return sum + v, 0) / most
	return {"sure": wins == 3, "never": wins == 0, "hp": left / maxi(1, wins)}


## 해가 지면 취소할 수 없고, 이 여행에 생길 일이 정해진다.
func _commit() -> void:
	var rng := RandomNumberGenerator.new()
	for p in parties:
		if p.trip != 0:
			continue
		_trips += 1
		p.trip = _trips
		rng.seed = _seed_of(p, "way")
		var hit: bool = rng.randf() < p.risk
		var hit_on := rng.randi_range(1, p.nights)
		var ask := rng.randf() < Data.EVENT_CHANCE
		var ask_on := rng.randi_range(1, maxi(1, p.nights - 1))
		if hit and p.trip > 1:
			p.hit = hit_on
		if ask and p.nights >= 2 and p.hit != ask_on:   # 도적과 같은 아침이면 묻지 않는다
			p.ask_on = ask_on
	if caravan.has("risk"):
		_caravans += 1
		rng.seed = hash("%d:caravan:%d:%d" % [MercCandidates.game_seed, _caravans, caravan.sent])
		caravan["robbed"] = rng.randf() < caravan.risk
		caravan.erase("risk")


func _seed_of(p: Dictionary, what: String) -> int:
	return hash("%d:%s:%d:%d" % [MercCandidates.game_seed, what, p.trip, p.sent])


func _meet_bandits(p: Dictionary) -> void:
	var where := "바다" if Data.land(where_is(p, _today()).road) == "sea" else "길"
	var who := "해적" if where == "바다" else "도적"
	var end := _battle(escorts_of(p), p.foes, _seed_of(p, "fight"))
	p.hit = 0
	for id in end.hp:
		MercCare3D.set_hp(_merc(id), end.hp[id])
	if end.won:
		_res().add("gold", Data.WIN_GOLD)
		p.news = "%s에서 %s %d명을 쫓아내고 %d골드를 얻었습니다" % [where, who, p.foes, Data.WIN_GOLD]
	else:
		var toll := mini(int(p.cost.gold * Data.LOSE_GOLD), _res().get_amount("gold"))
		_res().spend("gold", toll)
		p.late += 1
		p.news = "%s에서 %s을 만나 하루 늦어지고 %d골드를 더 썼습니다" % [where, who, toll]
	_tell("%s 일행: %s" % [_name_of(p.to), p.news], not end.won)


# ── 이벤트 ───────────────────────────────────────────────────

## 지금 묻고 있는 일행들.
func asking() -> Array:
	return parties.filter(func(p): return p.ask != "")


func _ask(p: Dictionary) -> void:
	var pool: Array = Events.pool(Data.land(where_is(p, _today()).road))
	if pool.all(func(id): return id in _seen):
		_seen = _seen.filter(func(id): return not id in pool)
	pool = pool.filter(func(id): return not id in _seen)
	var rng := RandomNumberGenerator.new()
	rng.seed = _seed_of(p, "ask")
	p.ask = pool[rng.randi() % pool.size()]
	p.ask_on = 0
	_seen.append(p.ask)
	_tell("%s 일행이 묻습니다: %s. 지도(M)의 대륙에서 고를 수 있습니다" % [_name_of(p.to), Events.LIST[p.ask].name], false)


## 이 선택지를 고를 수 없는 이유("" = 고를 수 있음).
func choice_block(p: Dictionary, choice: Dictionary) -> String:
	if not _day_now():
		return "낮에만 고를 수 있습니다"
	var need: String = choice.get("need", "")
	var kinds := {"swordsman": MercenaryData.MercClass.SWORDSMAN, "mage": MercenaryData.MercClass.MAGE}
	if need != "" and not escorts_of(p).any(func(m): return need == "any" or m.merc_class == kinds[need]):
		return "%s가 있어야 합니다" % Events.NEED_KO[need]
	return _short_of(choice.get("give", {}))


## index 번째 선택지를 고른다. -1은 그냥 지나가기.
func choose(id: int, index: int) -> bool:
	var p := party(id)
	if p.is_empty() or p.ask == "" or not _day_now():
		return false
	if index >= 0:
		var choice: Dictionary = Events.LIST[p.ask].choices[index]
		if choice_block(p, choice) != "" or not _res().apply_transaction(choice.get("give", {}), {}).ok:
			return false
		for thing in choice.get("get", {}):
			p.bag[thing] = p.bag.get(thing, 0) + choice.get[thing]
		p.late += choice.get("late", 0)
		p.tired += choice.get("tired", 0)
	p.ask = ""
	_walk(p)   # 하루 일찍 돌아오면 오늘 도착할 수도 있다
	changed.emit()
	return true


# ── 일행: 길 위 ──────────────────────────────────────────────

## 닿은 길목을 잇고, 돌아올 날이면 돌아온다.
func _walk(p: Dictionary) -> void:
	if not parties.has(p):
		return
	var opened: Array = p.new.filter(func(id): return _today() >= arrive_day(p, id))
	for id in opened:
		_linked[id] = true
		p.new.erase(id)
	var line := "" if opened.is_empty() else "길목 %d곳이 이어졌습니다" % opened.size()
	if _today() < back_day(p):
		if line != "":
			_tell("%s 일행: %s" % [_name_of(p.to), line], false)
		return
	var delivery: Dictionary = p.bag.duplicate()
	var herbs: Dictionary = p.get("harvest", {})
	for resource in herbs:
		delivery[resource] = int(delivery.get(resource, 0)) + int(herbs[resource])
	var arrived: Dictionary = _res().apply_transaction({}, delivery, "", _register_return.bind(p))
	if not arrived.ok:
		p.waiting_for_storage = true
		return
	var tired: int = p.tired + (1 if _today() - p.sent >= Data.TIRED_NIGHTS else 0)
	if tired > 0:
		for m in escorts_of(p):
			m.set_meta(MercCare3D.FATIGUE, MercCare3D.fatigue(m) - Data.TIRED * tired)
	var parts := ["%s 일행이 돌아왔습니다" % _name_of(p.to), line,
		"" if p.bag.is_empty() else "가져온 것: " + Events.goods(p.bag),
		"" if herbs.is_empty() else "채집 입고: " + Herbs.describe(herbs)]
	_tell(". ".join(parts.filter(func(s): return s != "")), false)


func _register_return(p: Dictionary) -> bool:
	if p.has("harvest"):
		_herb_ready_day[p.to] = _today() + int(Herbs.SITES[p.to].regrow)
	parties.erase(p)
	return true


## day에 일행이 있는 자리 {road, a, b, part: a에서 b로 간 비율}. 떠난 날은 길에 막 들어선 자리다.
func where_is(p: Dictionary, day: int) -> Dictionary:
	var out: float = p.clock[-1]
	var t := maxf(day - p.sent - p.late, 0.12 * out)
	if t > out:   # 돌아오는 길: 가는 시간의 절반, 하루를 넘지 않는다
		t = maxf(out * (1.0 - (t - out) / minf(out / 2.0, 1.0)), 0.05 * out)
	for i in range(1, p.clock.size()):
		if t <= p.clock[i] or i == p.clock.size() - 1:
			return {"road": Data.road_between(p.route[i - 1], p.route[i]), "a": p.route[i - 1], "b": p.route[i],
				"part": clampf(inverse_lerp(p.clock[i - 1], p.clock[i], t), 0.0, 1.0)}
	return {}


func _name_of(id: String) -> String:
	return Data.SITES[id][0]


func _tell(text: String, bad: bool) -> void:
	var hud := get_tree().get_first_node_in_group("command_hud_3d")
	if hud != null:
		hud._event(text, bad)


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


## 보내기 전에 보여 주는 약속 {days, back, payout, risk, robbed: 도적을 만났을 때 받는 돈}. 갈 수 없으면 {}.
func quote(from: String, to: String, stake: int) -> Dictionary:
	for m in markets(from):
		if m.to == to:
			var risk := 0.0
			for leg in Data.legs(from, to, func(road, next): return road.length if is_linked(next) else INF):
				risk += Data.road_risk(leg.road, false)
			return {"days": m.days, "back": _today() + m.days, "payout": stake + int(stake * m.rate), "risk": _tidy(minf(risk, Data.RISK_MAX)), "robbed": int(stake * Data.CARAVAN_KEEP)}
	return {}


func send_block(from: String, to: String, stake: int) -> String:
	if not caravan.is_empty():
		return "상단이 이미 나가 있습니다"
	if quote(from, to, stake).is_empty():
		return "길이 이어진 도시만 갈 수 있습니다"
	if not _day_now():
		return "상단은 낮에만 떠납니다"
	if not stake in Data.STAKES:
		return "맡길 수 없는 금액입니다"
	return "" if _res().get_amount("gold") >= stake else "골드 %d 부족" % (stake - _res().get_amount("gold"))


func send(from: String, to: String, stake: int) -> bool:
	if send_block(from, to, stake) != "" or not _res().apply_transaction({"gold": stake}, {}).ok:
		return false
	var deal := quote(from, to, stake)
	caravan = {"from": from, "to": to, "stake": stake, "payout": deal.payout, "sent": _today(), "back": deal.back, "risk": deal.risk}
	changed.emit()
	return true


## 해 질 때 일행이 정말 떠나고, 아침마다 길을 잇고 소식이 온다. 자동 저장은 이 신호가 끝난 뒤라 모두 함께 바뀐 상태로 남는다.
func _on_phase_changed(phase: int, day: int) -> void:
	_commit()
	if phase != get_node("/root/GameTime").Phase.DAY:
		for p in asking():
			p.ask = ""   # 답하지 않으면 그냥 지나간다
		changed.emit()
		return
	for p in parties.duplicate():
		p.news = ""
		if p.hit > 0 and day >= p.sent + p.hit:
			_meet_bandits(p)
		_walk(p)
		if p.ask_on > 0 and day >= p.sent + p.ask_on and party(p.id) == p:
			_ask(p)
	_caravan_back(day)
	changed.emit()


func _caravan_back(day: int) -> void:
	if caravan.is_empty() or day < int(caravan.back):
		return
	var robbed: bool = caravan.get("robbed", false)
	var gold := int(caravan.stake * Data.CARAVAN_KEEP) if robbed else int(caravan.payout)
	if not _res().apply_transaction({}, {"gold": gold}).ok:
		return   # 넣지 못하면 다음 날 아침에 다시 온다
	_tell("상단이 도적을 만나 %d골드만 가지고 돌아왔습니다" % gold if robbed else "상단이 돌아왔습니다. %d골드를 받았습니다" % gold, robbed)
	caravan = {}


func _today() -> int:
	return get_node("/root/GameTime").get_day_number()


# ── 저장 ─────────────────────────────────────────────────────

## 저장 파일에 글자로 적었다 읽어도 똑같은 값. 불러온 뒤 하루가 달라지지 않게 한다.
static func _tidy(value: float) -> float:
	return String.num(value, 4).to_float()


func to_snapshot() -> Dictionary:
	return {"linked": _linked.keys(), "caravan": caravan.duplicate(), "neighbor_open": neighbor_open, "parties": parties.duplicate(true),
		"serial": _serial, "trips": _trips, "caravans": _caravans, "seen": _seen.duplicate(), "herb_ready_day": _herb_ready_day.duplicate()}


## 예전 저장({})은 이은 길도 나간 상단과 일행도 없고 이웃 나라가 잠긴 것으로 읽는다. 지금 지도에 없는 길목은 버린다.
func from_snapshot(data: Dictionary) -> void:
	_linked = {Data.HOME: true}
	for id in data.get("linked", []):
		if Data.SITES.has(id):
			_linked[id] = true
	caravan = (data.get("caravan", {}) as Dictionary).duplicate()
	parties = data.get("parties", []).filter(func(p): return p.route.all(func(id): return Data.SITES.has(id)) and (not p.has("harvest") or Herbs.SITES.has(p.to))).map(func(p): return p.duplicate(true))
	_herb_ready_day = {}
	for id in data.get("herb_ready_day", {}):
		if Herbs.SITES.has(id) and id != Data.HOME:
			_herb_ready_day[id] = int(data.herb_ready_day[id])
	_serial = data.get("serial", 0)
	_trips = data.get("trips", 0)
	_caravans = data.get("caravans", 0)
	_seen = data.get("seen", []).filter(func(id): return Events.LIST.has(id))
	neighbor_open = data.get("neighbor_open", false)   # changed도 함께 나간다
