extends SceneTree

var _checks := 0
var _failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _check(condition: bool, label: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
	print(("PASS: " if condition else "FAIL: ") + label)


func _run() -> void:
	root.get_node("GameTime").set_auto_advance(false)
	root.get_node("ThreatSystem").set_auto_grow(false)
	var world := Node3D.new()
	root.add_child(world)
	var merc: MercenaryActor3D = load("res://scenes/mercenary_3d.tscn").instantiate()
	merc.merc_data = MercenaryData.new("direction_merc", "Direction Merc", MercenaryData.MercClass.SWORDSMAN)
	merc.model_look = "rustcloak_swordsman"
	world.add_child(merc)
	merc.set_physics_process(false)
	var enemy: EnemyActor3D = load("res://scenes/enemy_3d.tscn").instantiate()
	world.add_child(enemy)
	enemy.set_physics_process(false)
	var positions := [Vector3(0, 0, 1), Vector3(1, 0, 1), Vector3(1, 0, 0), Vector3(1, 0, -1), Vector3(0, 0, -1), Vector3(-1, 0, -1), Vector3(-1, 0, 0), Vector3(-1, 0, 1)]
	for i in positions.size():
		enemy.position = positions[i]
		merc._visual.rotation.y = 0.0
		merc.attack_performed.emit(enemy)
		_check(merc._sprite.animation == StringName("attack_" + MercSprite3D.DIRS[i]), "attack faces actual target despite stale visual yaw: " + MercSprite3D.DIRS[i])
		MercSprite3D.update(merc._sprite, Vector3.FORWARD, 3.0)
		_check(merc._sprite.animation == StringName("attack_" + MercSprite3D.DIRS[i]), "movement preserves target-facing strike: " + MercSprite3D.DIRS[i])
	enemy.position = Vector3.RIGHT
	merc._target = enemy
	merc._visual.rotation.y = 0.0
	merc._attack_cd = 0.0
	var hp_before := enemy.current_hp
	merc._tick_attack(0.016)
	_check(enemy.current_hp < hp_before and merc._sprite.animation == &"attack_east", "real damage path triggers an east-facing strike on its first frame")
	_check(is_equal_approx(merc._attack_cd, merc._get_attack_interval()), "real attack cooldown stays unchanged")
	merc._visual.rotation.y = 0.0
	merc.attack_performed.emit(null)
	_check(merc._sprite.animation == &"attack_north", "legacy targetless signal keeps yaw fallback")
	enemy.position = merc.position
	merc.attack_performed.emit(enemy)
	_check(merc._sprite.animation == &"attack_north", "overlapping target preserves existing facing")
	world.free()
	print("MERC_ATTACK_DIRECTION_ASSERTIONS=%d/%d" % [_checks - _failures, _checks])
	print("MERC_ATTACK_DIRECTION_RESULT=" + ("PASS" if _failures == 0 else "FAIL"))
	quit(0 if _failures == 0 else 1)
