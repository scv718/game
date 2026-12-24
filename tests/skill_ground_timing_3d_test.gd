extends SceneTree

class Target extends Node3D:
	var hp := 1000
	var alive := true

	func take_damage(amount: int) -> void:
		hp -= amount

var _failures := 0
var _checks := 0


func _initialize() -> void:
	call_deferred("_run")


func _target(parent: Node3D, at: Vector3) -> Target:
	var target := Target.new()
	parent.add_child(target)
	target.global_position = at
	target.add_to_group(&"enemies_3d")
	return target


func _check(ok: bool, message: String) -> void:
	_checks += 1
	if not ok:
		_failures += 1
	print(("PASS: " if ok else "FAIL: ") + message)


func _run() -> void:
	var field := Node3D.new()
	root.add_child(field)
	current_scene = field
	var wave_origin := Vector3.ZERO
	var anchor := _target(field, Vector3(8, 0, 0))
	var entrant := _target(field, Vector3(28, 0, 2))
	var escape := _target(field, Vector3(8, 0, -1))
	var wave_def: Dictionary = ElementSkills3D.SKILLS.w_wave
	# 2026-12-23 해일 범위·시간이 커져(20x16, 0.55+1.1초) 박아 둔 숫자 대신 정의에서 읽는다.
	var outside := _target(field, Vector3(8, 0, float(wave_def.width) * 0.5 + 0.6))
	await physics_frame
	_check(ElementSkills3D.cast(ElementSkills3D.SKILLS.w_wave, wave_origin, 100, 18.0, field) > 0, "wave casts at a distant ground group")
	await create_timer(0.10).timeout
	_check(anchor.hp == 1000, "the ground warning does not deal damage")
	entrant.position = Vector3(10, 0, 2)
	escape.position = Vector3(8, 0, -(float(wave_def.width) * 0.5 + 2.0))  # v3 폭 28: 예전 -12는 범위 안이 됐다
	paused = true
	await create_timer(0.40, true).timeout
	_check(anchor.hp == 1000, "the wave travel pauses with tactical time")
	paused = false
	await create_timer(float(wave_def.delay) + float(wave_def.travel) - 0.10 + 0.02).timeout
	_check(anchor.hp == 860 and entrant.hp == 860, "the wave hits both the anchor and the later entrant once")
	_check(escape.hp == 1000 and outside.hp == 1000, "the wave leaves targets outside its marked strip unharmed")
	await create_timer(0.40).timeout
	_check(anchor.position.x > 12.0 and entrant.position.x > 14.0, "the targets are swept in the wave direction")

	var bow_origin := Vector3(0, 0, 60)
	var near := _target(field, bow_origin + Vector3(7, 0, 0))
	var far := _target(field, bow_origin + Vector3(19, 0, 0.4))
	var off_axis := _target(field, bow_origin + Vector3(18, 0, 2.0))
	await physics_frame
	_check(ElementSkills3D.cast(ElementSkills3D.SKILLS.bow_pierce, bow_origin, 100, 25.0, field) == 2, "the bolt aims through two enemies")
	_check(field.find_children("SkillFlight*", "MeshInstance3D", true, false).size() == 1, "piercing fire launches one visible bolt")
	await create_timer(0.46).timeout
	_check(near.hp == 850 and far.hp == 1000, "the nearer target is struck before the farther target")
	await create_timer(0.50).timeout
	_check(far.hp == 850 and off_axis.hp == 1000, "the bolt strikes the farther target and misses outside the line")

	var meteor_origin := Vector3(0, 0, 120)
	var doomed := _target(field, meteor_origin + Vector3(10, 0, 0))
	var runner := _target(field, meteor_origin + Vector3(11, 0, 0))
	var late := _target(field, meteor_origin + Vector3(35, 0, 0))
	await physics_frame
	_check(ElementSkills3D.cast(ElementSkills3D.SKILLS.f_meteor, meteor_origin, 100, 22.0, field) == 2, "meteor chooses a ground target")
	runner.position += Vector3(0, 0, 10)
	late.position = meteor_origin + Vector3(11, 0, 1)
	await create_timer(0.90).timeout
	_check(doomed.hp == 700 and late.hp == 700 and runner.hp == 1000, "meteor decides the affected units at impact")

	var legacy_origin := Vector3(0, 0, 180)
	var legacy_target := _target(field, legacy_origin + Vector3(7, 0, 0))
	await physics_frame
	var legacy_skill := RangedSkills3D.skill_of(MercenaryData.MercClass.MAGE, "epic")
	var legacy_hits := RangedSkills3D.cast(legacy_skill, legacy_origin, 100, 22.0, field)
	_check(legacy_hits == 1 and legacy_target.hp == 700, "the legacy meteor keeps its instant damage")
	var legacy_effects := get_nodes_in_group(&"skill_vfx_3d").filter(func(node):
		return node.name == &"MeteorImpact" and node.global_position.distance_to(legacy_target.global_position) < 5.0)
	_check(legacy_effects.size() == 1, "the legacy meteor uses the shared impact effect")
	await create_timer(2.0).timeout
	field.queue_free()
	await process_frame
	print("SKILL_GROUND_TIMING_3D_ASSERTIONS=%d/%d" % [_checks - _failures, _checks])
	print("SKILL_GROUND_TIMING_3D_RESULT=" + ("PASS" if _failures == 0 else "FAIL"))
	quit(0 if _failures == 0 else 1)
