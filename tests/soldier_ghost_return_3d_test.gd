extends SceneTree

## 2026-11-17 핵심 훅: 죽은 아군(일반병)은 다음 웨이브 때 포탈에서 망령(적)으로 나온다.
## 포탈 웨이브 몬스터의 죽음은 기록하지 않는다(망령 몬스터는 추후 던전 몬스터만).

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


func _ghosts() -> Array:
	return get_nodes_in_group("enemies_3d").filter(func(e): return e is GhostActor3D)


func _run() -> void:
	var time := root.get_node("GameTime")
	time.set_auto_advance(false)
	var ledger := root.get_node("DeathLedger")
	var main: Node = load("res://scenes/main_3d.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	await _frames(40)
	var squads: SquadRoster3D = get_first_node_in_group("squad_roster_3d")
	TrainingGround3D.find(self).set_meta(TrainingGround3D.META_LEVEL, 2)
	squads.muster()
	var before: int = ledger.get_all_records().size()

	# 1일차 밤
	time.advance(time.get_phase_duration() + 0.1)
	await _frames(5)
	var spawner := main.find_child("FirstEncounterSpawner3D", true, false)
	var wave_enemies: Array = spawner.get_enemies()
	_check(not wave_enemies.is_empty(), "night 1 wave comes out of the portal (%d)" % wave_enemies.size())
	_check(_ghosts().is_empty(), "no ghosts on the first night")
	for i in 3:
		wave_enemies[i].take_damage(999999)
	await _frames(2)
	_check(ledger.get_all_records().size() == before, "portal wave monsters leave no death record")
	var soldiers: Array = get_nodes_in_group("squad_actors_3d").filter(func(a): return not a.get_meta("squad_leader", false))
	var fallen: Array[String] = []
	# 창병 1명 + 궁병 1명이 죽는다.
	var victims := [soldiers.filter(func(a): return not a.merc_data.is_ranged()).front(), soldiers.filter(func(a): return a.merc_data.is_ranged()).front()]
	for v in victims:
		fallen.append(v.merc_data.display_name)
		v.take_damage(999999)
	await _frames(2)
	var pending: Array = ledger.get_pending_records().filter(func(r): return r.source_kind == DeathRecord.SourceKind.MERCENARY)
	_check(pending.size() == 2, "a fallen spearman and archer are recorded at the portal (%d)" % pending.size())

	# 2일차 낮 → 밤
	time.advance(time.get_phase_duration() + 0.1)
	await _frames(5)
	time.advance(time.get_phase_duration() + 0.1)
	await _frames(5)
	var ghosts := _ghosts()
	var names := ghosts.map(func(g): return g.display_name)
	_check(ghosts.size() == 2, "both fallen soldiers return as ghosts on the next wave (%d)" % ghosts.size())
	_check(fallen.all(func(n): return n in names), "the ghosts carry the fallen soldiers' names %s" % [names])
	var looks_ok := ghosts.all(func(g):
		var spr: AnimatedSprite3D = g.find_child("MercSprite", true, false)
		if spr == null:
			return false
		var tex: AtlasTexture = spr.sprite_frames.get_frame_texture(&"idle_south", 0)
		return g.merc_look.begins_with("militia_") and tex.atlas.resource_path == MercSprite3D.ghost_path(g.merc_look))
	_check(looks_ok, "ghosts wear the fallen soldiers' look with purple cracks (ghost sheet)")
	# 공격 방식은 살아 있을 때와 같다: 궁병 망령은 원거리 역할로 멀리서 쏘고, 창병 망령은 근접.
	var archer_ghost: Node = ghosts.filter(func(g): return g.merc_look == SquadRoster3D.soldier_look(true)).front() if ghosts.any(func(g): return g.merc_look == SquadRoster3D.soldier_look(true)) else null
	var spear_ghost: Node = ghosts.filter(func(g): return g.merc_look == SquadRoster3D.soldier_look(false)).front() if ghosts.any(func(g): return g.merc_look == SquadRoster3D.soldier_look(false)) else null
	_check(archer_ghost != null and archer_ghost.role == MonsterRoles3D.Role.RANGED and archer_ghost.attack_range > EnemyActor3D.ATTACK_RANGE * 2.0, "archer ghost keeps its bow range (role ranged, range %.1f)" % (archer_ghost.attack_range if archer_ghost else 0.0))
	_check(spear_ghost != null and spear_ghost.role != MonsterRoles3D.Role.RANGED and spear_ghost.attack_range <= EnemyActor3D.ATTACK_RANGE * 1.5, "spear ghost still fights in melee")
	if archer_ghost != null:
		var target: Node = get_nodes_in_group("squad_actors_3d").filter(func(a): return a.alive).front()
		archer_ghost.global_position = target.global_position + Vector3(archer_ghost.attack_range * 0.8, 0, 0)
		target.set_physics_process(false)
		var hp0: int = target.current_hp
		archer_ghost._target = target
		archer_ghost.state = EnemyActor3D.EnemyState.ATTACK
		archer_ghost._attack_cd = 0.0
		# 적은 판단(공격 포함)을 CALM_SLICE(3) 물리 틱에 한 번, 적마다 엇갈려 한다. 처리 프레임 3개로는 판단 틱이 안 올 수 있어
		# 맞을 때까지 물리 틱으로 기다린다(2026-12-10).
		for k in 30:
			await physics_frame
			if target.current_hp < hp0:
				break
		var dist := WorldCoords3D.distance_xz(archer_ghost.global_position, target.global_position)
		_check(target.current_hp < hp0 and dist > EnemyActor3D.ATTACK_RANGE * 2.0, "archer ghost shoots a soldier from %.1f away (hp %d -> %d)" % [dist, hp0, target.current_hp])
		target.set_physics_process(true)
	if OS.get_cmdline_user_args().has("capture"):
		var cam := get_first_node_in_group("camera_controller_3d")
		ghosts[0].global_position = Vector3(-17, 0, 10.5)
		ghosts[1].global_position = Vector3(-14, 0, 11)
		ghosts[0].set_physics_process(false)
		ghosts[1].set_physics_process(false)
		cam.focus_area(Vector3(-15.5, 0, 9.5), Vector2(8, 4.5))
		await _frames(90)
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("D:/game-art/mercs_ai/pixellab/ghost_ingame.png")
	for g in ghosts:
		g.take_damage(999999)
	await _frames(2)
	_check(ledger.get_pending_records().filter(func(r): return r.source_kind == DeathRecord.SourceKind.MERCENARY).is_empty(), "slain ghosts are resolved and never come back")

	# 3일차 밤: 다시 나오지 않는다
	time.advance(time.get_phase_duration() + 0.1)
	await _frames(5)
	time.advance(time.get_phase_duration() + 0.1)
	await _frames(5)
	_check(_ghosts().is_empty(), "a ghost returns only once")
	print("SOLDIER_GHOST_ASSERTIONS=%d/%d" % [checks - failures, checks])
	print("SOLDIER_GHOST_RESULT=" + ("PASS" if failures == 0 else "FAIL"))
	quit(0 if failures == 0 else 1)
