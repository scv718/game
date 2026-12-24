extends SceneTree

## 2026-12-24 나눠 세우기: 실제 웨이브의 적을 여러 프레임에 나눠 월드에 넣어도 결과는 한꺼번에 넣을 때와 같다.
## 총 수·종류·순서·자리·길·고비·난수, 망령 1회 귀환, 덜 나온 적이 있을 때의 승리 판정, 밤 저장 제한, 나누는 중의 아침.

const WAVE := 10   # 정예와 보스까지 나오는 밤

var checks := 0
var failures := 0
var main: Node
var spawner: Node
var time: Node


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	checks += 1
	print("%s%s  [%.1fs]" % ["PASS: " if ok else "FAIL: ", label, Time.get_ticks_msec() / 1000.0])
	if not ok:
		failures += 1


func _frames(n: int) -> void:
	for i in n:
		await physics_frame


func _open() -> void:
	main = load("res://scenes/main_3d.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	await _frames(20)
	spawner = main.find_child("FirstEncounterSpawner3D", true, false)
	spawner.force_wave_scaling = true


func _close() -> void:
	main.queue_free()
	await _frames(5)


## 밤으로 넘긴다. 같은 웨이브, 같은 날, 같은 난수에서 시작한다.
func _nightfall() -> void:
	var waves := root.get_node("WaveManager")
	waves._wave_index = WAVE - 1
	waves._last_processed_night = -1
	waves._wave_triggered_this_night = false
	waves._nights_until_wave = 0
	time._day_number = WAVE
	seed(77)
	time.advance(time.get_phase_duration() + 0.1)


func _traits(e: Node) -> Array:
	return [e.enemy_id, e.sprite_look, e.role, e.get_meta("tier"), e.get_meta("surge", 0), e.can_climb, e.max_hp, e.attack_damage, snappedf(e.move_speed, 0.001), e._slice, e.records_death]


func _setup(e: Node) -> Array:
	return [e._waypoints.duplicate(), e._final_target, e._core_target != null, e.pack != null, e.pack_slot]


## 다르면 처음 다른 곳을 적는다.
func _first_diff(a: Array, b: Array) -> void:
	for i in maxi(a.size(), b.size()):
		if i >= a.size() or i >= b.size() or a[i] != b[i]:
			print("DIFF %d of %d/%d: %s | %s" % [i, a.size(), b.size(), a[i] if i < a.size() else null, b[i] if i < b.size() else null])
			return


func _run() -> void:
	time = root.get_node("GameTime")
	time.set_auto_advance(false)
	var ledger := root.get_node("DeathLedger")

	# ── 1. 한꺼번에 세운 밤 ──
	await _open()
	_nightfall()
	var placing: int = spawner._placing.size()
	var before := {"traits": spawner._enemies.map(_traits), "count": spawner.get_enemy_count(), "waiting": spawner.surge_status().waiting, "lingering": spawner.lingering_count(), "next": randi()}
	spawner._place_all()
	before.setup = spawner._enemies.map(_setup)
	before.pos = spawner._enemies.map(func(e): return e.position)
	before.order = main.get_node("World3D").get_children().filter(func(n): return n is EnemyActor3D).map(func(e): return e.enemy_id)
	_check(placing > 200, "nightfall leaves the placing for later frames (%d jobs)" % placing)
	_check(before.count == spawner.wave_plan(WAVE).size(), "every planned enemy exists at once (%d)" % before.count)
	_check(spawner.lingering_count() == before.lingering and spawner.surge_status().waiting == before.waiting, "counts do not change once all are placed (%d on the map, %d waiting)" % [before.lingering, before.waiting])
	await _close()

	# ── 2. 나눠 세운 밤: 결과가 같다 ──
	time._phase = time.Phase.DAY
	time._elapsed = 0.0
	await _open()
	var record := DeathRecord.new("")
	record.source_uid = "spread_dead"
	record.source_kind = DeathRecord.SourceKind.MERCENARY
	record.display_name = "돌아올 이"
	record.class_or_type = "Swordsman"
	record.max_hp = 100
	record.attack_damage = 10
	record.attack_interval = 1.0
	record.move_speed = 60.0
	var pos := {}
	node_added.connect(func(n):
		if n is EnemyActor3D and not n is GhostActor3D:
			pos[n.enemy_id] = n.position)
	_nightfall()
	_check(spawner._enemies.map(_traits) == before.traits, "same enemies, kinds, order, surges and random slices")
	_first_diff(before.traits, spawner._enemies.map(_traits))
	_check(randi() == before.next, "the shared random stream moved by the same amount")
	_check(spawner._placing.size() == placing and pos.is_empty(), "nothing is in the world yet")

	# 덜 나온 적이 있는데 이긴 것으로 치지 않는다: 먼저 선 적을 나오는 대로 쓰러뜨린다.
	var sounds := get_first_node_in_group("sound_events_3d")
	var frames := 0
	var most := 0
	var setup := {}
	var saved := false
	while not spawner._placing.is_empty() and frames < 2000:
		var had := pos.size()
		await process_frame
		frames += 1
		most = maxi(most, pos.size() - had)
		for e in spawner._enemies:
			if e.get_parent() != null and not setup.has(e.enemy_id):
				setup[e.enemy_id] = _setup(e)
		saved = saved or get_first_node_in_group("save_game_3d").save_block_reason() == ""
		sounds._scan()
		if sounds.wave_alive == 0:
			break
	_check(frames > 5 and most < 60, "spread over %d frames, at most %d in one frame" % [frames, most])
	_check(sounds.wave_alive > 0, "the raid is never counted as over while enemies are still coming")
	_check(not saved, "the game cannot be saved during the night, also while placing")
	_check(spawner._enemies.map(func(e): return pos.get(e.enemy_id)) == before.pos, "same places")
	_check(main.get_node("World3D").get_children().filter(func(n): return n is EnemyActor3D and not n is GhostActor3D).map(func(e): return e.enemy_id) == before.order, "same order in the world")
	_check(spawner._enemies.map(func(e): return setup.get(e.enemy_id, _setup(e)).slice(1, 3)) == before.setup.map(func(s): return s.slice(1, 3)), "same goals")
	_first_diff(before.setup, spawner._enemies.map(_setup))
	_first_diff(before.order, main.get_node("World3D").get_children().filter(func(n): return n is EnemyActor3D and not n is GhostActor3D).map(func(e): return e.enemy_id))
	_check(spawner._enemies.map(func(e): return _setup(e).slice(3)) == before.setup.map(func(s): return s.slice(3)), "same packs")
	_check(spawner.get_enemy_count() == before.count and spawner.surge_status().waiting == before.waiting, "same totals at the end")
	_check(spawner.spawn_encounter() == 0 and spawner.get_enemy_count() == before.count, "the same night does not spawn twice")
	await _close()

	# ── 3. 나누는 중에 첫 고비를 다 죽여도 끝나지 않고, 나누는 중에 아침이 와도 빠지는 적이 없다. 망령은 한 번만 ──
	time._phase = time.Phase.DAY
	time._elapsed = 0.0
	await _open()
	ledger.record_death(record.to_snapshot())
	_nightfall()
	var ghosts := func(): return get_nodes_in_group("ghosts_3d").filter(func(g): return not g.is_queued_for_deletion()).size()
	var total: int = spawner.get_enemy_count()
	_check(ghosts.call() == 1 and total == before.count - 1, "one dead ally returns as one ghost and takes one enemy's place (%d + %d)" % [total, ghosts.call()])
	while spawner.get_enemies().filter(func(e): return e.is_in_group("enemies_3d")).size() < 3 and not spawner._placing.is_empty():
		await process_frame
	var killed := 0
	for e in spawner.get_enemies():
		if e.is_in_group("enemies_3d"):
			e.take_damage(999999)
			killed += 1
	_check(killed >= 3 and not spawner._placing.is_empty(), "%d killed while others are still coming (%d jobs left)" % [killed, spawner._placing.size()])
	_check(spawner.get_enemy_count() == total - killed and spawner.lingering_count() > 0, "the rest are still counted (%d)" % spawner.get_enemy_count())
	var waiting: int = spawner.surge_status().waiting
	var left: int = spawner.lingering_count()
	_check(not spawner._placing.is_empty(), "morning comes while still placing")
	time.advance(time.get_phase_duration() + 0.1)
	_check(spawner._placing.is_empty() and spawner.lingering_count() == left and spawner._carry_hold.size() == waiting, "nobody is lost at dawn (%d on the map, %d carried)" % [left, waiting])
	var snap: Dictionary = spawner.to_snapshot()
	_check(snap.field.size() == left and snap.carried.size() == waiting, "the day save holds all of them")
	_check(ghosts.call() == 0 and ledger.get_pending_records().is_empty(), "the ghost does not come back a second time")

	# ── 4. 다음 밤을 나누는 중에 불러오면(빈 저장) 세우지 않은 적도 사라진다 ──
	time.advance(time.get_phase_duration() + 0.1)
	var carried: int = spawner._surge_wait[0].size()
	await _frames(3)
	_check(carried == waiting and not spawner._surge_wait.has(0) and spawner.get_enemy_count() == left + waiting + spawner.wave_plan(WAVE + 1).size(), "last night's enemies join the first surge at once (%d)" % carried)
	_check(not spawner._placing.is_empty(), "the new enemies are still spread (%d jobs left)" % spawner._placing.size())
	spawner.from_snapshot({})
	_check(spawner._placing.is_empty() and spawner.get_enemy_count() == 0, "loading drops enemies not placed yet")

	# ── 5. 고비를 당겨도 다 세운 다음에 나온다 / 세우는 중에 장면을 닫아도 남는 노드가 없다 ──
	spawner.despawn_encounter()
	spawner.spawn_encounter()
	var second: int = spawner._surge_wait[1].size()
	_check(spawner.release_next_surge() == second and spawner._placing.is_empty(), "an early surge brings all its %d enemies" % second)
	spawner.despawn_encounter()
	spawner.spawn_encounter()
	var orphan: Node = spawner._enemies.back()
	_check(orphan.get_parent() == null, "one enemy is still outside the world")
	await _close()
	_check(not is_instance_valid(orphan), "closing the scene frees enemies that were never placed")

	print("SPREAD_SPAWN checks=%d failures=%d" % [checks, failures])
	print("SPREAD_SPAWN_RESULT=" + ("PASS" if failures == 0 else "FAIL"))
	quit(1 if failures > 0 else 0)
