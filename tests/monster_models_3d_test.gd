extends SceneTree

const ENEMY := preload("res://scenes/enemy_3d.tscn")

var _checks := 0
var _failures := 0
var _world := Node3D.new()


func _initialize() -> void:
	call_deferred("_run")


func _check(condition: bool, label: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
	print(("PASS: " if condition else "FAIL: ") + label)


func _spawn(look: String) -> EnemyActor3D:
	var enemy := ENEMY.instantiate() as EnemyActor3D
	enemy.sprite_look = look
	_world.add_child(enemy)
	enemy.set_physics_process(false)
	return enemy


func _run() -> void:
	root.add_child(_world)
	_check(MonsterSprite3D.LOOKS.keys().all(func(look): return MonsterModel3D.RIGS.LOOKS.has(look)), "3D catalog covers the sprite roster")
	# 던전 전용 몬스터는 도트 시트 없이 3D만 있다.
	for look in MonsterModel3D.RIGS.LOOKS:
		var enemy := _spawn(look)
		var model := enemy._monster_model
		_check(model != null and enemy._sprite == null and not enemy._body_mesh.visible, "normal enemy path uses 3D: " + look)
		if model != null:
			var rig: Array = MonsterModel3D.RIGS.LOOKS[look]
			_check(model._skeleton.get_bone_count() > 0 and model._player.assigned_animation == rig[2], "rest pose and rig: " + look)
			for socket in rig[3]:
				var mount := model._skeleton.get_node_or_null(socket) as BoneAttachment3D
				_check(mount != null and mount.get_bone_idx() >= 0 and mount.get_child_count() == 1, "mounted prop: " + look + "/" + socket)
		enemy.free()

	var statue := _spawn("statue_sentinel")
	statue._monster_model.set_glow(Color.GREEN)
	var lit := statue._monster_model._materials.filter(func(m): return m.emission == Color.GREEN)
	_check(lit.size() == 1 and lit[0].emission_texture == null, "glow tint recolors only the ember, not the stone")
	statue.free()

	var goblin := _spawn("goblin_warrior")
	var wolf := _spawn("wolf")
	var slime := _spawn("corrupted_slime")
	if goblin._monster_model == null or wolf._monster_model == null or slime._monster_model == null:
		_finish()
		return
	var model := wolf._monster_model
	_check(not model._gait.is_empty(), "wolf has articulated movement")
	if not model._gait.is_empty():
		var joint: int = model._gait.keys()[0]
		var rest := model._skeleton.get_bone_pose_rotation(joint)
		model.update_motion(0.12, 8.0, 0.0)
		_check(not model._skeleton.get_bone_pose_rotation(joint).is_equal_approx(rest), "movement applies to a limb")
		model.update_motion(0.12, 0.0, 0.0)
		_check(model._skeleton.get_bone_pose_rotation(joint).is_equal_approx(rest), "stopping restores the authored pose")
	goblin.attack_performed.emit(wolf)
	goblin._update_visual_motion(0.05)
	goblin._update_visual_motion(0.05)
	await process_frame
	await process_frame
	_check(goblin._monster_model._body.position.z > 0.0, "attack signal drives the 3D fallback motion")
	goblin._monster_model.update_motion(1.0, 0.0, 0.0)
	_check(goblin._monster_model._body.position.is_zero_approx(), "attack motion restores its origin")
	var slime_model := slime._monster_model
	var squash := slime_model._skeleton.find_bone("Squash")
	var relaxed := slime_model._skeleton.get_bone_pose(squash)
	slime.attack_performed.emit(wolf)
	slime_model.update_motion(0.2, 0.0, 0.0)
	_check(slime_model._player.assigned_animation == &"Compress", "slime uses its authored action")
	_check(not slime_model._skeleton.get_bone_pose(squash).is_equal_approx(relaxed), "slime action deforms the rig")
	slime_model.update_motion(2.0, 0.0, 0.0)
	_check(slime_model._player.assigned_animation == &"Ready", "authored action restores ready pose")
	_check(slime_model._skeleton.get_bone_pose(squash).is_equal_approx(relaxed), "authored action restores the joint transform")
	_finish()


func _finish() -> void:
	print("MONSTER_MODELS checks=%d failures=%d" % [_checks, _failures])
	quit(0 if _failures == 0 else 1)
