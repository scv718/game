extends SceneTree

## 2026-12-16 궁술: 궁수 외형별 5칸, 화살이 꽂힐 때 피해, 다발·관통·부채·화살비·저격·발묶음.

var checks := 0
var failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
	print(("PASS: " if condition else "FAIL: ") + message)


func _enemy(main: Node, pos: Vector3) -> Node:
	var e: Node = (load("res://scenes/enemy_3d.tscn") as PackedScene).instantiate()
	main.add_child(e)
	e.global_position = pos
	e.set_physics_process(false)
	e.max_hp = 5000
	e.current_hp = 5000
	return e


func _run() -> void:
	root.get_node("GameTime").set_auto_advance(false)
	var main: Node = load("res://scenes/main_3d.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	for i in 40:
		await process_frame
	var E := ElementSkills3D
	# 칸 구성
	var seo := MercenaryData.new("t_seo", "세오", MercenaryData.MercClass.ARCHER)
	seo.set_meta("grade", "rare")
	MercSprite3D.assign_look(seo.id, "crossbow_ranger")
	_check(MercSprite3D.look_for(seo.id) == "crossbow_ranger", "Seo look assigned")
	_check(E.slots_for(seo).map(func(s): return s.id) == ["bow_mastery", "bow_aimed", "bow_pierce", "bow_focus", "bow_snipe"], "Seo gets the crossbow kit")
	_check(E.slots_for(seo).map(func(s): return s.unlock) == [1, 3, 5, 7, 10], "archer kit uses standard unlock levels")
	_check(E.element_of_look("crossbow_ranger") == "" and E.casts_on_ground(seo), "Seo uses bow arts, not ice, on the ground")
	_check(E.describe("", "rare", "crossbow_ranger").size() == 5 and str(E.describe("", "rare", "crossbow_ranger")[4]).contains("저격"), "tavern description lists the archer kit")
	var other := MercenaryData.new("t_bow_other", "옛", MercenaryData.MercClass.ARCHER)
	other.set_meta("grade", "epic")
	MercSprite3D.assign_look(other.id, "rustcloak_swordsman")
	_check(E.slots_for(other).size() == 1 and E.slots_for(other)[0].id == "legacy", "archers without a kit keep the old grade skill")
	for look in E.ARCHER_SKILLS:
		for id in E.ARCHER_SKILLS[look]:
			_check(E.SKILLS.has(id), "%s skill %s exists" % [look, id])
	# 효과
	var origin := Vector3(-40, 0, 40)
	var a := _enemy(main, origin + Vector3(10, 0, 0))
	var b := _enemy(main, origin + Vector3(14, 0, 0.5))
	var c := _enemy(main, origin + Vector3(12, 0, 4))
	var far := _enemy(main, origin + Vector3(60, 0, 0))
	await process_frame
	_check(E.cast(E.SKILLS.bow_aimed, origin, 100, 30.0, main) == 1 and a.current_hp == 5000, "aimed shot waits for the arrow to land")
	await create_timer(0.9).timeout
	_check(a.current_hp == 5000 - 170, "aimed shot lands its damage")
	_check(E.cast(E.SKILLS.bow_split, origin, 100, 30.0, main) == 3, "split arrows hit the three nearest")
	_check(E.cast(E.SKILLS.bow_pierce, origin, 100, 30.0, main) == 2, "piercing arrow hits enemies in a line")
	_check(E.cast(E.SKILLS.bow_fan, origin, 100, 30.0, main) == 3, "fan shot hits the cone ahead")
	_check(E.cast(E.SKILLS.bow_barrage, origin, 100, 30.0, main) == 3, "barrage hits everyone in reach (up to six)")
	_check(E.cast(E.SKILLS.bow_pin, origin, 100, 30.0, main) == 1, "pinning arrow casts")
	_check(E.cast(E.SKILLS.bow_leg, origin, 100, 30.0, main) == 1, "leg shot casts")
	await create_timer(0.9).timeout
	_check(E.is_stunned(a) and float(a.get_meta("slow_factor", 1.0)) < 1.0, "pinning arrow stuns and leg shot slows on landing")
	var hp_b: int = b.current_hp
	_check(E.cast(E.SKILLS.bow_rain, origin, 100, 30.0, main) >= 2 and b.current_hp == hp_b, "arrow rain waits before damage")
	await create_timer(0.6).timeout
	_check(b.current_hp < hp_b, "arrow rain lands")
	var hp_a: int = a.current_hp
	E.cast(E.SKILLS.bow_snipe, origin, 100, 30.0, main)
	await create_timer(0.9).timeout
	_check(hp_a - a.current_hp == 300, "snipe deals triple damage")
	_check(far.current_hp == 5000, "enemies out of reach are untouched")
	# 레벨에 따라 높은 칸부터
	var cds := {}
	seo.level = 10
	_check(E.try_cast(seo, cds, origin, 100, 30.0, main) == "저격" and cds.has("bow_snipe"), "Lv10 Seo opens with snipe")
	_check(E.try_cast(seo, cds, origin, 100, 30.0, main) == "관통 화살", "next ready slot is piercing arrow")
	_check(is_equal_approx(float(cds.bow_snipe), 13.0 * 0.85), "focus passive shortens cooldowns")
	print("ARCHER_SKILLS_ASSERTIONS=%d/%d" % [checks - failures, checks])
	print("ARCHER_SKILLS_RESULT=" + ("PASS" if failures == 0 else "FAIL"))
	quit(0 if failures == 0 else 1)
