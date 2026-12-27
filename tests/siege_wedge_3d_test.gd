extends SceneTree

const E := preload("res://scripts/element_skills_3d.gd")
const Wedge := preload("res://scripts/siege_wedge_3d.gd")
const MERC := preload("res://scenes/mercenary_3d.tscn")
const ENEMY := preload("res://scenes/enemy_3d.tscn")
const GATE := preload("res://scenes/gate_3d.tscn")
const C := MercenaryData.MercClass
const S := EnemyActor3D.EnemyState
const R := MonsterRoles3D.Role
const ID := "bow_siege_wedge"
const DEF := E.SKILLS.bow_siege_wedge
const DT := 1.0 / 60.0
const X := Vector3.RIGHT
const Z := Vector3.BACK
const AT := Vector3(20, 0, 21)

class TrialRing extends TownWall3D:
	func _ready() -> void:
		_body = StaticBody3D.new()
		_body.collision_layer = CollisionLayers3D.BUILDING
		add_child(_body)


class ImmuneGate extends Gate3D:
	func take_damage(_amount: int) -> void:
		pass


class Trial extends MercenaryActor3D:
	var kit := [ID]
	var turns := 0
	var release := -1
	var prepare := -1
	var marker := false
	var tip: Vector3

	func _ground_skill_slots() -> Array:
		var result := []
		for key in kit:
			result.append({"id": key, "def": E.SKILLS[key], "unlock": 10})
		return result

	func _attack_step() -> void:
		var before := _attack_cd
		super._attack_step()
		if _model3d != null and _model3d.time_to_release() > 0 and prepare < 0:
			prepare = Engine.get_physics_frames()
		if before <= 0.0 and _attack_cd > 0.0:
			turns += 1
			release = Engine.get_physics_frames()
			marker = _model3d != null and _model3d.released_now()
			if marker:
				tip = _model3d.tip_position()


var world: Node3D
var stage: Node3D
var hero: Trial
var foe: EnemyActor3D
var gate: Gate3D
var clock
var shots := []
var hits := []
var voices := []
var checks := 0
var failed := 0
var seq := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		failed += 1
	print(("PASS " if ok else "FAIL ") + what)


func _ticks(n: int) -> void:
	for _i in n:
		await physics_frame


func _run() -> void:
	seed(19027)
	clock = root.get_node(^"GameTime")
	clock.set_auto_advance(false)
	world = Node3D.new()
	root.add_child(world)
	current_scene = world
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 60.0
	camera.position = AT + Vector3(38, 38, 0)
	camera.rotation_degrees = Vector3(-45, 90, 0)
	world.add_child(camera)
	var floor_body := StaticBody3D.new()
	floor_body.position.y = -0.5
	floor_body.collision_layer = CollisionLayers3D.GROUND
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(180, 1, 180)
	shape.shape = box
	floor_body.add_child(shape)
	world.add_child(floor_body)
	root.get_node("AudioManager").child_entered_tree.connect(_voice)
	await _ticks(3)
	_registry()
	await _normal()
	await _filters()
	await _facilities()
	await _invalidations()
	await _timing()
	clock.set_time_scale(1.0)
	world.free()
	root.get_node("AudioManager").stop_one_shots()
	await _ticks(12)
	print("SIEGE_WEDGE checks=%d failures=%d" % [checks, failed])
	quit(1 if failed > 0 else 0)


func _voice(player: Node) -> void:
	if player is AudioStreamPlayer and player.stream != null and player.stream.resource_name.begins_with("SiegeWedge_"):
		voices.append(player.stream.resource_name)
		print("SFX ", Engine.get_physics_frames(), " ", player.stream.resource_name, " bus=", player.bus, " db=", player.volume_db)


func _registry() -> void:
	_check(DEF.candidate and DEF.tier == "high" and DEF.shot_power == 1.0 and DEF.cooldown == 12.0, "unassigned high archery candidate")
	var data := MercenaryData.new("wedge_kit", "시험", C.ARCHER)
	data.set_meta("grade", "epic")
	MercSprite3D.assign_look(data.id, "crossbow_ranger")
	data.level = 10
	_check(E.unlocked(data).map(func(s): return s.id) == ["bow_mastery", "bow_aimed", "bow_pierce", "bow_watch", "bow_snipe"], "crossbow kit unchanged")
	_check(not E.pool("", "high").has(ID) and not DungeonPanelBattle.skills_of(data).any(func(s): return s.id == ID), "no random or dungeon assignment")
	_check(DungeonPanelBattle.target_count(DEF) == 0, "no dungeon single-target fallback even with the trial definition")
	_check(E.cast(DEF, AT, 50, 30, world) == 0, "no casting outside a rig release")


func _archer(at: Vector3) -> Trial:
	seq += 1
	var data := MercenaryData.new("wedge_test_%d" % seq, "시험 쇠뇌", C.ARCHER)
	data.set_meta("grade", "epic")
	data.set_defense_zone(MercenaryData.DefenseZone.WEST)
	data.level = 10
	data.attack_damage = 40
	data.attack_interval = 2.0
	data.max_hp = 500
	MercSprite3D.assign_look(data.id, "wedge_trial")
	var a := MERC.instantiate()
	a.set_script(Trial)
	a.merc_data = data
	a.model_look = "crossbow_ranger"
	a.position = at
	stage.add_child(a)
	a.set_physics_process(false)
	a.defense_point = at
	a.attack_performed.connect(func(t): shots.append(t))
	a.state = MercenaryActor3D.MercState.ATTACK
	return a


func _gate(point: Vector3, immune := false) -> Gate3D:
	var g := GATE.instantiate() as Gate3D
	if immune:
		g.set_script(ImmuneGate)
	g.setup("west")
	g.position = point
	stage.add_child(g)
	return g


func _enemy(point: Vector3, target: Gate3D) -> EnemyActor3D:
	var unit := ENEMY.instantiate() as EnemyActor3D
	unit.position = point
	unit.records_death = false
	unit.sprite_look = "dead_kobold"
	MonsterRoles3D.apply(unit, R.SIEGE)
	unit.attack_damage = 12
	unit.attack_interval = 1.65
	unit.max_hp = 650
	stage.add_child(unit)
	unit.set_physics_process(false)
	unit._gate_target = target
	unit.state = S.GATE_ATTACK
	unit.hit_taken.connect(func(n): hits.append(n))
	EnemyGrid3D.invalidate()
	return unit


func _setup() -> void:
	if is_instance_valid(stage):
		stage.free()
	stage = Node3D.new()
	world.add_child(stage)
	gate = _gate(AT)
	foe = _enemy(AT - X * 4.0, gate)
	hero = _archer(AT - X * 23.0)
	hero._target = foe
	shots.clear()
	hits.clear()
	voices.clear()


func _shoot(a: Trial, remaining := 0.0) -> Wedge:
	var before := a.turns
	a._attack_cd = remaining
	a.set_physics_process(true)
	for _i in 58:
		await physics_frame
		if a.turns > before:
			break
	a.set_physics_process(false)
	return a.get_node_or_null(^"SiegeWedgeBolt") as Wedge


func _wait_for_hit(bolt: Wedge) -> void:
	for _i in 60:
		if not is_instance_valid(bolt) or bolt.is_queued_for_deletion():
			break
		await physics_frame


func _gate_hit(enemy: EnemyActor3D, g: Gate3D) -> int:
	var before := g.current_hp
	enemy._attack_cd = 0.0
	enemy._tick_gate_attack(DT)
	var raw := roundi(enemy.attack_damage * enemy.siege_multiplier)
	print("GATE t=", Engine.get_physics_frames(), " raw=", raw, " rounded=", roundi(raw * 0.65), " floor=1 hp=", before, "->", g.current_hp, " lost=", before - g.current_hp)
	return before - g.current_hp


func _normal() -> void:
	_setup()
	var front := _enemy(AT - X * 13.0 + Z * 3.0, gate)
	front.role = R.CHARGER
	hero._target = front
	var hp := foe.current_hp
	var b := await _shoot(hero, 0.45)
	_check(b != null and hero.marker and hero.turns == 1 and shots == [foe] and hero._target == front, "select one siege unit without replacing attack orders")
	if b == null:
		return
	print("RIG tip=", hero.tip, " origin=", b.muzzle, " mismatch=", hero.tip.distance_to(b.muzzle))
	_check(hero.tip.distance_to(b.muzzle) < 0.03, "bolt starts on crossbow release socket")
	_check(hero.prepare >= 0 and hero.prepare < hero.release, "visible preparation when attack cooldown allows windup")
	_check(foe.current_hp == hp and not foe.has_meta(Wedge.MARK) and voices == ["SiegeWedge_release"], "no hit or mark at launch")
	_check(is_equal_approx(hero._skill_cds.get(ID, 0.0), 12.0) and hero.last_skill == DEF.name, "one normal attack turn and candidate cooldown")
	_check(_gate_hit(foe, gate) == 30, "siege before contact unaffected")
	await _wait_for_hit(b)
	print("TRIAL start=", hero.prepare, " release=", hero.release, " contact=", Engine.get_physics_frames() - 1, " enemy=", hp, "->", foe.current_hp)
	_check(foe.has_meta(Wedge.MARK) and hp - foe.current_hp == 40 and hits == [40], "direct hit only, 1.00x")
	_check(voices == ["SiegeWedge_release", "SiegeWedge_seat"], "contact sound at HP loss only")
	var another := _enemy(AT - X * 4.0 + Z * 2.0, gate)
	_check(_gate_hit(another, gate) == 30 and foe.has_meta(Wedge.MARK), "other attacker cannot consume")
	var before := gate.current_hp
	foe.hit_special_structure(gate, 1.0, 1.0)
	_check(before - gate.current_hp == 30 and foe.has_meta(Wedge.MARK), "special strike bypasses the mark")
	_check(_gate_hit(foe, gate) == 20 and not foe.has_meta(Wedge.MARK), "30 * 0.65 = 19.5 rounded once to 20")
	_check(is_equal_approx(foe._attack_cd, 1.65) and _gate_hit(foe, gate) == 30, "interval unchanged and second strike full")
	_check(voices.count("SiegeWedge_brace") == 1, "one brace sound for one reduced hit")
	_check(voices == ["SiegeWedge_release", "SiegeWedge_seat", "SiegeWedge_brace"], "no second shot or damage cue")


func _filters() -> void:
	_setup()
	hero.position = AT + X * 11.0
	_check(await _shoot(hero) == null and shots.is_empty() and not hero._skill_cds.has(ID), "ground cannot fire through closed gate")
	hero.position = AT - X * 23.0
	foe.state = S.MOVE
	_check(await _shoot(hero) == null and shots == [foe] and not hero._skill_cds.has(ID), "ordinary shot fallback during approach")
	_setup()
	hero.kit = ["bow_aimed", ID]
	foe.role = R.CHARGER
	_check(await _shoot(hero) == null and hero._skill_cds.has("bow_aimed") and not hero._skill_cds.has(ID), "lower slot fallback against a non-sieger")
	await _ticks(34)
	_setup()
	hero.kit = [ID, "bow_aimed"]
	_check(await _shoot(hero) == null and hero._skill_cds.has("bow_aimed") and not hero._skill_cds.has(ID), "higher ready slot preserved")
	await _ticks(34)
	_setup()
	var slots := hero._ground_skill_slots()
	hero.position = AT - X * 75.0
	_check(Wedge.aim(hero, slots) == null, "outside actual archer range")
	hero.position = AT - X * 23.0
	foe.position = AT - X * 12.0
	_check(Wedge.aim(hero, slots) == null, "not close enough to attack gate")
	foe.position = AT - X * 4.0
	foe.state = S.CORE_ATTACK
	_check(Wedge.aim(hero, slots) == null, "core excluded")
	foe.state = S.GATE_ATTACK
	foe.siege_enabled = false
	_check(Wedge.aim(hero, slots) == null, "siege disabled")
	foe.siege_enabled = true
	hero._skill_cds[ID] = 4.0
	_check(Wedge.aim(hero, slots) == null, "existing cooldown respected")
	hero._skill_cds.clear()
	hero._vfx_look = "beastkin_archer"
	_check(Wedge.aim(hero, slots) == null, "no non-crossbow activation")
	hero._vfx_look = "crossbow_ranger"
	gate.set_open(true)
	_check(Wedge.aim(hero, slots) == null, "open gate is not a siege target")
	_setup()
	var segment := Node3D.new()
	segment.set_meta("wall_style", "fortress")
	stage.add_child(segment)
	hero.mount_wall(AT + Vector3(4.0, 6.0, 9.0), segment)
	var b := await _shoot(hero)
	await _wait_for_hit(b)
	_check(hero.on_wall and hero.marker and foe.has_meta(Wedge.MARK), "wall archer over the gate")
	_setup()
	var ring := TrialRing.new()
	stage.add_child(ring)
	gate.reparent(ring)
	segment = Node3D.new()
	segment.set_meta("wall_style", "fortress")
	ring.add_child(segment)
	hero.mount_wall(AT + Vector3(1.5, 9.0, 26.0), segment)
	var at := AT + Vector3(0.0, 8.0, 13.0)
	var size := Vector3(16.0, 16.0, 1.0)
	ring._add_box(Transform3D(Basis.IDENTITY, at), size)
	await _ticks(2)
	b = await _shoot(hero)
	_check(b != null, "standard rampart shot past its own gatehouse ground blocker")
	var barrier := StaticBody3D.new()
	barrier.collision_layer = CollisionLayers3D.BUILDING
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	barrier.add_child(shape)
	barrier.position = at - Z * 3.0
	stage.add_child(barrier)
	await _wait_for_hit(b)
	_check(foe.current_hp == 650 and not foe.has_meta(Wedge.MARK) and not voices.has("SiegeWedge_seat"), "new obstruction during elevated flight cancels the hit")


func _facility(at: Vector3) -> Node3D:
	var target := Node3D.new()
	target.position = at
	target.set_meta("footprint", Vector2(3.0, 4.0))
	stage.add_child(target)
	target.add_to_group("watch_towers_3d")
	return target


func _facilities() -> void:
	_setup()
	gate.setup("north")
	gate.rotation.y = PI * 0.5
	foe.global_position = gate.to_global(Vector3(0.57, 0.0, -5.0))
	var edge := gate.to_local(Wedge.Art.contact_point(foe, gate))
	var half := gate.get_footprint_size().y * WorldCoords3D.PX_TO_UNIT * 0.5
	_check(is_equal_approx(edge.x, 0.57) and is_equal_approx(edge.z, -half), "contact uses the rotated gate face")
	_setup()
	var building := _facility(AT)
	foe.state = S.STRUCTURE_ATTACK
	foe._structure_target = building
	foe._gate_target = null
	var b := await _shoot(hero)
	await _wait_for_hit(b)
	foe._attack_cd = 0.0
	foe._tick_structure_attack(DT)
	_check(SiegeTarget3D.current_hp(building) == 230 and not foe.has_meta(Wedge.MARK), "same watchtower takes 20")
	foe._attack_cd = 0.0
	foe._tick_structure_attack(DT)
	_check(SiegeTarget3D.current_hp(building) == 200, "next tower hit takes 30")
	_setup()
	foe.state = S.STRUCTURE_ATTACK
	foe._structure_target = _facility(AT)
	var other := _facility(AT + Z)
	await _wait_for_hit(await _shoot(hero))
	foe._structure_target = other
	foe._attack_cd = 0.0
	foe._tick_structure_attack(DT)
	_check(SiegeTarget3D.current_hp(other) == 220 and not foe.has_meta(Wedge.MARK), "facility change cannot transfer mark")
	_setup()
	foe.state = S.STRUCTURE_ATTACK
	foe._structure_target = _facility(AT)
	await _wait_for_hit(await _shoot(hero))
	foe._structure_target.free()
	await _ticks(2)
	_check(not foe.has_meta(Wedge.MARK), "removed structure clears the mark")
	_setup()
	foe.state = S.STRUCTURE_ATTACK
	foe._structure_target = _facility(AT)
	foe.position = AT - X * 7.0
	foe.velocity = X
	_check(Wedge.objective(foe) == null, "walking towards structure is not a strike")
	foe.position = AT - X * 4.0
	foe.velocity = Vector3.ZERO
	await _wait_for_hit(await _shoot(hero))
	_check(foe.has_meta(Wedge.MARK), "tower marked before destruction")
	SiegeTarget3D.damage(foe._structure_target, 999)
	await _ticks(2)
	_check(not foe.has_meta(Wedge.MARK), "collapsed structure invalidates protection")


func _invalidations() -> void:
	for case in ["veil", "blind", "shell", "dead", "switch", "gate", "removed", "block", "role", "shooter"]:
		_setup()
		var barrier := _gate(AT - X * 12.0)
		barrier.set_open(true)
		await _ticks(2)
		var b := await _shoot(hero)
		_check(b != null, case + " precondition: launch")
		var before := foe.current_hp
		var resources := []
		match case:
			"veil": foe.set_meta("rune_state", {"veil": 1})
			"blind": hero.set_meta("rune_state", {"blind": 1.0})
			"shell": Runes3D.Combat.lend_shell(foe, 0.8)
			"dead": foe.current_hp = 1
			"switch": foe._gate_target = _gate(AT + Z)
			"gate":
				# 더미 렌더러가 문 파손 모델의 재질을 해제 중 다시 읽는다.
				# 문 자체는 즉시 제거 대기시키고 렌더 리소스만 두 틱 더 보유한다.
				for part in gate.find_children("*", "MeshInstance3D", true, false):
					var mesh := part as MeshInstance3D
					resources.append(mesh.mesh)
					resources.append(mesh.material_override)
					for i in mesh.get_surface_override_material_count():
						resources.append(mesh.get_surface_override_material(i))
				gate.queue_free()
			"removed": foe.queue_free()
			"block": barrier.set_closed()
			"role": foe.role = R.BOSS
			"shooter": hero.queue_free()
		await _wait_for_hit(b)
		await _ticks(2)
		resources.clear()
		if case == "gate":
			_check(not is_instance_valid(gate), "gate freed during flight")
		_check(not is_instance_valid(foe) or (not foe.has_meta(Wedge.MARK) and foe.current_hp == before), case + " no invalid protection")
		if case != "dead":
			_check(not voices.has("SiegeWedge_seat"), case + " no false impact sound")
	_setup()
	hero.rune_fx = {"f": 1.0}
	var original := foe.current_hp
	Runes3D.Combat.lend_shell(foe, 40.0 / foe.max_hp)
	await _wait_for_hit(await _shoot(hero))
	_check(foe.current_hp == original and foe.has_node("RuneBurn"), "rune starts after shell absorbed direct damage")
	await _ticks(64)
	_check(foe.current_hp < original and not foe.has_meta(Wedge.MARK) and not voices.has("SiegeWedge_seat"), "rune damage alone cannot mark or make a contact sound")
	_check(_gate_hit(foe, gate) == 30, "no protection from rune damage")
	_setup()
	await _wait_for_hit(await _shoot(hero))
	gate.set_open(true)
	gate.set_closed()
	_check(not foe.has_meta(Wedge.MARK) and _gate_hit(foe, gate) == 30, "opened and reclosed gate loses the mark immediately")
	_setup()
	await _wait_for_hit(await _shoot(hero))
	foe._gate_target = _gate(AT + Z)
	await _ticks(2)
	foe._gate_target = gate
	_check(not foe.has_meta(Wedge.MARK) and _gate_hit(foe, gate) == 30, "returning to first target cannot restore the mark")
	_setup()
	await _wait_for_hit(await _shoot(hero))
	var stored: Node = foe.get_meta(Wedge.MARK, null)
	_check(stored != null, "marker stored on the siege enemy")
	foe.die()
	await _ticks(2)
	_check(not is_instance_valid(stored), "enemy death removes marker")
	_setup()
	await _wait_for_hit(await _shoot(hero))
	gate.take_damage(gate.current_hp)
	gate.restore(gate.max_hp)
	_check(not foe.has_meta(Wedge.MARK) and _gate_hit(foe, gate) == 30, "rebuilding breached gate cannot revive protection")
	_setup()
	await _wait_for_hit(await _shoot(hero))
	gate.current_hp = 4
	_check(_gate_hit(foe, gate) == 4 and gate.is_breached() and not voices.has("SiegeWedge_brace"), "lethal even after reduction gives no false HP-saving cue")
	_setup()
	await _wait_for_hit(await _shoot(hero))
	foe.attack_damage = 1
	foe.siege_multiplier = 1.0
	_check(_gate_hit(foe, gate) == 1 and not foe.has_meta(Wedge.MARK) and not voices.has("SiegeWedge_brace"), "one damage minimum with no false reduction cue")
	_setup()
	await _wait_for_hit(await _shoot(hero))
	foe.attack_damage = 15
	foe.siege_multiplier = 1.0
	_check(_gate_hit(foe, gate) == 10 and _gate_hit(foe, gate) == 15, "non-tie rounds to nearest and normal damage resumes")
	_setup()
	gate.free()
	gate = _gate(AT, true)
	foe._gate_target = gate
	await _wait_for_hit(await _shoot(hero))
	_check(foe.has_meta(Wedge.MARK) and _gate_hit(foe, gate) == 0 and not foe.has_meta(Wedge.MARK) and not voices.has("SiegeWedge_brace"), "target rejected submitted damage, no false brace")


func _timing() -> void:
	_setup()
	var other := _archer(AT - X * 26.0 + Z * 2.5)
	other._target = foe
	other.set_physics_process(true)
	var bolt := await _shoot(hero)
	other.set_physics_process(false)
	_check(bolt != null and other.marker and shots.size() == 2, "two simultaneous launch markers")
	if bolt == null:
		return
	clock.set_time_scale(0.0)
	var pos := bolt.global_position
	await _ticks(18)
	_check(is_instance_valid(bolt) and bolt.global_position == pos and hits.is_empty(), "pause stops flight")
	clock.set_time_scale(1.0)
	await _wait_for_hit(bolt)
	if not foe.has_meta(Wedge.MARK):
		_check(false, "first mark exists")
		return
	var mark: Wedge.Mark = foe.get_meta(Wedge.MARK)
	clock.set_time_scale(0.0)
	var left := mark.left
	await _ticks(20)
	_check(mark.left == left, "pause stops expiry")
	clock.set_time_scale(1.0)
	await _ticks(18)
	_check(hits == [40, 40] and foe.get_meta(Wedge.MARK) == mark and is_equal_approx(mark.left, left - 18.0 * DT), "second impact deals damage without stacking or refreshing")
	_check(_gate_hit(foe, gate) == 20 and _gate_hit(foe, gate) == 30, "two impacts reduce just one hit")
	for speed in [1.0, 2.0]:
		_setup()
		clock.set_time_scale(speed)
		await _wait_for_hit(await _shoot(hero))
		var steps := roundi(DEF.duration / (speed * DT))
		await _ticks(steps)
		_check(foe.has_meta(Wedge.MARK), "window inclusive at %.1fx" % speed)
		await _ticks(1)
		_check(not foe.has_meta(Wedge.MARK) and _gate_hit(foe, gate) == 30, "expired after %d physics ticks at %.1fx" % [steps, speed])
