extends SceneTree

## 직업별 무기, 방어시설 재질, 스킬과 게임 사건별 음원 연결.

var checks := 0
var failures := 0


func _check(ok: bool, msg: String) -> void:
	checks += 1
	if not ok:
		failures += 1
	print(("PASS: " if ok else "FAIL: ") + msg)


func _initialize() -> void:
	call_deferred("_run")


func _merc(cls: int) -> Node:
	# 클래스 이름을 직접 쓰면 -s 실행에서 autoload 의존 컴파일이 실패해 load()로 만든다.
	var holder: Node = load("res://scripts/mercenary_actor_3d.gd").new()
	holder.merc_data = load("res://scripts/mercenary_data.gd").new("t", "t", cls)
	return holder


func _run() -> void:
	var SE = load("res://scripts/sound_events_3d.gd")
	var SB = load("res://scripts/sound_bank.gd")
	var MD = load("res://scripts/mercenary_data.gd")
	var ST = load("res://scripts/siege_target_3d.gd")
	var cases := {
		MD.MercClass.WARRIOR: "merc_hammer_swing",
		MD.MercClass.LANCER: "merc_spear_thrust",
		MD.MercClass.ARCHER: "merc_bow_shot",
		MD.MercClass.MAGE: "merc_magic_cast",
		MD.MercClass.SWORDSMAN: "merc_sword_swing",
		MD.MercClass.ROGUE: "merc_dagger",
	}
	for cls in cases:
		var m := _merc(cls)
		_check(SE.merc_attack_id(m) == cases[cls], "class %d attacks with %s" % [cls, cases[cls]])
		m.free()

	var pal := Node3D.new()
	pal.set_meta("wall_style", "palisade")
	_check(SE.structure_hit_id(pal) == "hit_palisade", "palisade hit -> hit_palisade")
	var seg := Node3D.new()
	seg.add_to_group(ST.WALL_SEGMENT_GROUP)
	seg.set_meta("wall_style", "fortress")
	_check(SE.structure_hit_id(seg) == "hit_wall", "stone wall segment hit -> hit_wall")
	var gate := Node3D.new()
	gate.add_to_group("gates_3d")
	_check(SE.structure_hit_id(gate) == "hit_gate", "gate hit -> hit_gate")
	var other := Node3D.new()
	_check(SE.structure_hit_id(other) == "", "plain node (unit) -> no structure sound")
	_check(SE.structure_hit_id(null) == "", "null -> no sound")
	for n in [pal, seg, gate, other]:
		n.free()

	for id in ["merc_hammer_swing", "merc_spear_thrust", "skill_fireball", "hit_palisade", "hit_wall", "hit_gate", "merc_bow_shot", "merc_magic_cast"]:
		var v: Array = SB.load_variants(id)
		_check(v.size() == int(SB.get_def(id).n), "%s loads %d variant(s)" % [id, v.size()])

	# 2026-12-10 새 순간(노트 11 §11): 음원 로드 + 스킬 표 → 소리 ID + 사망·등장 분기.
	var new_ids := ["skill_lightning", "skill_ice", "skill_water", "skill_earth", "skill_wind", "skill_arrow_volley",
		"skill_void", "skill_void_collapse", "skill_knight_smash", "skill_knight_undying", "skill_blade_wave", "skill_execute",
		"skill_arcane_mark", "ballista_shot", "soldier_death", "torch_snuff", "enemy_dread_bell", "enemy_wraith_wail",
		"enemy_gaze", "expedition_depart", "expedition_return", "enemy_death_big",
		# 2026-12-10 2차(노트 11 §3 P2/P3 중 순간이 있는 것)
		"ui_coin", "ui_select_unit", "ui_time_speed", "ui_save", "ui_hover", "hire_worker", "gate_open", "gate_close",
		"building_hit", "work_farm", "work_tree_fall", "resource_drop", "food_shortage", "merc_hurt", "ghost_return",
		"potion_drink", "hit_armor", "enemy_arrow", "wolf_howl", "goblin_shout", "slime_squish", "spider_hiss",
		"skeleton_rattle", "ghoul_moan", "event_threat_up", "event_scout_return"]
	# 적 공격·피격 소리 고르기
	var MR = load("res://scripts/monster_roles_3d.gd")
	var unit := Node3D.new()
	unit.add_to_group("mercenaries_3d")
	var house := Node3D.new()
	var fake_enemy := func(look: String, role: int) -> Node:
		var n: Node = load("res://tests/sound_enemy_stub.gd").new()
		n.sprite_look = look
		n.role = role
		return n
	var gate2 := Node3D.new()
	gate2.add_to_group("gates_3d")
	var cases2 := [
		["corrupted_slime", MR.Role.SIEGE, unit, "slime_squish"], ["giant_spider", MR.Role.ASSASSIN, unit, "spider_hiss"],
		["skeleton_warrior", MR.Role.CHARGER, unit, "skeleton_rattle"], ["ghoul", MR.Role.BERSERKER, unit, "ghoul_moan"],
		["goblin_archer", MR.Role.RANGED, unit, "enemy_arrow"], ["goblin_warrior", MR.Role.CHARGER, house, "building_hit"],
		["goblin_warrior", MR.Role.CHARGER, unit, ""], ["goblin_warrior", MR.Role.CHARGER, gate2, "hit_gate"],
	]
	for c in cases2:
		var e: Node = fake_enemy.call(c[0], c[1])
		_check(SE.enemy_attack_id(e, c[2]) == c[3], "%s attacking -> '%s' (got '%s')" % [c[0], c[3], SE.enemy_attack_id(e, c[2])])
		e.free()
	var shield: Node = fake_enemy.call("orc_shieldbearer", MR.Role.GUARD)
	var gob: Node = fake_enemy.call("goblin_warrior", MR.Role.CHARGER)
	_check(SE.enemy_hit_id(shield) == "hit_armor" and SE.enemy_hit_id(gob) == "hit_flesh", "guard role hit -> hit_armor, others hit_flesh")
	for n in [shield, gob, unit, house, gate2]:
		n.free()
	_check(SE.ARRIVAL_SFX.get("wolf", "") == "wolf_howl" and SE.ARRIVAL_SFX.get("goblin_warrior", "") == "goblin_shout", "wolf/goblin arrival sounds")
	for id in new_ids:
		var v: Array = SB.load_variants(id)
		_check(not SB.get_def(id).is_empty() and v.size() == int(SB.get_def(id).n), "%s registered and loads %d variant(s)" % [id, v.size()])
	var ES = load("res://scripts/element_skills_3d.gd")
	var RS = load("res://scripts/ranged_skills_3d.gd")
	var missing := []
	for sid in ES.SKILLS:
		var d: Dictionary = ES.SKILLS[sid]
		var silent: bool = d.kind == "passive" or d.get("element", "") == "arcane" and not d.has("sfx")   # 란 무기고·탄막은 총마다 musket_shot
		var snd: String = ES.sound_id(d)
		if not silent and (snd == "" or SB.load_variants(snd).is_empty()):
			missing.append(sid)
	_check(missing.is_empty(), "every active element/unique skill has a playable sound (missing: %s)" % [missing])
	var archer: Dictionary = RS.SKILLS[MD.MercClass.ARCHER]
	for grade in archer:
		_check(str(archer[grade].get("sfx", "")) == "skill_arrow_volley", "legacy archer %s -> skill_arrow_volley" % grade)
	var soldier := _merc(MD.MercClass.ARCHER)
	soldier.add_to_group("squad_actors_3d")
	_check(SE.merc_death_id(soldier) == "soldier_death", "squad soldier death -> soldier_death")
	var guard := _merc(MD.MercClass.ARCHER)
	guard.add_to_group("wall_garrison_3d")
	_check(SE.merc_death_id(guard) == "soldier_death", "wall garrison archer death -> soldier_death")
	var elite := _merc(MD.MercClass.ARCHER)
	_check(SE.merc_death_id(elite) == "merc_death", "elite mercenary death stays merc_death")
	for n in [soldier, guard, elite]:
		n.free()
	_check(SE.ARRIVAL_SFX.get("funeral_bellkeeper", "") == "enemy_dread_bell" and SE.ARRIVAL_SFX.get("wandering_wraith", "") == "enemy_wraith_wail", "bellkeeper/wraith arrival sounds")

	# 실제 재생 경로: AudioManager.play_id가 새 ID를 '없음'으로 건너뛰지 않는다.
	var audio := root.get_node_or_null("AudioManager")
	if audio != null:
		for id in new_ids:
			if audio.sfx_voice_count() >= audio.MAX_SFX_VOICES:
				audio.stop_one_shots()
			var player: AudioStreamPlayer = audio.play_id(id, null)
			_check(player != null and player.playing and player.stream != null, "%s plays through AudioManager (skip=%s)" % [id, audio.last_skip_reason])
	else:
		_check(false, "AudioManager autoload present")

	print("SOUND_NEW_IDS checks=%d failures=%d" % [checks, failures])
	print("SOUND_NEW_IDS_RESULT=" + ("PASS" if failures == 0 else "FAIL"))
	quit(0 if failures == 0 else 1)
