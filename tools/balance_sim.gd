extends SceneTree

## 밸런스 시뮬레이션: 실제 메인 장면으로 N일을 자동 진행한다. 플레이어는 "무난한 선택"을 한다고 가정한다.
## - 새 게임 기본 창병 2명 + 시작 골드 30, 아침 세금(민가 1채당 골드 5).
## - 매일 낮: 놀고 있는 정예를 부대장으로, 목재가 되면 민가 1채, 주점·성 업그레이드는 자원이 되면.
## - 부대는 서쪽, 4웨이브부터 두 번째 부대는 북쪽.
## 사용: godot --headless --path . -s res://tools/balance_sim.gd -- --nights=6 [--wood-per-day=40]

var nights := 6
var wood_per_day := 40
var focus_commander := false


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--nights="):
			nights = int(arg.get_slice("=", 1))
		elif arg == "--focus-commander":
			focus_commander = true
		elif arg.begins_with("--wood-per-day="):
			wood_per_day = int(arg.get_slice("=", 1))
	call_deferred("_run")


func _run() -> void:
	var time := root.get_node("GameTime")
	var res := root.get_node("VillageResources")
	time.set_auto_advance(false)
	var main: Node = load("res://scenes/main_3d.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	for i in 40:
		await process_frame
	var sync := main.get_node("MercenaryHireSync3D")
	sync.grant_starting_soldiers()
	var spawner := main.get_node("FirstEncounterSpawner3D")
	spawner.force_wave_scaling = true
	if "--no-roles" in OS.get_cmdline_user_args():
		spawner.roles_enabled = false
	var squads: SquadRoster3D = get_first_node_in_group("squad_roster_3d")
	var builder: TownBuilder3D = get_first_node_in_group("town_builder_3d")
	var keep: Node3D = main.get_node("World3D/Keep")
	var house_spots := [Vector3(-60, 0, 62), Vector3(-36, 0, 62), Vector3(60, 0, 62), Vector3(-60, 0, -62), Vector3(40, 0, -40), Vector3(-75, 0, 30), Vector3(30, 0, 75)]
	for night in range(1, nights + 1):
		# ── 낮: 플레이어 선택 ──
		res.add("wood", wood_per_day)
		var actions: Array[String] = []
		# 2026-11-17: 부대장 고용 없음. 놀고 있는 정예를 부대장으로 넣는다.
		squads.muster()
		for sq in squads.squads:
			var free: Array = squads.available_elites()
			if sq.elite_id == "" and not free.is_empty() and squads.assign_elite(sq.id, free[0].id):
				actions.append("정예 부대장")
		if res.get_amount("wood") >= 20 and not house_spots.is_empty():
			builder.begin("house")
			while res.get_amount("wood") >= 20 and not house_spots.is_empty():
				var p: Vector3 = house_spots.pop_front()
				builder.update_preview(p)
				if builder._valid and builder.click_at(p):
					actions.append("민가")
			builder.cancel()
		for core_type in ["tavern", "keep", "equipment", "grocery"]:
			for b in get_nodes_in_group("core_buildings_3d"):
				if b.get_core_type() == core_type and CoreUpgrades.upgrade(b):
					actions.append("%s 업그레이드" % core_type)
		# 남는 골드로 정예 용병 고용(주점 후보, 싼 순서)
		var tavern_ui := get_first_node_in_group("recruitment_ui")
		var cands: Array = MercCandidates.today(self)
		cands.sort_custom(func(a, b): return int(a.cost) < int(b.cost))
		for c in cands:
			if res.get_amount("gold") >= int(c.cost) and tavern_ui.hire_candidate(String(c.id)):
				actions.append("정예 %s" % MercCandidates.GRADE_NAMES[c.grade])
		squads.muster()
		# 오늘 밤 예고에 북쪽이 있으면 부대 하나를 북쪽으로
		var north_tonight: bool = spawner.wave_plan(root.get_node("WaveManager").get_wave_index() + 1).any(func(e): return e.dir == "north")
		for i in squads.squads.size():
			squads.set_zone(squads.squads[i].id, MercenaryData.DefenseZone.NORTH if north_tonight and i % 2 == 1 else MercenaryData.DefenseZone.WEST)
			# --wall: 첫 부대는 서쪽 성벽 위, 나머지는 서문(2026-11-21 성벽 수비)
			if "--wall" in OS.get_cmdline_user_args():
				squads.set_post(squads.squads[i].id, WallRampart3D.POST if i == 0 else "west_gate")
		var squad_men := squads.total_soldiers() + squads.squads.size()
		# ── 밤 ──
		var deaths_before: int = root.get_node("DeathLedger").get_death_count()
		time.advance(time.get_phase_duration() + 0.1)
		time.set_auto_advance(true)
		for i in 5:
			await process_frame
		var enemies: Array = spawner.get_enemies()
		var tiers := {}
		for e in enemies:
			tiers[e.get_meta("tier", "?")] = tiers.get(e.get_meta("tier", "?"), 0) + 1
		var allies_start := get_nodes_in_group("mercenaries_3d").size()
		var frames := 0
		var gate_min := 1.0
		var hp_start := 0
		var max_sum := 0
		for m in get_nodes_in_group("mercenaries_3d"):
			hp_start += int(m.current_hp)
		while time.get_phase() == time.Phase.NIGHT and keep.alive and frames < 12000:
			await physics_frame
			frames += 1
			# --focus-commander: 플레이어가 적 지휘관에게 '집중'을 거는 대응(30프레임마다 확인).
			if focus_commander and frames % 30 == 0:
				var roster3d: Node = get_first_node_in_group("mercenary_roster_3d")
				if roster3d.focus_target == null or not is_instance_valid(roster3d.focus_target):
					for e in spawner.get_enemies():
						if is_instance_valid(e) and e.alive and e.role == MonsterRoles3D.Role.COMMANDER and e.global_position.x > -200.0:
							roster3d.set_focus_target(e)
							break
			if frames == 8400:
				for e in spawner.get_enemies():
					if is_instance_valid(e) and e.alive:
						print("BALANCE_LATE night=%d look=%s role=%s state=%d pos=%s hp=%d/%d target=%s struct=%s" % [night, e.sprite_look, e.role, e.state, e.global_position.round(), e.current_hp, e.max_hp, e._target, e.get_structure_target()])
			if frames % 10 == 0:
				for g in get_nodes_in_group("gates_3d"):
					gate_min = minf(gate_min, float(g.current_hp) / maxf(g.max_hp, 1))
				var cur := 0
				for m in get_nodes_in_group("mercenaries_3d"):
					cur += int(m.current_hp)
				max_sum = maxi(max_sum, hp_start - cur)
			if spawner.get_enemy_count() == 0 and frames > 600:
				break
		var allies_end := get_nodes_in_group("mercenaries_3d").size()
		var breached := 0
		for e in enemies:
			if is_instance_valid(e) and e.has_meta("breached_wall"):
				breached += 1
		print("BALANCE_TENSION night=%d gate_min=%d%% ally_hp_dip=%d/%d climbers_in=%d" % [night, int(gate_min * 100.0), max_sum, hp_start, breached])
		var recs: Array = root.get_node("DeathLedger").get_all_records().slice(deaths_before)
		print("BALANCE_DEATHS night=%d ally=%d enemy=%d frames=%d phase=%d" % [night, recs.filter(func(r): return r.source_kind != DeathRecord.SourceKind.ENEMY).size(), recs.filter(func(r): return r.source_kind == DeathRecord.SourceKind.ENEMY).size(), frames, time.get_phase()])
		var alive_roles := {}
		for e in spawner.get_enemies():
			if is_instance_valid(e) and e.alive:
				var rn := MonsterRoles3D.name_ko(e.role) if e.role >= 0 else "없음"
				alive_roles[rn] = alive_roles.get(rn, 0) + 1
		print("BALANCE_ALIVE night=%d roles=%s state=%s" % [night, alive_roles, spawner.get_enemies().filter(func(e): return is_instance_valid(e) and e.alive).map(func(e): return [e.state, int(e.global_position.x), int(e.global_position.z)])])
		var down := []
		for group in SiegeTarget3D.GROUPS:
			for n in get_nodes_in_group(group):
				if SiegeTarget3D.is_destroyed(n):
					down.append(n.name)
		print("BALANCE night=%d wave=%d enemies=%s left=%d | allies %d->%d (squad men %d) | keep %d/%d | destroyed=%d | gold=%d wood=%d | t=%.0fs | %s" % [
			night, root.get_node("WaveManager").get_wave_index(), tiers, spawner.get_enemy_count(), allies_start, allies_end, squad_men,
			keep.current_hp, keep.max_hp, down.size(), res.get_amount("gold"), res.get_amount("wood"), time.get_phase_elapsed(), ", ".join(actions)])
		time.set_auto_advance(false)
		if not keep.alive:
			print("BALANCE_RESULT=LOST night=%d" % night)
			quit(0)
			return
		# 남은 밤을 넘기고 아침으로
		if time.get_phase() == time.Phase.NIGHT:
			time.advance(time.get_phase_duration() - time.get_phase_elapsed() + 0.1)
		for i in 5:
			await process_frame
	print("BALANCE_RESULT=SURVIVED nights=%d" % nights)
	quit(0)
