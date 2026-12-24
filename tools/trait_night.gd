extends SceneTree

## 특성이 밤 난이도에 주는 영향(2026-12-24): 같은 용병·같은 웨이브를 특성 없이(off) / 처음 2개(two) / 4개(four)로 싸우게 하고 한 줄로 적는다.
## --arena=판수: 성벽과 병사 없이 용병 6명 대 적 10명(정예 1명 포함)의 작은 전투를 많이 돌려 승률을 센다.
## 사용: Godot --headless --fixed-fps 60 --path . -s res://tools/trait_night.gd -- --wave=5 --mode=two --seed=1

const T := preload("res://scripts/merc_traits_3d.gd")


func _initialize() -> void:
	_run.call_deferred()


func _arg(key: String, fallback: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--%s=" % key):
			return a.get_slice("=", 1)
	return fallback


func _run() -> void:
	var wave := int(_arg("wave", "5"))
	var mode := _arg("mode", "two")
	var pick := int(_arg("seed", "1"))
	seed(pick)
	var time := root.get_node("GameTime")
	time.set_auto_advance(false)
	var main: Node = load("res://scenes/main_3d.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	for i in 40:
		await process_frame
	if _arg("arena", "") != "":
		await _arena(mode, int(_arg("arena", "20")), pick)
		quit(0)
		return
	main.get_node("MercenaryHireSync3D").grant_starting_soldiers()
	root.get_node("InnCapacity")._level = 4
	var roster := root.get_node("MercenaryRoster")
	var ids := []
	for m in _team(mode, pick):
		roster.add_mercenary(m)
		ids.append(m.id)
	var squads := get_first_node_in_group("squad_roster_3d")
	squads.muster()
	await process_frame
	for sq in squads.squads:
		squads.set_post(sq.id, "west_gate")
	for id in ids:
		DefensePosts3D.assign_merc(self, id, "west_gate")
	var waves := root.get_node("WaveManager")
	waves._wave_index = wave - 1
	var spawner := main.find_child("FirstEncounterSpawner3D", true, false)
	spawner.force_wave_scaling = true
	time.advance(time.get_phase_duration() + 0.1)
	for i in 30:
		await physics_frame
	time.set_auto_advance(true)
	var foes: int = spawner.get_enemy_count()
	var night_roster := get_first_node_in_group("mercenary_roster_3d")
	var frames := 0
	while time.get_phase() == time.Phase.NIGHT and spawner.get_enemy_count() > 0 and frames < 5400:
		await physics_frame
		frames += 1
	var alive := 0
	var hp := 0.0
	for id in ids:
		var a = night_roster.get_actor(id)
		if is_instance_valid(a) and a.alive:
			alive += 1
			hp += float(a.current_hp) / Runes3D.Combat.full_hp(a)
	var keep: Node = main.get_node("World3D/Keep")
	print("NIGHT wave=%d mode=%s seed=%d foes=%d left=%d sec=%.0f elites=%d/6 hp=%.2f units=%d keep=%d events=%d" % [wave, mode, pick, foes, spawner.get_enemy_count(), frames / 60.0,
		alive, hp / 6.0, get_nodes_in_group("mercenaries_3d").size(), keep.current_hp,
		roster.get_mercenaries().filter(func(m): return m.has_meta(T.EVENTS)).size()])
	quit(0)


## 직업이 다른 용병 6명. 씨앗마다 특성이 다르다.
func _team(mode: String, pick: int) -> Array:
	var C := MercenaryData.MercClass
	var team := []
	for e in [["sword", C.SWORDSMAN, "m2_veteran"], ["archer", C.ARCHER, "crossbow_ranger"], ["mage", C.MAGE, "greatstaff_mage"], ["lancer", C.LANCER, "iron_vanguard"], ["warrior", C.WARRIOR, "fortress_guardian"], ["healer", C.HEALER, "temple_healer"]]:
		var m := MercenaryData.new("night%d_%s" % [pick, e[0]], e[0], e[1])
		m.max_hp = 130
		m.attack_damage = 14
		m.level = 3
		m.set_meta("grade", "rare")
		MercSprite3D.assign_look(m.id, e[2])
		if mode == "off":
			m.set_meta(T.BORN, "")
		else:
			T.ensure(m)
			if mode == "four":
				for turn in 2:
					var id := T._choose(m, T.CAUSES.keys(), [], T.dice(["night", pick, turn, m.id]))
					m.set_meta(T.GAINED, ",".join(PackedStringArray(T.gained(m) + [id])))
		team.append(m)
	return team


## 서로 멀리 떨어진 자리에서 여덟 판씩 동시에 싸운다.
func _arena(mode: String, count: int, first: int) -> void:
	var time := root.get_node("GameTime")
	var world := get_first_node_in_group("world3d")
	time._phase = time.Phase.NIGHT
	var wins := 0
	var saved := 0
	var hp := 0.0
	var seconds := 0.0
	var foes_left := 0
	var events := {}
	for batch in ceili(count / 8.0):
		time._elapsed = 0.0
		var fights := []
		for slot in 8:
			var at := Vector3(-900 - 300 * slot, 0, 900)
			var mercs := []
			for m in _team(mode, first + batch * 8 + slot):
				var a: MercenaryActor3D = load("res://scenes/mercenary_3d.tscn").instantiate()
				a.merc_data = m
				a.position = at + Vector3(6 if m.is_ranged() else 0, 0, mercs.size() * 2.5 - 6)
				a.defense_point = a.position
				world.add_child(a)
				mercs.append(a)
			var foes := []
			for i in 10:
				var e: EnemyActor3D = load("res://scenes/enemy_3d.tscn").instantiate()
				var big := i < 1
				e.setup("arena_%d_%d_%d" % [batch, slot, i], "적", "west")
				e.records_death = false
				e.max_hp = 300 if big else 70
				e.current_hp = e.max_hp
				e.attack_damage = 16 if big else 8
				e.sprite_look = "goblin_warrior"
				e.set_meta("tier", "elite" if big else "common")
				e.position = at + Vector3(-24 - 3 * (i / 5), 0, (i % 5) * 2.5 - 5)
				world.add_child(e)
				e.set_route([], at)
				e.state = EnemyActor3D.EnemyState.MOVE
				foes.append(e)
			fights.append([mercs, foes, 0.0])
		for frame in 60 * 45:
			await physics_frame
			var open := false
			for f in fights:
				if f[0].any(func(a): return is_instance_valid(a) and a.alive) and f[1].any(func(e): return is_instance_valid(e) and e.alive):
					f[2] = frame / 60.0
					open = true
			if not open:
				break
		for f in fights:
			var left: Array = f[0].filter(func(a): return is_instance_valid(a) and a.alive)
			wins += 1 if not f[1].any(func(e): return is_instance_valid(e) and e.alive) else 0
			saved += left.size()
			foes_left += f[1].filter(func(e): return is_instance_valid(e) and e.alive).size()
			seconds += f[2]
			for a in left:
				hp += float(a.current_hp) / Runes3D.Combat.full_hp(a)
				for cause in str(a.merc_data.get_meta(T.EVENTS, "")).split(",", false):
					events[cause] = int(events.get(cause, 0)) + 1
			for n in f[0] + f[1]:
				if is_instance_valid(n):
					n.queue_free()
		await physics_frame
	var total := ceili(count / 8.0) * 8
	print("NIGHT arena mode=%s fights=%d win=%.0f%% alive=%.2f/6 hp=%.2f foes_left=%.1f/10 sec=%.0f events=%s" % [mode, total, 100.0 * wins / total, float(saved) / total, hp / total / 6.0, float(foes_left) / total, seconds / total, events])
