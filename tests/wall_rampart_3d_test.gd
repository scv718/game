extends SceneTree

## 2026-11-21 성벽 위 배치(방향 B 성벽 수비 1단계): 진지 '서쪽 성벽'의 원거리 병력은 밤에 서문 둘레 성벽 위로 오르고,
## 근접은 성문 안쪽을 지킨다. 성벽 위 유닛은 사거리 +보너스, 근접 적은 노리지 못하고 원거리 적은 노린다.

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
		await physics_frame


func _run() -> void:
	var time := root.get_node("GameTime")
	time.set_auto_advance(false)
	var main: Node = load("res://scenes/main_3d.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	await _frames(40)
	var world := get_first_node_in_group("world3d")

	# 자리: 서문 둘레 돌 성벽 위
	var gate := WallRampart3D.anchor(self)
	var slots := WallRampart3D.free_slots(self, gate, 64)
	_check(slots.size() >= 12, "the stone walls around the west gate have rampart slots (%d)" % slots.size())
	_check(slots.size() > 0 and slots[0].pos.y > 5.5 and WorldCoords3D.distance_xz(slots[0].pos, gate) < 40.0, "slots sit on the wall top near the gate (y %.1f)" % (slots[0].pos.y if slots.size() > 0 else 0.0))
	_check(DefensePosts3D.POSTS.has(WallRampart3D.POST) and DefensePosts3D.is_main(WallRampart3D.POST), "'서쪽 성벽' is a main post")

	# 정예: 궁수·검사, 부대 1개를 서쪽 성벽에
	var roster := root.get_node("MercenaryRoster")
	var archer := MercenaryData.new("wall_archer", "궁수 리아", MercenaryData.MercClass.ARCHER)
	roster.add_mercenary(archer)
	var sword := MercenaryData.new("wall_sword", "검사 카엘", MercenaryData.MercClass.SWORDSMAN)
	roster.add_mercenary(sword)
	var squads: SquadRoster3D = get_first_node_in_group("squad_roster_3d")
	squads.muster()
	await _frames(3)
	_check(squads.squads.size() > 0, "a squad mustered")
	var sq: Dictionary = squads.squads[0]
	squads.set_post(sq.id, WallRampart3D.POST)
	DefensePosts3D.assign_merc(self, "wall_archer", WallRampart3D.POST)
	DefensePosts3D.assign_merc(self, "wall_sword", WallRampart3D.POST)

	# 밤
	time.advance(time.get_phase_duration() + 0.1)
	await _frames(30)
	var actors: Array = squads.get_actors(sq.id)
	var ranged: Array = actors.filter(func(a): return a.merc_data.is_ranged())
	var melee: Array = actors.filter(func(a): return not a.merc_data.is_ranged())
	_check(ranged.size() > 0 and ranged.all(func(a): return a.on_wall and a.global_position.y > 5.5), "the squad's bowmen are on the wall at night (%d)" % ranged.size())
	_check(melee.size() > 0 and melee.all(func(a): return a.on_wall and a.global_position.y > 5.5), "the squad's spearmen also man the wall against climbers (%d)" % melee.size())
	var actors3d := get_first_node_in_group("mercenary_roster_3d")
	var a_archer: Node3D = actors3d.get_actor("wall_archer")
	var a_sword: Node3D = actors3d.get_actor("wall_sword")
	_check(a_archer != null and a_archer.on_wall, "a ranged elite on the wall post climbs the wall")
	_check(a_sword != null and a_sword.on_wall, "a melee elite on the wall post climbs it too")
	await _frames(240)
	_check(a_sword != null and a_sword.on_wall and WorldCoords3D.distance_xz(a_sword.global_position, a_sword._wall_slot) < 0.5, "with no climbers the wall swordsman holds its slot")
	var positions := {}
	for a in get_nodes_in_group(WallRampart3D.GROUP):
		positions[str(a.global_position.snapped(Vector3.ONE * 0.5))] = true
	_check(positions.size() == get_nodes_in_group(WallRampart3D.GROUP).size(), "every unit on the wall has its own slot (%d)" % positions.size())
	_check(a_archer != null and is_equal_approx(a_archer._attack_range(), RangedSkills3D.range_for(MercenaryData.MercClass.ARCHER) + WallRampart3D.RANGE_BONUS), "height gives wall archers +%.0f range" % WallRampart3D.RANGE_BONUS)
	var y0: float = a_archer.global_position.y if a_archer != null else 0.0
	await _frames(60)
	_check(a_archer != null and absf(a_archer.global_position.y - y0) < 0.01 and a_archer.on_wall, "wall units stay put (no falling or drifting)")

	# 성 밖 적을 쏜다
	var outward := Vector3(-1, 0, 0)
	var foe: EnemyActor3D = load("res://scenes/enemy_3d.tscn").instantiate()
	foe.setup("wall_foe", "약탈자", "west")
	foe.records_death = false
	world.add_child(foe)
	foe.global_position = Vector3(a_archer.global_position.x, 0, a_archer.global_position.z) + outward * 12.0
	foe.max_hp = 1000
	foe.current_hp = 1000
	foe.set_physics_process(false)
	await _frames(240)
	_check(foe.current_hp < 1000, "wall archers shoot a raider outside the wall (%d dmg)" % (1000 - foe.current_hp))

	# 근접 적은 성벽 위 유닛을 노리지 못하고, 원거리 적은 노린다
	foe.global_position = Vector3(a_archer.global_position.x, 0, a_archer.global_position.z) + outward * 2.0
	_check(foe._find_nearby_mercenary() != a_archer and not foe._can_hit(a_archer), "a melee raider at the wall foot cannot hit wall units")
	foe.attack_range = 7.0
	_check(foe._can_hit(a_archer), "a ranged raider can shoot wall units")
	foe.queue_free()

	# 구간이 무너지면 내려온다
	var seg: Node3D = a_archer._wall_segment
	SiegeTarget3D.damage(seg, 999999)
	await _frames(5)
	_check(not a_archer.on_wall and a_archer.global_position.y < 1.0, "when its wall piece falls, the archer comes down inside")

	# 진지를 옮기면 성벽에서 내려온다
	squads.set_post(sq.id, "square")
	await _frames(3)
	_check(actors.all(func(a): return not is_instance_valid(a) or not a.on_wall), "moving the squad to another post brings everyone down")
	print("WALL_RAMPART_ASSERTIONS=%d/%d" % [checks - failures, checks])
	print("WALL_RAMPART_RESULT=" + ("PASS" if failures == 0 else "FAIL"))
	quit(0 if failures == 0 else 1)
