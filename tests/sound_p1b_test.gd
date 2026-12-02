extends SceneTree

## 2026-11-30 빈 소리 채우기(P1-B 등): 새 음원 9개가 실제로 실리고, 게임 사건에 연결됐는지 본다.
## 재생 여부는 AudioManager가 마지막으로 울린 시각을 적는 _id_last_ms로 확인한다.

var checks := 0
var failures := 0


func _check(ok: bool, msg: String) -> void:
	checks += 1
	if not ok:
		failures += 1
	print(("PASS: " if ok else "FAIL: ") + msg)


func _initialize() -> void:
	call_deferred("_run")


func _frames(n: int) -> void:
	for i in n:
		await process_frame


const SE_SILENT := -60.0


func _played(audio: Node, id: String) -> bool:
	return audio._id_last_ms.has(id)


func _run() -> void:
	var SB = load("res://scripts/sound_bank.gd")
	for id in ["gate_breach", "event_dawn_bell", "building_collapse", "troll_roar", "hire_merc", "ui_open", "ui_close", "ui_confirm"]:
		var def: Dictionary = SB.get_def(id)
		_check(not def.is_empty() and ResourceLoader.exists(SB.variant_path(def.dir, id, 1)), "%s has a sound file" % id)
	_check(SB.load_loop("amb_night") != null, "amb_night loop loads")

	root.get_node("GameTime").set_auto_advance(false)
	var main: Node = load("res://scenes/main_3d.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	await _frames(30)
	var audio: Node = root.get_node("AudioManager")
	var ev: Node = get_first_node_in_group("sound_events_3d")

	# 관리 창 열기/닫기
	var tavern = load("res://scripts/tavern_interior_ui.gd").open_in(self)
	await _frames(2)
	_check(_played(audio, "ui_open"), "opening the tavern window plays ui_open")
	tavern.close()
	await _frames(2)
	_check(_played(audio, "ui_close"), "closing it plays ui_close")

	# 용병 고용
	var board := get_first_node_in_group("recruitment_ui")
	root.get_node("VillageResources").add("gold", 5000)
	var hired := false
	if board != null:
		for c in load("res://scripts/merc_candidates.gd").today(self):
			if board.hire_candidate(String(c.id)):
				hired = true
				break
	_check(hired and _played(audio, "hire_merc"), "hiring a mercenary plays hire_merc")

	# 성문 돌파
	var gate: Node = get_first_node_in_group("gates_3d")
	if gate != null:
		gate.set_open(false)   # 낮엔 열려 있고, 닫힌 성문만 피해를 받는다
		gate.take_damage(gate.max_hp * 10)
	await _frames(2)
	_check(gate != null and gate.is_breached() and _played(audio, "gate_breach"), "a breached gate plays gate_breach")

	# 건물 무너짐
	var ST = load("res://scripts/siege_target_3d.gd")
	var seg: Node3D = get_first_node_in_group(ST.WALL_SEGMENT_GROUP)
	var down: bool = seg != null and ST.damage(seg, 100000)
	_check(down and _played(audio, "building_collapse"), "a collapsing structure plays building_collapse")

	# 보스 등장
	ev._roar_if_boss(gate)   # tier 없는 노드는 무음
	_check(not _played(audio, "troll_roar"), "non-boss does not roar")
	var boss := Node3D.new()
	boss.set_meta("tier", "boss")
	main.add_child(boss)
	ev._roar_if_boss(boss)
	_check(_played(audio, "troll_roar"), "a boss arriving plays troll_roar")

	# 밤 환경음: 낮엔 꺼짐, 밤(해질녘 연출 뒤)엔 켜짐
	_check(ev._amb_night != null and ev._amb_night.volume_db <= SE_SILENT + 0.1, "night ambience silent by day")
	var time: Node = root.get_node("GameTime")
	time.advance(time.get_phase_duration() + 0.1)
	ev.dusk_active = false
	await create_timer(4.5).timeout   # 12dB/초로 -60 → -18
	_check(ev.is_night() and ev._amb_night.volume_db > -20.0, "night ambience fades in at night (%.1f dB)" % ev._amb_night.volume_db)

	print("SOUND_P1B checks=%d failures=%d" % [checks, failures])
	print("SOUND_P1B_RESULT=" + ("PASS" if failures == 0 else "FAIL"))
	quit(0 if failures == 0 else 1)
