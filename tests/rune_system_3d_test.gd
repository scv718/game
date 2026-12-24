extends SceneTree

## 2026-12-23 룬 재기획 첫 버전: 이름표·합치기 규칙·슬롯, 용병 창에서 끼우기(저절로 합쳐지지 않음), HUD 공방 창, 오오라, 부대장 룬이 부대원에게 절반,
## 망령이 룬을 가져와 떨구고, 아침까지 못 잡으면 원소 절반이 돌아온다. 효과 수치는 rune_actions_3d_test, 제단·저장은 rune_workshop_3d_test.

var checks := 0
var failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
	print(("PASS: " if condition else "FAIL: ") + message)


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _merc(id: String, cls: int, grade: String) -> MercenaryData:
	var m := MercenaryData.new(id, "룬 " + id, cls)
	m.set_meta("grade", grade)
	m.max_hp = 300
	m.attack_damage = 40
	return m


func _btn(hud: Node, name: String) -> Button:
	return hud.context.find_child(name, true, false) as Button


func _foe(world: Node, pos: Vector3, hp := 5000) -> EnemyActor3D:
	var e: EnemyActor3D = load("res://scenes/enemy_3d.tscn").instantiate()
	e.setup("rune_foe_%d" % randi(), "허수아비 적", "west")
	e.records_death = false
	e.max_hp = hp
	world.add_child(e)
	e.global_position = pos
	e.current_hp = hp
	e.set_physics_process(false)
	return e


func _run() -> void:
	# ── 순수 규칙 ──
	Runes3D.Config.on = false   # 새 기능을 끈 첫 버전의 상태. 켠 상태는 rune_mix_3d_test와 rune_react_3d_test가 본다.
	_check(Runes3D.live_ids().size() == 14 and Runes3D.DEFS.size() == 24, "switched off, only the first 14 runes work")
	for a in Runes3D.BASE:
		for b in Runes3D.BASE:
			var id := Runes3D.combine([a, b])
			_check(Runes3D.is_rune(id) and Runes3D.combine([b, a]) == id and Runes3D.elements_of(id).size() == 2, "%s + %s → %s, in any order" % [a, b, id])
	_check(Runes3D.combine(["fw", "f"]) == "" and Runes3D.combine(["fw", "ae", "ff"]) == "", "combinations without a finished rune give nothing yet")
	_check(Runes3D.hint("ff") == "불 원소만 들었다 · 피해 쪽" and Runes3D.hint("fw") == "원소가 고르다 · 뜻밖의 것" and Runes3D.page_of("ff") == "f" and Runes3D.page_of("ae") == "=", "hints describe the character without naming the rune")
	_check(Runes3D.elements_of("someday_special").is_empty() and Runes3D.name_of("someday_special") == "someday_special", "an id that is not made of elements is not read as letters")
	_check(Runes3D.slot_count(_merc("a", 0, "common"), false) == 2 and Runes3D.slot_count(_merc("b", 0, "legendary"), false) == 3 and Runes3D.slot_count(_merc("c", 0, "legendary"), true) == 1, "slots: elite 2, epic/legendary 3, leader 1")
	_check(Runes3D.effects_for(["f"], Runes3D.SQUAD_SHARE).f == 0.5, "a leader's rune reaches the squad at half strength")
	for id in Runes3D.DEFS:
		_check(load("res://scripts/item_icons.gd").texture_for(Runes3D.res_key(id)) != null, "%s has an icon" % id)

	var time := root.get_node("GameTime")
	time.set_auto_advance(false)
	var main: Node = load("res://scenes/main_3d.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	await _frames(60)
	var res := root.get_node("VillageResources")
	var smith := Runes3D.find_smith(self)
	_check(smith != null and smith.is_inside_tree(), "the town has a rune workshop")
	_check(ResourceLoader.exists("res://assets/production/lowpoly_services/runesmith.glb"), "the workshop has its own Blender model")

	# ── 룬 공방: 합성만 한다(기본 룬은 던전에서) ──
	var hud := get_first_node_in_group("command_hud_3d")
	hud._building_selected(smith.find_child("Interact", true, false))
	for id in ["gold", "stone", "wood"]:
		res.add(id, 2000)
	res.add("arcane_dust", 20)
	res.add("runebloom", 20)  # 2026-12-11 합성 비용에 룬 재료가 들어갔다(Runes3D.FUSE_COST)
	res.add("mana_crystal", 5)
	hud._refresh_context()
	var presses: Array = hud.context.find_children("*", "Button", true, false).filter(func(b): return b.name.begins_with("Rune") and not b.disabled and b.name != "RuneAltarButton")
	_check(presses.is_empty() and hud.context.find_children("RuneCarve*", "", true, false).is_empty(), "gold and materials alone cannot make a rune (%s)" % [presses])
	_check((hud.context.find_child("RuneSourceHint", true, false) as Label).text.contains("던전"), "the window says basic runes come from dungeons")
	for id in Runes3D.BASE:
		res.add(Runes3D.res_key(id), 1)  # 던전 전리품
	hud._refresh_context()
	_check((hud.context.find_child("RuneCodexLine", true, false) as Label).text.contains("4 / 14"), "basic runes are known from the start")

	# ── 끼우기: 저절로 합쳐지지 않는다 ──
	var roster := root.get_node("MercenaryRoster")
	var hero := _merc("rune_hero", MercenaryData.MercClass.SWORDSMAN, "rare")
	roster.add_mercenary(hero)
	await _frames(2)
	hud.selected_building = null
	hud.selected_id = hero.id
	hud._refresh_context()
	# 2026-12-03 UI: 룬 끼우기는 HUD 선택 창이 아니라 용병 상세창(룬 탭)에서 한다.
	_check(hud.context.find_child("RuneSummary", true, false) != null, "the HUD window shows a rune summary line")
	var detail: Node = load("res://scripts/merc_detail_window_3d.gd").open_in(self, hero.id)
	await _frames(2)
	var dbtn := func(n: String) -> Button: return detail.find_child(n, true, false) as Button
	var eq: Button = dbtn.call("RuneEquip_f")
	_check(eq != null and eq.tooltip_text.contains("30%"), "the mercenary window lists runes to equip with their effect")
	eq.pressed.emit()
	dbtn.call("RuneEquip_w").pressed.emit()
	_check(Runes3D.equipped(hero) == ["f", "w"] and Runes3D.active(self, hero) == ["f", "w"], "two runes work side by side without reacting (%s)" % [Runes3D.equipped(hero)])
	_check(not Runes3D.is_known(self, "fw"), "equipping does not discover a combination")
	_check(dbtn.call("RuneEquip_a") == null, "a full rune slot hides the equip list")
	var fx_label: Label = detail.find_child("RuneEffects", true, false)
	_check(fx_label != null and fx_label.text.contains("불의 룬") and fx_label.text.contains("물의 룬"), "the window shows both effects")
	dbtn.call("RuneSlot1").pressed.emit()
	_check(Runes3D.equipped(hero) == ["f"] and Runes3D.stock(self).get("w", 0) == 1, "clicking a slot returns the rune to the stock")
	res.add("rune_f", 1)
	_check(not Runes3D.equip(self, hero, "f", false).ok, "a second copy of the same rune cannot be equipped")
	dbtn.call("RuneEquip_w").pressed.emit()
	detail.close()

	# ── 업그레이드는 다음 조합이 준비될 때까지 잠긴다 ──
	hud._building_selected(smith.find_child("Interact", true, false))
	var up := _btn(hud, "RunesmithUpgradeButton")
	_check(up != null and up.disabled and up.tooltip_text.contains("룬 3개") and not Runes3D.upgrade(self), "the workshop upgrade is locked with a reason (%s)" % up.tooltip_text)

	# ── 전투 효과 ──
	time.advance(time.get_phase_duration() + 0.1)
	await _frames(10)
	var world := get_first_node_in_group("world3d")
	var scene: PackedScene = load("res://scenes/mercenary_3d.tscn")
	var fighter := _merc("rune_fighter", MercenaryData.MercClass.SWORDSMAN, "rare")
	fighter.set_meta("runes", "f,af")
	var a: MercenaryActor3D = scene.instantiate()
	a.merc_data = fighter
	world.add_child(a)
	a.global_position = FortressLayout3D.spread3(Vector3(-60, 0, 120))
	a.set_physics_process(false)
	await _frames(2)
	var aura: RuneAura3D = a.get_node_or_null("RuneAura")
	_check(aura != null and aura._flames.size() == 2, "mana motes per element of the active runes (%d)" % (aura._flames.size() if aura else 0))
	var foe := _foe(world, a.global_position + Vector3(1.5, 0, 0))
	a._target = foe
	a._attack_cd = 0.0
	a._attack_step()
	_check(foe.get_node_or_null("RuneBurn") != null, "a real basic attack triggers the rune")
	var hp_after_hit := foe.current_hp
	await create_timer(1.4).timeout
	_check(foe.current_hp < hp_after_hit, "the burn keeps hurting (%d → %d)" % [hp_after_hit, foe.current_hp])

	# 부대장 룬 → 부대원
	var squads: SquadRoster3D = get_first_node_in_group("squad_roster_3d")
	var soldier: MercenaryActor3D = scene.instantiate()
	soldier.merc_data = _merc("rune_soldier", MercenaryData.MercClass.SWORDSMAN, "common")
	soldier.add_to_group("squad_actors_3d")
	world.add_child(soldier)
	soldier.apply_squad_runes(["f"])
	var faint: RuneAura3D = soldier.get_node_or_null("RuneAura")
	_check(soldier.rune_fx.get("f", 0.0) == 0.5 and faint != null and faint.faint, "squad soldiers carry their leader's rune at half strength (faint aura)")
	soldier.queue_free()

	# ── 망령: 룬을 가져오고 떨군다 ──
	fighter.set_meta("runes", "f,ew")
	a.refresh_runes()
	a.die()
	_check(Runes3D.equipped(fighter).is_empty(), "a dead mercenary loses its runes")
	var ledger := root.get_node("DeathLedger")
	var rec: DeathRecord = null
	for r in ledger.get_all_records():
		if r.source_uid == "rune_fighter":
			rec = r
	_check(rec != null and str(rec.get_metadata().get("runes", "")) == "f,ew", "the death record keeps the runes for the ghost")
	var ghost: GhostActor3D = load("res://scenes/ghost_3d.tscn").instantiate()
	ghost.setup_ghost("ghost_rune", "망령", "west", rec.record_id if rec else "", "rune_fighter")
	ghost.apply_runes(str(rec.get_metadata().get("runes", "")) if rec else "")
	world.add_child(ghost)
	ghost.global_position = Vector3(-70, 0, 120)
	await _frames(2)
	_check(ghost.get_node_or_null("RuneAura") != null and ghost.rune_fx == {"f": 1.0, "ew": 1.0} and ghost.armor == 1.0, "the ghost returns with the same runes and aura")
	var fire_before: int = res.get_amount("rune_f")
	ghost.take_damage(999999)
	await _frames(2)
	_check(res.get_amount("rune_f") == fire_before + 1 and res.get_amount("rune_ew") == 1, "killing the ghost drops its runes back to the stock")
	var late: GhostActor3D = load("res://scenes/ghost_3d.tscn").instantiate()
	late.setup_ghost("ghost_late", "망령", "west", "", "nobody")
	late.apply_runes("ff,ew,a")
	world.add_child(late)
	var mix: Node = get_first_node_in_group("ghost_spawn_mix")
	mix._spawned_ghosts.append(late)
	var letters := func() -> int: return Runes3D.BASE.reduce(func(sum, id): return sum + res.get_amount(Runes3D.res_key(id)), 0)
	var before_dawn: int = letters.call()
	mix._despawn_ghosts()
	_check(letters.call() == before_dawn + 3, "a ghost that survives the night leaves half of its five elements, rounded up")
	await _frames(2)
	_check(letters.call() == before_dawn + 3, "leaving gives the runes back only once")

	# ── 저장 ──
	var save := get_first_node_in_group("save_game_3d")
	if save == null:
		save = main.find_child("SaveGame3D", true, false)
	if save != null:
		var data: Dictionary = save.capture()
		_check(int(data.resources.get("rune_ew", 0)) == 1, "runes are saved")
		var hero_entry: Dictionary = (data.mercs as Array).filter(func(m): return m.get("id", "") == "rune_hero").front()
		_check(str(hero_entry.__meta.get("runes", "")) == "f,w", "equipped runes are saved with the mercenary")
	else:
		_check(false, "save node found")
	print("RUNE_SYSTEM_ASSERTIONS=%d/%d" % [checks - failures, checks])
	print("RUNE_SYSTEM_RESULT=" + ("PASS" if failures == 0 else "FAIL"))
	quit(0 if failures == 0 else 1)
