extends SceneTree
## Pounce timing, targeting, obstructions, interruption and save projection.
## Run with godot --headless --path . -s res://tests/rift_gargoyle_flight_3d_test.gd

const ENEMY := preload("res://scenes/enemy_3d.tscn")
const MERC := preload("res://scenes/mercenary_3d.tscn")
const CONTACT := preload("res://scripts/melee_contact_3d.gd")
const LOOK := "rift_gargoyle"
const FLIGHT := preload("res://scripts/gargoyle_flight_3d.gd")

class Defender extends Node3D:
	var alive := true
	var on_wall := false
	var current_hp := 1000
	var _wall_segment: Node3D

	func take_damage(amount: int) -> void:
		current_hp -= amount


var arena := Node3D.new()
var checks := 0
var failures := 0
var lane := 0


func _initialize() -> void:
	call_deferred("_run")


func _check(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		failures += 1
	print(("PASS " if ok else "FAIL ") + what)


func _enemy(look := LOOK, tier := "elite", height := 0.0) -> EnemyActor3D:
	lane += 1
	var e := ENEMY.instantiate() as EnemyActor3D
	e.setup("flight_%d" % lane, look, "west")
	e.set_meta("tier", tier)
	e.sprite_look = look
	e.records_death = false
	e.position = Vector3(-400, height, lane * 80.0)
	e.max_hp = 1000
	e.current_hp = 1000
	e.attack_damage = 20
	arena.add_child(e)
	e.set_physics_process(false)
	return e


func _target(e: EnemyActor3D, distance := 12.0) -> Defender:
	var m := Defender.new()
	m.position = e.position + Vector3.RIGHT * distance
	arena.add_child(m)
	m.add_to_group("mercenaries_3d")
	return m


func _merc(id: String, cls: int, pos: Vector3) -> MercenaryActor3D:
	var m := MERC.instantiate() as MercenaryActor3D
	m.merc_data = MercenaryData.new(id, id, cls)
	m.position = pos
	m.defense_point = pos
	arena.add_child(m)
	m.set_physics_process(false)
	return m


func _wall(pos: Vector3, layer: int) -> void:
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(0.3, 0.55, 9.0)
	shape.shape = box
	body.add_child(shape)
	body.collision_layer = layer
	body.position = pos + Vector3.UP * 0.275
	arena.add_child(body)


func _timing() -> void:
	var e := _enemy(LOOK, "elite", 0.25)
	var m := _target(e)
	var origin := e.global_position
	var mark := m.global_position
	var sc := e._specials
	_check(sc.tick(1.6, true) and sc.active == "Pounce", "elite starts its authored attack")
	if sc.active != "Pounce":
		return
	var ring: Node3D = sc._warning
	_check(is_instance_valid(ring) and ring.top_level and ring.global_position.is_equal_approx(mark + Vector3.UP * 0.09), "ground warning is fixed to the advertised point")
	sc.tick(0.40, false)
	_check(not e.is_airborne() and e.global_position == origin, "feet planted during anticipation")
	sc.tick(0.01, false)
	_check(e.is_airborne() and not e.on_wall and e.global_position.y > origin.y and e.global_position.y < 2.0, "airborne on the first low frame")
	var sword := _merc("blade", MercenaryData.MercClass.SWORDSMAN, origin + Vector3.BACK)
	_check(not sword._can_reach(e) and not CONTACT.ground_enemy(e), "ground weapons and combo contacts excluded below height two")
	sword.set_focus_target(e)
	_check(sword.get_focus_target() == e and sword._resolve_priority_target() != e, "focus remembered without an air attack")
	sword.order_attack(e)
	sword._tick_drafted(0.1)
	_check(sword.get_order_target() == e and sword.get_target() == null and sword.velocity == Vector3.ZERO, "direct melee order held until landing")
	sword._target = e
	_check(not sword._in_attack_range() and sword._target_invalid(), "a locked target becomes unreachable at lift")
	sword._land_melee_basic(e, 60)
	KardinBlade3D.strike(sword, e, 50)
	ImmortalKnight3D.undying_sweep(sword, 50)
	ElementSkills3D._land({"_melee":true, "stun":1.0}, [e], origin, 50, Vector3.RIGHT, arena)
	_check(e.current_hp == 1000 and not e.has_meta("stun_until"), "pending hits and melee sweeps cannot damage or stun the flyer")
	Runes3D.Combat.direct({}, e, 30, null, Callable(), sword)
	_check(e.current_hp == 1000 and e.get_meta("rune_missed", false), "late attributed melee hit cannot trigger a rune")
	var sweep := {"kind":"self_aoe", "radius":4.0, "min_targets":2}
	var second := _enemy("goblin_warrior", "common")
	second.global_position = origin + Vector3.FORWARD
	EnemyGrid3D.invalidate()
	var candidates := EnemyGrid3D.near(self, origin, 4.0)
	_check(candidates.has(e) and candidates.has(second) and ElementSkills3D.cast(sweep, origin, 20, 4.0, arena, sword) == 0 \
		and not sweep.has("_melee"), "air targets do not satisfy a melee area count or alter its definition")
	second.queue_free()
	EnemyGrid3D.invalidate()
	sword.on_wall = true
	_check(not sword._can_reach(e), "wall melee cannot hit a flyer")
	sword.on_wall = false
	for cls in [MercenaryData.MercClass.ARCHER, MercenaryData.MercClass.MAGE]:
		var a := _merc("shot%d" % cls, cls, origin + Vector3.FORWARD * 2.0)
		a.order_attack(e)
		a._target = e
		_check(a._can_reach(e) and a._in_attack_range() and not a._target_invalid(), "ranged class %d can engage in the air" % cls)
	sc.tick(0.60, false)
	_check(e.is_airborne() and is_equal_approx(e.global_position.y, origin.y + FLIGHT.HEIGHT) and e.global_position.x > origin.x, "real body gains altitude and horizontal distance")
	var shadow := ring.get_node_or_null("FlightShadow") as MeshInstance3D
	_check(shadow != null and shadow.global_position.is_equal_approx(e.ground_position() + Vector3.UP * 0.055), "shadow follows the actual body at ground level")
	_check(ring.global_position.is_equal_approx(mark + Vector3.UP * 0.09) and m.current_hp == 1000, "no attack during wing beats")
	var spawner: Node = load("res://scripts/first_encounter_spawner_3d.gd").new()
	var entry: Dictionary = spawner._enemy_entry(e)
	_check(is_equal_approx(entry.pos[1], origin.y) and is_equal_approx(entry.pos[0], e.global_position.x) and is_equal_approx(entry.pos[2], e.global_position.z), "save stores current footprint at original floor height")
	_check(e.is_airborne() and e.global_position.y > 3.0 and entry.specials.waits.Pounce > 16.0, "saving does not ground the live actor or skip its cooldown")
	spawner.free()
	sc.tick(0.63, false)
	_check(e.is_airborne() and e.global_position.y < 2.0 and not sword._can_reach(e) and m.current_hp == 1000, "no early hit or melee window just above the floor")
	sc.tick(0.01, false)
	_check(not e.is_airborne() and e.global_position.is_equal_approx(mark) and sc._warning == null and m.current_hp == 975, "one 125% ground hit exactly at 1.65 s")
	sword.global_position = mark + Vector3.BACK
	sword._tick_drafted(0.01)
	_check(sword._can_reach(e) and sword.get_order_target() == e and sword.get_target() == e and sword._in_attack_range(), "held attack order reacquires on landing")
	var hp := e.current_hp
	sword._land_melee_basic(e, 14)
	_check(e.current_hp < hp, "melee damage on the ground")
	sc.tick(1.19, false)
	_check(sc.active == "Pounce" and m.current_hp == 975, "still in recovery at 2.84 s, no repeat hit")
	sc.tick(0.01, false)
	_check(sc.active.is_empty() and not e.is_airborne() and m.current_hp == 975 and not sc.tick(0.6, true), "ready at 2.85 s with cooldown retained")


func _blockers() -> void:
	for layer in [CollisionLayers3D.WALL, CollisionLayers3D.GATE, CollisionLayers3D.BUILDING]:
		var blocked := _enemy()
		_target(blocked)
		_wall(blocked.position + Vector3.RIGHT * 6.0, layer)
		await physics_frame
		_check(not blocked._specials.tick(1.6, true), "low blocker on layer %d prevents launch" % layer)
	var e := _enemy()
	var m := _target(e)
	var start := e.global_position
	e._specials.tick(1.6, true)
	e._specials.tick(0.95, false)
	_wall(start + Vector3.RIGHT * 8.0, CollisionLayers3D.WALL)
	await physics_frame
	e._specials.tick(0.8, false)
	_check(not e.is_airborne() and e.global_position.y == start.y and e.global_position.x < start.x + 8.0, "a new low wall blocks even an oversize landing tick")
	_check(e._specials.active.is_empty() and e._specials._warning == null and m.current_hp == 1000, "interrupted flight cannot hit through the wall")
	var front := _enemy()
	_target(front, 1.5)
	_target(front, 11.0)
	_check(not front._specials.tick(1.6, true), "a melee front cannot be skipped for the rear line")
	var wall := _enemy()
	_target(wall).on_wall = true
	_check(not wall._specials.tick(1.6, true), "no landing on a wall defender")


func _interruptions() -> void:
	for reason in ["stun", "root", "death", "push"]:
		var e := _enemy(LOOK, "elite", 0.2)
		var m := _target(e)
		e._specials.tick(1.6, true)
		e._specials.tick(1.12, false)
		_check(e.is_airborne(), reason + " fixture airborne")
		match reason:
			"stun":
				e.set_meta("stun_until", Time.get_ticks_msec() + 5000)
				e._physics_process(0.02)
			"root":
				e.set_eclipse_rate(101, 0.0)
				e._specials.tick(0.02, false)
			"death":
				e.take_damage(2000)
			"push":
				ElementSkills3D._shove(e, e.global_position + Vector3.LEFT, 0.03)
				await create_timer(0.08).timeout
		_check(not e.is_airborne() and is_equal_approx(e.global_position.y, 0.2) and e._specials._warning == null and m.current_hp == 1000, reason + " clears altitude and warning with no phantom damage")
	var miss := _enemy()
	var mover := _target(miss)
	miss._specials.tick(1.6, true)
	var mark := mover.position
	mover.position.z += 5.0
	miss._specials.tick(3.0, false)
	_check(miss.global_position.is_equal_approx(mark) and mover.current_hp == 1000 and not miss.is_airborne(), "dodging leaves an empty fixed mark")
	var big := _enemy()
	var target := _target(big)
	big._specials.tick(1.6, true)
	big._specials.tick(3.2, false)
	_check(big.global_position.is_equal_approx(target.position) and target.current_hp == 975 and big._specials.active.is_empty(), "one long tick lands and strikes once")


func _run() -> void:
	root.add_child(arena)
	_check(not MonsterRoles3D.look_unlocked(LOOK, "elite", 4) and MonsterRoles3D.look_unlocked(LOOK, "elite", 5), "wave 5 unlock preserved")
	_check(_enemy("imp", "common")._specials == null and _enemy(LOOK, "common")._specials == null, "no flight for imps or common tiers")
	_timing()
	await _blockers()
	await _interruptions()
	arena.queue_free()
	for i in 5:
		await process_frame
	print("RIFT_FLIGHT checks=%d failures=%d" % [checks, failures])
	quit(0 if failures == 0 else 1)
