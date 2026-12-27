extends SceneTree

## 길 위의 일행(2026-12-24): 보내기와 짐, 취소, 두 팀, 도적, 호위, 이벤트, 저장·불러오기(운이 바뀌지 않는지), 예전 저장, 밤 편성, 지도 쪽지.

const Data := preload("res://scripts/world_roads_data.gd")
const Roads := preload("res://scripts/world_roads.gd")
const Events := preload("res://scripts/road_events.gd")
const SLOT := "test_road_parties"
const TO_CAPITAL := ["old_beacon", "river_store", "fork_inn", "wind_gate", "laden", "capital"]
const GOODS := ["wood", "stone", "gold", "crop", "herb", "mooncap", "arcane_dust"]

var checks := 0
var failures := 0
var time: Node
var res: Node
var roads: Node
var roster: Node
var service: Node


func _initialize() -> void:
	call_deferred("_run")


func _check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
	print(("PASS: " if ok else "FAIL: ") + message)


func _boot() -> Node:
	var main: Node = load("res://scenes/main_3d.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	for i in 30:
		await process_frame
	while get_first_node_in_group("save_game_3d") == null or not get_first_node_in_group("save_game_3d").is_ready():
		await process_frame
	service = get_first_node_in_group("save_game_3d")
	roads = Roads.service(self)
	return main


func _stock(amount: int) -> void:
	for id in GOODS:
		res.spend(id, res.get_amount(id))
		res.add(id, amount)


func _have() -> Dictionary:
	var out := {}
	for id in GOODS:
		out[id] = res.get_amount(id)
	return out


## 길의 규칙만 넘긴다(밤 전투는 _check_night에서 실제로 돌린다).
func _dusk() -> void:
	time._phase = time.Phase.NIGHT
	roads._on_phase_changed(time.Phase.NIGHT, time.get_day_number())


func _dawn() -> void:
	time._phase = time.Phase.DAY
	time._day_number += 1
	roads._on_phase_changed(time.Phase.DAY, time.get_day_number())


func _pass_day() -> void:
	_dusk()
	_dawn()


func _fresh(linked: Array = [], trips := 1) -> void:
	time._phase = time.Phase.DAY
	roads.from_snapshot({"linked": linked, "trips": trips})
	_stock(1000)
	for m in roster.get_mercenaries().duplicate():
		roster.remove_mercenary(m)


func _hire(id: String, grade := "common", kind := MercenaryData.MercClass.SWORDSMAN) -> MercenaryData:
	var stats: Array = {"weak": [30, 1], "common": [100, 10], "legendary": [900, 60]}[grade]
	var m := MercenaryData.new(id, id, kind)
	m.max_hp = stats[0]
	m.attack_damage = stats[1]
	m.set_defense_zone(MercenaryData.DefenseZone.WEST)
	roster.add_mercenary(m)
	return m


## 이 여행에서 도적·이벤트가 바라는 대로 되는 게임 씨앗을 찾아 정한다.
func _seed_for(want: Callable) -> bool:
	var before: Dictionary = roads.to_snapshot()
	for s in range(1, 4000):
		MercCandidates.game_seed = s
		roads._commit()
		var good: bool = want.call(roads.parties[-1])
		roads.from_snapshot(before)
		if good:
			return true
	return false


func _check_plan() -> void:
	_fresh()
	var way: Dictionary = roads.plan("capital")
	_check(way.route == ["home"] + TO_CAPITAL and way.new == TO_CAPITAL, "the way to the capital passes and links six places")
	_check(way.cost == {"wood": 435, "stone": 220, "gold": 140} and way.nights == 2 and way.foes == 3 and absf(way.risk - 0.216) < 0.002, "to the capital: %s, %d nights, %d bandits at %.1f%%" % [way.cost, way.nights, way.foes, way.risk * 100])
	var near: Dictionary = roads.plan("old_beacon")
	_check(near.nights == 1 and near.cost == {"wood": 30, "stone": 15, "gold": 10} and near.foes == 2 and near.risk < 0.02, "the nearest place takes one night")
	_fresh(TO_CAPITAL)
	var far: Dictionary = roads.plan("orpe")
	_check(far.new == ["oak_fort", "bernha", "orpe"] and far.nights == 4 and is_equal_approx(far.risk, 0.4), "the east end takes four nights and the risk stops at 40%")
	_fresh()
	_check(["red_gate", "harben", "gull_port", "tern_isle"].all(func(id): return roads.plan(id).is_empty() and roads.party_block(id).contains("휴전")), "the locked country cannot be chosen")
	_check(Data.SITES.keys().all(func(id): return id in Data.NEIGHBOR or id == "home" or not roads.plan(id).is_empty() and not roads.plan(id).route.any(func(x): return x in Data.NEIGHBOR)), "every other place can be reached and no way crosses the locked country")
	_check(Data.LANDS.values().all(func(ids): return ids.all(func(id): return Data.SITES.has(id))), "the land lists name real places")


func _check_send_and_cancel() -> void:
	_fresh()
	var before := _have()
	time._phase = time.Phase.NIGHT
	_check(not roads.send_party("capital") and _have() == before, "parties do not leave at night")
	time._phase = time.Phase.DAY
	_check(roads.send_party("capital") and res.get_amount("wood") == 565 and res.get_amount("stone") == 780 and res.get_amount("gold") == 860, "the whole load is taken once")
	_check(not roads.is_linked("old_beacon"), "nothing is linked before the party gets there")
	# 같은 길목을 두 팀이 함께 잇지 않는다
	var paid := _have()
	_check(roads.party_block("capital").contains("다른 일행") and roads.party_block("herb_pass").contains("다른 일행") and not roads.send_party("herb_pass") and _have() == paid, "a second party cannot use or pay for a road the first one is linking")
	_check(roads.send_party("west_shore") and roads.party_block("north_village") != "" and roads.parties.size() == 2, "another road can be linked at the same time")
	_check(roads.send_party("west_shore") == false, "the same place cannot be ordered twice")
	var first: int = roads.parties[0].id
	var second: int = roads.parties[1].id
	_check(roads.cancel_party(first) and roads.cancel_party(second) and _have() == before and roads.parties.is_empty(), "calling both off before dusk gives everything back")
	_check(not roads.cancel_party(first) and _have() == before, "a party cannot be called off twice")
	# 취소 → 저장 → 불러오기로도 두 번 받지 못한다
	roads.send_party("capital")
	_check(service.save_slot(SLOT), "saved on the day the party leaves")
	_check(roads.cancel_party(roads.parties[0].id) and service.load_slot_now(SLOT) and res.get_amount("wood") == 565 and roads.parties.size() == 1, "loading after calling off brings back the party, not the goods")
	_check(roads.cancel_party(roads.parties[0].id) and _have() == before, "and it can still be called off once")
	roads.send_party("capital")
	_dusk()
	_check(not roads.can_cancel(roads.parties[0]) and not roads.cancel_party(roads.parties[0].id), "after dusk it cannot be called off")
	_dawn()
	_check(not roads.cancel_party(roads.parties[0].id), "nor the next morning")
	roads.from_snapshot({"linked": ["west_shore"], "trips": 1})
	_check(roads.send_party("old_beacon") and roads.send_party("watch_cape") == false and roads.parties.size() == 1, "a road through a place being linked waits")


func _check_way() -> void:
	_fresh([], 0)
	_stock(1000)
	_check(roads.plan("capital").risk == 0.0, "the first party ever is safe")
	roads.send_party("capital")
	_check(roads.plan("west_shore").risk > 0.0, "the second party is not")
	MercCandidates.game_seed = 5
	_dusk()
	_check(roads.parties[0].hit == 0, "no bandits on the first trip")
	roads.parties[0].ask_on = 0
	var before := _have()
	_dawn()
	_check(TO_CAPITAL.slice(0, 5).all(roads.is_linked) and not roads.is_linked("capital"), "five places are linked the next morning")
	_check(roads.party_on("capital").to == "capital" and roads.where_is(roads.parties[0], time.get_day_number()).b == "capital", "the party is on the last road")
	_pass_day()
	_check(roads.is_linked("capital") and roads.parties.is_empty() and _have() == before, "the capital follows on the second morning, the party is home, nothing more was paid")
	# 씨앗을 바꿔도 첫 일행은 안전하다
	var safe := true
	for s in 200:
		_fresh([], 0)
		roads.send_party("old_beacon")
		MercCandidates.game_seed = s
		roads._commit()
		safe = safe and roads.parties[0].hit == 0
	_check(safe, "the first trip is safe in 200 games")


func _check_bandits() -> void:
	# 진 경우
	_fresh()
	var weak := _hire("weak_one", "weak")
	_hire("stays")
	_check(roads.send_party("capital", ["weak_one"]), "a party leaves with an escort")
	_check(_seed_for(func(p): return p.hit == 1 and p.ask_on == 0), "found a trip that meets bandits on the first night")
	var ledger: int = root.get_node("DeathLedger").get_all_records().size()
	var before := _have()
	_pass_day()
	var p: Dictionary = roads.parties[0]
	_check(res.get_amount("gold") == before.gold - 70 and res.get_amount("wood") == before.wood and res.get_amount("stone") == before.stone, "losing costs half the load's gold and no goods")
	_check(p.late == 1 and not roads.is_linked("old_beacon") and p.news != "", "and a day")
	_check(weak.alive and MercCare3D.hp(weak) == 6 and root.get_node("DeathLedger").get_all_records().size() == ledger, "the beaten escort lives with a fifth of the health and no death is recorded")
	_pass_day()
	_check(TO_CAPITAL.slice(0, 5).all(roads.is_linked), "the road still gets linked, a day late")
	_pass_day()
	_check(roads.is_linked("capital") and roads.parties.is_empty(), "and so does the last place")
	_check(is_equal_approx(MercCare3D.fatigue(weak), 0.9), "three nights out make the escort tired")
	# 골드가 없어도 0 아래로 가지 않는다
	_fresh()
	roads.send_party("capital")
	_seed_for(func(q): return q.hit == 1)
	res.spend("gold", res.get_amount("gold") - 20)
	_pass_day()
	_check(res.get_amount("gold") == 0 and roads.parties[0].late == 1, "a poor village only loses what it has")
	# 이긴 경우
	_fresh()
	var strong := _hire("strong_one", "legendary")
	_hire("stays")
	var guess: Dictionary = roads.forecast(["strong_one"], 3)
	_check(guess.sure and guess.hp > 0.5, "the forecast says a strong escort wins")
	roads.send_party("capital", ["strong_one"])
	_seed_for(func(q): return q.hit == 1 and q.ask_on == 0)
	before = _have()
	_pass_day()
	_check(res.get_amount("gold") == before.gold + 15 and roads.parties[0].late == 0 and roads.is_linked("laden") and strong.alive and MercCare3D.hp(strong) > 450, "winning keeps the load, the day and earns 15 gold")
	# 상단
	_fresh(["old_beacon", "river_store", "old_observatory", "clam_bay"])
	_stock(1000)
	var met := 0
	var honest := true
	for s in range(1, 400):
		roads.caravan = {}
		roads.send("home", "clam_bay", 300)
		var payout: int = roads.caravan.payout
		MercCandidates.game_seed = s
		roads._commit()
		var robbed: bool = roads.caravan.robbed
		met += int(robbed)
		var gold: int = res.get_amount("gold")
		roads._caravan_back(int(roads.caravan.back))
		honest = honest and res.get_amount("gold") == gold + (270 if robbed else payout) and roads.caravan.is_empty()
	_check(honest and met > 8 and met < 45, "a robbed caravan brings back 270 of 300, others the promise (%d of 399 robbed, 6.2%% told)" % met)
	var worst := INF
	_fresh(Data.SITES.keys().filter(func(id): return not id in Data.NEIGHBOR))
	for from in Data.SPECIALTY:
		if not from in Data.NEIGHBOR:
			for m in roads.markets(from):
				var deal: Dictionary = roads.quote(from, m.to, 300)
				worst = minf(worst, (1.0 - deal.risk) * deal.payout + deal.risk * deal.robbed - 300)
	_check(worst > 0.0, "on average every caravan earns, the worst %.1f gold" % worst)


func _check_escorts() -> void:
	_fresh()
	var a := _hire("esc_a", "common")
	_hire("esc_b")
	_check(roads.escort_block("esc_a") == "" and roads.escort_block("esc_b", ["esc_a"]).contains("밤"), "with two fighters only one may leave")
	_check(not roads.send_party("capital", ["esc_a", "esc_b"]) and not roads.send_party("capital", ["nobody"]) and not roads.send_party("capital", ["esc_a", "esc_a"]), "too many, unknown or doubled escorts are refused")
	_hire("esc_c")
	_hire("esc_d")
	_check(roads.send_party("capital", ["esc_a", "esc_b"]) and roads.parties[0].escorts.size() == 2, "with four fighters two may leave")
	_check(roads.escort_block("esc_c") == "" and roads.escort_block("esc_a").contains("원정"), "someone on the road cannot be sent again")
	var expedition := root.get_node("DungeonExpedition")
	var care := root.get_node("VillageCare")
	MercCare3D.set_hp(a, 50)
	_check(expedition.merc_block_reason("esc_a") != "" and not expedition.idle_mercenaries().has(a) and care._away("esc_a") and root.get_node("DungeonPreparationManager").get_unavailable_member_ids().has("esc_a"), "dungeon, infirmary and night lists all know the escort is away")
	_check(MercSwords3D.busy_block(a) != "", "the sword of someone away cannot be swapped")
	# 병상·목욕·부상
	_fresh()
	var hurt := _hire("esc_a")
	_hire("esc_b")
	hurt.set_meta(MercCare3D.IN_BED, true)
	_check(roads.escort_block("esc_a").contains("치료소"), "someone in the infirmary cannot escort")
	hurt.remove_meta(MercCare3D.IN_BED)
	# 떠난 뒤 해고
	roads.send_party("capital", ["esc_a"])
	roster.remove_mercenary(hurt)
	_seed_for(func(p): return p.hit == 1)
	_pass_day()
	_check(roads.parties[0].late == 1 and roads.escorts_of(roads.parties[0]).is_empty(), "if the escort leaves the village, the party goes on alone")
	for i in 3:
		_pass_day()
	_check(roads.parties.is_empty() and roads.is_linked("capital"), "and still finishes")
	# 떠난 뒤 부대장으로 넣기
	_fresh()
	var leader := _hire("esc_a", "legendary")
	_hire("esc_b")
	var squads: Node = get_first_node_in_group("squad_roster_3d")
	roads.send_party("capital", ["esc_a"])
	squads.muster()
	_check(not squads.squads.is_empty() and squads.assign_elite(squads.squads[0].id, "esc_a") and squads.leader_bonus(squads.squads[0]).attack == 0, "a leader on the road gives the squad nothing")
	roads.cancel_party(roads.parties[0].id)
	_check(squads.leader_bonus(squads.squads[0]).attack > 0, "at home the bonus is back")
	squads.clear_elite(squads.squads[0].id)
	_check(leader.alive and roads.night_share(["esc_a"]) > roads.night_share(["esc_b"]) and roads.night_share([]) == 0.0, "a stronger escort weakens the night more")


func _check_events() -> void:
	for id in Events.LIST:
		var event: Dictionary = Events.LIST[id]
		var known: bool = event.land.all(func(land): return Data.RISK_PER_100.has(land)) and event.choices.any(func(c): return not c.has("need"))
		for choice in event.choices:
			known = known and Events.result_line(choice) != "" and choice.get("need", "any") in Events.NEED_KO
			for goods in [choice.get("give", {}), choice.get("get", {})]:
				known = known and goods.keys().all(func(thing): return thing in GOODS)
		_check(known, "event %s is complete and can be answered without an escort" % id)
	_check(Events.LIST.size() == 10 and Data.RISK_PER_100.keys().all(func(land): return Events.pool(land).size() >= 3), "ten events, at least three for every land")
	# 하룻밤 여행에는 없고, 이틀 밤이면 절반쯤
	_stock(1000)
	var asked := 0
	var short_asked := 0
	var clash := false
	for s in 300:
		_fresh()
		MercCandidates.game_seed = s
		roads.send_party("capital")
		roads.send_party("west_shore")
		roads._commit()
		asked += int(roads.parties[0].ask_on > 0)
		short_asked += int(roads.parties[1].ask_on > 0)
		clash = clash or roads.parties[0].ask_on > 0 and roads.parties[0].ask_on == roads.parties[0].hit
		for p in roads.parties:
			res.apply_transaction({}, p.cost)
	_check(short_asked == 0 and not clash and asked > 90 and asked < 170, "events only on longer trips and never with bandits (%d of 300)" % asked)
	# 답하지 않으면 그냥 지나간다
	_fresh()
	roads.send_party("capital")
	_seed_for(func(p): return p.hit == 0 and p.ask_on == 1)
	_pass_day()
	var p: Dictionary = roads.parties[0]
	_check(p.ask != "" and roads.asking() == [p], "an event asks in the morning (%s)" % p.ask)
	var before := _have()
	_dusk()
	_check(p.ask == "" and roads.asking().is_empty() and _have() == before, "at dusk it closes by itself without a cost")
	_check(not roads.choose(p.id, 0), "it cannot be answered at night")
	_dawn()
	_check(roads.parties.is_empty() and _have() == before, "the party comes home as planned")
	# 모든 선택지를 골라 본다
	for id in Events.LIST:
		for i in Events.LIST[id].choices.size():
			_try_choice(id, i)
	# 낼 것이 없으면 못 고른다
	_fresh()
	roads.send_party("capital")
	_pass_day()
	roads.parties[0].ask = "bridge"
	res.spend("wood", res.get_amount("wood"))
	_check(not roads.choose(roads.parties[0].id, 0) and roads.parties[0].ask == "bridge" and roads.choice_block(roads.parties[0], Events.LIST.bridge.choices[0]).contains("목재"), "a choice the village cannot pay is refused")
	_check(roads.choose(roads.parties[0].id, -1) and roads.parties[0].ask == "" and not roads.choose(roads.parties[0].id, 0), "passing by closes it for good")
	# 본 이벤트는 그 땅의 것을 다 보기 전에는 다시 나오지 않는다
	_fresh()
	var seen := []
	for turn in Events.pool("mountain").size():
		roads.parties = [{"id": 1, "to": "capital", "route": ["home"] + TO_CAPITAL, "clock": [0.0, 0.1, 0.3, 0.4, 0.6, 0.9, 1.2], "new": ["capital"], "sent": time.get_day_number() - 1, "late": 0, "nights": 2, "trip": turn, "ask": "", "ask_on": 1, "escorts": []}]
		roads._ask(roads.parties[0])
		seen.append(roads.parties[0].ask)
	_check(seen.size() == 3 and seen.all(func(id): return seen.count(id) == 1), "events do not repeat before all of that land were seen (%s)" % ", ".join(seen))
	roads.parties = []


func _try_choice(id: String, index: int) -> void:
	_fresh()
	var kinds := {"swordsman": MercenaryData.MercClass.SWORDSMAN, "mage": MercenaryData.MercClass.MAGE, "any": MercenaryData.MercClass.ARCHER}
	var choice: Dictionary = Events.LIST[id].choices[index]
	var escort := _hire("esc_a", "common", kinds.get(choice.get("need", "any")))
	_hire("esc_b")
	MercCandidates.game_seed = 5
	roads.send_party("capital", ["esc_a"])
	roads._commit()
	roads.parties[0].hit = 0
	roads.parties[0].ask_on = 0
	_pass_day()
	var p: Dictionary = roads.parties[0]
	p.ask = id
	var want := _have()
	for thing in choice.get("give", {}):
		want[thing] -= choice.give[thing]
	if choice.has("need"):
		var kept: Array = p.escorts
		p.escorts = []
		_check(not roads.choose(p.id, index), "%s %d needs its escort" % [id, index])
		p.escorts = kept
	var ok: bool = roads.choose(p.id, index) and (choice.get("late", 0) < 0 or _have() == want)
	var nights := 0
	for thing in choice.get("get", {}):
		want[thing] += choice.get[thing]
	while not roads.parties.is_empty() and nights < 5:
		nights += 1
		_pass_day()
	var tired: float = 1.0 - Data.TIRED * (choice.get("tired", 0) + (1 if nights + 1 >= Data.TIRED_NIGHTS else 0))
	_check(ok and nights == 1 + choice.get("late", 0) and _have() == want and roads.is_linked("capital") and is_equal_approx(MercCare3D.fatigue(escort), tired), "%s %d gives what it promised (%s)" % [id, index, Events.result_line(choice)])


## 저장을 다시 불러와도 같은 일이 생기고, 얻는 것은 한 번만 들어온다.
func _check_saves() -> void:
	_fresh(["old_beacon", "river_store", "old_observatory", "clam_bay"])
	_stock(2000)
	var a := _hire("esc_a")
	_hire("esc_b")
	roads.send_party("capital", ["esc_a"])
	roads.send_party("sarhan")
	roads.send("home", "clam_bay", 300)
	_seed_for(func(p): return p.hit > 0 and p.ask_on > 0)   # 사르한 일행이 도적과 이벤트를 모두 만난다
	var day: int = time.get_day_number()
	_check(service.save_slot(SLOT), "saved before dusk with two parties and a caravan out")
	var ends := []
	for turn in 2:
		if turn == 1:
			_check(service.load_slot_now(SLOT) and roads.parties.size() == 2 and time.get_day_number() == day, "loaded, both parties are still waiting for dusk")
		var log := []
		for i in 7:
			_pass_day()
			log.append([_have(), roads.parties.map(func(p): return [p.id, p.ask, p.late, p.news, p.hit]), roads._linked.keys(), roads.caravan.duplicate(), MercCare3D.hp(roster.get_mercenary("esc_a"))])
			if i == 1:   # 길 위에서도 저장했다가 이어 간다
				_check(service.save_slot(SLOT + "_b"), "saved with parties on the road")
				var kept: Dictionary = roads.to_snapshot()
				roads.from_snapshot({})
				_check(service.load_slot_now(SLOT + "_b") and roads.to_snapshot() == kept, "loading gives back the same state")
		ends.append(log)
	_check(ends[0] == ends[1], "the same save always leads to the same bandits, events and gold")
	_check(roads.parties.is_empty() and roads.caravan.is_empty() and roads.is_linked("sarhan") and roads.is_linked("capital") and a != null, "everyone is home at the end")
	# 예전 저장: 일행 칸이 없고 상단이 나가 있다
	var old_save: Dictionary = SaveGame3D.read_slot(SLOT)
	var out := {"from": "home", "to": "clam_bay", "stake": 300, "payout": 411, "sent": day, "back": day + 2}
	old_save["world_roads"] = {"linked": ["home", "old_beacon", "river_store", "old_observatory", "clam_bay", "red_gate"], "caravan": out.duplicate(), "neighbor_open": false}
	var paid_all := true
	for s in range(1, 60):
		MercCandidates.game_seed = s
		roads.from_snapshot(old_save["world_roads"])
		var gold: int = res.get_amount("gold")
		time._day_number = day
		_pass_day()
		_pass_day()
		paid_all = paid_all and res.get_amount("gold") == gold + 411 and roads.caravan.is_empty()
	_check(paid_all, "a caravan from an older save is never robbed")
	service.apply(old_save)
	_check(roads.parties.is_empty() and roads.caravan == out and roads.is_linked("red_gate") and roads.is_locked("harben") and roads.plan("capital").risk == 0.0, "an older save keeps its roads, caravan and lock, and its first party is safe")


## 실제 낮과 밤을 넘겨 호위가 밤 편성에서 빠졌다가 돌아온 날 밤에 다시 나오는지 본다.
func _check_night() -> void:
	_fresh()
	var a := _hire("esc_a", "legendary")
	_hire("esc_b", "legendary")
	MercCandidates.game_seed = 5
	roads.send_party("old_beacon", ["esc_a"])
	var world := get_first_node_in_group("mercenary_roster_3d")
	_check(world.get_mercenary("esc_a") != null, "the night roster knows both")
	var hud: Node = get_first_node_in_group("command_hud_3d")
	var said: int = hud.event_items.filter(func(e): return e.text.contains("일행")).size()
	time.advance(time.get_phase_duration() - time.get_phase_elapsed() + 0.1)
	await process_frame
	_check(time.get_phase() == time.Phase.NIGHT and world.get_actor("esc_a") == null and world.get_actor("esc_b") != null, "at night the escort is not in the village and the other fights")
	_check(hud.event_items.filter(func(e): return e.text.contains("일행")).size() == said, "nothing about the road is announced at night")
	for enemy in get_first_node_in_group("first_encounter_spawner_3d").get_enemies():
		enemy.queue_free()
	await process_frame
	time.advance(time.get_phase_duration() - time.get_phase_elapsed() + 0.1)
	await process_frame
	_check(time.get_phase() == time.Phase.DAY and roads.is_linked("old_beacon") and roads.parties.is_empty(), "the next real morning links the place")
	_check(hud.event_items.any(func(e): return e.text.contains("일행이 돌아왔습니다")), "and the return is announced")
	await process_frame
	time.advance(time.get_phase_duration() - time.get_phase_elapsed() + 0.1)
	await process_frame
	_check(world.get_actor("esc_a") != null and a.alive, "the next night the escort fights again")
	for enemy in get_first_node_in_group("first_encounter_spawner_3d").get_enemies():
		enemy.queue_free()
	await process_frame
	time.advance(time.get_phase_duration() - time.get_phase_elapsed() + 0.1)
	await process_frame


func _check_map(main: Node) -> void:
	_fresh([], 1)
	_stock(1000)
	var a := _hire("esc_a", "legendary")
	_hire("esc_b")
	var overlay: Control = main.get_node("WorldMapOverlay/Control")
	overlay.open()
	overlay.show_continent(true)
	var map: Control = overlay._continent
	map.select("capital")
	await process_frame
	_check(map._info.has_node("LinkButton") and map._ways.size() == 6 and not map._info.get_node("LinkButton").disabled, "a far place can be chosen and its way is drawn")
	map._info.find_child("Escort_esc_a", true, false).pressed.emit()
	await process_frame
	_check(map._escorts == ["esc_a"] and map._info.find_child("Escort_esc_b", true, false).disabled, "choosing one escort of two fighters closes the other")
	map._info.get_node("LinkButton").pressed.emit()
	await process_frame
	_check(roads.parties.size() == 1 and roads.parties[0].escorts == ["esc_a"] and map._pins.size() == 1 and map._party_list.has_node("Party_%d" % roads.parties[0].id), "the button sends the party, the map shows it")
	_check(map.site_at(map._pin_at(map._pins[0])) == "party:%d" % roads.parties[0].id, "its mark can be clicked")
	_seed_for(func(p): return p.hit == 0 and p.ask_on == 1)
	_pass_day()
	await process_frame
	var button: Node = get_first_node_in_group("command_hud_3d").find_child("Dock_map", true, false)
	_check(button.get_node("RoadAsk").visible and overlay._view_switch.get_child(0).get_child(1).text == "대륙 !", "the map button shows that a party is asking")
	overlay.close()
	_check(not overlay.is_open(), "the map does not open by itself")
	overlay.open_party(roads.parties[0].id)
	await process_frame
	root.size = Vector2i(960, 540)
	for frame in 8:
		await process_frame
	# 크기가 바뀌면 하단 버튼도 새로 생성된다. 실제로 표시 중인 지도의 배지를 다시 찾는다.
	button = get_first_node_in_group("command_hud_3d").find_child("Dock_map", true, false)
	_check(is_instance_valid(button) and button.has_node("RoadAsk") and button.get_node("RoadAsk").visible, "the new map button keeps the pending question after resizing")
	var first := map._info.find_child("Answer_1", true, false) as Button
	var skip := map._info.get_node_or_null("Answer_0") as Button
	_check(overlay.is_open() and is_instance_valid(skip) and is_instance_valid(first), "the note offers the answers")
	_check(map.get_global_rect().encloses(map._panel.get_global_rect()) and is_instance_valid(skip) and map.get_global_rect().encloses(skip.get_global_rect()), "the whole note and skip action fit at 960x540")
	_check(is_instance_valid(first) and map._choices.get_global_rect().has_point(first.get_global_rect().get_center()), "a choice is accessible inside the scrolling list")
	if skip != null:
		skip.pressed.emit()
	await process_frame
	_check(roads.asking().is_empty() and not map._info.has_node("Answer_0") and is_instance_valid(button) and button.has_node("RoadAsk") and not button.get_node("RoadAsk").visible, "after passing by, the marks go away")
	_pass_day()
	await process_frame
	_check(map.selected == "" and map._pins.is_empty() and a.alive, "when the party is home its note closes")
	overlay.close()


func _run() -> void:
	root.size = Vector2i(1920, 1080)
	time = root.get_node("GameTime")
	time.set_auto_advance(false)
	res = root.get_node("VillageResources")
	roster = root.get_node("MercenaryRoster")
	var main := await _boot()
	root.get_node("InnCapacity")._level = 3
	_check_plan()
	_check_send_and_cancel()
	_check_way()
	_check_bandits()
	_check_escorts()
	_check_events()
	_check_saves()
	await _check_map(main)
	await _check_night()
	for slot in [SLOT, SLOT + "_b"]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SaveGame3D.slot_path(slot)))
	print("ROAD_PARTIES_3D checks=%d failures=%d" % [checks, failures])
	quit(1 if failures else 0)
