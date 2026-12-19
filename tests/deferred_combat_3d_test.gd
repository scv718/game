extends SceneTree

class Target extends Node3D:
	var alive := true
	var current_hp := 200
	var merc_data := MercenaryData.new("wounded", "부상자")

	func take_damage(amount: int) -> void:
		current_hp -= amount


var checks := 0
var failures := 0
var landed: Array = []


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
	print(("PASS: " if ok else "FAIL: ") + message)


func _target(world: Node, x := 5.0) -> Target:
	var target := Target.new()
	world.add_child(target)
	target.position = Vector3(x, 0, 0)
	return target


func _hit(target: Node3D, index: int) -> void:
	landed.append(index)
	target.take_damage(10)


func _run() -> void:
	root.get_node("GameTime").set_auto_advance(false)
	var world := Node3D.new()
	root.add_child(world)
	var camera := Camera3D.new()
	world.add_child(camera)
	camera.position = Vector3(0, 8, 20)
	camera.look_at(Vector3.ZERO)
	camera.current = true
	var healer: MercenaryActor3D = load("res://scenes/mercenary_3d.tscn").instantiate()
	healer.merc_data = MercenaryData.new("healer", "치료사", MercenaryData.MercClass.HEALER)
	healer.model_look = "grove_herbalist"
	world.add_child(healer)
	healer.set_physics_process(false)
	var gone := _target(world)
	gone.add_to_group("mercenaries_3d")
	gone.current_hp = 1
	_check(healer._try_heal(10), "healing projectile launched")
	gone.queue_free()
	var ally := _target(world)
	ally.add_to_group("mercenaries_3d")
	ally.current_hp = 20
	await create_timer(0.6).timeout
	_check(ally.current_hp == 20 and healer._try_heal(10), "freed ally cannot redirect healing")
	await create_timer(0.6).timeout
	_check(ally.current_hp == 20 + roundi(10 * MercenaryData.HEAL_POWER), "live ally receives one heal")
	var hp := ally.current_hp
	healer._try_heal(10)
	ally.alive = false
	await create_timer(0.6).timeout
	_check(ally.current_hp == hp, "dead ally is not healed")

	var shooter := Node3D.new()
	world.add_child(shooter)
	var idle := ArcaneVolley3D.idle(shooter, 2)
	shooter.set_meta("arsenal_idle", idle)
	var lost := _target(world)
	var survivor := _target(world)
	ArcaneVolley3D.shoot_idle(idle, [lost, survivor], world, _hit)
	lost.queue_free()
	await create_timer(1.0).timeout
	_check(landed == [1] and survivor.current_hp == 190, "idle volley skips freed target, second shot still hits")
	landed.clear()
	var dead := _target(world)
	var removed := _target(world)
	ArcaneVolley3D.play(Vector3.ZERO, [dead, removed, survivor], world, _hit, shooter)
	dead.alive = false
	removed.queue_free()
	await create_timer(1.4).timeout
	_check(landed == [2] and survivor.current_hp == 180, "skill skips dead and freed targets without dropping other shots")
	landed.clear()
	var before_shot := _target(world)
	ArcaneVolley3D.hand_shot(shooter, before_shot, _hit)
	before_shot.queue_free()
	ArcaneVolley3D.hand_shot(shooter, survivor, _hit)
	await create_timer(0.7).timeout
	_check(landed == [-1] and survivor.current_hp == 170, "hand shot lands exactly once")
	landed.clear()
	var in_flight := _target(world, 24.0)
	ArcaneVolley3D.hand_shot(shooter, in_flight, _hit)
	await create_timer(0.32).timeout
	in_flight.queue_free()
	await create_timer(0.4).timeout
	_check(landed.is_empty(), "removed target is skipped at impact")
	ArcaneVolley3D.play(Vector3.ZERO, [survivor, survivor, survivor], world, _hit, shooter, {"gap": 0.4})
	await create_timer(0.85).timeout
	_check(landed == [0], "first shot lands before battle teardown")
	shooter.queue_free()
	await create_timer(2.5).timeout
	_check(landed == [0], "caster teardown cancels remaining shots")
	landed.clear()
	var ran := MercenaryData.new("ran", "란", MercenaryData.MercClass.ARCHER)
	MercSprite3D.assign_look(ran.id, "navy_musketeer")
	ran.level = 10
	ran.set_meta("grade", "legendary")
	var caster := Node3D.new()
	world.add_child(caster)
	survivor.add_to_group("enemies_3d")
	EnemyGrid3D.invalidate()
	var judgment: Dictionary = ElementSkills3D.SKILLS.r_judgment
	_check(Arsenal3D.cast(judgment, ran, Vector3.ZERO, 10, 20, world, caster) > 0, "judgment starts on a live target")
	caster.queue_free()
	await create_timer(3.2).timeout
	_check(survivor.current_hp == 160, "judgment cannot restart after caster removal")
	_check(Arsenal3D.cast(judgment, ran, Vector3.ZERO, 10, 20, world, null) > 0, "tower judgment starts without a ground caster")
	await create_timer(3.2).timeout
	_check(Arsenal3D.guns(ran) == 6 and survivor.current_hp == 160 - 12 * roundi(10 * judgment.power), "both tower salvos deal their full damage (%d HP, %d guns)" % [survivor.current_hp, Arsenal3D.guns(ran)])
	survivor.remove_from_group("enemies_3d")
	var first := _target(world, 2)
	var second := _target(world, 4)
	first.add_to_group("enemies_3d")
	second.add_to_group("enemies_3d")
	EnemyGrid3D.invalidate()
	_check(ElementSkills3D.cast(ElementSkills3D.SKILLS.l_chain, Vector3.ZERO, 10, 20, world) == 2, "chain lightning finds both targets")
	second.queue_free()
	await create_timer(0.8).timeout
	_check(first.current_hp == 184, "chain lightning hits the surviving target once")
	var last := _target(world)
	ArcaneVolley3D.play(Vector3.ZERO, [last, last], world, _hit)
	ArcaneVolley3D.hand_shot(healer, last, _hit)
	world.queue_free()
	await create_timer(2.0).timeout
	_check(landed.is_empty(), "scene teardown cancels delayed callbacks")
	root.get_node("AudioManager").stop_one_shots()
	await process_frame
	await process_frame
	print("DEFERRED_COMBAT checks=%d failures=%d" % [checks, failures])
	print("DEFERRED_COMBAT_RESULT=" + ("PASS" if failures == 0 else "FAIL"))
	quit(0 if failures == 0 else 1)
