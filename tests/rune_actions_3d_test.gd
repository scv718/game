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


const RC := Runes3D.Combat
var world: Node3D
var enemies: Array = []


func _actor(look: String, cls: int, rune: String) -> MercenaryActor3D:
	var actor: MercenaryActor3D = load("res://scenes/mercenary_3d.tscn").instantiate()
	var m := _merc("rc_" + look, cls, "legendary")
	MercSprite3D.assign_look(m.id, look)
	m.level = 10
	m.set_meta("runes", rune)
	actor.merc_data = m
	actor.model_look = look
	world.add_child(actor)
	actor.set_physics_process(false)
	return actor


func _reset() -> void:
	for e in enemies:
		if is_instance_valid(e):
			e.remove_from_group("enemies_3d")
			e.queue_free()
	enemies.clear()
	for i in 4:
		var e := _foe(world, Vector3(3.0 + i * 0.8, 0, 0), 20000)
		e.armor = 1.0
		enemies.append(e)
	EnemyGrid3D.invalidate()


func _count(actor: Node) -> int:
	return RC.state(actor).get("actions", 0)


func _cast(actor: MercenaryActor3D, key: String) -> void:
	var cds := {}
	for entry in ElementSkills3D.unlocked(actor.merc_data):
		if entry.id != key:
			cds[entry.id] = 50.0
	var name := ElementSkills3D.try_cast(actor.merc_data, cds, Vector3.ZERO, 100, 24, world, actor)
	_check(name == ElementSkills3D.SKILLS[key].name, "live cast %s = %s" % [key, name])


func _run() -> void:
	root.get_node("GameTime").set_auto_advance(false)
	world = Node3D.new()
	root.add_child(world)
	var region := NavigationRegion3D.new()
	var nav := NavigationMesh.new()
	nav.vertices = PackedVector3Array([Vector3(-12, 0, -12), Vector3(12, 0, -12), Vector3(12, 0, 12), Vector3(-12, 0, 12)])
	nav.add_polygon(PackedInt32Array([0, 1, 2, 3]))
	region.navigation_mesh = nav
	world.add_child(region)
	var cam := Camera3D.new()
	world.add_child(cam)
	cam.position = Vector3(5, 14, 25)
	cam.look_at(Vector3.ZERO)
	cam.current = true
	_reset()
	var seo := _actor("crossbow_ranger", MercenaryData.MercClass.ARCHER, "sandstorm")
	_cast(seo, "bow_pierce")
	await create_timer(0.9).timeout
	_check(_count(seo) == 1 and enemies[1].current_hp < enemies[0].current_hp and enemies[3].current_hp < 20000, "Seo piercing arrow triggers one splash across four hits")
	var a := RC.action(seo)
	var hp: int = enemies[1].current_hp
	RC.direct(a, enemies[0], 100)
	_check(hp - enemies[1].current_hp == 25, "skill splash 25 percent")
	hp = enemies[1].current_hp
	RC.direct(RC.action(seo, false), enemies[0], 100)
	_check(hp - enemies[1].current_hp == 35, "basic splash 35 percent")
	hp = enemies[1].current_hp
	var empowered := RC.action(seo, false)
	empowered.base_damage = 100
	var primary_hp: int = enemies[0].current_hp
	RC.direct(empowered, enemies[0], 135)
	_check(primary_hp - enemies[0].current_hp == 135 and hp - enemies[1].current_hp == 35, "basic attack bonus does not multiply rune damage")
	_reset()
	var ran := _actor("navy_musketeer", MercenaryData.MercClass.ARCHER, "tempest")
	_check(RC.dodge(ran, ran.rune_fx, 0.19) and not RC.dodge(ran, ran.rune_fx, 0.2), "20 percent dodge charges tempest")
	_cast(ran, "r_barrage")
	enemies[0].queue_free()
	await create_timer(1.8).timeout
	_check(_count(ran) == 1 and enemies[1].current_hp < 20000 and enemies[2].get_meta("slow_factor", 1) < 1 and not RC.state(ran).has("tempest"), "Ran barrage skips lost first target, one charged chain")
	_reset()
	ran.remove_meta("volley_until")
	var before := _count(ran)
	var action := RC.action(ran, false)
	Arsenal3D.fire(ran.merc_data, ran.global_position, 100, 24, world, ran, action)
	ArcaneVolley3D.hand_shot(ran, enemies[0], func(e, _i): RC.direct(action, e, 100))
	await create_timer(1.45).timeout
	_check(_count(ran) == before + 1, "Ran hand gun and all idle guns share one basic action")
	_reset()
	var selene := _actor("moon_selene", MercenaryData.MercClass.MAGE, "tempest")
	_cast(selene, "l_chain")
	await create_timer(0.65).timeout
	_check(_count(selene) == 1 and enemies[1].current_hp < enemies[0].current_hp, "Selene one rune proc across lightning chain")
	_reset()
	var kardin := _actor("kardin_blade", MercenaryData.MercClass.SWORDSMAN, "lava")
	_cast(kardin, "c_wave")
	await create_timer(0.7).timeout
	hp = enemies[0].current_hp
	await create_timer(0.8).timeout
	_check(_count(kardin) == 1 and hp - enemies[0].current_hp == 19 and enemies[3].current_hp < 20000, "Kardin one lava zone on wave, 12 percent tick")
	kardin.queue_free()
	await process_frame
	_reset()
	var knight := _actor("immortal_knight", MercenaryData.MercClass.SWORDSMAN, "earth")
	_check(ImmortalKnight3D.shield_max(knight) == 104, "Valter actual shield +15 percent")
	knight.merc_data.set_meta("runes", "obsidian")
	knight.refresh_runes()
	knight.remove_meta(ImmortalKnight3D.SHIELD_META)
	ImmortalKnight3D.tick(knight, 0.1)
	ImmortalKnight3D.tick(knight, 0.1)
	_check(RC.state(knight).get("obsidian", 0) == 24, "Valter shield creation grants one nonstacking obsidian shield")
	RC.direct(RC.action(knight), enemies[0], 100)
	RC.direct(RC.action(knight), enemies[0], 100)
	_check(enemies[0].current_hp == 19775, "obsidian adds one 25 percent hit %s" % enemies[0].current_hp)
	_reset()
	var lena := _actor("f1_tsundere", MercenaryData.MercClass.MAGE, "firestorm")
	_cast(lena, "f_blockade" if ElementSkills3D.SKILLS.has("f_blockade") else "f_wall")
	await create_timer(1.5).timeout
	_check(_count(lena) == 1 and enemies.filter(func(e): return e.has_node("RuneBurn")).size() == 3, "Lena first fire area hit, one spread, no burn recursion")
	await create_timer(2.0).timeout
	_reset()
	var healer := _actor("grove_herbalist", MercenaryData.MercClass.HEALER, "obsidian")
	seo.current_hp = 1
	_check(healer._try_heal(100), "healing projectile launched")
	await create_timer(0.5).timeout
	_check(_count(healer) == 0 and seo.current_hp > 1, "healing does not trigger attack runes")
	healer.take_damage(5)
	_check(RC.state(healer).get("obsidian", 0) == 24, "healer direct defense is active")
	seo.merc_data.set_meta("runes", "wind")
	seo.refresh_runes()
	seo._attack_cd = 1.0
	var muzzle := preload("res://scripts/vfx/skill_contact.gd").source(seo, Vector3.ZERO, Vector3.RIGHT)
	var ray := Vector3(muzzle.x, 0, muzzle.z).normalized()
	if ray.is_zero_approx():
		ray = Vector3.RIGHT
	for i in enemies.size():
		enemies[i].global_position = ray * (muzzle.length() + 3 + i)
	EnemyGrid3D.invalidate()
	_cast(seo, "bow_pierce")
	await create_timer(1.2).timeout
	_check(enemies[0].current_hp < 20000 and is_equal_approx(seo._attack_cd, 0.9), "wind reduces basic wait once (%.3f, %s)" % [seo._attack_cd, RC.state(seo)])
	var start := seo.global_position
	SwordArts3D._dash(seo, start + Vector3(2, 0, 0), 0.1, world, 0)
	await create_timer(0.3).timeout
	_check(is_equal_approx(seo.global_position.x - start.x, 2.2), "wind extends actual dash before navigation check %s" % [seo.global_position - start])
	RC.tick(ran, 8)
	RC.dodge(ran, ran.rune_fx, 0.01)
	RC.tick(ran, 4.01)
	_check(not RC.state(ran).has("tempest"), "unused charge expires")
	_reset()
	var mage := _actor("greatstaff_mage", MercenaryData.MercClass.MAGE, "earth")
	mage.set_meta("squad_leader", true)
	_check(SquadTactics3D.tick(mage, [seo]) == "shield" and mage.tactic_shield == 104 and seo.tactic_shield == 104, "earth increases actual squad shield %d, %d" % [mage.tactic_shield, seo.tactic_shield])
	mage.merc_data.set_meta("runes", "obsidian")
	mage.refresh_runes()
	SquadTactics3D.tick(mage, [seo])
	_check(RC.state(mage).get("obsidian", 0) == 24, "obsidian from actual leader shield")
	seo.merc_data.set_meta("runes", "earth")
	seo.refresh_runes()
	RC.direct(RC.action(seo), enemies[0], 100)
	_check(RC.state(seo).get("earth", 0) == 12, "non-shield caster earth fallback")
	RC.tick(seo, 3.1)
	RC.direct(RC.action(seo), enemies[0], 100)
	_check(not RC.state(seo).has("earth"), "earth fallback respects cooldown")
	_reset()
	var combo := _actor("rose_sash_duelist", MercenaryData.MercClass.SWORDSMAN, "squall,steam")
	RC.direct(RC.action(combo), enemies[0], 100)
	_check(RC.state(enemies[1]).get("chill") == 0.1 and is_equal_approx(float(enemies[0].get_meta("slow_factor")), 0.7) and RC.state(combo).get("mist") == 0.1, "squall and steam both trigger once")
	RC.slow(enemies[0], 0.15, 2)
	_check(is_equal_approx(float(enemies[0].get_meta("slow_factor")), 0.7), "weaker slow cannot overwrite")
	_reset()
	combo.merc_data.set_meta("runes", "geyser,downpour")
	combo.refresh_runes()
	RC.direct(RC.action(combo), enemies[0], 100)
	await create_timer(1.25).timeout
	_check(enemies[0].current_hp == 19880 and enemies[1].current_hp == 19960 and enemies[3].current_hp == 20000 and RC.state(enemies[1]).get("chill") == 0.15, "geyser and downpour first tick bonuses, cap three")
	combo.queue_free()
	await process_frame
	_reset()
	var doomed := _actor("iron_vanguard", MercenaryData.MercClass.SWORDSMAN, "lava")
	RC.direct(RC.action(doomed), enemies[0], 100)
	doomed.queue_free()
	await create_timer(1.2).timeout
	_check(enemies[0].current_hp == 19900, "removed caster cancels pending zones")
	RC.direct(RC.action(lena), enemies[0], 100)
	world.queue_free()
	await create_timer(1.1).timeout
	root.get_node("AudioManager").stop_one_shots()
	await _frames(3)
	print("RUNE_ACTIONS checks=%d failures=%d" % [checks, failures])
	quit(0 if failures == 0 else 1)
