extends SceneTree

## 실제 스킬 표와 모델을 사용한다. 서로 다른 칸을 60만큼 띄워 다른 시전의 표적이 섞이지 않게 한다.
const FX := preload("res://scripts/vfx/skill_playback.gd")
const E := preload("res://scripts/element_skills_3d.gd")
const MERC := preload("res://scenes/mercenary_3d.tscn")
const GROUP := &"skill_vfx_3d"
var _world: Node3D
var _checks := 0
var _errors := 0


class Target extends Node3D:
	var alive := true
	var current_hp := 100000
	var max_hp := 100000
	var move_speed := 1.0
	var hits: Array[int] = []
	var _sprite: AnimatedSprite3D

	func take_damage(amount: int) -> void:
		hits.append(amount)
		current_hp -= amount


func _initialize() -> void:
	call_deferred("_run")


func _check(ok: bool, message: String) -> void:
	_checks += 1
	if not ok:
		print("FAIL: ", message)
		_errors += 1


func _target(parent: Node3D, at: Vector3) -> Target:
	var t := Target.new()
	parent.add_child(t)
	t.global_position = at
	t.add_to_group("enemies_3d")
	return t


func _unit(parent: Node3D, look: String, at: Vector3) -> MercenaryActor3D:
	var m: MercenaryActor3D = MERC.instantiate()
	var data := MercenaryData.new("test_vfx_" + look, look, MercCandidates.class_of_look(look))
	MercSprite3D.assign_look(data.id, look)
	data.set_meta("grade", MercCandidates.LOOK_GRADES.get(look, "common"))
	data.level = 10
	m.merc_data = data
	m.model_look = look
	parent.add_child(m)
	m.global_position = at
	m.set_physics_process(false)
	return m


func _run() -> void:
	root.get_node("GameTime").set_auto_advance(false)
	root.get_node("ThreatSystem").set_auto_grow(false)
	_world = Node3D.new()
	root.add_child(_world)
	current_scene = _world
	var camera := Camera3D.new()
	_world.add_child(camera)
	camera.look_at_from_position(Vector3(16, 19, 0), Vector3.ZERO)
	camera.current = true
	await _geometry()
	await _melee_contacts()
	await _rig_releases()
	await _timed_hit()
	await _skill_table()
	await _unique()
	await _teardown()
	_world.free()
	await process_frame
	_check(get_nodes_in_group(GROUP).is_empty(), "all 3D effects are owned by the scene")
	print("SKILL_VFX_3D_ASSERTIONS=%d/%d" % [_checks - _errors, _checks])
	print("SKILL_VFX_3D_RESULT=", "PASS" if _errors == 0 else "FAIL")
	quit(0 if _errors == 0 else 1)


func _geometry() -> void:
	var cb := FX.Geo.view(_world)
	for dir in [Vector3.ZERO, cb.z, -cb.z, Vector3.UP, Vector3.LEFT]:
		var axes := FX.Geo.along(dir, cb)
		_check(axes.is_finite() and is_equal_approx(axes.determinant(), 1.0), "stable flight basis along %s" % dir)
	var arena := Node3D.new()
	arena.position = Vector3(78, 2.0, -143)
	arena.rotation.y = 0.45
	_world.add_child(arena)
	var start := Vector3(2, 4, 3)
	var end := start + Vector3(0, 0, -10)
	var target := _target(arena, end)
	var first := FX.Projectile.fly(arena, start, end, 0.42, "fire", 1.0, target)
	var second := FX.Projectile.fly(arena, start, end, 0.42, "fire")
	_check(first.global_position.is_equal_approx(start), "world origin survives a translated and rotated parent")
	_check(first.mesh == second.mesh and first.mesh.get_surface_count() == 1, "repeated projectiles reuse a single mesh")
	var mat := first.mesh.surface_get_material(0)
	_check(mat is ShaderMaterial and mat.render_priority > 1, "stroke is drawn after the pixel outline")
	for style in ["ice", "earth", "lightning", "wind", "water", "fire", "arrow", "pierce", "snipe", "bullet", "iron"]:
		var shot := FX.Projectile.fly(arena, start, end, 0.42, style)
		var bounds := shot.mesh.get_aabb()
		_check(bounds.is_finite() and bounds.size.x > 0.1 and bounds.size.y > 0.01 and shot.mesh.surface_get_material(0) == mat,
				"valid mesh and shared material for " + style)
	await create_timer(0.08).timeout
	var before := first.global_position
	paused = true
	await create_timer(0.08, true).timeout
	_check(first.global_position.is_equal_approx(before), "pause freezes the visible projectile")
	paused = false
	target.global_position += Vector3(0, 8, 0)
	await create_timer(0.16).timeout
	_check(first.global_position.y > second.global_position.y + 2.0, "single shot follows a moving target, fixed blast does not")
	var last_y := first.global_position.y
	target.free()
	await create_timer(0.045).timeout
	_check(is_instance_valid(first) and first.global_position.y > last_y, "lost target keeps the last visible trajectory")
	await create_timer(0.42).timeout
	_check(not is_instance_valid(first) and get_nodes_in_group(GROUP).is_empty(), "lost target and other projectiles expire")
	arena.free()


func _melee_contacts() -> void:
	var arena := Node3D.new()
	_world.add_child(arena)
	var target := _target(arena, Vector3(5.0, 1.0, 2.0))
	var cb := FX.Geo.view(arena)
	var body := FX.Contact.body(target, 2.85)
	for i in 8:
		var d := Vector3.RIGHT.rotated(Vector3.UP, i * PI / 4.0)
		var strike := Node3D.new()
		arena.add_child(strike)
		var art := "lunge" if i % 2 else "pierce"
		FX.Blade.strike(strike, target, art, "rose", d)
		var mark := strike.get_node_or_null("BladeMark") as MeshInstance3D
		var offset := mark.global_position - body if mark else Vector3.ZERO
		_check(mark and offset.dot(cb.z) > 0.0 and offset.slide(cb.z).length() < 0.001
				and mark.global_basis.x.normalized().dot(d.slide(cb.z).normalized()) > 0.99,
				"thrust clears the attacker without shifting the hit or reversing direction %d" % i)
	FX.Blade.strike(arena, target, "shield_bash", "silver", Vector3.RIGHT)
	FX.Blade.wave(arena, Vector3.ZERO, Vector3.RIGHT, 5.0, 85.0, 0.08, "silver", true)
	var wave := arena.get_node_or_null("ShieldWave") as MeshInstance3D
	_check(arena.has_node("ShieldImpact") and wave and not wave.visible, "shield contact and delayed push are distinct")
	await create_timer(0.15).timeout
	_check(is_instance_valid(wave) and wave.visible and is_equal_approx(wave.global_basis.x.length(), 5.0),
			"shield wave appears with the skill's reach")
	await create_timer(0.46).timeout
	_check(get_nodes_in_group(GROUP).is_empty(), "shield and thrust effects clear after impact")
	arena.free()


## 실제 공격 루프에서 모델별 두 동작을 실행해 준비·발사·명중 시점을 비교한다.
func _rig_releases() -> void:
	var count := 0
	for look in MercModel3D._load_rigs():
		var arena := Node3D.new()
		_world.add_child(arena)
		var unit := _unit(arena, look, Vector3.ZERO)
		var rig := unit._model3d
		_check(rig != null and rig.weapon_hand != null, "equipped 3D model " + look)
		if not rig:
			arena.free()
			continue
		var target := _target(arena, Vector3.RIGHT * 4.0)
		unit._target = target
		for id in E.SKILLS:
			unit._skill_cds[id] = 99.0
		var ranged := unit.merc_data.is_ranged()
		var previous := &""
		var cycles := 2 if rig.has_strikes() else 1
		for turn in cycles:
			var hp := target.current_hp
			var gates := 0
			var dt := 1.0 / 60.0
			var premature := false
			var prepared := false
			unit._attack_cd = 0.0
			for tick in 65:
				unit._attack_step()
				if unit._attack_cd > 0.0:
					break
				premature = premature or target.current_hp < hp or arena.has_node("SkillFlight")
				prepared = prepared or rig.has_node("WeaponFocus" if ranged else "BladeTrail")
				rig.update(0.0, dt)
				gates += 1
			var label := "%s / %d" % [look, turn + 1]
			_check(unit._attack_cd > 0.0 and not premature, "one release, with no premature shot or damage " + label)
			if rig.has_strikes():
				_check(rig.released_now() and prepared and absf(gates * dt - rig.release_time) <= dt + 0.0001,
						"windup lines up with the motion marker " + label)
				_check(rig.current_motion != previous, "alternate attack motion " + label)
			previous = rig.current_motion
			if ranged:
				var shot := arena.get_node_or_null("SkillFlight") as MeshInstance3D
				_check(shot and target.current_hp == hp, "ranged release before impact " + label)
				if rig.has_strikes():
					_check(shot and shot.global_position.distance_to(rig.tip_position()) < 0.001, "shot starts at the weapon tip " + label)
				if shot:
					shot.free()
			else:
				_check(target.current_hp < hp and rig.has_node("BladeTrail") and arena.has_node("BladeMark"), "blade contact " + label)
			count += 1
			await process_frame
		arena.free()
		await process_frame
	print("SKILL_VFX_3D_MOTIONS=", count)


func _timed_hit() -> void:
	var arena := Node3D.new()
	_world.add_child(arena)
	var target := _target(arena, Vector3.RIGHT * 11.2)
	await physics_frame
	await physics_frame
	var hp := target.current_hp
	_check(E.cast(E.SKILLS.bow_snipe, Vector3.ZERO, 20, 17, arena) == 1, "a 0.4 second shot begins")
	await create_timer(0.09).timeout
	var arrow := arena.get_node_or_null("SkillFlight") as MeshInstance3D
	var at := arrow.global_position if arrow else Vector3.ZERO
	var clock := root.get_node("GameTime")
	clock.set_time_scale(0.0)
	await create_timer(0.52, true).timeout
	_check(is_instance_valid(arrow) and arrow.global_position.is_equal_approx(at), "tactical pause holds a real arrow")
	_check(target.current_hp == hp, "damage must not precede the paused arrow")
	clock.set_time_scale(2.0)
	await create_timer(0.11, false).timeout
	_check(target.current_hp == hp, "2x speed preserves the remaining flight time in simulation seconds")
	await create_timer(0.28, false).timeout
	_check(target.current_hp == hp - 60 and not is_instance_valid(arrow), "one snipe hit at the end of flight")
	clock.set_time_scale(1.0)
	arena.free()
	await process_frame


func _skill_table() -> void:
	var arena := Node3D.new()
	_world.add_child(arena)
	var cases := {}
	for id in E.SKILLS:
		var def: Dictionary = E.SKILLS[id]
		if def.kind == "passive" or id.get_slice("_", 0) not in ["f", "w", "l", "i", "e", "a", "sword", "bow"]:
			continue
		var from := Vector3(60 * cases.size(), 0, 0)
		var target := _target(arena, from + Vector3.RIGHT * 2.5)
		cases[id] = [from, target]
	_check(cases.size() == 52, "31 elemental spells, 12 sword arts and 9 archer skills")
	await physics_frame
	await physics_frame
	for id in cases:
		var def: Dictionary = E.SKILLS[id]
		var from: Vector3 = cases[id][0]
		var target: Target = cases[id][1]
		var hits := E.cast(def, from, 20, 20.0, arena)
		_check(hits == 1, "one target in range, " + id)
		var delayed: bool = def.has("proj") or def.get("arrows", false) or float(def.get("delay", 0.0)) > 0.0
		_check(target.hits.is_empty() == delayed, "first damage respects the skill's timing, " + id)
	_check(not get_nodes_in_group(GROUP).is_empty(), "casts produced geometry")
	_check(get_nodes_in_group("vfx_players_3d").is_empty(), "common casts omit the obsolete sprite sheets")
	await create_timer(1.26).timeout
	for id in cases:
		var target: Target = cases[id][1]
		var expected := maxi(1, roundi(20.0 * float(E.SKILLS[id].get("power", 1.0))))
		_check(not target.hits.is_empty() and target.hits.front() == expected, "unchanged first hit damage, " + id)
	_check(get_nodes_in_group("vfx_players_3d").is_empty(), "common impacts omit the obsolete sprite sheets")
	print("SKILL_VFX_3D_CASTS=", cases.size())
	var legacy := 0
	for table in RangedSkills3D.SKILLS.values():
		for skill in table.values():
			var target: Target = cases.values()[0][1]
			var hp := target.current_hp
			var hits := RangedSkills3D.cast(skill, Vector3.ZERO, 20, 20.0, arena)
			_check(hits == 1 and hp - target.current_hp == roundi(20 * float(skill.power)), "legacy grade skill " + skill.name)
			legacy += 1
	_check(legacy == 6, "all older grade skills still cast")
	await create_timer(3.7).timeout
	_check(get_nodes_in_group(GROUP).is_empty(), "projectiles, sword marks, binding and burning expire")
	arena.free()
	await process_frame


func _unique() -> void:
	var arena := Node3D.new()
	_world.add_child(arena)
	var knight := _unit(arena, "immortal_knight", Vector3.ZERO)
	var ally := _unit(arena, "rustcloak_swordsman", Vector3.LEFT * 2.0)
	var front := _target(arena, Vector3.RIGHT * 2.8)
	var heavy := _unit(arena, "kardin_blade", Vector3.RIGHT * 80.0)
	var victim := _target(arena, heavy.global_position + Vector3.RIGHT * 2.8)
	var ran := _unit(arena, "navy_musketeer", Vector3.RIGHT * 155.0)
	var mark := _target(arena, ran.global_position + Vector3.RIGHT * 10)
	await physics_frame
	await physics_frame
	ImmortalKnight3D.tick(knight, 0.016)
	_check(knight.get_node_or_null(ImmortalKnight3D.AURA_NAME) is MeshInstance3D, "aegis is a mesh on the knight")
	_check(ally._model3d != null and ally._model3d._aegis > 0, "the ally has a silver rim on its own mesh")
	_check(ImmortalKnight3D.smash(E.SKILLS.k_smash, knight.merc_data, knight.global_position, 8, 5, arena, knight) == 1, "smash hits in the forward cone")
	_check(knight._model3d.has_node("BladeTrail"), "smash uses the knight's sword")
	knight.take_damage(roundi(ImmortalKnight3D.shield(knight)) + 1)
	_check(knight._skill_cds.has("k_counter") and front.hits.size() >= 2, "shield counter also deals damage")
	knight.take_damage(100000)
	ImmortalKnight3D.tick(knight, 0.016)
	_check(knight.get_node_or_null(ImmortalKnight3D.UNDYING_AURA_NAME) is MeshInstance3D and knight.current_hp == 1, "undying wings with one HP")
	knight.free()
	ally.set_meta(ImmortalKnight3D.ALLY_UNTIL_META, -1)
	ImmortalKnight3D.tick(ally, 0.016)
	_check(ally._model3d._aegis == 0.0, "the rim clears even if the knight has left")
	_check(KardinBlade3D.wave(E.SKILLS.c_wave, heavy.global_position, 5, 6, arena, heavy) == 1, "wave released")
	_check(KardinBlade3D.execute(E.SKILLS.c_execute, heavy.global_position, 5, 6, arena, heavy) == 1, "execution hit")
	_check(KardinBlade3D.behead(E.SKILLS.c_behead, heavy.global_position, 5, 6, arena, heavy) == 1, "repeating cuts began")
	var hp := mark.current_hp
	for id in ["r_sentence", "r_barrage", "r_judgment"]:
		_check(Arsenal3D.cast(E.SKILLS[id], ran.merc_data, ran.global_position, 8, 20, arena, ran) > 0, "volley started " + id)
		await create_timer(2.6).timeout
		_check(mark.current_hp < hp, "volley connected " + id)
		hp = mark.current_hp
	_check(victim.hits.size() == 2 + int(E.SKILLS.c_behead.strikes), "one wave, one execution and all authored cuts")
	arena.free()
	await process_frame


func _teardown() -> void:
	var arena := Node3D.new()
	_world.add_child(arena)
	var actor := _unit(arena, "kardin_blade", Vector3.ZERO)
	var victim := _target(arena, Vector3.RIGHT * 2)
	await physics_frame
	await physics_frame
	for id in ["f_fireball", "l_storm", "e_quake", "f_meteor", "sword_heavy_cut", "bow_rain", "w_vortex"]:
		_check(E.cast(E.SKILLS[id], Vector3.ZERO, 4, 20, arena, actor) == 1, "cast before scene removal " + id)
	KardinBlade3D.after_basic(actor, victim, 4, true)
	KardinBlade3D.behead(E.SKILLS.c_behead, Vector3.ZERO, 4, 6, arena, actor)
	arena.free()
	await create_timer(1.35).timeout
	_check(get_nodes_in_group(GROUP).is_empty(), "scene removal cancels delayed visual work")
