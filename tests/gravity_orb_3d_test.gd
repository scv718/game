extends SceneTree

## 성벽 줄의 문 자리에서 잰 거리(문루가 깊어 문짝 줄과 다르다).
var START := Vector3(9.95, 0.001, -39.586 - FortressLayout3D.GATES.west.door_at)
var TARGET := Vector3(0, 0.001, -29.586 - FortressLayout3D.GATES.west.door_at)
const Flight := preload("res://scripts/gargoyle_flight_3d.gd")
var total := 0
var failures := 0
var world: Node3D
var primary: Gate3D
var main: Node
var clock_node: Node
var orb
var mage: MercenaryData


func _initialize() -> void:
	run.call_deferred()


func expect(ok: bool, label: String) -> void:
	total += 1
	if not ok:
		failures += 1
	print(("PASS " if ok else "FAIL ") + label)


func ticks(count: int) -> void:
	for i in count:
		await physics_frame


func boot() -> void:
	main = load("res://scenes/main_3d.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	await ticks(65)
	world = get_first_node_in_group("world3d")
	primary = DefensePosts3D.gate_of(self, "west_gate")


func run() -> void:
	clock_node = root.get_node("GameTime")
	clock_node.set_auto_advance(false)
	await boot()
	var res := root.get_node("VillageResources")
	var builder := get_first_node_in_group("town_builder_3d")
	expect(not builder.begin("gravity_orb"), "stone technology required")
	var works := EngineerWorks3D.find(self)
	works.set_meta(EngineerWorks3D.META_LEVEL, 3)
	var quarry := get_first_node_in_group("site_quarry_3d")
	res.add("gold", 100)
	if not EngineerWorks3D.stone_production(self):
		EngineerWorks3D.QUARRY_SITE.hire(quarry)
	var segments := get_nodes_in_group("town_wall_segments_3d").filter(func(s): return WallRampart3D.can_climb(s))
	segments.sort_custom(
		func(a, b):
			return (
				a.global_position.distance_to(primary.global_position)
				< b.global_position.distance_to(primary.global_position)
			)
	)
	var seg: Node3D = segments[2]
	res.add("stone", 25)
	var wood: int = res.get_amount("wood")
	expect(builder.begin("gravity_orb"), "orb in build tools")
	expect(not builder.click_at(seg.global_position), "dust required")
	res.add("arcane_dust", 2)
	expect(not builder.click_at(primary.global_position), "no gate mount")
	expect(builder.click_at(seg.global_position), "stone wall mount")
	builder.cancel()
	expect(
		(
			res.get_amount("wood") == wood - 15
			and res.get_amount("stone") == 0
			and res.get_amount("arcane_dust") == 0
		),
		"exact 15/25/2 payment"
	)
	orb = seg.get_node("GravityOrb")
	expect(not Ballista3D.can_mount(seg) and Ballista3D.mount(seg) == null, "no ballista overlap")
	var arrow := MercenaryData.new("gravity_bow", "궁수", MercenaryData.MercClass.ARCHER)
	mage = MercenaryData.new("gravity_mage", "마법사", MercenaryData.MercClass.MAGE)
	MercSprite3D.assign_look(mage.id, "greatstaff_mage")
	var roster := root.get_node("MercenaryRoster")
	roster.add_mercenary(mage)
	roster.add_mercenary(arrow)
	expect(not orb.station_elite(arrow.id) and not orb.add_soldier(), "only a mage")
	var tower := WatchTower3D.new()
	var magic := MageTower3D.new()
	for t in [tower, magic]:
		main.add_child(t)
		expect(t.station_elite(mage.id) and not orb.station_elite(mage.id), "tower prevents reservation")
		t.unstation_elite()
	expect(orb.station_elite(mage.id) and not orb.arrived(), "reservation before arrival")
	expect(not magic.station_elite(mage.id) and not tower.station_elite(mage.id), "both towers blocked")
	expect(not get_first_node_in_group("squad_roster_3d").available_elites().has(mage), "no squad duty")
	await ticks(72)
	expect(orb.arrived() and not orb.projecting(), "day inactive")
	var save := get_first_node_in_group("save_game_3d")
	expect(save.save_slot("gravity_test"), "day save")
	main.queue_free()
	await ticks(3)
	await boot()
	expect(get_first_node_in_group("save_game_3d").load_slot_now("gravity_test"), "reload")
	await ticks(4)
	orb = get_first_node_in_group("gravity_orbs_3d")
	expect(
		orb != null and orb.elite_id == "gravity_mage" and not orb.projecting(),
		"mount and staffing restored, no transient field"
	)
	if orb == null:
		quit(1)
		return
	mage = orb.get_elite()
	clock_node._phase = clock_node.Phase.NIGHT
	await ticks(30)
	expect(not orb.projecting(), "arrival and warmup required")
	await ticks(95)
	expect(orb.projecting(), "armed")
	expect(
		orb.center.distance_to(primary.to_global(Vector3(0, 0, -36 - FortressLayout3D.GATES.west.door_at))) < 0.001 and orb.RADIUS == 6.0,
		"north gate 36/6"
	)
	var ground = orb.ground
	expect(ground.judge(orb.center) == "ground", "navigable and connected")
	var air: Vector3 = orb.center + Vector3.UP * 3.8
	expect(not ground.resolve(air + Vector3.RIGHT * 8, orb.center, 6).is_finite(), "outside")
	expect(
		ground.first_entry(air - Vector3.RIGHT * 8, air + Vector3.RIGHT * 8, orb.center, 6).is_finite(),
		"swept high-speed crossing"
	)
	# Two projectors share one circle. Losing one must neither double nor clear the other.
	var extra := MercenaryData.new("gravity_extra", "다른 마법사", MercenaryData.MercClass.MAGE)
	roster.add_mercenary(extra)
	var second := TownBuilder3D.Orb.new()
	var other := get_nodes_in_group("town_wall_segments_3d").filter(func(s): return Ballista3D.can_mount(s))
	other.front().add_child(second)
	clock_node._phase = clock_node.Phase.DAY
	expect(second.station_elite(extra.id), "second mage")
	clock_node._phase = clock_node.Phase.NIGHT
	await ticks(112)
	expect(
		orb.projecting() and second.projecting() and second._field.visible != orb._field.visible,
		"overlap one field"
	)
	primary.set_closed()
	await ticks(3)
	await trial("closed")
	SiegeTarget3D.damage(second, 999)
	expect(orb.projecting() and not second.projecting(), "second offline")
	primary.set_open(true)
	await ticks(4)
	await trial("open")
	mage.alive = false
	expect(not orb.projecting(), "immediate loss of operator")
	await trial("normal")
	mage.alive = true
	await ticks(55)
	await trial("blocked")
	await trial("warmup")
	await trial("long_tick")
	await trial("invalid")
	primary.set_closed()
	primary.take_damage(9999)
	await ticks(4)
	await trial("destroyed")
	print("GRAVITY_RESULT ", total - failures, "/", total)
	quit(1 if failures else 0)


func trial(kind: String) -> void:
	var enemy := make_gargoyle()
	var merc := make_defender()
	await ticks(3)
	var hp := merc.current_hp
	var sk = enemy._specials
	var start := primary.to_global(START)
	var target := primary.to_global(TARGET)
	if kind == "warmup":
		orb.charge = 0.0
		enemy.global_position = orb.center + Vector3.UP * 0.001
		expect(sk.tick(1.6, true) and sk.active == "Pounce", "unpowered windup")
		orb.charge = orb.WARMUP
		sk.tick(0.1, true)
		expect(
			sk.active == "" and sk._warning == null and sk._cooldown.Pounce > sk._time,
			"windup cancelled without cooldown reset"
		)
		enemy.queue_free()
		merc.queue_free()
		await ticks(2)
		return
	if kind == "blocked":
		enemy.global_position = orb.center + Vector3.UP * 0.001
		expect(Flight.destination(enemy, [merc]).is_finite(), "AI in range")
		expect(
			not sk.tick(1.6, true) and sk.active == "" and sk._cooldown.is_empty(),
			"takeoff suppressed without cooldown"
		)
		enemy.global_position = start
		expect(not sk.tick(0.3, true) and sk.tick(0.6, true), "rearm after exit")
		sk.interrupt()
		enemy.queue_free()
		merc.queue_free()
		await ticks(2)
		return
	enemy.global_position = start
	merc.global_position = target
	var anchor: Vector3 = orb.ground.anchor
	if kind == "invalid":
		orb.ground.anchor = primary.global_position + Vector3.RIGHT * 50
	expect(sk.tick(1.6, true) and sk.active == "Pounce", kind + " attack")
	if kind == "long_tick":
		sk.tick(1.7, false)
		expect(
			merc.current_hp == hp and sk.active == "" and not enemy.is_airborne(),
			"whole flight in a single tick still caught"
		)
		enemy.queue_free()
		merc.queue_free()
		await ticks(2)
		return
	var captured := -1
	var landed := -1
	var peak := 0.0
	for i in 110:
		sk.tick(1.0 / 60, false)
		peak = maxf(peak, enemy.global_position.y)
		if sk.descent != null and captured == -1:
			captured = i
			expect(enemy.is_airborne() and sk._warning == null, "warn off, still airborne")
			if kind == "destroyed":
				SiegeTarget3D.damage(orb, 999)
				expect(not orb.projecting(), "loss of orb")
		if captured >= 0 and not enemy.is_airborne():
			landed = i
			break
	print(
		"TRACE ",
		kind,
		" peak ",
		peak,
		" capture ",
		captured,
		" landed ",
		landed,
		" damage ",
		hp - merc.current_hp,
		" gate ",
		primary.current_hp,
		" status ",
		sk.active,
		" hp ",
		enemy.current_hp,
		" pos ",
		enemy.global_position,
		" ",
		orb.ground.judge(enemy.global_position),
		" next ",
		sk._next_scan
	)
	if kind in ["normal", "invalid"]:
		expect(captured == -1 and sk._strike_index == 1 and hp - merc.current_hp == 25, kind + " original hit")
	else:
		expect(captured >= 0 and landed - captured == 21, "0.35s drop")
		expect(
			(
				sk.active == ""
				and sk._strike_index == 0
				and merc.current_hp == hp
				and enemy.current_hp == 1000
				and not enemy.has_meta("stun_until")
			),
			"no impact, stun or fall damage"
		)
		expect(
			orb.ground.judge(enemy.global_position) == "ground" and orb.ground.outside(enemy.global_position),
			"safe exterior"
		)
		enemy.global_position = start
		expect(not sk.tick(5, true) and sk.tick(14, true), "original cooldown then reflight")
	orb.ground.anchor = anchor
	enemy.queue_free()
	merc.queue_free()
	await ticks(2)


func make_gargoyle() -> EnemyActor3D:
	var enemy := load("res://scenes/enemy_3d.tscn").instantiate() as EnemyActor3D
	enemy.setup("gravity_preview_gargoyle", "rift_gargoyle", "west")
	enemy.sprite_look = "rift_gargoyle"
	enemy.set_meta("tier", "elite")
	enemy.records_death = false
	enemy.max_hp = 1000
	enemy.attack_damage = 20
	enemy.position = world.to_local(primary.to_global(START))
	world.add_child(enemy)
	enemy.set_physics_process(false)
	return enemy


func make_defender() -> MercenaryActor3D:
	var merc := load("res://scenes/mercenary_3d.tscn").instantiate() as MercenaryActor3D
	var id := "gravity_preview_defender"
	merc.merc_data = MercenaryData.new(id, "가렛", MercenaryData.MercClass.SWORDSMAN)
	MercSprite3D.assign_look(id, "m2_veteran")
	merc.position = world.to_local(primary.to_global(TARGET))
	merc.defense_point = primary.to_global(TARGET)
	world.add_child(merc)
	merc.set_physics_process(false)
	return merc
