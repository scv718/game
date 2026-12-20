extends SceneTree

class SpriteEnemy extends EnemyActor3D:
	func _attach_monster_model() -> MonsterModel3D:
		return null

var _checks := 0
var _failures := 0
var _world: Node3D


func _initialize() -> void:
	call_deferred("_run")


func _check(condition: bool, label: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
	print(("PASS: " if condition else "FAIL: ") + label)


func _enemy(look: String) -> EnemyActor3D:
	var enemy: EnemyActor3D = load("res://scenes/enemy_3d.tscn").instantiate()
	enemy.set_script(SpriteEnemy)
	enemy.sprite_look = look
	_world.add_child(enemy)
	enemy.set_physics_process(false)
	return enemy


func _run() -> void:
	root.get_node("GameTime").set_auto_advance(false)
	root.get_node("ThreatSystem").set_auto_grow(false)
	_world = Node3D.new()
	root.add_child(_world)
	for look in MonsterSprite3D.LOOKS:
		var enemy := _enemy(look)
		var sprite := enemy._sprite
		_check(sprite != null, "real sprite loads: " + look)
		if sprite == null:
			continue
		var boss: bool = MonsterSprite3D.LOOKS[look][0] == "boss"
		var valid := true
		for direction in MercSprite3D.DIRS:
			var animation := StringName("attack_" + direction)
			if boss:
				valid = valid and not sprite.sprite_frames.has_animation(animation)
			else:
				valid = valid and sprite.sprite_frames.has_animation(animation)
				if sprite.sprite_frames.has_animation(animation):
					valid = valid and sprite.sprite_frames.get_frame_count(animation) == 7 and not sprite.sprite_frames.get_animation_loop(animation)
		_check(valid, "eight seven-frame one-shot directions, or honest boss fallback: " + look)
		if boss:
			_check(not MonsterSprite3D.play_attack(sprite, Vector3.RIGHT), "missing boss attack is a safe no-op: " + look)
		enemy.free()

	var enemy := _enemy("wolf")
	var sprite := enemy._sprite
	MonsterSprite3D.play_attack(sprite, Vector3.LEFT)
	_check(sprite.animation == &"attack_west" and sprite.flip_h, "west mirrors the east attack")
	var east := sprite.sprite_frames.get_frame_texture(&"attack_east", 0) as AtlasTexture
	var west := sprite.sprite_frames.get_frame_texture(&"attack_west", 0) as AtlasTexture
	_check(east.atlas == west.atlas and east.region == west.region, "mirrored attack reuses original pixels")
	MonsterSprite3D.update(sprite, Vector3.RIGHT, 3.0)
	_check(sprite.animation == &"attack_west" and sprite.flip_h, "movement update cannot interrupt an unfinished attack")
	await create_timer(0.15).timeout
	_check(sprite.frame > 0, "actual playback advances past the first attack frame")
	await create_timer(0.65).timeout
	_check(not sprite.is_playing(), "one-shot attack completes naturally")
	MonsterSprite3D.update(sprite, Vector3.RIGHT, 3.0)
	_check(sprite.animation == &"walk_east" and not sprite.flip_h, "finished attack restores walking without stale mirror")
	MonsterSprite3D.play_attack(sprite, Vector3(1, 0, -1), 0.2)
	_check(sprite.animation == &"attack_north-east" and not sprite.flip_h, "diagonal attack uses its generated source direction")
	await create_timer(0.25).timeout
	_check(not sprite.is_playing(), "short cooldown fits the attack clip before the next strike")
	MonsterSprite3D.update(sprite, Vector3.FORWARD, 0.0)
	_check(sprite.animation == &"idle_north" and not sprite.flip_h, "finished attack returns to idle")
	_check(not MonsterSprite3D.play_attack(null, Vector3.ZERO), "missing sprite is safe")

	var merc: MercenaryActor3D = load("res://scenes/mercenary_3d.tscn").instantiate()
	merc.merc_data = MercenaryData.new("monster_attack_target", "Target", MercenaryData.MercClass.SWORDSMAN)
	merc.position = Vector3(1, 0, 0)
	_world.add_child(merc)
	merc.set_physics_process(false)
	enemy._target = merc
	enemy._attack_cd = 0.0
	var hp_before := merc.current_hp
	enemy._tick_attack(0.016)
	_check(merc.current_hp == hp_before - enemy.attack_damage, "real enemy attack keeps its existing damage")
	_check(sprite.animation == &"attack_east" and sprite.is_playing() and not sprite.flip_h, "real enemy attack signal triggers a target-facing clip")
	_check(is_equal_approx(enemy._attack_cd, enemy.attack_interval), "existing attack cooldown is preserved")
	var frame_before := sprite.frame
	enemy._tick_attack(0.016)
	_check(merc.current_hp == hp_before - enemy.attack_damage and sprite.frame == frame_before, "cooldown prevents extra damage or animation restart")
	merc.position = Vector3(100, 0, 0)
	enemy._attack_cd = 0.0
	enemy._tick_attack(0.016)
	_check(merc.current_hp == hp_before - enemy.attack_damage and enemy._target == null, "out-of-range enemy attack causes no damage")

	var gate: Gate3D = load("res://scenes/gate_3d.tscn").instantiate()
	gate.position = Vector3(-1, 0, 0)
	_world.add_child(gate)
	enemy._gate_target = gate
	enemy._attack_cd = 0.0
	var gate_hp := gate.current_hp
	enemy._tick_gate_attack(0.016)
	_check(gate.current_hp == gate_hp - enemy.attack_damage, "real closed-gate attack keeps its existing damage")
	_check(sprite.animation == &"attack_west" and sprite.flip_h, "real gate attack plays the mirrored target-facing clip")
	MonsterSprite3D.update(sprite, Vector3.RIGHT, 0.0)
	_check(sprite.animation == &"attack_west", "same physics-frame update preserves gate attack")
	gate.set_open(true)
	enemy._attack_cd = 0.0
	enemy._tick_gate_attack(0.016)
	_check(gate.current_hp == gate_hp - enemy.attack_damage and enemy._gate_target == null, "open gate is not attacked")

	_world.free()
	await process_frame
	print("MONSTER_ATTACK_ASSERTIONS=%d/%d" % [_checks - _failures, _checks])
	print("MONSTER_ATTACK_RESULT=" + ("PASS" if _failures == 0 else "FAIL"))
	quit(0 if _failures == 0 else 1)
