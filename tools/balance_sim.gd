extends SceneTree

## 밸런스 시뮬레이션: 실제 메인 장면으로 N일을 자동 진행한다. 플레이어는 "무난한 선택"을 한다고 가정한다.
## - 새 게임 기본 창병 2명 + 시작 골드 30, 아침 세금(민가 1채당 골드 5).
## - 매일 낮: 골드가 되면 부대장 고용, 목재가 되면 민가 1채, 주점·성 업그레이드는 자원이 되면.
## - 부대는 서쪽, 4웨이브부터 두 번째 부대는 북쪽.
## 사용: godot --headless --path . -s res://tools/balance_sim.gd -- --nights=6 [--wood-per-day=40]

var nights := 6
var wood_per_day := 40


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--nights="):
			nights = int(arg.get_slice("=", 1))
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
	var squads: SquadRoster3D = get_first_node_in_group("squad_roster_3d")
	var builder: TownBuilder3D = get_first_node_in_group("town_builder_3d")
	var keep: Node3D = main.get_node("World3D/Keep")
	var house_spots := [Vector3(-60, 0, 62), Vector3(-36, 0, 62), Vector3(60, 0, 62), Vector3(-60, 0, -62), Vector3(40, 0, -40), Vector3(-75, 0, 30), Vector3(30, 0, 75)]
	for night in range(1, nights + 1):
		# ── 낮: 플레이어 선택 ──
		res.add("wood", wood_per_day)
		var actions: Array[String] = []
		while squads.hire_block_reason() == "":
			squads.hire_leader()
			actions.append("부대장 고용")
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
		while time.get_phase() == time.Phase.NIGHT and keep.alive and frames < 12000:
			await physics_frame
			frames += 1
			if spawner.get_enemy_count() == 0 and frames > 600:
				break
		var allies_end := get_nodes_in_group("mercenaries_3d").size()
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
