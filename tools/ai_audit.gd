extends SceneTree

## 적·아군 AI 관찰(2026-11-23, 사용자: "적 AI와 아군 AI 개선작업하자").
## 실제 메인 장면에서 웨이브 하나를 돌리며 0.5초마다 아군·적 상태를 재서, 비효율·멍때림·막힘을 숫자로 뽑는다.
## 사용: godot --audio-driver Dummy --headless -s res://tools/ai_audit.gd -- [--wave=3] [--layout=wall|gate|field]

var wave := 3
var layout := "wall"

const SAMPLE := 0.5
const NEAR := 12.0


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--wave="):
			wave = int(arg.get_slice("=", 1))
		elif arg.begins_with("--layout="):
			layout = arg.get_slice("=", 1)
	call_deferred("_run")


func _run() -> void:
	var time := root.get_node("GameTime")
	time.set_auto_advance(false)
	var main: Node = load("res://scenes/main_3d.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	for i in 40:
		await process_frame
	main.get_node("MercenaryHireSync3D").grant_starting_soldiers()
	var roster := root.get_node("MercenaryRoster")
	var elites := [["ai_sword", MercenaryData.MercClass.SWORDSMAN], ["ai_archer", MercenaryData.MercClass.ARCHER],
		["ai_mage", MercenaryData.MercClass.MAGE], ["ai_lancer", MercenaryData.MercClass.LANCER]]
	for e in elites:
		var m := MercenaryData.new(e[0], e[0], e[1])
		m.set_meta("grade", "rare")
		roster.add_mercenary(m)
	var squads = get_first_node_in_group("squad_roster_3d")
	squads.muster()
	await process_frame
	match layout:
		"wall":
			for i in squads.squads.size():
				squads.set_post(squads.squads[i].id, "west_wall" if i == 0 else "west_gate")
			DefensePosts3D.assign_merc(self, "ai_archer", "west_wall")
			DefensePosts3D.assign_merc(self, "ai_mage", "west_wall")
			DefensePosts3D.assign_merc(self, "ai_sword", "west_gate")
			DefensePosts3D.assign_merc(self, "ai_lancer", "west_gate")
		"field":
			for i in squads.squads.size():
				squads.set_post(squads.squads[i].id, "camp")
			for id in ["ai_sword", "ai_archer", "ai_mage", "ai_lancer"]:
				DefensePosts3D.assign_merc(self, id, "camp")
		_:
			for i in squads.squads.size():
				squads.set_post(squads.squads[i].id, "west_gate")
			for id in ["ai_sword", "ai_archer", "ai_mage", "ai_lancer"]:
				DefensePosts3D.assign_merc(self, id, "west_gate")
	# --palisade[=x]: 서문 앞(기본 x=-112)에 남북으로 목책 줄(12 × 5구간)을 친다(플레이어 목책).
	var palisades := []
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--palisade"):
			var px := -112.0 if not "=" in arg else float(arg.get_slice("=", 1))
			var parent := get_first_node_in_group("world3d").find_child("TownWall3D", true, false)
			for k in 5:
				var piece = load("res://scripts/town_wall_3d.gd").make_segment("palisade", 1.5, 12.0)
				piece.set_meta("player_wall", true)
				parent.add_child(piece)
				piece.global_transform = Transform3D(Basis(Vector3.UP, PI / 2.0), Vector3(px, 0, -24.0 + k * 12.0))
				palisades.append(piece)
			# --palisade_seal: 줄 양끝을 성벽까지 이어 완전히 막는다(가로 구간 z=±36, x -112 → -97)
			if "--palisade_seal" in OS.get_cmdline_user_args():
				for zz in [-36.0, 36.0]:
					for xx in [-106.0, -100.0]:
						var cap = load("res://scripts/town_wall_3d.gd").make_segment("palisade", 1.5, 12.0)
						cap.set_meta("player_wall", true)
						parent.add_child(cap)
						cap.global_transform = Transform3D(Basis.IDENTITY, Vector3(xx, 0, zz))
						palisades.append(cap)
				for zz in [-36.0, 36.0]:
					var side = load("res://scripts/town_wall_3d.gd").make_segment("palisade", 1.5, 12.0)
					side.set_meta("player_wall", true)
					parent.add_child(side)
					side.global_transform = Transform3D(Basis(Vector3.UP, PI / 2.0), Vector3(px, 0, zz))
					palisades.append(side)
			NavigationPolicy3D.request_rebuild_debounced(self)
			for i in 90:
				await physics_frame
	# --torches: 2026-11-23 서쪽 성벽 밖에 횃불대를 세운다(x=-108 줄 7개, x=-124 줄 5개).
	var torches := []
	if "--torches" in OS.get_cmdline_user_args():
		var world3d := get_first_node_in_group("world3d")
		for z in [-42.0, -28.0, -14.0, 0.0, 14.0, 28.0, 42.0]:
			torches.append(Vector3(-108, 0, z))
		for z in [-28.0, -14.0, 0.0, 14.0, 28.0]:
			torches.append(Vector3(-124, 0, z))
		for i in torches.size():
			var t = load("res://scripts/torch_post_3d.gd").new()
			world3d.add_child(t)
			t.global_position = torches[i]
			torches[i] = t
	var dark_samples := 0
	var near_samples := 0
	var waves := root.get_node("WaveManager")
	waves._wave_index = wave - 1
	var spawner := main.find_child("FirstEncounterSpawner3D", true, false)
	spawner.force_wave_scaling = true
	time.advance(time.get_phase_duration() + 0.1)
	for i in 30:
		await physics_frame
	if spawner.get_enemy_count() == 0:
		waves._wave_index = wave
		spawner.spawn_encounter()
	time.set_auto_advance(true)
	var all_enemies: Array = spawner.get_enemies()
	var start_hp := {}
	for e in all_enemies:
		start_hp[e] = e.max_hp
	print("AI_AUDIT wave=%d layout=%s enemies=%d allies=%d" % [wave, layout, all_enemies.size(), get_nodes_in_group("mercenaries_3d").size()])

	var ally_state := {}
	var enemy_state := {}
	var idle_near := 0
	var wall_idle := 0
	var ally_samples := 0
	var enemy_samples := 0
	var overkill := 0
	var stuck_ally := 0
	var stuck_enemy := 0
	var hold_enemy := 0
	var last_pos := {}
	var still := {}
	var gate_min := 1.0
	var ally_deaths := 0
	var allies_before := get_nodes_in_group("mercenaries_3d").size()
	var first_contact := -1.0
	var clock := 0.0
	var stuck_spots := {}
	var pal_attackers := {}
	var pal_around := {}
	var pal_first_hit := -1.0
	var dead_allies := {}
	var inside := {}
	var engaged_enemy := {}
	var kill_times := []
	var spawn_seen := {}
	var alive_prev := {}
	# 2026-11-23 사용자: "계속 부르르르 떨면서 아군 용병 ai 고장". 매 물리 프레임 아군의 이동 방향이
	# 확 뒤집히는 횟수(flip)와 상태가 1초 안에 왔다 갔다 하는 횟수(bounce)를 센다.
	var jit := {"flip": {}, "bounce": {}, "why": {}, "prev_v": {}, "prev_st": {}, "st_time": {}, "frames": 0}
	var jitter_probe := func() -> void:
		jit.frames += 1
		for m in get_nodes_in_group("mercenaries_3d"):
			if not is_instance_valid(m) or not m.alive:
				continue
			var k = m.get_instance_id()
			var v: Vector3 = m.velocity
			v.y = 0.0
			var st: String = MercenaryActor3D.MercState.keys()[m.state] if m.state < MercenaryActor3D.MercState.size() else str(m.state)
			if m.get("drafted"):
				st = "DRAFTED"
			if m.get("on_wall"):
				st = "WALL"
			var pv: Vector3 = jit.prev_v.get(k, Vector3.ZERO)
			if v.length() > 0.5 and pv.length() > 0.5 and v.normalized().dot(pv.normalized()) < -0.3:
				jit.flip[k] = int(jit.flip.get(k, 0)) + 1
				var ft = m.get_target()
				var fd: float = WorldCoords3D.distance_xz(m.global_position, ft.global_position) if ft != null and is_instance_valid(ft) else -1.0
				var tag := "flip:%s %s d%.0f" % [st, "ranged" if m.merc_data.is_ranged() else "melee", fd]
				jit.why[tag] = int(jit.why.get(tag, 0)) + 1
			jit.prev_v[k] = v
			var ps: String = jit.prev_st.get(k, st)
			if ps != st:
				var since: int = jit.frames - int(jit.st_time.get(k, 0))
				if since < 60:
					jit.bounce[k] = int(jit.bounce.get(k, 0)) + 1
					var tgt = m.get_target()
					var same: bool = tgt != null and jit.get("tgt_" + str(k)) == tgt
					var dist: float = WorldCoords3D.distance_xz(m.global_position, tgt.global_position) - m._attack_range(tgt) if tgt != null and is_instance_valid(tgt) else -99.0
					var tag2 := "bounce:%s>%s %s d%+.0f" % [ps, st, "same" if same else "new", dist]
					jit.why[tag2] = int(jit.why.get(tag2, 0)) + 1
				jit.st_time[k] = jit.frames
			jit.prev_st[k] = st
			jit["tgt_" + str(k)] = m.get_target()
	physics_frame.connect(jitter_probe)
	while time.get_phase() == time.Phase.NIGHT and clock < 174.0:
		await create_timer(SAMPLE).timeout
		clock += SAMPLE
		var enemies := get_nodes_in_group("enemies_3d").filter(func(e): return is_instance_valid(e) and e.alive)
		var mercs := get_nodes_in_group("mercenaries_3d").filter(func(m): return is_instance_valid(m) and m.alive)
		for m in get_nodes_in_group("mercenaries_3d"):
			if is_instance_valid(m):
				alive_prev[m.get_instance_id()] = m
		for k in alive_prev.keys():
			var mm = alive_prev[k]
			if not is_instance_valid(mm) or not mm.alive:
				dead_allies[k] = true
		for e in get_nodes_in_group("enemies_3d"):
			if not spawn_seen.has(e):
				spawn_seen[e] = clock
			if e.global_position.x > -95.0 and e.alive:
				inside[e.get_instance_id()] = true
		var targeted := {}
		for m in mercs:
			ally_samples += 1
			var st: String = MercenaryActor3D.MercState.keys()[m.state] if m.state < MercenaryActor3D.MercState.size() else str(m.state)
			ally_state[st] = ally_state.get(st, 0) + 1
			var t = m.get_target()
			if t != null and is_instance_valid(t):
				targeted[t] = targeted.get(t, 0) + 1
			var near := false
			for e in enemies:
				if WorldCoords3D.distance_xz(e.global_position, m.global_position) <= NEAR and m._can_reach(e):
					near = true
					break
			if near and first_contact < 0.0:
				first_contact = clock
			if near and st in ["IDLE", "ACQUIRE_TARGET", "RETURN_TO_DEFENSE_ZONE", "REGROUP"]:
				idle_near += 1
				var ne: Node3D = null
				for e in enemies:
					if WorldCoords3D.distance_xz(e.global_position, m.global_position) <= NEAR and m._can_reach(e):
						ne = e
						break
				var why := "%s/%s d_zone=%d unreach=%s eState=%s" % [st, "ranged" if m.merc_data.is_ranged() else "melee", int(WorldCoords3D.distance_xz(ne.global_position, m.defense_point)), ne == m._unreachable_target and m._unreachable_cooldown > 0.0, EnemyActor3D.EnemyState.keys()[ne.state]]
				stuck_spots["idle:" + why.substr(0, 60)] = stuck_spots.get("idle:" + why.substr(0, 60), 0) + 1
			if m.get("on_wall") == true and m.merc_data.is_ranged() and (t == null or not is_instance_valid(t)):
				for e in enemies:
					if WorldCoords3D.distance_xz(e.global_position, m.global_position) <= m._attack_range():
						wall_idle += 1
						break
			var key = m.get_instance_id()
			var p: Vector3 = m.global_position
			if last_pos.has(key) and st in ["MOVE_TO_TARGET", "RETURN_TO_DEFENSE_ZONE", "REGROUP"] and p.distance_to(last_pos[key]) < 0.15:
				still[key] = still.get(key, 0) + 1
				if still[key] >= 4:
					stuck_ally += 1
					var sk := "ally_stuck:%s %d,%d post %d,%d" % [st, int(p.x / 5) * 5, int(p.z / 5) * 5, int(m.defense_point.x), int(m.defense_point.z)]
					stuck_spots[sk] = stuck_spots.get(sk, 0) + 1
			else:
				still[key] = 0
			last_pos[key] = p
		for e in targeted:
			engaged_enemy[e.get_instance_id()] = true
			if targeted[e] >= 4 and e.current_hp < e.max_hp * 0.3:
				overkill += 1
		for e in enemies:
			enemy_samples += 1
			if e.global_position.x > -150.0 and e.global_position.x < -96.0:
				near_samples += 1
				if e.get("lit") == false:
					dark_samples += 1
			var st2: String = EnemyActor3D.EnemyState.keys()[e.state]
			enemy_state[st2] = enemy_state.get(st2, 0) + 1
			if e.state == EnemyActor3D.EnemyState.HOLD:
				hold_enemy += 1
			var k2 = e.get_instance_id()
			var p2: Vector3 = e.global_position
			if last_pos.has(k2) and e.state == EnemyActor3D.EnemyState.MOVE and p2.distance_to(last_pos[k2]) < 0.15:
				still[k2] = still.get(k2, 0) + 1
				if still[k2] >= 4:
					stuck_enemy += 1
					var cell := "%d,%d" % [int(p2.x / 10) * 10, int(p2.z / 10) * 10]
					stuck_spots[cell] = stuck_spots.get(cell, 0) + 1
					var why := "aggro" if e.get("_aggro") else ("struct" if e._structure_target != null else ("gap" if e._gap_left > 0.0 else (("pack_" + str(e.pack.stage) + ("L" if e.pack.leader == e else "M")) if e.pack != null else "route")))
					stuck_spots["why_" + why] = stuck_spots.get("why_" + why, 0) + 1
			else:
				still[k2] = 0
			last_pos[k2] = p2
		for g in get_nodes_in_group("gates_3d"):
			gate_min = minf(gate_min, float(g.current_hp) / maxf(g.max_hp, 1))
		for e in enemies:
			var st_t = e.get("_structure_target")
			if st_t != null and is_instance_valid(st_t) and st_t.has_meta("player_wall"):
				pal_attackers[e.get_instance_id()] = true
				if pal_first_hit < 0.0 and e.state == EnemyActor3D.EnemyState.STRUCTURE_ATTACK:
					pal_first_hit = clock
			if e.global_position.x > -110.0 and absf(e.global_position.z) > 32.0 and e.global_position.x < -96.0:
				pal_around[e.get_instance_id()] = true
		if enemies.is_empty() and spawner.get_enemy_count() == 0 and clock > 10.0:
			break
	ally_deaths = dead_allies.size()
	var alive_end: int = spawner.get_enemy_count()
	var killed: int = all_enemies.filter(func(e): return not is_instance_valid(e) or not e.alive).size()
	var pct := func(d: Dictionary, n: int) -> String:
		var parts := []
		for k in d:
			parts.append("%s %d%%" % [k, int(100.0 * d[k] / maxi(n, 1))])
		return ", ".join(parts)
	if not palisades.is_empty():
		var down := palisades.filter(func(pc): return SiegeTarget3D.is_destroyed(pc)).size()
		var hp := []
		for pc in palisades:
			hp.append(SiegeTarget3D.current_hp(pc))
		print("AI_PALISADE down=%d/%d hp=%s first_hit=%.0fs attackers=%d went_around_ends=%d" % [down, palisades.size(), hp, pal_first_hit, pal_attackers.size(), pal_around.size()])
	print("AI_LIGHT dark_near_wall=%d%% torches_out=%d/%d" % [int(100.0 * dark_samples / maxi(near_samples, 1)), torches.filter(func(t): return is_instance_valid(t) and t.is_snuffed()).size(), torches.size()])
	print("AI_TIME end=%.0fs first_contact=%.0fs killed=%d/%d alive_at_dawn=%d got_inside_town=%d never_engaged_by_allies=%d" % [clock, first_contact, killed, all_enemies.size(), alive_end, inside.size(), all_enemies.size() - engaged_enemy.size()])
	for e in all_enemies:
		if is_instance_valid(e) and e.alive:
			print("AI_SURVIVOR look=%s role=%s state=%s pos=%s hp=%d/%d visible=%s in_group=%s climber=%s" % [e.sprite_look, e.role, EnemyActor3D.EnemyState.keys()[e.state], e.global_position.round(), e.current_hp, e.max_hp, e.visible, e.is_in_group("enemies_3d"), e.get("can_climb")])
	print("AI_ALLY states: ", pct.call(ally_state, ally_samples))
	print("AI_ALLY idle_with_enemy_near=%d%% wall_idle_with_target_in_range=%d stuck_samples=%d overkill_samples=%d deaths=%d" % [int(100.0 * idle_near / maxi(ally_samples, 1)), wall_idle, stuck_ally, overkill, ally_deaths])
	var flips := 0
	var bounces := 0
	var jittery := 0
	for k in jit.flip:
		flips += int(jit.flip[k])
	for k in jit.bounce:
		bounces += int(jit.bounce[k])
	for k in jit.prev_v:
		if int(jit.flip.get(k, 0)) + int(jit.bounce.get(k, 0)) >= 60:
			jittery += 1
	var whys: Array = jit.why.keys()
	whys.sort_custom(func(a, b): return jit.why[a] > jit.why[b])
	print("AI_JITTER flips=%d bounces=%d jittery_allies=%d/%d top=%s" % [flips, bounces, jittery, jit.prev_v.size(), whys.slice(0, 14).map(func(w): return "%s:%d" % [w, jit.why[w]])])
	print("AI_ENEMY states: ", pct.call(enemy_state, enemy_samples))
	var spots := stuck_spots.keys()
	spots.sort_custom(func(a, b): return stuck_spots[a] > stuck_spots[b])
	print("AI_ENEMY hold_samples=%d stuck_samples=%d top_stuck=%s gate_min=%d%%" % [hold_enemy, stuck_enemy, spots.slice(0, 8).map(func(s): return "%s:%d" % [s, stuck_spots[s]]), int(gate_min * 100.0)])
	quit(0)
