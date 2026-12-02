extends SceneTree

## 성벽 위 배치.
## 2026-11-21 방향 B 성벽 수비 1단계: 서문 둘레 성벽 위 자리, 사거리 +보너스, 근접 적은 못 노리고 원거리 적은 노린다.
## 2026-11-29 사용자: "성벽 위에 배치해 둔 부대도 공격 버튼 누르면 앞으로 가거든? 그거 고치고
##   애초에 성벽 위에 배치는 그냥 자동으로 가자. 부대 인원이 아니라 거기엔 그냥 궁수가 상시 있는 거야."
##   → 진지 '서쪽 성벽'을 없애고, 밤마다 성벽 수비대(WallGarrison3D) 궁수가 저절로 선다. 공격 명령에 움직이지 않는다.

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
	_check(slots.size() >= WallGarrison3D.SIZE, "the stone walls around the west gate have rampart slots (%d)" % slots.size())
	_check(slots.size() > 0 and slots[0].pos.y > 5.5 and WorldCoords3D.distance_xz(slots[0].pos, gate) < 40.0, "slots sit on the wall top near the gate (y %.1f)" % (slots[0].pos.y if slots.size() > 0 else 0.0))
	_check(not DefensePosts3D.POSTS.has(WallRampart3D.POST), "'서쪽 성벽' is no longer a post you assign troops to")

	# 정예: 궁수·검사, 부대 1개. 예전 저장처럼 정예 하나에 'west_wall'이 남아 있어도 성문으로 간다.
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
	squads.set_post(sq.id, "west_gate")
	roster.set_defense_zone("wall_archer", MercenaryData.DefenseZone.WEST)
	archer.set_meta("post", WallRampart3D.POST)
	_check(DefensePosts3D.post_of_merc(archer) == "west_gate", "an old 'west_wall' post falls back to the west gate")

	# 밤: 성벽 수비대가 저절로 선다
	time.advance(time.get_phase_duration() + 0.1)
	await _frames(30)
	var guards: Array = squads.garrison.actors()
	_check(guards.size() == WallGarrison3D.SIZE, "the wall garrison mans the wall at night (%d archers)" % guards.size())
	_check(guards.all(func(a): return a.on_wall and a.global_position.y > 5.5 and a.merc_data.merc_class == MercenaryData.MercClass.ARCHER), "garrison archers stand on the wall top")
	var actors: Array = squads.get_actors(sq.id)
	_check(actors.size() > 0 and actors.all(func(a): return not a.on_wall), "squad members stay off the wall")
	var actors3d := get_first_node_in_group("mercenary_roster_3d")
	var a_archer: Node3D = actors3d.get_actor("wall_archer")
	_check(a_archer != null and not a_archer.on_wall, "an elite with an old wall post stays on the ground")
	_check(guards.all(func(a): return not a.is_in_group("squad_actors_3d") and actors3d.get_actor(a.merc_data.id) == null), "garrison archers are neither squad members nor elites")
	_check(guards.all(func(a): return not SquadRoster3D.commandable_actor(self, a)), "garrison archers cannot be selected or commanded")
	var positions := {}
	for a in get_nodes_in_group(WallRampart3D.GROUP):
		positions[str(a.global_position.snapped(Vector3.ONE * 0.5))] = true
	_check(positions.size() == get_nodes_in_group(WallRampart3D.GROUP).size(), "every unit on the wall has its own slot (%d)" % positions.size())
	var g: Node3D = guards[0] if guards.size() > 0 else null
	_check(g != null and is_equal_approx(g._attack_range(), RangedSkills3D.range_for(MercenaryData.MercClass.ARCHER) + WallRampart3D.RANGE_BONUS), "height gives wall archers +%.0f range" % WallRampart3D.RANGE_BONUS)
	var y0: float = g.global_position.y if g != null else 0.0
	var p0: Vector3 = g.global_position if g != null else Vector3.ZERO
	await _frames(60)
	_check(g != null and absf(g.global_position.y - y0) < 0.01 and g.on_wall, "wall units stay put (no falling or drifting)")

	# 공격 명령(땅 클릭): 부대·정예는 나가고 성벽 수비대는 자리를 지킨다
	var far := Vector3(-160.0, 0.0, 2.0)
	actors3d.attack_move(roster.get_alive().map(func(m): return m.id), far)
	actors3d._squad_attack_move(far)
	# 성벽 위에 올라 있는 유닛을 직접 명단에 넣어도 움직이지 않는다
	var sent: int = actors3d.attack_move(["wall_archer"], far)
	_check(sent == 1, "the ground elite takes the attack order")
	await _frames(60)
	_check(guards.all(func(a): return is_instance_valid(a) and a.on_wall and not a.attack_moving), "the attack button does not pull the wall garrison forward")
	_check(g != null and WorldCoords3D.distance_xz(g.global_position, p0) < 0.5, "a wall archer holds its slot after the attack order")
	_check(actors.any(func(a): return is_instance_valid(a) and a.attack_moving), "squad soldiers still follow the attack order")
	# 퇴각도 성벽 수비대는 따르지 않는다
	var cmd_ui := get_first_node_in_group("tactical_command_ui_3d")
	if cmd_ui != null:
		cmd_ui.command_issued.emit(TacticalCommandUI.Command.RETREAT, 0)
	await _frames(10)
	_check(guards.all(func(a): return is_instance_valid(a) and a.on_wall), "retreat leaves the wall garrison in place")

	# 성 밖 적을 쏜다
	var outward := Vector3(-1, 0, 0)
	var foe: EnemyActor3D = load("res://scenes/enemy_3d.tscn").instantiate()
	foe.setup("wall_foe", "약탈자", "west")
	foe.records_death = false
	world.add_child(foe)
	foe.global_position = Vector3(g.global_position.x, 0, g.global_position.z) + outward * 28.0
	foe.max_hp = 1000
	foe.current_hp = 1000
	foe.set_physics_process(false)
	await _frames(240)
	_check(foe.current_hp < 1000, "wall archers shoot a raider outside the wall (%d dmg)" % (1000 - foe.current_hp))

	# 근접 적은 성벽 위 유닛을 노리지 못하고, 원거리 적은 노린다
	foe.global_position = Vector3(g.global_position.x, 0, g.global_position.z) + outward * 2.0
	_check(foe._find_nearby_mercenary() != g and not foe._can_hit(g), "a melee raider at the wall foot cannot hit wall units")
	foe.attack_range = 7.0
	_check(foe._can_hit(g), "a ranged raider can shoot wall units")
	foe.queue_free()

	# 구간이 무너지면 내려온다
	var seg: Node3D = g._wall_segment
	SiegeTarget3D.damage(seg, 999999)
	await _frames(5)
	_check(not g.on_wall and g.global_position.y < 1.0, "when its wall piece falls, the archer comes down inside")

	# 죽은 자리는 다음 밤에 다시 채운다
	for a in squads.garrison.actors():
		a.queue_free()
	await _frames(2)
	_check(squads.garrison.actors().is_empty(), "garrison can be wiped out")
	_check(squads.garrison.spawn() > 0 and squads.garrison.actors().all(func(a): return a.on_wall), "next night refills the wall")
	squads._despawn()
	await _frames(2)
	_check(squads.garrison.actors().is_empty(), "the garrison leaves with the squads after the battle")
	print("WALL_RAMPART_ASSERTIONS=%d/%d" % [checks - failures, checks])
	print("WALL_RAMPART_RESULT=" + ("PASS" if failures == 0 else "FAIL"))
	quit(0 if failures == 0 else 1)
