extends "res://tests/gravity_orb_3d_test.gd"

const Attack = preload("res://scripts/gravity/rupture.gd")
const COMMAND = MonsterRoles3D.Role.COMMANDER
const SUPPORT = MonsterRoles3D.Role.SUPPORT
var events := []


func run() -> void:
	clock_node = root.get_node("GameTime")
	clock_node.set_auto_advance(false)
	await boot()
	var res := root.get_node("VillageResources")
	var builder := get_first_node_in_group("town_builder_3d")
	expect(not builder.begin("rupture_orb"), "stone technology required")
	EngineerWorks3D.find(self).set_meta(EngineerWorks3D.META_LEVEL, 3)
	res.add("gold", 100)
	if not EngineerWorks3D.stone_production(self):
		EngineerWorks3D.QUARRY_SITE.hire(get_first_node_in_group("site_quarry_3d"))
	var setback: float = FortressLayout3D.GATES.west.door_at   # 문짝 줄에서 성벽 줄까지
	var sides = [[], []]
	var corner = null
	for seg in get_nodes_in_group("town_wall_segments_3d"):
		if not Ballista3D.can_mount(seg):
			continue
		var local = primary.to_local(seg.global_position)
		if absf(local.z + setback) < 0.1:
			sides[int(local.x > 0)].append(seg)
		var probe = Attack.new()
		seg.add_child(probe)
		if probe.candidates().size() > 1 and not corner:
			corner = seg
		probe.free()
	expect(corner != null, "adjacent lane at corner")
	if corner:
		var probe = Attack.new()
		corner.add_child(probe)
		var ids = probe.candidates()
		print("CORNER ", corner.global_position, ids)
		expect(probe.post == ids[0] and probe.choose(SUPPORT, ids[1]), "closest default and adjacent selection")
		probe.from_snapshot(probe.to_snapshot())
		expect(probe.post == ids[1] and probe.role == SUPPORT, "valid choice persists")
		probe.from_snapshot({"post": "outside"})
		expect(probe.post == ids[0], "invalid lane repaired")
		probe.free()
	for side in sides:
		side.sort_custom(
			func(a, b):
				return (
					a.global_position.distance_to(primary.global_position)
					< b.global_position.distance_to(primary.global_position)
				)
		)
		var probe = Attack.new()
		side[1].add_child(probe)
		expect(
			not "east_gate" in probe.candidates() and not probe.choose(COMMAND, "east_gate"),
			"opposite gate excluded"
		)
		probe.fx.mark(primary.to_global(Vector3(3, 0, -25 - setback)), 0.5)
		var a = probe.fx.tether.global_position.distance_to(probe.global_position + Vector3.UP * 5.35)
		var b = probe.fx.tether.to_global(Vector3.UP).distance_to(probe.fx.crown.global_position)
		print("TETHER ", probe.global_position, " ", a, " ", b)
		expect(a < 0.001 and b < 0.001, "caster to mark in world space")
		probe.free()
	var wall = sides[0][1]
	res.add("stone", 30)
	var wood = res.get_amount("wood")
	expect(builder.begin("rupture_orb") and not builder.click_at(wall.global_position), "dust required")
	res.add("arcane_dust", 2)
	expect(builder.click_at(wall.global_position), "install")
	builder.cancel()
	orb = wall.get_node("GravityOrb")
	expect(
		(
			res.get_amount("wood") == wood - 20
			and res.get_amount("stone") == 0
			and res.get_amount("arcane_dust") == 0
		),
		"20/30/2"
	)
	expect(not Ballista3D.can_mount(wall) and not orb.recharge(), "socket taken, recharge needs dust")
	res.add("arcane_dust", 4)
	expect(orb.recharge() and not orb.recharge() and res.get_amount("arcane_dust") == 2, "charge exactly once")
	mage = MercenaryData.new("test_ru", "전담", MercenaryData.MercClass.MAGE)
	MercSprite3D.assign_look(mage.id, "greatstaff_mage")
	root.get_node("MercenaryRoster").add_mercenary(mage)
	expect(orb.station_elite(mage.id), "station")
	var tower = MageTower3D.new()
	main.add_child(tower)
	expect(not tower.station_elite(mage.id), "no dual appointment")
	await ticks(70)
	clock_node._phase = clock_node.Phase.NIGHT
	await ticks(52)
	expect(orb.projecting() and not orb.choose(SUPPORT, "west_gate") and not orb.recharge(), "day-only controls")
	var p = primary.to_global(Vector3(0, 0.001, -26 - setback))
	var e = spawn("test_troll", p, COMMAND)
	var common = spawn("front", p + Vector3.RIGHT * 2, MonsterRoles3D.Role.CHARGER)
	var ally = make_defender()
	var nearby = func():
		return [common.current_hp, ally.current_hp, primary.current_hp, SiegeTarget3D.hp_of(wall)]
	orb.marked.connect(func(unit): events.append(["mark", Engine.get_physics_frames(), unit.enemy_id]))
	orb.cancelled.connect(func(id, why): events.append([why, Engine.get_physics_frames(), id]))
	orb.impacted.connect(func(id, b, a): events.append(["hit", Engine.get_physics_frames(), id, b, a]))
	for why in ["outside", "covered", "offline", "wall", "device"]:
		for i in 200:
			await physics_frame
			if orb.lock_id != "":
				break
		expect(orb.lock_id == e.enemy_id, "mark before " + why)
		await ticks(24)
		var roof = StaticBody3D.new()
		if why == "covered":
			var shape = CollisionShape3D.new()
			shape.shape = BoxShape3D.new()
			shape.shape.size = Vector3(8, 1, 8)
			roof.collision_layer = CollisionLayers3D.BUILDING
			roof.add_child(shape)
			world.add_child(roof)
			roof.global_position = p + Vector3.UP * 11
		if why == "outside":
			e.global_position = primary.to_global(Vector3(11, 0.001, -26 - setback))
		if why == "offline":
			mage.alive = false
		if why == "wall":
			expect(SiegeTarget3D.damage(wall, 400), "wall broken")
		if why == "device":
			expect(SiegeTarget3D.damage(orb, 250), "device broken")
		await ticks(4)
		var cause = why if why in ["outside", "covered"] else "offline"
		expect(
			(
				orb.lock_id == ""
				and not orb.fx.visible
				and events.back()[0] == cause
				and orb.wait > 1.9
				and orb.rounds == 2
				and e.current_hp == 260
			),
			why + " cancel preserves both charges"
		)
		roof.free()
		e.global_position = p
		mage.alive = true
		if why == "wall":
			SiegeTarget3D.reset(wall)
		if why == "device":
			SiegeTarget3D.reset(orb)
		await ticks(110)
		expect(orb.wait > 0 and orb.lock_id == "", "retry delay")
	var before = nearby.call()
	await ticks(73)
	print("EVENTS ", events, " NEAR ", before, " -> ", nearby.call())
	expect(events.back()[0] == "hit" and events.back()[1] - events[-2][1] == 60, "one second")
	expect(e.current_hp == 175 and e.alive and orb.rounds == 1 and orb.wait > 19, "single armored hit")
	expect(before == nearby.call(), "no common, ally, gate or wall splash")
	expect(not e.has_meta(Attack.KEY), "reservation released")
	clock_node.advance(clock_node.get_phase_duration())
	expect(orb.rounds == 0 and orb.wait == 0, "dawn expires unused round")
	print("RUPTURE ", total - failures, "/", total)
	quit(int(failures > 0))


func spawn(id: String, p: Vector3, role: int) -> EnemyActor3D:
	var e = load("res://scenes/enemy_3d.tscn").instantiate()
	e.setup(id, id, "west")
	e.sprite_look = "giant_troll"
	e.max_hp = 260
	e.records_death = false
	e.position = world.to_local(p)
	world.add_child(e)
	e.role = role
	e.armor = 0.85
	e.set_physics_process(false)
	return e
