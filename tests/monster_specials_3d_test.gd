extends SceneTree

const ENEMY := preload("res://scenes/enemy_3d.tscn")
const SKILLS := preload("res://scripts/monster_skills_3d.gd")

class Defender extends CharacterBody3D:
	var alive := true
	var on_wall := false
	var _wall_segment: Node3D
	var current_hp := 1000

	func take_damage(amount: int) -> void:
		current_hp -= amount

class TestGate extends StaticBody3D:
	var max_hp := 100
	var current_hp := 100
	var closed := true

	func is_closed() -> bool:
		return closed

	func take_damage(amount: int) -> void:
		current_hp -= amount

var _world := Node3D.new()
var _checks := 0
var _failures := 0
var _next_arena := 0.0


func _initialize() -> void:
	call_deferred("_run")


func _check(ok: bool, label: String) -> void:
	_checks += 1
	if not ok:
		_failures += 1
	print(("PASS " if ok else "FAIL ") + label)


func _enemy(look: String, tier: String) -> EnemyActor3D:
	var enemy := ENEMY.instantiate() as EnemyActor3D
	enemy.set_meta("tier", tier)
	enemy.sprite_look = look
	enemy.position.x = _next_arena
	_next_arena += 80.0
	_world.add_child(enemy)
	enemy.set_physics_process(false)
	enemy.records_death = false
	return enemy


func _defender(enemy: EnemyActor3D, offset: Vector3) -> Defender:
	var target := Defender.new()
	target.position = enemy.position + offset
	_world.add_child(target)
	target.add_to_group("mercenaries_3d")
	return target


func _gate(enemy: EnemyActor3D, distance := 3.0) -> TestGate:
	var gate := TestGate.new()
	gate.position = enemy.position + Vector3.FORWARD * distance
	_world.add_child(gate)
	enemy.state = EnemyActor3D.EnemyState.GATE_ATTACK
	enemy._gate_target = gate
	return gate


func _tick(actor: EnemyActor3D, seconds: float, allow_start := false) -> void:
	while seconds > 0.00001:
		var step := minf(seconds, 1.0 / 60.0)
		actor._specials.tick(step, allow_start)
		seconds -= step


func _on_tick(actor: EnemyActor3D) -> void:
	actor._specials._time = maxf(2.0, actor._specials._time)
	actor._specials._next_scan = 0.0
	actor._slice = -Engine.get_physics_frames() % actor.CALM_SLICE
	actor._physics_process(0.05)


func _run() -> void:
	root.add_child(_world)
	var common := _enemy("goblin_warrior", "common")
	_check(common._specials == null, "regular monster has no active skill")
	_check(_enemy("giant_troll", "common")._specials == null, "specials require matching tier")
	var troll := _enemy("giant_troll", "elite")
	var pack := MonsterPack3D.form(troll, [common])
	pack.charge()
	_on_tick(troll)
	_check(troll._specials.active == "WarCry" and not common.is_charging(), "war cry has a visible wind-up before buffs")
	_tick(troll, 1.15)
	_check(not common.is_charging(), "pack buff does not start early")
	_tick(troll, 0.07)
	_check(pack.stage == MonsterPack3D.Stage.CHARGE and common.is_charging(), "war cry activates existing pack charge")
	var loaded_troll := _enemy("giant_troll", "elite")
	var loaded_member := _enemy("wolf", "common")
	loaded_troll._specials.restore(troll._specials.snapshot())
	var loaded_pack := MonsterPack3D.form(loaded_troll, [loaded_member])
	loaded_pack.charge()
	_check(loaded_pack.stage == MonsterPack3D.Stage.CHARGE and not loaded_member.is_charging(), "restoring a pack does not fire its charge twice")
	_tick(troll, 2.5)

	var ram := _enemy("wallbreaker", "elite")
	ram.attack_damage = 100
	var gate := _gate(ram)
	_on_tick(ram)
	_check(ram._specials.active == "Ram" and gate.current_hp == 100, "Ram starts through normal enemy physics, with no early damage")
	_tick(ram, 1.54)
	_check(gate.current_hp == 100, "Ram waits for the strike frame")
	_tick(ram, 0.08)
	_check(gate.current_hp == 82, "Ram strikes once with 18 percent HP cap")
	_tick(ram, 4.0)
	_check(gate.current_hp == 82 and not ram._specials._available("Ram"), "Ram recovers and remains on cooldown")
	var fast_ram := _enemy("wallbreaker", "elite")
	var fast_gate := _gate(fast_ram)
	_on_tick(fast_ram)
	for frame in 47:
		fast_ram._specials.tick(2.0 / 60.0, false)
	_check(fast_gate.current_hp == 100, "2x game speed still waits for Ram's contact")
	fast_ram._specials.tick(2.0 / 60.0, false)
	_check(fast_gate.current_hp < 100, "2x game speed fires Ram at 1.6 game seconds")
	_tick(fast_ram, 3.0)
	var interrupted := _enemy("wallbreaker", "elite")
	var untouched := _gate(interrupted)
	_on_tick(interrupted)
	interrupted.set_meta("stun_until", Time.get_ticks_msec() + 500)
	interrupted._physics_process(0.02)
	_check(interrupted._specials.active == "" and untouched.current_hp == 100, "stun interrupts Ram before contact")
	var dying := _enemy("wallbreaker", "elite")
	var doomed_gate := _gate(dying)
	_on_tick(dying)
	dying.die()
	_check(dying._specials.active == "" and doomed_gate.current_hp == 100, "death cancels the cast and clears the warning")

	var minotaur := _enemy("rotten_minotaur", "elite")
	var first := _defender(minotaur, Vector3(0, 0, -7))
	var second := _defender(minotaur, Vector3(0, 0, -9))
	_on_tick(minotaur)
	_tick(minotaur, 2.1)
	_check(first.current_hp < 1000 and second.current_hp == 1000, "charge stops after the first defender")
	_tick(minotaur, 3.0)
	var blocked := _enemy("rotten_minotaur", "elite")
	var behind := _defender(blocked, Vector3(0, 0, -7))
	var wall := StaticBody3D.new()
	wall.position = blocked.position + Vector3.FORWARD * 4
	wall.collision_layer = CollisionLayers3D.WALL
	var collision := CollisionShape3D.new()
	var slab := BoxShape3D.new()
	slab.size = Vector3(5, 5, 1)
	collision.shape = slab
	wall.add_child(collision)
	_on_tick(blocked)
	_world.add_child(wall)
	await physics_frame
	await physics_frame
	_tick(blocked, 2.1)
	_check(behind.current_hp == 1000 and blocked.position.z > -4.0, "a new wall blocks an already telegraphed charge")
	_tick(blocked, 3.0)

	var knight := _enemy("headless_knight", "elite")
	var front := _defender(knight, Vector3(0, 0, -3))
	var back := _defender(knight, Vector3(0, 0, 3))
	knight.take_damage_from(1, back)
	knight.take_damage_from(1, back)
	_on_tick(knight)
	_check(knight._specials.active == "", "rear hits do not prime the knight's counter")
	knight.take_damage_from(1, front)
	knight.take_damage_from(1, front)
	_on_tick(knight)
	var previous_hp := knight.current_hp
	knight.take_damage_from(20, front)
	knight.take_damage_from(20, back)
	_check(previous_hp - knight.current_hp == 31, "counter guard reduces only frontal hits")
	_tick(knight, 1.12)
	_check(front.current_hp < 1000 and back.current_hp == 1000, "knight hits only the marked front arc")
	_tick(knight, 3.0)

	var warlord := _enemy("lizardman_warlord", "elite")
	var one := _defender(warlord, Vector3(-1, 0, -3))
	_on_tick(warlord)
	_check(warlord._specials.active == "", "glaive sweep waits for a group")
	var two := _defender(warlord, Vector3(1, 0, -3))
	_on_tick(warlord)
	_tick(warlord, 1.21)
	_check(one.current_hp < 1000 and two.current_hp < 1000, "glaive sweep catches both defenders")
	_tick(warlord, 3.0)

	var gargoyle := _enemy("rift_gargoyle", "elite")
	var landing := _defender(gargoyle, Vector3(0, 0, -6))
	_on_tick(gargoyle)
	_tick(gargoyle, 1.5)
	_check(landing.current_hp == 1000 and gargoyle.position.z < 0.0, "pounce travels before it damages")
	_tick(gargoyle, 0.17)
	_check(landing.current_hp < 1000 and absf(gargoyle.position.z + 6.0) < 0.01, "pounce hits the marked landing point")
	_tick(gargoyle, 3.0)

	var bell := _enemy("funeral_bellkeeper", "elite")
	var distant := _defender(bell, Vector3(0, 0, -12))
	_on_tick(bell)
	_tick(bell, 1.62)
	var duration := float(Runes3D.Combat.state(distant).get("monster_toll_left", 0.0))
	_check(is_equal_approx(duration, 3.0) and distant.current_hp == 1000, "bell applies three game seconds of dread without damage")
	bell._dread_aura(15.0)
	_check(is_equal_approx(MonsterRoles3D.dread_multiplier(distant), 0.8) and is_equal_approx(Runes3D.Combat.state(distant).monster_toll_left, duration), "bell dread and passive dread do not stack")
	distant.remove_meta("dread_until")
	Runes3D.Combat.tick(distant, 3.0)
	_check(MonsterRoles3D.dread_multiplier(distant) == 1.0, "bell expires on the gameplay clock")
	_tick(bell, 3.0)

	var golem := _enemy("ragged_flesh_golem", "boss")
	var pair := _defender(golem, Vector3(0, 0, -4))
	_on_tick(golem)
	_check(golem._specials.active == "", "boss opens with a basic attack")
	golem.attack_performed.emit(pair)
	_on_tick(golem)
	_tick(golem, 1.11)
	var after_left := pair.current_hp
	var restored := _enemy("ragged_flesh_golem", "boss")
	restored._specials.restore(golem._specials.snapshot())
	_check(restored._specials.did_basic_attack and restored._specials.active == "" and not restored._specials._available("Heave"), "loading remembers the opener and cooldown without repeating a hit")
	_tick(golem, 0.60)
	_check(after_left < 1000 and pair.current_hp < after_left, "Heave has two separately timed impacts")
	_tick(golem, 3.0)
	var boss_gate := _gate(golem, 2.5)
	golem.attack_damage = 100
	_on_tick(golem)
	_tick(golem, 1.72)
	_check(boss_gate.current_hp == 76, "GateSmash hits the captured gate and caps damage at 24 percent")
	golem.current_hp = 60 * golem.max_hp / 100
	_tick(golem, 0.8, true)
	_check(golem._specials.active == "GateSmash", "threshold does not interrupt a boss recovery")
	_tick(golem, 3.0, true)
	_check(golem._specials.active == "Unseam", "golem phase two adds Unseam")
	var before_blast := pair.current_hp
	_tick(golem, 1.8)
	_check(pair.current_hp < before_blast, "Unseam damages nearby defenders")
	_tick(golem, 4.5)

	var mass := _enemy("crawling_flesh_mass", "boss")
	var victim := _defender(mass, Vector3(0, 0, -5))
	mass.attack_performed.emit(victim)
	_on_tick(mass)
	_tick(mass, 2.05)
	_check(victim.current_hp == 1000 - roundi(mass.attack_damage * 1.2), "Haul can hit a defender only once while travelling")
	_tick(mass, 3.0)
	victim.position = mass.position + Vector3(-2, 0, -3)
	_on_tick(mass)
	var before_spread := victim.current_hp
	_tick(mass, 1.31)
	_check(mass._specials.active == "Spread" and victim.current_hp < before_spread, "Spread hits its marked flank")
	_tick(mass, 3.3)
	mass.current_hp = 60 * mass.max_hp / 100
	_on_tick(mass)
	_tick(mass, 0.26, true)
	_tick(mass, 1.62)
	_check(mass._specials.active == "Residue" and victim.has_meta(SKILLS.SLOW_META), "low-health mass leaves a slowing patch")
	_tick(mass, 4.1)
	_check(not victim.has_meta(SKILLS.SLOW_META), "residue expiry removes its slow")

	for look in SKILLS.LOOKS:
		var enemy := _enemy(look, "boss" if look in SKILLS.BOSSES else "elite")
		var model := enemy._monster_model
		_check(not model._base_motion.is_empty() and not model._swing_bones.is_empty(), look + " has a distinct basic motion")
		for clip: String in SKILLS.LOOKS[look]:
			var imported := model._player.has_animation(StringName(clip))
			_check(imported, look + " has its authored " + clip + " animation")
			var timing: Array = model.SPECIAL_TIMING.CLIPS.get(clip, [])
			_check(timing.size() >= 2 and timing[0][0] == 0.0 and timing[0][1] == 0.0, clip + " has a gameplay-to-clip timeline")
			if imported and not timing.is_empty():
				model.begin_special(clip)
				model.update_special(clip, float(SKILLS.PATTERNS[clip][1][0]))
				model._process(0.0)
				_check(model._player.assigned_animation == clip and model._player.current_animation_position > 0.0, clip + " samples its authored motion at contact")
				model.end_special()
				_check(model._player.assigned_animation == model._pose, clip + " restores the idle pose")
	_world.queue_free()
	await process_frame
	print("MONSTER_SPECIALS checks=%d failures=%d" % [_checks, _failures])
	quit(0 if _failures == 0 else 1)
