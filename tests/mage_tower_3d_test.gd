extends SceneTree

## 마력탑(MageTower3D): 건설·마법사 전용 배치/해제·밤 구슬 범위 공격·출전 제외·붕괴·HUD 창·저장/불러오기.

const SLOT := "test_mage_tower"

var checks := 0
var failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
	print(("PASS: " if condition else "FAIL: ") + message)


func _boot() -> Node:
	var main: Node = load("res://scenes/main_3d.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	for i in 30:
		await process_frame
	var service: Node = get_first_node_in_group("save_game_3d")
	while service == null or not service.is_ready():
		await process_frame
		service = get_first_node_in_group("save_game_3d")
	return main


func _enemy_near(pos: Vector3, hp: int) -> Node3D:
	var enemy: Node3D = (load("res://scenes/enemy_3d.tscn") as PackedScene).instantiate()
	enemy.setup("mage_tower_enemy_%d" % randi(), "Raider", "west")
	get_first_node_in_group("world3d").add_child(enemy)
	enemy.global_position = pos
	enemy.max_hp = hp
	enemy.current_hp = hp
	enemy.set_physics_process(false)
	return enemy


func _mage_towers() -> Array:
	return WatchTower3D.towers(self).filter(func(t): return t is MageTower3D)


func _run() -> void:
	var time := root.get_node("GameTime")
	time.set_auto_advance(false)
	var res := root.get_node("VillageResources")
	var mercs := root.get_node("MercenaryRoster")
	var main_a: Node = await _boot()
	var plain_towers := WatchTower3D.towers(self).size()

	# ── 건설 ──
	res.add("wood", 100)
	res.add("stone", 100)
	var builder: Node = get_first_node_in_group("town_builder_3d")
	_check("mage_tower" in TownBuilder3D.MODES and builder.begin("mage_tower"), "mage tower is in the build tool")
	var spot := FortressLayout3D.spread3(Vector3(-60, 0, 120))
	builder.update_preview(spot)
	_check(builder.preview_state().get("model", false), "build preview shows the mage tower model")
	var stone: int = res.get_amount("stone")
	var wood: int = res.get_amount("wood")
	_check(builder.click_at(spot) and _mage_towers().size() == 1, "built a mage tower")
	_check(res.get_amount("stone") == stone - 40 and res.get_amount("wood") == wood - 20, "mage tower costs wood 20 · stone 40 (temp)")
	builder.cancel()
	var tower: MageTower3D = _mage_towers()[0]
	_check(tower.get_parent().get_meta("town_kind", "") == "mage_tower" and tower.get_parent().is_in_group("movable_3d"), "mage tower root is a movable town building")
	_check(tower.title() == "마력탑" and tower.name == "WatchTower", "mage tower shares the watchtower node path for save/repair")
	await process_frame
	_check(tower.get_node_or_null("DamagePresentation") != null and tower._tower_model() != null, "damage states attached to the mage tower model")

	# ── 배치: 마법사만 ──
	var mage := MercenaryData.new("mt_mage", "마법사 엘", MercenaryData.MercClass.MAGE)
	mage.set_meta("grade", "common")
	mage.attack_damage = 20
	mercs.add_mercenary(mage)
	var archer := MercenaryData.new("mt_archer", "궁수 리아", MercenaryData.MercClass.ARCHER)
	mercs.add_mercenary(archer)
	_check(not tower.add_soldier() and tower.soldier_block_reason().contains("마법사"), "soldiers cannot climb a mage tower")
	_check(tower.eligible_elites().has(mage) and not tower.eligible_elites().has(archer), "only mages are eligible")
	_check(not tower.station_elite("mt_archer") and tower.station_block_reason("mt_archer").contains("마법사"), "archer refused with a reason")
	_check(not tower._orb_light.visible, "orb is dark without a mage")
	_check(tower.station_elite("mt_mage") and tower.get_elite() == mage, "mage stationed")
	tower._update_orb()
	_check(tower._orb_light.visible, "orb lights up with a mage")
	_check(WatchTower3D.garrisoned_ids(self).has("mt_mage"), "stationed mage counts as tower garrison")
	_check(tower.unstation_elite() and tower.elite_id == "", "mage can be taken down by day")
	var prep: Node = load("res://scripts/night_prep_3d.gd").service(self)
	_check(prep.total_of("charge") == 0 and prep.fill("charge") == 0, "a tower without a mage cannot be charged")
	tower.station_elite("mt_mage")
	res.add("arcane_dust", 2)
	_check(prep.fill("charge") == 1 and res.get_amount("arcane_dust") == 0, "charging one tower takes 2 arcane dust")

	# ── HUD 창 ──
	var hud := get_first_node_in_group("command_hud_3d")
	if hud == null:
		for n in root.find_children("*", "CanvasLayer", true, false):
			if n.has_method("_refresh_context"):
				hud = n
	if hud != null:
		hud.selected_building = tower
		hud._refresh_context()
		await process_frame
		var texts: Array = hud.context.find_children("*", "Label", true, false).map(func(l): return l.text)
		var buttons: Array = hud.context.find_children("*", "Button", true, false).map(func(b): return b.text)
		_check(texts.has("마력탑"), "HUD window titled 마력탑")
		_check(texts.any(func(t): return t.contains("마력 구슬")), "HUD shows the orb attack line")
		_check(buttons.has("탑에서 내리기") and not buttons.any(func(t): return t.contains("일반병")), "HUD offers unstation, no soldier buttons")
	else:
		_check(false, "HUD found")

	# ── 밤: 출전 제외 + 구슬 범위 공격 ──
	time._phase = time.Phase.NIGHT
	_check(not tower.unstation_elite(), "garrison changes are day-only")
	var roster3d: Node = get_first_node_in_group("mercenary_roster_3d")
	mage.set_defense_zone(MercenaryData.DefenseZone.WEST)
	main_a.get_node("MercenaryHireSync3D")._sync()
	roster3d.spawn_night_actors()
	_check(roster3d.get_actor("mt_mage") == null, "tower mage does not also spawn on the ground")
	roster3d.despawn_night_actors()
	var o := tower.orb_position()
	var a := _enemy_near(Vector3(o.x + 20.0, 0, o.z), 500)
	var b := _enemy_near(Vector3(o.x + 21.5, 0, o.z + 1.0), 500)
	var c := _enemy_near(Vector3(o.x + 20.0 + MageTower3D.ORB_SPLASH + 3.0, 0, o.z), 500)
	EnemyGrid3D.invalidate()
	_check(tower.fire_elite() == 2, "orb hits the target and its neighbour")
	_check(a.current_hp == 480 and b.current_hp == 480, "splash damage = attack x ORB_POWER (%d, %d)" % [a.current_hp, b.current_hp])
	_check(c.current_hp == 500, "enemy outside the splash is untouched")
	for e in [a, b, c]:
		e.queue_free()
	await process_frame
	prep._on_phase_changed(time.Phase.NIGHT, time.get_day_number())   # 해가 진 것으로: 넣어 둔 충전이 든다
	var charged := _enemy_near(Vector3(o.x + 20.0, 0, o.z), 500)
	EnemyGrid3D.invalidate()
	tower.fire_elite()
	_check(charged.current_hp == 460, "a charged tower hits twice as hard (%d)" % charged.current_hp)
	charged.queue_free()
	await process_frame
	var far := _enemy_near(Vector3(o.x + MageTower3D.ORB_RANGE + 6.0, 0, o.z), 500)
	EnemyGrid3D.invalidate()
	_check(tower.fire_elite() == 0 and far.current_hp == 500, "no shot beyond orb range")
	var near := _enemy_near(Vector3(o.x + 10.0, 0, o.z), 5000)
	EnemyGrid3D.invalidate()
	tower._elite_cd = 0.0
	tower._physics_process(0.016)
	_check(near.current_hp < 5000, "night tick fires the orb automatically")

	# ── 붕괴 ──
	SiegeTarget3D.damage(tower, 99999)
	_check(SiegeTarget3D.is_destroyed(tower) and not tower.is_active(), "mage tower can be destroyed")
	tower._update_orb()
	_check(not tower._orb.visible, "orb disappears with the ruined tower")
	var hp_before: int = near.current_hp
	tower._elite_cd = 0.0
	tower._skill_cds = {}
	tower._physics_process(0.016)
	_check(near.current_hp == hp_before, "a ruined tower does not fire")
	_check(tower.elite_id == "mt_mage", "mage keeps the posting while the tower is down")
	SiegeTarget3D.reset(tower)
	tower.set_visual_integrity(1.0)
	time._phase = time.Phase.DAY
	for e in [far, near]:
		e.queue_free()

	# ── 저장 ──
	var tower_pos: Vector3 = tower.get_parent().global_position
	var service: Node = get_first_node_in_group("save_game_3d")
	_check(service.save_slot(SLOT), "saved with mage tower")
	main_a.queue_free()
	await process_frame
	await process_frame
	await _boot()
	service = get_first_node_in_group("save_game_3d")
	service.load_slot_now(SLOT)
	await process_frame
	var loaded := _mage_towers()
	_check(loaded.size() == 1 and WatchTower3D.towers(self).size() == plain_towers + 1, "mage tower restored as a mage tower (%d)" % loaded.size())
	_check(not loaded.is_empty() and loaded[0].elite_id == "mt_mage", "stationed mage restored")
	_check(not loaded.is_empty() and loaded[0].get_parent().global_position.distance_to(tower_pos) < 0.5, "position restored")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SaveGame3D.slot_path(SLOT)))

	print("MAGE_TOWER checks=%d failures=%d" % [checks, failures])
	print("MAGE_TOWER_RESULT=" + ("PASS" if failures == 0 else "FAIL"))
	quit(1 if failures > 0 else 0)
