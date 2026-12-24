extends SceneTree

## 한손검 바꿔 들기(MercSwords3D): 맞바꾸기, 되돌리기, 막는 이유, 저장, 죽음과 망령, 모델과 장비 칸.

const EXPECTED := 46
var checks := 0
var failures := 0
var roster: Node
var ledger: Node


func _initialize() -> void:
	_run.call_deferred()


func _check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
	print(("PASS: " if condition else "FAIL: ") + message)


func _hire(id: String, look: String) -> MercenaryData:
	var m := MercenaryData.new(id, MercCandidates.name_of_look(look), MercCandidates.class_of_look(look))
	MercSprite3D.assign_look(id, look)
	roster._mercenaries.append(m)
	return m


## 산 용병끼리 같은 검을 드는 일이 없어야 한다.
func _unique() -> bool:
	var seen := {}
	for m in roster.get_alive():
		if seen.has(MercSwords3D.owner_of(m)):
			return false
		seen[MercSwords3D.owner_of(m)] = true
	return true


func _weapon_file(model: MercModel3D) -> String:
	return (model.weapon_hand.get_child(0) as Node).scene_file_path.get_file().get_basename()


func _die(m: MercenaryData) -> String:
	m.alive = false
	var record := DeathRecord.new("")
	record.source_uid = m.id
	record.source_kind = DeathRecord.SourceKind.MERCENARY
	record.display_name = m.display_name
	record.max_hp = 50
	record.set_metadata({"sprite_look": MercSprite3D.look_for(m.id)})
	return ledger.record_death(record.to_snapshot()).record_id


func _run() -> void:
	var time := root.get_node("GameTime")
	time.set_auto_advance(false)
	roster = root.get_node("MercenaryRoster")
	ledger = root.get_node("DeathLedger")
	var game: Node3D = load("res://scenes/main_3d.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	for i in 40:
		await process_frame
	roster._mercenaries.clear()
	var seric := _hire("sw_seric", "m3_knight")
	var ria := _hire("sw_ria", "f2_wanderer")
	var garret := _hire("sw_garret", "m2_veteran")
	var kail := _hire("sw_kail", "rustcloak_swordsman")
	var kallen := _hire("sw_kallen", "iron_vanguard")
	var kardin := _hire("sw_kardin", "kardin_blade")
	roster.mercenaries_changed.emit()

	# 맞바꾸기와 막는 이유
	_check(MercSwords3D.borrowed(seric) == "", "처음에는 자기 검을 든다")
	_check(MercSwords3D.swap(seric, ria), "세릭과 리아가 검을 맞바꾼다")
	_check(MercSwords3D.borrowed(seric) == "f2_wanderer" and MercSwords3D.borrowed(ria) == "m3_knight", "서로의 검을 든다")
	_check(MercSwords3D.name_of(MercSwords3D.owner_of(seric)) == "리아의 검", "검 이름은 주인 이름을 따른다")
	_check(MercSwords3D.swap_block(seric, kallen).contains("망치"), "망치 용병은 이유와 함께 막힌다")
	_check(MercSwords3D.swap_block(seric, kardin).contains("양손검"), "양손검 용병은 이유와 함께 막힌다")
	_check(not MercSwords3D.swap(seric, kallen) and MercSwords3D.borrowed(kallen) == "", "막힌 교환은 아무것도 바꾸지 않는다")
	_check(not MercSwords3D.swap(seric, seric), "자기 자신과는 바꿀 수 없다")
	_check(MercSwords3D.swap(ria, garret) and _unique(), "셋이 돌려 들어도 겹치지 않는다")
	_check(MercSwords3D.borrowed(garret) == "m3_knight" and MercSwords3D.borrowed(ria) == "m2_veteran", "빌린 검도 다시 바꿀 수 있다")
	_check(MercSwords3D.restore(seric) and MercSwords3D.borrowed(seric) == "", "세릭이 가렛에게서 자기 검을 되찾는다")
	_check(MercSwords3D.borrowed(garret) == "f2_wanderer" and _unique(), "가렛은 세릭이 들던 검을 받는다")
	_check(MercSwords3D.restore(ria) and MercSwords3D.borrowed(garret) == "" and _unique(), "리아까지 되돌리면 모두 자기 검이다")
	_check(MercSwords3D.swap(kail, ria), "카일도 외날검을 들 수 있다")
	MercSwords3D.restore(kail)

	# 원정, 밤, 전투 중
	var expedition := root.get_node("DungeonExpedition")
	expedition.party = [{"id": ria.id, "alive": true}]
	expedition.state = expedition.State.CHOOSING
	_check(MercSwords3D.swap_block(seric, ria).contains("원정"), "원정 중인 용병과는 바꿀 수 없다")
	_check(not MercSwords3D.swap(seric, ria), "원정 중 교환은 실패한다")
	expedition.party = []
	expedition.state = expedition.State.IDLE
	time._phase = time.Phase.NIGHT
	_check(MercSwords3D.swap_block(seric, ria).contains("낮에만"), "밤에는 바꿀 수 없다")
	time._phase = time.Phase.DAY

	# 모델: 메시, 크기, 손잡이, 날 방향
	var rigs := MercModel3D._load_rigs()
	var before := str(rigs["m3_knight"])
	for look: String in MercSwords3D.SWORDS:
		var worst := 0.0
		for sword: String in MercSwords3D.SWORDS:
			var fit := MercSwords3D.fit(rigs, look, sword)
			if sword == look:
				continue
			var t: Transform3D = fit.weapon_fit
			var grip := t * -MercSwords3D._v3(rigs[sword].weapon_hand.mesh_pos) + MercSwords3D._v3(rigs[look].weapon_hand.mesh_pos)
			var axis := (t.basis * MercSwords3D._v3(rigs[sword].weapon_hand.axis_up)).normalized()
			var edge: Vector3 = (t.basis * MercSwords3D.SWORDS[sword]).normalized()
			worst = maxf(worst, maxf(grip.length(), maxf((axis - MercSwords3D._v3(rigs[look].weapon_hand.axis_up)).length(), (edge - MercSwords3D.SWORDS[look]).length())))
			worst = maxf(worst, absf(t.basis.get_scale().x * MercSwords3D._unit(rigs[look]) - MercSwords3D._unit(rigs[sword])))
		_check(worst < 0.001, "%s: 모든 검의 손잡이, 칼끝, 날, 크기가 맞는다 (%.5f)" % [look, worst])
	_check(str(rigs["m3_knight"]) == before, "함께 쓰는 rigs 표는 바뀌지 않는다")
	MercSwords3D.swap(seric, garret)
	var visual := Node3D.new()
	game.add_child(visual)
	var plain := MercModel3D.attach(visual, null, "m3_knight")
	var swapped := MercModel3D.attach(visual, null, "m3_knight", MercSwords3D.borrowed(seric))
	_check(_weapon_file(plain) == "seric_verdant" and _weapon_file(swapped) == "m2_veteran", "세릭 모델이 가렛 검을 든다")
	var daon := MercModel3D.attach(visual, null, "night_courier", "m3_knight")
	_check(daon.sheath_back == null, "다온은 남의 검을 들 때 자기 칼집을 차지 않는다")
	visual.queue_free()

	# 전장 배우와 던전 화면
	var actor: MercenaryActor3D = load("res://scenes/mercenary_3d.tscn").instantiate()
	actor.merc_data = seric
	game.add_child(actor)
	_check(_weapon_file(actor._model3d) == "m2_veteran", "전장 배우가 바꾼 검을 든다")
	actor.free()
	var battle := DungeonPanelBattle.new()
	battle.setup([{"merc_id": seric.id, "name": "세릭", "hp": 100, "max_hp": 100, "dmg": 10, "interval": 1.0, "ranged": false,
		"healer": false, "front": true, "potions": [], "runes": [], "skills": []}], [{"name": "적", "hp": 10, "max_hp": 10, "dmg": 1, "interval": 1.0, "kind": "guard", "ranged": false}], 1)
	var stage: Control = load("res://scripts/dungeon_battle_stage.gd").new()
	root.add_child(stage)
	stage.setup(battle)
	_check(_weapon_file(stage._actors.party[0].model) == "m2_veteran", "던전 화면도 바꾼 검을 든다")
	stage.free()

	# 저장과 불러오기
	var save := get_first_node_in_group("save_game_3d")
	var data: Dictionary = JSON.to_native(JSON.parse_string(JSON.stringify(JSON.from_native(save.capture()))))
	MercSwords3D.restore(seric)
	save._apply_mercs(data.mercs)
	seric = roster.get_mercenary(seric.id)
	garret = roster.get_mercenary(garret.id)
	ria = roster.get_mercenary(ria.id)
	_check(MercSwords3D.borrowed(seric) == "m2_veteran" and MercSwords3D.borrowed(garret) == "m3_knight" and _unique(), "불러와도 바꾼 검을 든다")

	# 장비 칸
	var window: Control = load("res://scripts/merc_detail_window_3d.gd").open_in(self, seric.id)
	await process_frame
	_check((window.find_child("SwordHeld", true, false) as Label).text.contains("가렛의 검"), "장비 칸에 든 검이 보인다")
	(window.find_child("SwordRestore", true, false) as Button).pressed.emit()
	_check(MercSwords3D.borrowed(seric) == "" and MercSwords3D.borrowed(garret) == "", "원래 검으로 버튼이 되돌린다")
	await process_frame
	(window.find_child("SwordSwap_sw_ria", true, false) as Button).pressed.emit()
	_check(MercSwords3D.borrowed(seric) == "f2_wanderer", "상대 버튼이 맞바꾼다")
	window.select(kallen.id)
	await process_frame
	_check(window.find_child("SwordSwap", true, false) == null, "망치 용병에게는 교환 버튼이 없다")
	window.close()

	# 죽음과 망령: 세릭이 리아 검을 든 채 죽는다
	var record := _die(seric)
	_check(MercSwords3D.borrowed_by_id(seric.id) == "f2_wanderer", "죽어도 들고 있던 검이 기록된다")
	_check(MercSwords3D.restore_block(ria).contains("망령"), "망령이 든 검은 되찾을 수 없다")
	_check(not MercSwords3D.restore(ria) and MercSwords3D.borrowed(ria) == "m3_knight", "되찾기 전에는 죽은 세릭의 검을 계속 든다")
	var ghost: GhostActor3D = load("res://scenes/ghost_3d.tscn").instantiate()
	ghost.setup_ghost("g", "세릭", "west", record, seric.id)
	ghost.merc_look = "m3_knight"
	game.add_child(ghost)
	_check(ghost._merc != null and _weapon_file(ghost._merc) == "ria_obsidian", "망령이 죽을 때 든 검을 든다")
	_check(ghost._sprite == null, "망령은 도트 그림을 쓰지 않는다")
	ghost.take_damage(999999)
	await process_frame
	_check(MercSwords3D.restore_block(ria) == "", "망령을 쓰러뜨리면 되찾을 수 있다")
	_check(MercSwords3D.restore(ria) and MercSwords3D.borrowed(ria) == "" and _unique(), "리아가 자기 검을 되찾고 검은 하나뿐이다")
	var plain_ghost: GhostActor3D = load("res://scenes/ghost_3d.tscn").instantiate()
	plain_ghost.setup_ghost("g2", "가렛", "west", _die(garret), garret.id)
	plain_ghost.merc_look = "m2_veteran"
	game.add_child(plain_ghost)
	_check(plain_ghost._merc != null and _weapon_file(plain_ghost._merc) == "m2_veteran", "자기 검으로 죽은 망령은 자기 검을 든다")

	# 명단에서 빠진 용병(해고, 교체)이 든 검도 주인이 되찾는다
	kail = roster.get_mercenary(kail.id)
	MercSwords3D.swap(kail, ria)
	roster.remove_mercenary(kail)
	_check(MercSwords3D.restore(ria) and _unique(), "명단에서 빠진 용병이 든 검을 주인이 되찾는다")

	_check(checks == EXPECTED - 1, "검사 수 %d" % checks)
	print("RESULT merc_swords_3d_test checks=%d failures=%d" % [checks, failures])
	quit(1 if failures > 0 else 0)
