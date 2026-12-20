extends SceneTree

const E := preload("res://scripts/element_skills_3d.gd")
const ENEMY := preload("res://scenes/enemy_3d.tscn")
const MERCENARY := preload("res://scenes/mercenary_3d.tscn")

class Target extends Node3D:
	var hp := 1000
	var alive := true
	var role := MonsterRoles3D.Role.CHARGER

	func take_damage(amount: int) -> void:
		hp -= amount

var _checks := 0
var _failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _target(field: Node3D, point: Vector3, role := MonsterRoles3D.Role.CHARGER) -> Target:
	var target := Target.new()
	field.add_child(target)
	target.position = point
	target.role = role
	target.add_to_group(&"enemies_3d")
	return target


func _merc(look: String, level: int) -> MercenaryData:
	var merc := MercenaryData.new("test_" + look, look, MercCandidates.class_of_look(look))
	MercSprite3D.assign_look(merc.id, look)
	merc.level = level
	return merc


func _check(ok: bool, message: String) -> void:
	_checks += 1
	if not ok:
		_failures += 1
	print(("PASS: " if ok else "FAIL: ") + message)


func _run() -> void:
	var field := Node3D.new()
	root.add_child(field)
	current_scene = field
	var lena := _merc("f1_tsundere", 5)
	var jenna := _merc("shortwand_elven_mage", 5)
	var luca := _merc("dagger_shadow_scout", 10)
	var seo := _merc("crossbow_ranger", 10)
	_check(E.unlocked(lena)[-1].id == "f_blockade" and E.slots_for(_merc("m1_lighter", 10))[-1].id == "f_wall", "Lena gains the persistent skill and Bas retains Fire Wall")
	_check(E.slots_for(jenna).map(func(slot): return slot.id).slice(1, 3) == ["axe_hook", "axe_sunder"], "Jenna's axe kit uses the standard levels")
	_check(E.casts_on_ground(jenna) and E.casts_on_ground(luca) and E.describe("", "common", "dagger_shadow_scout").size() == 5, "new melee skills are listed and cast from the ground")
	_check(E.slots_for(seo).map(func(slot): return slot.id).slice(3) == ["bow_watch", "bow_snipe"], "Seo's new passive unlocks before the snipe")

	var anchor := _target(field, Vector3(10, 0, 0))
	var late := _target(field, Vector3(13, 0, 3))
	var outside := _target(field, Vector3(18, 0, 8))
	await physics_frame
	_check(E.try_cast(lena, {}, Vector3.ZERO, 100, 17.0, field) == "화염 봉쇄", "Lena uses the new skill through normal slot selection")
	await create_timer(0.16).timeout
	var initial_hp := anchor.hp
	_check(initial_hp < 1000 and late.hp == 1000 and outside.hp == 1000, "the fire hits its initial occupants while leaving the outside alone")
	var barrier := field.find_child("FireBarrier", true, false)
	paused = true
	late.position.x = 10
	await create_timer(0.22, true).timeout
	_check(is_instance_valid(barrier) and late.hp == 1000, "the zone and its contact damage follow tactical pause")
	paused = false
	await create_timer(0.20).timeout
	var late_hp := late.hp
	_check(late_hp < 1000, "a later entrant is ignited")
	late.position.x = 13
	await create_timer(0.11).timeout
	late.position.x = 10
	await create_timer(0.11).timeout
	_check(late.hp == late_hp and anchor.hp == initial_hp, "re-entry does not repeat the first hit")

	var axe_origin := Vector3(0, 0, 40)
	var guard := ENEMY.instantiate()
	field.add_child(guard)
	guard.position = axe_origin + Vector3(2, 0, 0)
	guard.set_physics_process(false)
	guard.max_hp = 1000
	guard.current_hp = 1000
	guard.armor = 0.6
	guard.take_damage(100)
	_check(guard.current_hp == 940, "the real enemy starts with its normal armor")
	await physics_frame
	_check(E.try_cast(jenna, {}, axe_origin, 100, 4.2, field, null, guard) == "갑주 깨기", "Jenna spends the armor breaker on an armored enemy")
	await create_timer(0.33).timeout
	var armor_cue := guard.get_node_or_null("ArmorExposure") as MeshInstance3D
	_check(is_instance_valid(armor_cue) and armor_cue.get_parent() == guard, "armor exposure has a marker attached to the struck enemy")
	var exposed_hp: int = guard.current_hp
	guard.take_damage(100)
	_check(exposed_hp - guard.current_hp == 86, "armor break benefits follow-up damage without replacing base armor")
	await create_timer(3.1).timeout
	_check(not is_instance_valid(armor_cue), "the marker expires with armor exposure")
	var restored_hp: int = guard.current_hp
	guard.take_damage(100)
	_check(restored_hp - guard.current_hp == 60 and is_equal_approx(guard.armor, 0.6), "original armor applies when exposure expires")
	_check(not is_instance_valid(barrier) and outside.hp == 1000, "fire visuals and new contacts stop after the zone expires")
	jenna.level = 3
	_check(E.try_cast(jenna, {}, axe_origin, 100, 4.2, field, null, guard) == "도끼 걸기", "Jenna has a pulling attack at level three")
	await create_timer(0.49).timeout
	_check(guard.position.x < 1.35 and guard.position.x >= 1.19, "the hook pulls a close enemy toward Jenna without pulling it through her")

	var dagger_origin := Vector3(0, 0, 85)
	var front := _target(field, dagger_origin + Vector3(2, 0, 0))
	var support := _target(field, dagger_origin + Vector3(2.8, 0, 1), MonsterRoles3D.Role.SUPPORT)
	await physics_frame
	var rogue_cd := {}
	_check(E.try_cast(luca, rogue_cd, dagger_origin, 100, 4.0, field, null, front) == "틈새 급습", "Luca prioritizes a nearby support enemy")
	await create_timer(0.24).timeout
	_check(front.hp == 1000 and support.hp < 1000 and E.is_stunned(support), "the chosen support enemy suffers the interrupt")
	support.position.x = 20
	luca.level = 3
	await physics_frame
	_check(E.try_cast(luca, rogue_cd, dagger_origin, 100, 4.0, field, null, front) == "쌍날 찌르기", "Luca can use a lower-level double strike")
	await create_timer(0.15).timeout
	var first_hit := front.hp
	front.position.x = 12
	await create_timer(0.18).timeout
	_check(first_hit < 1000 and front.hp == first_hit, "the second dagger hit misses a target that escapes reach")

	var bow_origin := Vector3(0, 0, 130)
	var minion := _target(field, bow_origin + Vector3(7, 0, 0))
	var siege := _target(field, bow_origin + Vector3(14, 0, 3), MonsterRoles3D.Role.SIEGE)
	await physics_frame
	_check(E.try_cast(seo, {}, bow_origin, 100, 30.0, field) == "저격", "Seo casts snipe through his normal kit")
	await create_timer(0.72).timeout
	_check(siege.hp < 1000 and minion.hp == 1000, "the unlocked archer passive prioritizes siege over a closer minion")

	var volley_origin := Vector3(0, 0, 180)
	var middle := _target(field, volley_origin + Vector3(10, 0, 0))
	await physics_frame
	_check(E.cast(E.SKILLS.bow_legend_cordon, volley_origin, 100, 25.0, field) == 1, "the legendary preview starts from a ground aim point")
	var first_wave := _target(field, volley_origin + Vector3(6, 0, 0))
	var overlap := _target(field, volley_origin + Vector3(8, 0, 0))
	var last_wave := _target(field, volley_origin + Vector3(14, 0, 0))
	await create_timer(0.70).timeout
	_check(first_wave.hp == 785 and middle.hp == 1000 and last_wave.hp == 1000, "only the first warned region lands initially")
	await create_timer(0.44).timeout
	_check(middle.hp == 785 and last_wave.hp == 785, "the next volleys move outward over time")
	_check(overlap.hp == 785, "overlapping volleys damage a unit once per cast")

	var retreat_origin := Vector3(0, 0, 220)
	var interruptee := _target(field, retreat_origin + Vector3(2.0, 0, 0), MonsterRoles3D.Role.DISRUPTOR)
	luca.level = 10
	var actor := MERCENARY.instantiate()
	actor.merc_data = luca
	actor.position = retreat_origin
	field.add_child(actor)
	actor.set_physics_process(false)
	await physics_frame
	actor._target = interruptee
	actor._attack_cd = 0.0
	actor._attack_step()
	_check(actor.last_skill == "틈새 급습", "the real rogue actor selects the interrupt in its attack loop")
	await create_timer(0.34).timeout
	_check(interruptee.hp < 1000 and actor.position.x < retreat_origin.x - 0.6, "the rogue completes the hit and steps out")

	guard.queue_free()
	await create_timer(1.5).timeout
	field.queue_free()
	await process_frame
	print("CLASS_SKILL_ROLES_3D_ASSERTIONS=%d/%d" % [_checks - _failures, _checks])
	print("CLASS_SKILL_ROLES_3D_RESULT=" + ("PASS" if _failures == 0 else "FAIL"))
	quit(0 if _failures == 0 else 1)
