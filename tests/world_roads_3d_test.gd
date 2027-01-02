extends SceneTree

## 대륙의 길(2026-12-24): 잇는 순서, 비용, 상단(약속한 돈·날짜·한도·균형), 이웃 나라 잠금, 저장·불러오기, 예전 저장, 지도 창.

const Data := preload("res://scripts/world_roads_data.gd")
const Roads := preload("res://scripts/world_roads.gd")
const SLOT := "test_world_roads"
const WAY := ["old_beacon", "river_store", "old_observatory", "clam_bay"]
const NEIGHBOR := ["red_gate", "harben", "gull_port", "tern_isle"]
## 2026-12-24에 잰 하루 생산(벌목장·채석장 일꾼 2명씩: 목재 160, 석재 120(2026-12-24 채석 간격 3초))
const DAILY := {"wood": 160, "stone": 120}

var checks := 0
var failures := 0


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
	return main


## 길을 바로 잇는다. 값과 날짜는 road_parties_3d_test가 본다.
func _link(roads: Node, id: String) -> bool:
	if not roads.can_reach(id):
		return false
	roads._linked[id] = true
	roads.changed.emit()
	return true


## 아침 세금(기존 규칙)은 상단 돈과 함께 들어온다.
func _tax() -> int:
	return SquadCapacity.house_count(self) * load("res://scripts/squad_roster_3d.gd").TAX_PER_HOUSE


func _click(map: Control, at: Vector2) -> void:
	for pressed in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = pressed
		event.position = map.get_global_transform() * at
		event.global_position = event.position
		root.push_input(event)   # 실제 마우스처럼 창을 거쳐 보낸다


func _wheel(map: Control, at: Vector2) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_WHEEL_UP
	event.pressed = true
	event.position = map.get_global_transform() * at
	event.global_position = event.position
	root.push_input(event)


func _check_data() -> void:
	var seen := {Data.HOME: true}
	var queue := [Data.HOME]
	while not queue.is_empty():
		for next in Data.neighbors(queue.pop_back()):
			if not seen.has(next):
				seen[next] = true
				queue.append(next)
	_check(seen.size() == Data.SITES.size() and Data.SITES.size() == 60, "all 60 places can be reached from the village")
	var ids := _own().filter(func(id): return id != Data.HOME)
	var far := Data.distances(Data.HOME, func(id): return not id in NEIGHBOR)
	_check(ids.all(func(id): return far.has(id)), "every place at home can be reached without crossing the neighbour country")
	ids.sort_custom(func(a, b): return far[a] < far[b])
	var rising := true
	for i in ids.size() - 1:
		for resource in Data.COST_BASE:
			rising = rising and Data.cost(ids[i])[resource] <= Data.cost(ids[i + 1])[resource]
	_check(rising and Data.cost(ids[0]).wood * 3 < Data.cost(ids[-1]).wood, "farther places cost more")
	var through := Data.distances(Data.HOME, func(_id): return true)
	var shorter := ids.filter(func(id): return through[id] < far[id] - 1.0)
	_check(shorter.has("north_village") and shorter.all(func(id): return Data.cost(id).wood == maxi(5, snappedi(Data.COST_BASE.wood + Data.COST_PER_100.wood * far[id] / 100.0, 5))), "prices never use the neighbour country as a shortcut (%s)" % ", ".join(shorter))
	var added := Data.SITES.keys().filter(func(id): return Data.SITES[id][2] in ["hamlet", "town"])
	_check(added.size() == 14 and not added.any(func(id): return Data.is_special(id) or Data.SPECIALTY.has(id)), "the 14 added villages are ordinary places without a specialty")
	_check(Data.SITES.keys().all(func(id): return Data.is_special(id) == (Data.SITES[id][4] != "")), "only special places have their own line")


func _own() -> Array:
	return Data.SITES.keys().filter(func(id): return not id in NEIGHBOR)


## 이웃 나라는 휴전 전에는 어느 길로도 새로 이을 수 없다. 이미 이은 저장은 그대로 쓴다.
func _check_neighbor(roads: Node, service: Node, time: Node, res: Node) -> void:
	for id in ["wood", "stone", "gold"]:
		res.add(id, 1000)
	var wood: int = res.get_amount("wood")
	for way in [["home", "red_gate"], ["west_shore", "gull_port"], ["blind_light", "gull_port"], ["snow_foot", "harben"], ["herb_pass", "red_gate"]]:
		roads.from_snapshot({"linked": [way[0]]})
		_check(way[1] in Data.neighbors(way[0]) and not roads.can_reach(way[1]) and not roads.send_party(way[1]) and roads.party_block(way[1]).contains("휴전") and res.get_amount("wood") == wood, "%s does not lead into %s before the truce" % way)
	roads.from_snapshot({})
	_check(roads.can_reach("west_shore") and _link(roads, "west_shore"), "the west shore itself can be linked")
	roads.from_snapshot({"linked": ["north_village"]})
	_check(roads.can_reach("snow_foot"), "the snow foot village itself can be linked")
	roads.from_snapshot({"linked": _own()})
	_check(not Data.SITES.keys().any(roads.can_reach), "with all of our side linked nothing is left to link")
	var far := Data.distances("home", func(id): return not id in NEIGHBOR)
	_check(roads.markets("home").size() == Data.SPECIALTY.size() - 3 and roads.markets("home").all(func(m): return is_equal_approx(m.rate, Data.PROFIT_PER_100 * far[m.to] / 100.0)), "caravans neither visit nor cross the locked country")
	# 잠금 저장
	_check(service.save_slot(SLOT) and service.load_slot_now(SLOT) and not roads.neighbor_open and not roads.can_reach("red_gate"), "a locked save stays locked")
	roads.neighbor_open = true
	_check(["red_gate", "harben", "gull_port"].all(roads.can_reach) and not roads.can_reach("tern_isle"), "one switch opens the neighbour country, still in order")
	_check(service.save_slot(SLOT), "saved with the country open")
	roads.from_snapshot({})
	_check(not roads.neighbor_open, "a new state is locked")
	_check(service.load_slot_now(SLOT) and roads.neighbor_open and _link(roads, "red_gate"), "an open save stays open")
	# 잠금이 없던 때의 저장: 이웃 나라 길을 잇고 상단까지 나가 있다
	var day: int = time.get_day_number()
	var old_save: Dictionary = SaveGame3D.read_slot(SLOT)
	var out := {"from": "home", "to": "harben", "stake": 100, "payout": 139, "sent": day, "back": day + 1}
	old_save["world_roads"] = {"linked": ["home", "red_gate", "harben"], "caravan": out}
	service.apply(old_save)
	_check(roads.is_linked("red_gate") and roads.is_linked("harben") and roads.caravan == out and not roads.neighbor_open, "an older save keeps its roads and caravan in the neighbour country")
	_check(roads.party_block("gull_port").contains("휴전") and roads.can_reach("snow_foot") and roads.can_reach("herb_pass"), "from there only our own side can be linked")
	var gold: int = res.get_amount("gold")
	time._day_number = day + 1
	time.phase_changed.emit(time.Phase.DAY, day + 1)
	_check(res.get_amount("gold") == gold + _tax() + 139 and roads.caravan.is_empty(), "that caravan still pays")
	time._phase = time.Phase.DAY
	_check(roads.send("harben", "home", 50), "the roads already linked can still be used")
	roads.from_snapshot({})


func _check_balance() -> void:
	var everywhere := func(_id): return true
	var market: Dictionary = load("res://scripts/village_services_3d.gd").DEFAULT_TRADE_PRICES
	var village := 0
	for id in DAILY:
		village += int(DAILY[id]) * int(market[id].sell)
	var best := 0.0
	for from in Data.SPECIALTY:
		var far := Data.distances(from, everywhere)
		for to in Data.SPECIALTY:
			if to != from:
				var days: int = 1 + int(far[to] / Data.TRAVEL_PER_DAY)
				best = maxf(best, Data.STAKES[-1] * Data.PROFIT_PER_100 * far[to] / 100.0 / days)
	_check(best < village * 0.1, "the best caravan earns %d a day, under a tenth of the village's %d" % [best, village])
	_check(Data.SPECIALTY.keys().all(func(id): return Data.SITES.has(id) and Data.SITES[id][2] in ["home", "capital", "city", "port"]) \
		and Data.SITES.keys().all(func(id): return not Data.SITES[id][2] in ["home", "capital", "city", "port"] or Data.SPECIALTY.has(id)), "every city and port has one specialty")


func _run() -> void:
	root.size = Vector2i(1920, 1080)
	var time := root.get_node("GameTime")
	time.set_auto_advance(false)
	var res := root.get_node("VillageResources")
	_check_data()
	_check_balance()

	var main: Node = await _boot()
	var roads: Node = Roads.service(self)
	for id in ["wood", "stone", "gold"]:
		res.spend(id, res.get_amount(id))
	# 순서와 비용
	_check(Data.SITES.keys().filter(roads.can_reach) == ["old_beacon", "west_shore"], "only the village's neighbours can be linked first")
	_check(not roads.send_party("old_beacon") and roads.parties.is_empty() and roads.party_block("old_beacon").contains("목재"), "a poor village cannot send a party and is told what is missing")
	var cost: Dictionary = Data.cost("old_beacon")
	res.add("wood", cost.wood)
	res.add("stone", cost.stone)
	res.add("gold", cost.gold - 1)
	_check(not roads.send_party("old_beacon") and res.get_amount("wood") == cost.wood, "one gold short takes nothing")
	res.add("gold", 1)
	_check(roads.send_party("old_beacon") and res.get_amount("wood") == 0 and res.get_amount("stone") == 0 and res.get_amount("gold") == 0, "the party carries exactly the price")
	_check(roads.cancel_party(roads.parties[0].id) and _link(roads, "old_beacon"), "the first place is linked")
	for id in ["wood", "stone", "gold"]:
		res.add(id, 1000)
	var before: int = res.get_amount("wood")
	_check(not roads.send_party("old_beacon") and not roads.send_party("no_such_place") and res.get_amount("wood") == before, "linked and unknown places are refused for free")
	_check(roads.markets("home").is_empty() and not roads.send("home", "clam_bay", 50), "no caravan before a road reaches a city")
	for id in WAY.slice(1):
		_check(_link(roads, id), "linked %s in order" % id)
	# 상단
	res.spend("gold", res.get_amount("gold"))
	res.add("gold", 349)
	var deal: Dictionary = roads.quote("home", "clam_bay", 300)
	_check(roads.markets("home").size() == 1 and deal.days == 2 and deal.payout > 300, "one linked city is enough to trade: 300 becomes %d in %d days" % [deal.payout, deal.days])
	_check(not roads.send("home", "clam_bay", 299) and not roads.send("home", "clam_bay", 400) and not roads.send("home", "home", 50) and not roads.send("home", "capital", 50) and res.get_amount("gold") == 349, "odd amounts, amounts over the limit and unlinked cities are refused for free")
	time._phase = time.Phase.NIGHT
	_check(not roads.send("home", "clam_bay", 50), "caravans do not leave at night")
	time._phase = time.Phase.DAY
	_check(roads.send("home", "clam_bay", 300) and res.get_amount("gold") == 49, "the caravan takes exactly the stake")
	_check(not roads.send("clam_bay", "home", 50) and roads.send_block("clam_bay", "home", 50).contains("이미") and res.get_amount("gold") == 49, "only one caravan at a time")
	var sent_day: int = time.get_day_number()
	time.phase_changed.emit(time.Phase.NIGHT, sent_day)
	roads.caravan.robbed = false   # 도적은 road_parties_3d_test가 본다
	time._day_number = sent_day + 1
	time.phase_changed.emit(time.Phase.DAY, sent_day + 1)
	_check(res.get_amount("gold") == 49 + _tax() and not roads.caravan.is_empty(), "nothing comes back early")
	# 나가 있는 동안 저장하고 새 월드에 불러온다
	var service: Node = get_first_node_in_group("save_game_3d")
	_check(service.save_slot(SLOT), "saved with the caravan on the road")
	var gold: int = res.get_amount("gold")
	main.queue_free()
	await process_frame
	await process_frame
	main = await _boot()
	roads = Roads.service(self)
	_check(not roads.is_linked("old_beacon") and roads.caravan.is_empty(), "a new game starts with no roads and no caravan")
	service = get_first_node_in_group("save_game_3d")
	for turn in 2:   # 같은 저장을 두 번 불러와도 돈은 한 번만 들어온다
		_check(service.load_slot_now(SLOT) and WAY.all(roads.is_linked) and not roads.is_linked("capital"), "loaded, roads come back")
		_check(roads.caravan == {"from": "home", "to": "clam_bay", "stake": 300, "payout": deal.payout, "sent": sent_day, "back": sent_day + 2, "robbed": false} and res.get_amount("gold") == gold, "the caravan is still out and the stake is still spent")
		time._day_number = sent_day + 2
		var before_tax: int = res.get_amount("gold")
		time.phase_changed.emit(time.Phase.DAY, sent_day + 2)
		_check(res.get_amount("gold") == before_tax + _tax() + deal.payout and roads.caravan.is_empty(), "the promised gold arrives on the promised morning")
		time.phase_changed.emit(time.Phase.DAY, sent_day + 3)
		_check(res.get_amount("gold") == before_tax + _tax() * 2 + deal.payout, "it is paid only once")
	_check(service.save_slot(SLOT) and service.load_slot_now(SLOT) and roads.caravan.is_empty(), "a save after the return holds no caravan")
	_check(not res._amounts.keys().any(func(id): return Data.SPECIALTY.has(id) or id in Data.SPECIALTY.values()), "specialties never enter the village stock")
	# 지난 날의 저장이라도 다음 아침에 돌아온다
	roads.from_snapshot({"linked": WAY, "caravan": {"from": "home", "to": "clam_bay", "stake": 50, "payout": 60, "sent": 1, "back": 2}})
	gold = res.get_amount("gold")
	time.phase_changed.emit(time.Phase.DAY, sent_day + 4)
	_check(res.get_amount("gold") == gold + _tax() + 60, "an overdue caravan is not lost")
	var old_save: Dictionary = SaveGame3D.read_slot(SLOT)
	old_save.erase("world_roads")
	service.apply(old_save)
	_check(not WAY.any(roads.is_linked) and roads.can_reach("old_beacon") and roads.caravan.is_empty(), "an older save reads as no roads")
	_check_neighbor(roads, service, time, res)
	# 지도 창
	var overlay: Control = main.get_node("WorldMapOverlay/Control")
	overlay.open()
	_check(not overlay._continent.visible and overlay._map_container.visible, "the window opens on the old map")
	overlay.show_continent(true)
	await process_frame
	var map: Control = overlay._continent
	_check(not overlay._map_container.visible and not overlay._region_panel.visible and overlay._frame.get_rect().encloses(map.get_rect()), "the continent covers the pages and stays inside the book")
	_check(Data.GATES.keys().filter(map.gate_shown) == ["gate_w"], "only our own gate is shown at first")
	_check(map._count.text == "이을 수 있는 길목 2곳", "the count leaves out the locked country")
	_click(map, map.to_screen(Vector2(712, 1168)))
	_check(map.selected == "gate_w" and Data.GATES.gate_w[0] == "서쪽 게이트", "the western gate keeps its map position and name")
	_check(map._info.find_children("*", "Label", true, false).any(
		func(l): return l.text.contains("우리 도시의 두 앞문으로")), "the western gate explains where its raiders go")
	_click(map, map.to_screen(Data.SITES.red_gate[1]))
	_check(map.selected == "red_gate" and map._info.get_children().any(func(n): return n is Label and n.text.contains("휴전")) and not map._info.has_node("LinkButton"), "clicking a locked place says why and offers no button")
	_check(Data.roads().all(func(r): return map.road_state(r) != "open" or not (r.a in NEIGHBOR or r.b in NEIGHBOR)), "no road into the locked country looks open")
	_click(map, map.to_screen(Data.SITES.old_beacon[1]))
	_check(map.selected == "old_beacon" and map._panel.visible, "clicking a place opens its note")
	var button: Button = map._info.get_node("LinkButton")
	_check(not button.disabled, "the link button is ready when the village can pay")
	button.pressed.emit()
	_check(roads.party_on("old_beacon").get("to") == "old_beacon" and map._info.has_node("CancelButton") and not map._info.has_node("LinkButton"), "the button sends a party and the note offers to call it off")
	map._info.get_node("CancelButton").pressed.emit()
	for id in WAY:
		_link(roads, id)
	map.select("clam_bay")
	_check(map._info.get_node("SendButton").text == "상단 보내기" and map._info.find_child("Sell_home", true, false).button_pressed, "a linked city offers the caravan to our village")
	map._info.get_node("SendButton").pressed.emit()
	await process_frame
	_check(roads.caravan.get("from") == "clam_bay" and not map._info.has_node("SendButton") and map._caravan_note.visible and map._caravan_line.size() > 10, "after sending, the note and the map show the caravan")
	var pinned: Vector2 = map.to_screen(Data.SITES.home[1])
	var zoom: float = map._zoom
	_wheel(map, pinned)
	_check(map._zoom > zoom and map.to_screen(Data.SITES.home[1]).distance_to(pinned) < 1.0, "the wheel zooms at the pointer")
	for id in _own():
		roads._linked[id] = true
	roads.changed.emit()
	_check(map._count.text.contains("이웃 나라") and not Data.roads().any(func(r): return map.road_state(r) == "open"), "with our side finished the map does not claim everything is linked")
	for id in Data.SITES:
		roads._linked[id] = true
	roads.changed.emit()
	_check(Data.GATES.keys().all(map.gate_shown) and Data.roads().all(func(r): return map.road_state(r) == "linked"), "every road can be linked and then all gates are known")
	# 목적지는 스크롤 안에, 견적과 보내기는 실제 지도 클리핑 경계 안에 남는다.
	roads.caravan.clear()
	map.select("clam_bay")
	map._info.find_child("Sell_laden", true, false).pressed.emit()
	await process_frame
	map._info.find_child("Stake_100", true, false).pressed.emit()
	for dims in [Vector2i(960, 540), Vector2i(1024, 768), Vector2i(1152, 648), Vector2i(1280, 720), Vector2i(1366, 768), Vector2i(1920, 1080), Vector2i(2560, 1080)]:
		root.size = dims
		for frame in 8:
			await process_frame
		var clip := map.get_global_rect()
		var send: Button = map._info.get_node("SendButton")
		var target: Button = map._info.find_child("Sell_laden", true, false)
		_check(clip.encloses(map._panel.get_global_rect()) and clip.encloses(send.get_global_rect()), "Clam Bay panel and dispatch stay inside ContinentMap at %s" % dims)
		_check(map._choices.get_global_rect().grow(0.1).encloses(target.get_global_rect()) and target.button_pressed and map._stake == 100, "selected seller stays visible at %s" % dims)
		_check(not overlay._view_switch.get_global_rect().intersects(map._card.get_global_rect()), "view switch clears the map legend at %s" % dims)
	overlay.close()
	overlay.open()
	_check(map.visible and map.is_visible_in_tree(), "the window remembers the continent page")
	overlay.show_continent(false)
	_check(overlay._map_container.visible and overlay._region_panel.visible and not map.visible, "the old map comes back")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SaveGame3D.slot_path(SLOT)))
	print("WORLD_ROADS_3D checks=%d failures=%d" % [checks, failures])
	quit(1 if failures else 0)
