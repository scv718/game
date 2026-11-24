extends SceneTree

## 2026-11-24 사용자: 치료소 "1번(부상 회복소)으로 가고" + "목욕탕 만들어서 피로도 없애게".
## - 다친 체력은 다음 날로 이어지고 아침마다 30% 회복. 밤 전투 체력도 남는다.
## - 치료소 병상(Lv1 2칸): 낮 1분에 최대 체력 50% 회복, 다 나으면 일어남, 누운 동안 원정 불가, 밤에 비움.
## - 목욕탕(Lv1 2자리): 무료, 20초 뒤 원정 피로가 풀림, 씻는 동안 원정 불가, 밤에 못 다 씻으면 피로가 남음.
## - 레벨 업그레이드, 메인 마을에 치료소·목욕탕이 서고 클릭하면 창이 열린다.

var checks := 0
var failures := 0
var time: Node
var care: Node
var res: Node
var roster: Node


func _initialize() -> void:
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
	print(("PASS: " if condition else "FAIL: ") + message)


func _merc(id: String, hp: int) -> MercenaryData:
	var m := MercenaryData.new(id, id, MercenaryData.MercClass.SWORDSMAN)
	m.max_hp = 200
	roster.add_mercenary(m)
	MercCare3D.set_hp(m, hp)
	return m


func _facility(kind: String) -> Node3D:
	var n := Node3D.new()
	n.add_to_group("service_buildings_3d")
	n.set_meta("service_type", kind)
	root.add_child(n)
	return n


func _phase(night: bool) -> void:
	time._phase = time.Phase.NIGHT if night else time.Phase.DAY
	time._elapsed = 0.0
	time.phase_changed.emit(time._phase, time.get_day_number())


func _run() -> void:
	time = root.get_node("GameTime")
	time.set_auto_advance(false)
	care = root.get_node("VillageCare")
	res = root.get_node("VillageResources")
	roster = root.get_node("MercenaryRoster")
	var ex: Node = root.get_node("DungeonExpedition")
	time._phase = time.Phase.DAY

	# ── 부상 체력 ──
	var a := _merc("care_a", 40)
	var b := _merc("care_b", 100)
	var c := _merc("care_c", 150)
	var fit := _merc("care_fit", 200)
	_check(MercCare3D.hp(a) == 40 and MercCare3D.is_wounded(a), "wound HP stored")
	_check(not MercCare3D.is_wounded(fit) and not fit.has_meta(MercCare3D.WOUND_HP), "full HP keeps no meta")
	_check(care.bed_block("care_a") == "치료소가 없습니다", "no infirmary, no beds")

	# ── 치료소 ──
	var inf := _facility(MercCare3D.INFIRMARY)
	_check(care.bed_block("care_fit") != "", "healthy merc cannot take a bed")
	_check(care.put_in_bed("care_a") == "" and care.put_in_bed("care_b") == "", "two wounded mercs lie down")
	_check(care.put_in_bed("care_c") == "병상이 모두 찼습니다", "Lv1 has only 2 beds")
	_check(ex.merc_block_reason("care_a") == "치료소에 누워 있습니다", "patient cannot go on an expedition")
	care.step(60.0)
	_check(MercCare3D.hp(a) == 140, "1 minute in bed heals 50%% of max (%d)" % MercCare3D.hp(a))
	_check(MercCare3D.in_bed(a), "still in bed while wounded")
	care.step(30.0)
	_check(not MercCare3D.is_wounded(b) and not MercCare3D.in_bed(b), "fully healed patient gets up")
	_check(MercCare3D.hp(c) == 150, "merc outside a bed does not heal by day")
	_phase(true)
	_check(not MercCare3D.in_bed(a), "night empties the beds")
	_check(care.bed_block("care_c") == "밤에는 모두 방어에 나섭니다", "no beds at night")
	care.step(60.0)
	_check(MercCare3D.hp(c) == 150, "no healing at night")
	_phase(false)
	await process_frame
	_check(MercCare3D.hp(c) == mini(200, 150 + 60), "morning recovers 30%% of max (%d)" % MercCare3D.hp(c))
	_check(MercCare3D.hp(a) == mini(200, MercCare3D.hp(a)), "morning recovery capped at max")

	# 업그레이드: 병상 3칸, 1분 65%.
	res.add("gold", 40)
	res.add("wood", 20)
	_check(MercCare3D.upgrade(inf) and MercCare3D.level_of(inf) == 2, "infirmary upgraded to Lv2")
	_check(MercCare3D.bed_count(self) == 3, "Lv2 has 3 beds")
	MercCare3D.set_hp(c, 20)
	care.put_in_bed("care_c")
	care.step(60.0)
	_check(MercCare3D.hp(c) == 20 + 130, "Lv2 heals 65%% per minute (%d)" % MercCare3D.hp(c))
	care.leave_bed("care_c")
	_check(not MercCare3D.in_bed(c), "patient can get up early")

	# ── 목욕탕 ──
	fit.set_meta(MercCare3D.FATIGUE, 0.8)
	_check(care.bath_block("care_fit") == "목욕탕이 없습니다", "no bathhouse, no bath")
	_facility(MercCare3D.BATHHOUSE)
	_check(care.bath_block("care_c") == "피로하지 않습니다", "only fatigued mercs bathe")
	# 2026-11-24 사용자: "씻기에 돈 넣지 마" — 목욕은 무료.
	res.spend("wood", res.get_amount("wood"))
	res.spend("gold", res.get_amount("gold"))
	_check(care.start_bath("care_fit") == "", "bath starts with no resources at all")
	_check(res.get_amount("wood") == 0 and res.get_amount("gold") == 0, "bath costs nothing")
	_check(ex.merc_block_reason("care_fit") == "목욕 중입니다", "bather cannot go on an expedition")
	care.step(19.0)
	_check(MercCare3D.is_fatigued(fit), "still tired before the bath ends")
	care.step(1.5)
	_check(not MercCare3D.is_fatigued(fit) and not MercCare3D.in_bath(fit), "bath clears fatigue")
	fit.set_meta(MercCare3D.FATIGUE, 0.85)
	care.start_bath("care_fit")
	_phase(true)
	_check(MercCare3D.is_fatigued(fit) and not MercCare3D.in_bath(fit), "unfinished bath at nightfall keeps the fatigue")
	_phase(false)
	await process_frame

	# ── 밤 전투 체력이 다음 날로 ──
	var roster3d: Node = load("res://scripts/mercenary_roster_3d.gd").new()
	root.add_child(roster3d)
	var actor: MercenaryActor3D = load("res://scenes/mercenary_3d.tscn").instantiate()
	MercCare3D.set_hp(b, 200)
	actor.merc_data = b
	root.add_child(actor)
	_check(actor.current_hp == 200, "healthy merc spawns at full HP")
	actor.current_hp = 77
	roster3d._actors["care_b"] = actor
	roster3d.despawn_night_actors()
	_check(MercCare3D.hp(b) == 77, "night battle HP saved when the actors leave")
	var actor2: MercenaryActor3D = load("res://scenes/mercenary_3d.tscn").instantiate()
	actor2.merc_data = b
	root.add_child(actor2)
	_check(actor2.current_hp == 77, "next night starts with the wounded HP")
	actor2.queue_free()
	roster3d.queue_free()

	# ── 마을에 시설이 서고 창이 열린다 ──
	inf.queue_free()
	for n in get_nodes_in_group("service_buildings_3d"):
		n.queue_free()
	await process_frame
	var main: Node = load("res://scenes/main_3d.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	for i in 40:
		await process_frame
	var town_inf := MercCare3D.find(self, MercCare3D.INFIRMARY)
	var town_bath := MercCare3D.find(self, MercCare3D.BATHHOUSE)
	_check(town_inf != null, "town has an infirmary")
	_check(town_bath != null, "town has a bathhouse")
	var ui := get_first_node_in_group("care_ui")
	_check(ui != null, "care window exists")
	for node in [town_inf, town_bath]:
		var area: Node = node.get_node_or_null("Interact") if node != null else null
		_check(area != null and area.interact(null) == ui and ui.is_open(), "clicking %s opens the care window" % (node.get_meta("service_type") if node != null else "?"))
	_check(ui.section() == "bath", "bathhouse opens the bath section")
	ui.close()

	print("merc_care_3d_test: %d checks, %d failures" % [checks, failures])
	quit(0 if failures == 0 else 1)
