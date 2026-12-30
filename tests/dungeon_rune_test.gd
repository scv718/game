extends SceneTree

## 룬 ↔ 던전: 던전에서 얻은 룬 → 보관함 → 용병에게 장착 → 다음 원정 패널 전투에서 효과가 작동한다.
## 14종이 패널 전투에서 하는 일은 rune_panel_effects_test, 여기서는 특수 행동·무대·보상 흐름을 본다.

var checks := 0
var failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
	print(("PASS: " if condition else "FAIL: ") + message)


## 되풀이하는 검사는 틀렸을 때만 적는다.
func _check_quiet(condition: bool, message: String) -> void:
	if not condition:
		_check(false, message)


func _unit(runes: Array, dmg := 10, interval := 1.0) -> Dictionary:
	return {"merc_id": "m", "name": "용병", "hp": 1000, "max_hp": 1000, "dmg": dmg, "interval": interval,
		"ranged": false, "healer": false, "front": true, "potions": [], "runes": runes}


func _foe(hp := 1000, dmg := 10) -> Dictionary:
	return {"name": "해골", "hp": hp, "dmg": dmg, "interval": 1.0, "ranged": false}


func _finish_node(ex: Node) -> void:
	for i in 240:
		if ex.state != ex.State.IN_NODE:
			break
		ex.step(0.5)


func _enter_boss(ex: Node) -> bool:
	for i in DungeonNodeMap.LAYERS:
		if ex.state == ex.State.NODE_DONE and not ex.continue_on():
			return false
		var choices: Array = ex.choices()
		if choices.is_empty() or not ex.enter_node(choices[0]):
			return false
		if ex.map.node_type(ex.current_node) == DungeonNodeMap.BOSS:
			return ex.battle != null
		_finish_node(ex)
	return false


## 모든 액티브 기술의 던전 대상 수(마을에서 kind가 맞히는 방식 기준). 새 기술이 생기면 여기에 넣어야 통과한다.
const ALL := DungeonPanelBattle.ALL
const TARGETS := {
	0: ["axe_iron_standard", "dagger_low_smoke", "dagger_retreat_wedge", "dagger_legend_decoy"],
	1: ["l_bolt", "l_shock", "f_lance", "f_ignite", "f_ember_transfer", "w_bolt", "w_geyser", "i_lance", "i_bolt", "i_frost_trace", "e_bolt", "a_blade",
		"sword_quick_cut", "sword_lunge", "sword_pommel", "sword_shield_bash", "sword_hamstring", "sword_finisher",
		"axe_hook", "axe_sunder", "axe_weight_break", "axe_brace_strike", "dagger_twin", "dagger_slow", "dagger_interrupt", "dagger_sidestep", "dagger_weakness_fracture",
		"bow_aimed", "bow_leg", "bow_pin", "bow_snipe", "bow_fixed_shot", "bow_path_snare", "bow_return_fire", "r_sentence", "s_prison", "c_execute",
		"axe_legend_lead", "axe_legend_beat", "dagger_legend_cross", "dagger_legend_ankle", "bow_legend_heel", "s_knot"],
	2: ["axe_pressure_reversal", "s_tack"],
	3: ["f_fireball", "e_rockfall", "e_split_ridge", "sword_pierce", "bow_split", "s_eclipse_suture"],
	4: ["bow_pierce"],
	5: ["c_behead", "bow_legend_guide"],
	6: ["l_chain", "w_jet", "bow_barrage"],
	8: ["r_barrage"],
	ALL: ["l_discharge", "l_storm", "f_wall", "f_meteor", "f_blockade", "w_spray", "w_wave", "w_vortex", "i_burst", "i_spikes", "i_prison",
		"e_slam", "e_spikes", "e_quake", "a_gust", "a_swirl", "a_tornado", "a_gale", "sword_round_cut", "sword_sweep", "sword_shield_push", "sword_heavy_cut", "sword_hold_line",
		"axe_rend", "bow_fan", "bow_rain", "bow_legend_cordon", "r_judgment", "s_compress", "s_collapse", "k_smash", "c_wave"],
}


func _test_target_counts() -> void:
	var expected := {}
	for count in TARGETS:
		for id in TARGETS[count]:
			expected[id] = count
	var seen := 0
	for id in ElementSkills3D.SKILLS:
		var def: Dictionary = ElementSkills3D.SKILLS[id]
		if def.kind in ["passive", "trigger"]:
			continue
		seen += 1
		var want: int = expected.get(id, -1)
		if want < 0 or DungeonPanelBattle.target_count(def) != want:
			_check(false, "%s (%s, %s) hits %d enemies, expected %d" % [id, def.name, def.kind, DungeonPanelBattle.target_count(def), want])
			continue
		if want == 0:
			continue
		# 적 다섯을 세워 놓고 실제로 맞은 수를 센다.
		var u := _unit([])
		u["skills"] = [{"id": id, "name": def.name, "element": "", "power": 1.0, "cooldown": 5.0, "cd": 0.0, "targets": want, "stun": 0.0, "slow": [], "burn": []}]
		var b := DungeonPanelBattle.new()
		b.setup([u], [_foe(), _foe(), _foe(), _foe(), _foe()], 1)
		b.use_skill(0)
		var struck := b.enemies.filter(func(e): return e.hp < e.max_hp).size()
		if struck != mini(want, 5):
			_check(false, "%s struck %d of 5 enemies" % [id, struck])
	_check(seen == expected.size() and seen > 90, "all %d active skills have a checked target count" % seen)
	var old := {}
	for c in RangedSkills3D.SKILLS:
		for grade in RangedSkills3D.SKILLS[c]:
			var def: Dictionary = RangedSkills3D.SKILLS[c][grade]
			old[def.name] = DungeonPanelBattle.target_count(def)
	_check(old == {"관통 사격": 3, "연발 다중 사격": 5, "화살비": ALL, "화염창": 1, "서리 감옥": ALL, "유성우": ALL}, "grade skills keep their target counts (%s)" % old)


func _special_foe(kind: String, crypt := false) -> Dictionary:
	var types: Dictionary = root.get_node("DungeonExpedition").ENEMY_TYPES
	var foe: Dictionary = types[kind].duplicate(true)
	if crypt:
		foe.merge(root.get_node("DungeonExpedition").CRYPT_WARDEN, true)
	foe.merge({"hp": 1000, "dmg": 10, "kind": kind}, true)
	return foe


## 예고가 시작될 때까지 / 터질 때까지 진행한다. 용병은 공격하지 않는다.
func _charge(b: DungeonPanelBattle, on: bool) -> void:
	for i in 200:
		if (not (b.enemies[0].charge as Array).is_empty()) == on:
			return
		for u in b.party:
			u.cd = 100.0
		b.step(0.1)


func _test_specials() -> void:
	# 전체 공격: 예고하는 동안은 피해가 없고, 예고가 끝나면 모두 맞는다.
	var b := DungeonPanelBattle.new()
	b.setup([_unit([]), _unit([]), _unit([])], [_special_foe("warden")], 3)
	_charge(b, true)
	var hp: Array = b.party.map(func(u): return u.hp)
	var started := b.elapsed
	b.step(0.5)
	_check(b.party.map(func(u): return u.hp) == hp and b.enemies[0].charge.size() == 3, "the colossus warns the whole party before its attack")
	b.party[0].cd = 100.0
	_charge(b, false)
	_check(b.elapsed - started >= 1.0 and range(3).all(func(i): return int(b.party[i].hp) == int(hp[i]) - 6), "after the warning the sun judgment hits everyone for 60%")

	b = DungeonPanelBattle.new()
	b.setup([_unit([]), _unit([])], [_special_foe("warden", true)], 3)
	_charge(b, true)
	_charge(b, false)
	_check(b.enemies[0].name == "종을 인 대신관" and b.party.all(func(u): return is_equal_approx(float(u.slow), 0.6) and float(u.slow_left) > 2.0), "the high priest's bell slows everyone")

	b = DungeonPanelBattle.new()
	b.setup([_unit([])], [_special_foe("knight")], 3)
	_charge(b, true)
	var delayed := float(b.enemies[0].cd)
	b.party[0]["skills"] = [{"id": "x", "name": "기절", "element": "", "power": 1.0, "cooldown": 5.0, "cd": 0.0, "targets": 1, "stun": 1.5, "slow": [], "burn": []}]
	b.use_skill(0)
	_check(is_equal_approx(float(b.enemies[0].cd), delayed + 1.5), "stunning a charging enemy postpones its attack")
	var before := int(b.party[0].hp)
	_charge(b, false)
	_check(int(b.party[0].hp) == before - 16 and float(b.party[0].cd) > 101.0, "the executioner's blow deals 160% and stuns")

	b = DungeonPanelBattle.new()
	b.setup([_unit([])], [_special_foe("archer")], 3)
	_charge(b, true)
	_charge(b, false)
	_check(int(b.party[0].get("burn_dps", 0)) == 3 and float(b.party[0].burn_left) > 0.0, "the eye of light burns its target")

	b = DungeonPanelBattle.new()
	b.setup([_unit([])], [_special_foe("wraith"), _foe()], 3)
	b.enemies[1].hp = 500
	_charge(b, true)
	_charge(b, false)
	_check(int(b.enemies[1].hp) == 511, "the masked priest gives the stolen health to the most hurt enemy (%d)" % int(b.enemies[1].hp))

	# 예고 중에 노리던 용병이 쓰러지면 다른 용병을 노리고, 시전자가 쓰러지면 터지지 않는다.
	b = DungeonPanelBattle.new()
	b.setup([_unit([]), _unit([])], [_special_foe("knight")], 3)
	_charge(b, true)
	var aimed: Dictionary = b.enemies[0].charge[0]
	aimed.alive = false
	_charge(b, false)
	_check(int(b.party[1 - int(aimed.slot)].hp) < 1000, "a charged blow finds a new target when the first one is down")

	# 대신 맞기: 한 명을 노린 공격만, 정해진 간격으로, 집중 지정한 적은 빼고.
	b = DungeonPanelBattle.new()
	b.setup([_unit([])], [_foe(), _special_foe("shield")], 3)
	b._hit(b.party[0], b.enemies[0])
	_check(int(b.enemies[0].hp) == 1000 and int(b.enemies[1].hp) == 990, "the shieldbearer takes a blow meant for an ally")
	b._hit(b.party[0], b.enemies[0])
	_check(int(b.enemies[0].hp) == 990, "it cannot guard again right away")
	b.enemies[1].guard_left = 0.0
	b.set_focus_target(0)
	b._hit(b.party[0], b.enemies[0])
	_check(int(b.enemies[0].hp) == 980, "a focused enemy cannot be guarded")


func _test_stage() -> void:
	var b := DungeonPanelBattle.new()
	b.setup([_unit([]), _unit([])], [_special_foe("warden"), _special_foe("skeleton"), _special_foe("shield")], 3)
	var stage: Node = preload("res://scripts/dungeon_battle_stage.gd").new()
	root.add_child(stage)
	stage.setup(b)
	_charge(b, true)
	stage._refresh_actors()
	_check(stage._actors.enemy[0].omen.discs.size() == 2, "a warning mark appears under every threatened mercenary")
	b._hit(b.party[0], b.enemies[1])
	_check(not stage._actors.enemy[2].has("at") and stage._actors.enemy[2].motion != null, "the shieldbearer leaps in front of its ally")
	var children: int = stage._arena.get_child_count()
	b.enemies[1].alive = false
	stage._refresh_actors()
	_check(stage._arena.get_child_count() >= children + 16 and not stage._actors.enemy[1].actor.visible, "the statue sentinel breaks into pieces")
	b.enemies[0].alive = false
	stage._refresh_actors()
	_check(stage._actors.enemy[0].omen.is_empty(), "the warning disappears when the caster falls")
	stage.queue_free()

	# 상태 그림은 전투 값이 남아 있는 동안만 붙어 있다.
	b = DungeonPanelBattle.new()
	b.setup([_unit([]), _unit([])], [_special_foe("knight")], 3)
	stage = preload("res://scripts/dungeon_battle_stage.gd").new()
	root.add_child(stage)
	stage.setup(b)
	_charge(b, true)
	_charge(b, false)
	var hit: Dictionary = b.party.filter(func(u): return u.hp < u.max_hp)[0]
	Runes3D.Combat.slow(hit, 0.4, 1.0)
	stage._refresh_actors()
	var view: Dictionary = stage._actors.party[hit.slot]
	_check(view.status.has("stun") and view.status.has("slow") and stage._actors.party[1 - int(hit.slot)].status.is_empty(), "stun stars and slow frost appear only on the struck mercenary")
	hit.slow_left = 0.0
	b.elapsed += 2.0
	stage._refresh_actors()
	_check(view.status.is_empty(), "status effects are removed when the state ends")
	stage.queue_free()

	# 글자 자리: 캐릭터와 다른 글자를 피해 서로 겹치지 않는다.
	var labels: Control = preload("res://scripts/dungeon_battle_labels.gd").new()
	root.add_child(labels)
	var body := Rect2(640, 20, 150, 200)
	var placed: Array = []
	for text in ["속박의 종!", "타는 눈빛!", "화염창", "모두 느려짐", "화상"]:
		var label: Label = labels.say(text, Color.WHITE, Vector2(715, 20), [body], Vector2(992, 260))
		placed.append(Rect2(label.position, label.size))
	var clear := true
	for i in placed.size():
		clear = clear and not placed[i].intersects(body) and Rect2(0, 0, 992, 260).encloses(placed[i])
		for j in i:
			clear = clear and not placed[i].intersects(placed[j])
	_check(clear, "five labels over one boss avoid the boss and each other")
	labels.queue_free()


func _run() -> void:
	_test_target_counts()
	_test_specials()
	_test_stage()
	# ── 던전 스킬(2026-12-21): 용병이 가진 스킬을 읽어 공격 차례·버튼으로 쓴다 ──
	var mage := MercenaryData.new("skill_test_mage", "유나", MercenaryData.MercClass.MAGE)
	mage.level = 10
	MercSprite3D.assign_look(mage.id, "f1_tsundere")
	var mage_skills := DungeonPanelBattle.skills_of(mage)
	_check(mage_skills.size() == 3 and mage_skills[0].id == "f_ignite" and not (mage_skills[0].burn as Array).is_empty(),
		"skills_of reads the mercenary's unlocked active skills, highest slot first (%s)" % str(mage_skills.map(func(s): return s.id)))
	mage.level = 1
	_check(DungeonPanelBattle.skills_of(mage).is_empty(), "locked skills are not used in the dungeon")
	var caster := _unit([])
	caster["skills"] = [{"id": "x", "name": "광역", "element": "fire", "power": 2.0, "cooldown": 5.0, "cd": 0.0, "targets": 99, "stun": 1.0, "slow": [], "burn": []}]
	var sb := DungeonPanelBattle.new()
	sb.setup([caster], [_foe(), _foe()], 1)
	var cast_seen := []
	sb.skill_cast.connect(func(_c, _s, targets): cast_seen.append(targets.size()))
	var foe_cd := float(sb.enemies[1].cd)
	_check(sb.use_skill(0) and int(sb.enemies[0].hp) == 980 and int(sb.enemies[1].hp) == 980 and cast_seen == [2],
		"an area skill hits every enemy for power x damage")
	_check(is_equal_approx(float(sb.enemies[1].cd), foe_cd + 1.0), "skill stun delays the enemy's next attack")
	_check(not sb.use_skill(0) and is_equal_approx(float(sb.next_skill(0).cd), 5.0), "a used skill waits for its cooldown")
	sb.party[0].cd = 0.05
	sb.party[0].skills[0].cd = 0.0
	sb.step(0.1)
	_check(cast_seen.size() == 2, "a ready skill replaces the basic attack on the attack turn")

	# ── 패널 전투 효과 ──
	var b := DungeonPanelBattle.new()
	b.setup([_unit(["f"])], [_foe()], 1)
	_check(b.log_lines.any(func(l): return l.kind == "rune" and str(l.text).contains("불의 룬")), "battle log announces the active runes")
	b._hit(b.party[0], b.enemies[0])
	_check(int(b.enemies[0].hp) == 990 and int(b.enemies[0].burn_dps) == 3, "fire rune hit sets a 30%% burn (%d)" % int(b.enemies[0].get("burn_dps", 0)))
	b.party[0].cd = 100.0
	b.step(3.05)
	_check(float(b.enemies[0].burn_left) <= 0.0 and int(b.enemies[0].burn_dps) == 0 and int(b.enemies[0].hp) == 981, "burn deals exactly three ticks before expiring")
	b = DungeonPanelBattle.new()
	b.setup([_unit(["f"])], [_foe()], 1)
	b._hit(b.party[0], b.enemies[0])
	b.party[0].cd = 100.0
	b.step(0.03)
	b.step(3.07)
	b._hit(b.party[0], b.enemies[0])
	b.step(0.97)
	_check(int(b.enemies[0].hp) == 971, "a fresh burn waits one full second after the previous burn expires")
	var armored := _unit(["w"])
	armored.potions = ["iron_skin_tonic", "iron_skin_tonic"]
	b = DungeonPanelBattle.new()
	b.setup([armored], [_foe(1000, 100)], 1)
	var rng_before := b._rng.state
	b._hit(b.enemies[0], b.party[0])
	_check(int(b.party[0].hp) == 920 and b.potions_used == 1 and b.party[0].potions == ["iron_skin_tonic"], "one iron skin consumed per battle and spare preserved (%d)" % int(b.party[0].hp))
	_check(b._rng.state == rng_before, "a hit without blindness does not consume a random roll")

	b = DungeonPanelBattle.new()
	b.setup([_unit([])], [_foe()], 1)
	_check(is_equal_approx(float(b.party[0].interval), 1.0) and b.party[0].rune_fx.is_empty(), "a mercenary without runes fights as before")
	b.party[0].cd = 100.0
	b.enemies[0].cd = 100.0
	b.step(DungeonPanelBattle.MAX_TIME + 0.1)
	_check(b.result == DungeonPanelBattle.Result.VICTORY and b.enemies[0].alive, "ordinary enemies can still withdraw at the battle time limit")

	# ── 던전 보상 → 보관 → 장착 → 다음 원정 ──
	var time := root.get_node("GameTime")
	time.set_auto_advance(false)
	time._phase = time.Phase.DAY
	time._elapsed = 0.0
	var ex: Node = root.get_node("DungeonExpedition")
	ex.set_auto_explore(false)
	ex.set_process(false)
	var main := (load("res://scenes/main_3d.tscn") as PackedScene).instantiate()
	root.add_child(main)
	current_scene = main
	for i in 40:
		await process_frame
	var save := get_first_node_in_group("save_game_3d")
	var res: Node = root.get_node("VillageResources")
	var roster: Node = root.get_node("MercenaryRoster")
	root.get_node("DungeonManager").create_dungeon("ne_ruins")
	var hero := MercenaryData.new("rune_hero", "룬 용사", MercenaryData.MercClass.SWORDSMAN)
	hero.max_hp = 5000
	hero.attack_damage = 500
	roster.add_mercenary(hero)
	var before := {}
	for id in Runes3D.BASE:
		before[id] = res.get_amount(Runes3D.res_key(id))
	ex.begin_draft("ne_ruins")
	ex.draft_add("rune_hero")
	ex.set_retreat_ratio(0.0)
	_check(ex.depart() == "", "expedition departs")
	var random_state: int = ex._rng.state
	var seen := {}
	for sample in 64:
		ex._rng.seed = sample + 1
		for kind in [DungeonNodeMap.ELITE, DungeonNodeMap.TREASURE, DungeonNodeMap.BATTLE]:
			ex.node_loot.clear()
			ex._roll_loot(kind)
			if kind == DungeonNodeMap.ELITE:
				_check_quiet(ex.node_loot.keys().filter(func(id): return str(id).begins_with("rune_")).size() == 1, "every elite drops one rune")
				seen[[ex.node_loot.has("ghost_essence"), ex.node_loot.has("mana_crystal")]] = true
			elif kind == DungeonNodeMap.TREASURE:
				seen[int(ex.node_loot.get("runebloom", 0))] = true
			elif ex.node_loot.has("arcane_dust"):
				seen["dust"] = true
	ex.node_loot.clear()
	ex._roll_loot(DungeonNodeMap.BOSS)
	_check(ex.node_loot.keys().filter(func(id): return str(id).begins_with("rune_")).size() == 2, "a boss drops two different runes")
	_check(seen.size() == 8, "every elite drops a rune; essence/crystal independent rolls, treasure 0/1/2 blooms and battle dust")
	ex.node_loot.clear()
	ex.node_log.clear()
	ex._rng.state = random_state
	_check(save != null and save.save_block_reason().contains("귀환"), "the expedition blocks saving while the party is away")
	ex.step(20.5)
	_check(_enter_boss(ex), "the first expedition reaches the real boss node")
	_finish_node(ex)
	var carried_runes: Array = ex.loot.keys().filter(func(k): return str(k).begins_with("rune_"))
	_check(ex.boss_cleared and not carried_runes.is_empty(), "the boss drops a rune into the carried loot")
	var carried_id := str(carried_runes[0]) if not carried_runes.is_empty() else ""
	_check(ex.loot_name(carried_id).ends_with("룬"), "loot shows the rune's name")
	_check(load("res://scripts/item_icons.gd").texture_for(carried_id) != null, "loot rune has an item icon")
	_check(int(ex.loot.get("mana_crystal", 0)) >= 1 and ex.loot_name("mana_crystal") == "마력 결정", "the boss also drops a mana crystal (rune material)")
	var initial_amount := int(before.get(carried_id.trim_prefix("rune_"), 0))
	var carried_amount := int(ex.loot.get(carried_id, 0))
	_check(res.get_amount(carried_id) == initial_amount, "the carried boss rune is unavailable in village stock until return")
	var stocks: Dictionary = res._amounts.duplicate()
	var cap: int = res.get_capacity(carried_id)
	res.set_capacity(carried_id, initial_amount)
	ex.step(21.0)
	_check(res._amounts == stocks and ex.loot.get(carried_id) == carried_amount and ex.state == ex.State.RETURNING, "no partial credit on full stock, rewards retained for retry")
	res.set_capacity(carried_id, cap)
	ex.step(21.0)
	var settled: Dictionary = res._amounts.duplicate()
	ex._arrive(false)
	_check(res._amounts == settled, "duplicate arrival cannot grant rewards twice")
	_check(carried_amount > 0 and res.get_amount(carried_id) == initial_amount + carried_amount, "return credits each carried rune only once")
	var got := ""
	for id in Runes3D.BASE:
		if res.get_amount(Runes3D.res_key(id)) > int(before[id]):
			got = id
	_check(got != "" and Runes3D.stock(self).has(got), "the rune reaches the village rune stock on return")
	time._phase = time.Phase.DAY
	time.phase_changed.emit(time.Phase.DAY, 2)
	await process_frame
	var result: Dictionary = Runes3D.equip(self, hero, got, false)
	_check(result.get("ok", false) and Runes3D.equipped(hero) == [got], "the dungeon rune is equipped from stock (%s)" % str(result))
	var saved_rune_stock := Runes3D.stock(self)
	var slot := "test_dungeon_rune_%d" % Time.get_ticks_usec()
	if save != null:
		var saved: bool = save.save_slot(slot)
		_check(saved, "the returned expedition and equipped rune can be saved")
		if saved:
			Runes3D.unequip(self, hero, 0)
			_check(save.load_slot_now(slot), "the save loads after changing the equipped rune")
			DirAccess.remove_absolute(ProjectSettings.globalize_path(save.slot_path(slot)))
			hero = roster.get_mercenary("rune_hero")
			_check(Runes3D.equipped(hero) == [got] and Runes3D.stock(self) == saved_rune_stock, "reloading restores the earned rune and village stock without duplication")
	time._phase = time.Phase.DAY
	time._elapsed = 0.0
	# 폐허는 오늘 정복했으니 열린 묘실로 간다.
	ex.begin_draft("ne_crypt")
	ex.draft_add("rune_hero")
	var second := str(ex.depart())
	_check(second == "", "second expedition departs: " + second)
	ex.step(20.5)
	ex.enter_node(ex.choices()[0])
	_check(ex.battle != null and ex.battle.party[0].runes == [got] and not ex.battle.party[0].rune_fx.is_empty(), "the equipped rune is carried into the next dungeon battle")
	_finish_node(ex)
	_check(ex.node_log.any(func(l): return l.kind == "rune"), "the node log shows the rune taking effect")
	if _enter_boss(ex):
		var carried_before: Dictionary = ex.loot.duplicate()
		var nodes_before: int = ex.nodes_cleared
		var boss_battle: DungeonPanelBattle = ex.battle
		for unit in boss_battle.party + boss_battle.enemies:
			unit.cd = 100.0
		ex.step((DungeonPanelBattle.MAX_TIME + 0.1) / boss_battle.pace)
		var boss_alive := boss_battle.enemies.any(func(enemy): return enemy.kind == "warden" and enemy.alive)
		_check(boss_alive and boss_battle.result == DungeonPanelBattle.Result.RETREAT and ex.state == ex.State.RETURNING
			and not ex.boss_cleared and ex.nodes_cleared == nodes_before and ex.loot == carried_before,
			"a living boss at the time limit sends the party home without clearing the boss or granting its rune")
		ex.step(21.0)
		_check(ex.state == ex.State.IDLE and ex.last_summary.get("returned", false) and not ex.last_summary.get("boss", false)
			and ex.last_summary.get("loot", {}) == carried_before, "returning keeps previously earned loot and does not count a boss clear")
	else:
		_check(false, "the second expedition reaches the actual boss for the time-limit test")

	ex.reset()
	main.queue_free()
	await process_frame
	await process_frame
	print("RESULT: %d checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)
