extends SceneTree

## 2026-11-18 룬 시스템: 상반 룬 반응(불+물=수증기, 바람+대지=모래폭풍), 장착 반응 → 도감, 룬 공방(새기기·합성·상위 합성),
## 슬롯(정예 2/3, 부대장 1), 전투 효과(화상·둔화·바람·대지·안개), 오오라, 부대장 룬이 부대원에게 절반, 망령이 룬을 가져오고 떨군다, 저장.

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
	_check(Runes3D.resolve(["fire", "water"]).active == ["steam"], "fire + water react into steam (not both effects)")
	_check(Runes3D.resolve(["wind", "earth"]).active == ["sandstorm"], "wind + earth react into a sandstorm")
	_check(Runes3D.resolve(["fire", "wind"]).active == ["fire", "wind"] and Runes3D.resolve(["fire", "wind"]).reactions.is_empty(), "non-opposing runes both work")
	_check(Runes3D.resolve(["fire", "water", "fire"]).active.has("fire") and Runes3D.resolve(["fire", "water", "fire"]).active.has("steam"), "a leftover rune stays after a reaction")
	_check(Runes3D.slot_count(_merc("a", 0, "common"), false) == 2 and Runes3D.slot_count(_merc("b", 0, "legendary"), false) == 3 and Runes3D.slot_count(_merc("c", 0, "legendary"), true) == 1, "slots: elite 2, epic/legendary 3, leader 1")
	_check(Runes3D.effects_for(["fire"], Runes3D.SQUAD_SHARE).fire == 0.5, "a leader's rune reaches the squad at half strength")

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

	# ── 룬 공방: 새기기 ──
	var hud := get_first_node_in_group("command_hud_3d")
	hud._building_selected(smith.find_child("Interact", true, false))
	var carve := _btn(hud, "RuneCarve_fire")
	_check(carve != null and carve.disabled, "carving needs materials (%s)" % (carve.tooltip_text if carve else "none"))
	for id in ["gold", "stone", "wood"]:
		res.add(id, 2000)
	res.add("arcane_dust", 20)
	res.add("runebloom", 20)  # 2026-12-11 합성 비용에 룬 재료가 들어갔다(Runes3D.FUSE_COST)
	res.add("mana_crystal", 5)
	hud._refresh_context()
	carve = _btn(hud, "RuneCarve_fire")
	_check(carve != null and not carve.disabled, "the workshop window can carve a fire rune")
	carve.pressed.emit()
	_btn(hud, "RuneCarve_water").pressed.emit()
	_btn(hud, "RuneCarve_wind").pressed.emit()
	_btn(hud, "RuneCarve_earth").pressed.emit()
	_check(Runes3D.stock(self) == {"fire": 1, "water": 1, "wind": 1, "earth": 1}, "carving fills the rune stock (%s)" % Runes3D.stock(self))
	var fuse := _btn(hud, "RuneFuse_steam")
	_check(fuse != null and fuse.disabled and fuse.text.begins_with("???"), "unknown reactions are hidden and cannot be fused")

	# ── 장착 반응 → 도감 ──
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
	var eq: Button = dbtn.call("RuneEquip_fire")
	_check(eq != null, "the mercenary window lists runes to equip")
	var wind_button: Button = dbtn.call("RuneEquip_wind")
	_check(wind_button != null and wind_button.tooltip_text.contains("공격 간격 -20%"), "the wind rune tooltip describes the actual attack interval reduction")
	eq.pressed.emit()
	dbtn.call("RuneEquip_water").pressed.emit()
	_check(Runes3D.equipped(hero) == ["fire", "water"], "two runes are equipped (%s)" % [Runes3D.equipped(hero)])
	_check(Runes3D.is_known(self, "steam"), "equipping fire + water discovers steam in the codex")
	_check(hud.event_items.any(func(e): return str(e.text).contains("수증기")), "a discovery event is shown")
	_check(dbtn.call("RuneEquip_wind") == null, "a full rune slot hides the equip list")
	var fx_label: Label = detail.find_child("RuneEffects", true, false)
	_check(fx_label != null and fx_label.text.contains("수증기"), "the window shows the reaction effect, not fire and water")
	dbtn.call("RuneSlot1").pressed.emit()
	_check(Runes3D.equipped(hero) == ["fire"] and Runes3D.stock(self).get("water", 0) == 1, "clicking a slot returns the rune to the stock")
	dbtn.call("RuneEquip_water").pressed.emit()
	detail.close()

	# ── 합성: Lv.2 ──
	hud._building_selected(smith.find_child("Interact", true, false))
	fuse = _btn(hud, "RuneFuse_steam")
	_check(fuse.disabled and fuse.tooltip_text.contains("Lv.2"), "fusing needs workshop Lv.2 (%s)" % fuse.tooltip_text)
	_btn(hud, "RunesmithUpgradeButton").pressed.emit()
	_check(Runes3D.smith_level(self) == 2, "workshop Lv.2")
	Runes3D.carve(self, "fire")
	Runes3D.carve(self, "water")
	hud._refresh_context()
	fuse = _btn(hud, "RuneFuse_steam")
	_check(fuse != null and not fuse.disabled, "a discovered reaction can be fused (%s)" % fuse.tooltip_text)
	fuse.pressed.emit()
	_check(Runes3D.stock(self).get("steam", 0) == 1 and Runes3D.stock(self).get("fire", 0) == 0, "fusing turns fire + water into one steam rune")
	_check(Runes3D.fuse_block(self, "tempest").contains("Lv.3"), "upper fusion needs Lv.3")

	# ── 전투 효과 ──
	time.advance(time.get_phase_duration() + 0.1)
	await _frames(10)
	var world := get_first_node_in_group("world3d")
	var scene: PackedScene = load("res://scenes/mercenary_3d.tscn")
	var fighter := _merc("rune_fighter", MercenaryData.MercClass.SWORDSMAN, "rare")
	fighter.set_meta("runes", "fire,wind")
	var a: MercenaryActor3D = scene.instantiate()
	a.merc_data = fighter
	world.add_child(a)
	a.global_position = FortressLayout3D.spread3(Vector3(-60, 0, 120))
	a.set_physics_process(false)
	await _frames(2)
	var aura: RuneAura3D = a.get_node_or_null("RuneAura")
	_check(aura != null and aura._flames.size() == 2, "mana motes per active rune (%d)" % (aura._flames.size() if aura else 0))
	var foe := _foe(world, a.global_position + Vector3(1.5, 0, 0))
	var speed_before := foe.move_speed
	a._target = foe
	a._attack_cd = 0.0
	a._attack_step()
	_check(foe.get_node_or_null("RuneBurn") != null, "a fire rune hit sets the enemy on fire")
	var hp_after_hit := foe.current_hp
	await create_timer(1.4).timeout
	_check(foe.current_hp < hp_after_hit, "the burn keeps hurting (%d → %d)" % [hp_after_hit, foe.current_hp])
	_check(is_equal_approx(a._get_attack_interval(), fighter.attack_interval * 0.8), "a wind rune attacks faster")
	fighter.set_meta("runes", "water")
	a.refresh_runes()
	a._attack_cd = 0.0
	a._attack_step()
	_check(foe.move_speed < speed_before, "a water rune slows the enemy (%.2f < %.2f)" % [foe.move_speed, speed_before])
	fighter.set_meta("runes", "earth")
	a.refresh_runes()
	var hp0 := a.current_hp
	a.take_damage(100)
	_check(hp0 - a.current_hp == 80, "an earth rune cuts damage taken by 20%% (%d)" % (hp0 - a.current_hp))
	fighter.set_meta("runes", "steam")
	a.refresh_runes()
	a.current_hp = 100000
	var missed := 0
	for i in 400:
		var before := a.current_hp
		a.take_damage(1)
		if a.current_hp == before:
			missed += 1
	_check(missed > 60 and missed < 150, "steam fog makes about a quarter of hits miss (%d/400)" % missed)

	# 부대장 룬 → 부대원
	var squads: SquadRoster3D = get_first_node_in_group("squad_roster_3d")
	var soldier: MercenaryActor3D = scene.instantiate()
	soldier.merc_data = _merc("rune_soldier", MercenaryData.MercClass.SWORDSMAN, "common")
	soldier.add_to_group("squad_actors_3d")
	world.add_child(soldier)
	soldier.apply_squad_runes(["fire"])
	var faint: RuneAura3D = soldier.get_node_or_null("RuneAura")
	_check(soldier.rune_fx.get("fire", 0.0) == 0.5 and faint != null and faint.faint, "squad soldiers carry their leader's rune at half strength (faint aura)")
	soldier.queue_free()

	# ── 망령: 룬을 가져오고 떨군다 ──
	fighter.set_meta("runes", "fire,earth")
	a.refresh_runes()
	a.die()
	_check(Runes3D.equipped(fighter).is_empty(), "a dead mercenary loses its runes")
	var ledger := root.get_node("DeathLedger")
	var rec: DeathRecord = null
	for r in ledger.get_all_records():
		if r.source_uid == "rune_fighter":
			rec = r
	_check(rec != null and str(rec.get_metadata().get("runes", "")) == "fire,earth", "the death record keeps the runes for the ghost")
	var ghost: GhostActor3D = load("res://scenes/ghost_3d.tscn").instantiate()
	ghost.setup_ghost("ghost_rune", "망령", "west", rec.record_id if rec else "", "rune_fighter")
	ghost.apply_runes(str(rec.get_metadata().get("runes", "")) if rec else "")
	world.add_child(ghost)
	ghost.global_position = Vector3(-70, 0, 120)
	await _frames(2)
	_check(ghost.get_node_or_null("RuneAura") != null and ghost.rune_fx.has("fire") and ghost.armor < 1.0, "the ghost returns with the same runes and aura")
	var fire_before: int = res.get_amount("rune_fire")
	ghost.take_damage(999999)
	await _frames(2)
	_check(res.get_amount("rune_fire") == fire_before + 1 and res.get_amount("rune_earth") >= 1, "killing the ghost drops its runes back to the stock")

	# ── 저장 ──
	var save := get_first_node_in_group("save_game_3d")
	if save == null:
		save = main.find_child("SaveGame3D", true, false)
	if save != null:
		var data: Dictionary = save.capture()
		_check(int(data.resources.get("rune_steam", 0)) == 1 and int(data.resources.get("rune_known_steam", 0)) == 1, "runes and the codex are saved")
		var hero_entry: Dictionary = (data.mercs as Array).filter(func(m): return m.get("id", "") == "rune_hero").front()
		_check(str(hero_entry.__meta.get("runes", "")) == "fire,water", "equipped runes are saved with the mercenary")
	else:
		_check(false, "save node found")
	print("RUNE_SYSTEM_ASSERTIONS=%d/%d" % [checks - failures, checks])
	print("RUNE_SYSTEM_RESULT=" + ("PASS" if failures == 0 else "FAIL"))
	quit(0 if failures == 0 else 1)
