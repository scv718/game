extends SceneTree

const VFX = preload("res://scripts/vfx_player_3d.gd")
const EXPECTED := 51
var _checks := 0
var _failures := 0
var _world: Node3D


func _initialize() -> void:
	call_deferred("_run")


func _check(condition: bool, label: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
	print(("PASS: " if condition else "FAIL: ") + label)


func _effects(id: String) -> Array:
	return get_nodes_in_group("vfx_players_3d").filter(func(node): return node.effect_name == id)


func _run() -> void:
	root.get_node("GameTime").set_auto_advance(false)
	root.get_node("ThreatSystem").set_auto_grow(false)
	_world = Node3D.new()
	_world.position = Vector3(17, 0, -9)
	root.add_child(_world)
	for id in VFX.EFFECTS:
		var effect: Node = VFX.play(id, Vector3(20, 2, -7), _world)
		_check(effect != null and effect.texture != null and effect._frames.size() >= 7,
			"real VFX sheet and metadata load: " + id)
		if effect == null:
			continue
		var first_two: float = effect._durations[0] + effect._durations[1] + effect._durations[2] * 0.5
		effect._process(first_two)
		_check(effect._frame_index == 2 and effect.region_rect == effect._frames[2],
			"frame durations and multi-frame catch-up: " + id)
		effect.queue_free()
		await process_frame
	_check(VFX.play("unknown", Vector3.ZERO, _world) == null, "unknown effect is rejected")
	_check(VFX.play("hit_spark", Vector3.ZERO, null) == null, "missing parent does not leak an effect")
	var effect: Node = VFX.play("heal", Vector3(20, 2, -7), _world, 2)
	_check(effect.global_position.is_equal_approx(Vector3(20, 2, -7)), "effect placement respects a translated world")
	_check(is_equal_approx(effect.pixel_size, MercSprite3D.PIXEL_SIZE), "VFX and pixel characters share a world pixel scale")
	var meta: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/vfx/common_effects/heal/shared-heal-pillar.json"))
	var anchor: Dictionary = meta["meta"]["anchor"]
	_check(effect.offset == Vector2(-float(anchor["x"]), float(anchor["y"]) - effect._frames[0].size.y), "PixelLab export anchor is preserved")
	var duration := 0.0
	for seconds in effect._durations:
		duration += seconds
	effect._process(duration + 0.001)
	_check(not effect.is_queued_for_deletion() and effect._loops_left == 1, "explicit two-loop playback completes its first cycle")
	effect._process(duration)
	await process_frame
	_check(not is_instance_valid(effect), "effect frees itself after its final cycle")

	var data := MercenaryData.new("vfx_merc", "VFX Merc", MercenaryData.MercClass.SWORDSMAN)
	var merc: MercenaryActor3D = load("res://scenes/mercenary_3d.tscn").instantiate()
	merc.merc_data = data
	merc.model_look = "rustcloak_swordsman"
	_world.add_child(merc)
	merc.set_physics_process(false)
	var enemy: EnemyActor3D = load("res://scenes/enemy_3d.tscn").instantiate()
	enemy.setup("vfx_enemy", "VFX Enemy", "west")
	if enemy.get_property_list().any(func(property): return property["name"] == "sprite_look"):
		enemy.set("sprite_look", "goblin_warrior")
	enemy.max_hp = 100
	enemy.position = Vector3(2, 0, 0)
	_world.add_child(enemy)
	enemy.set_physics_process(false)
	_check(merc._model3d != null and merc._model3d.weapon_hand != null and merc._sprite == null and enemy._sprite != null,
		"Tripo sword and enemy sprite remain attached")
	merc._target = enemy
	merc._attack_cd = 0
	var hp_before := enemy.current_hp
	merc._tick_attack(0.016)
	if merc._model3d.has_strikes():
		_check(enemy.current_hp == hp_before and not _world.has_node("BladeMark"), "a sword windup has no hit mark or damage")
		merc._model3d.update(0.0, merc._model3d.release_time)
		merc._tick_attack(0.016)
	_check(enemy.current_hp < hp_before, "real mercenary attack still deals damage")
	var mark := _world.get_node_or_null("BladeMark") as MeshInstance3D
	_check(mark != null and mark.mesh != null and merc._model3d.has_node("BladeTrail") and _effects("crescent_slash").is_empty(),
		"3D swing leaves a blade mark and a weapon trail without a duplicate sprite")
	_check(_effects("hit_spark").is_empty(), "enemy damage shows no hit spark (2026-12-07 user: removed, red flash only)")
	var hits := _effects("hit_spark").size()
	enemy.take_damage(0)
	_check(_effects("hit_spark").size() == hits, "zero damage creates no extra hit effect")
	enemy._tick_hit_flash(0.2)
	var underlying_tint := Color(0.66, 0.64, 0.76)
	enemy._sprite.modulate = underlying_tint
	enemy.velocity = Vector3.RIGHT * 3.0
	ElementSkills3D.stun(enemy, 2.0)
	var stunned_hp := enemy.current_hp
	enemy.take_damage(2)
	_check(enemy.current_hp == stunned_hp - 2 and enemy._sprite.modulate != underlying_tint, "a stunned enemy still takes damage and briefly flashes")
	enemy._physics_process(0.08)
	_check(ElementSkills3D.is_stunned(enemy) and enemy._hit_flash_left > 0.0, "the hit flash remains visible briefly during stun")
	enemy.take_damage(2)
	enemy._physics_process(0.08)
	_check(enemy._hit_flash_left > 0.0, "a second hit restarts the brief flash")
	enemy._physics_process(0.08)
	_check(ElementSkills3D.is_stunned(enemy) and enemy._hit_flash_left <= 0.0 and enemy._sprite.modulate.is_equal_approx(underlying_tint),
		"the flash expires and restores the underlying tint while the enemy is still stunned")
	_check(enemy.velocity.is_zero_approx() and _effects("hit_spark").size() == hits, "stun still stops movement and damage still creates no hit spark")
	merc.take_damage(1)
	_check(_effects("hit_spark").size() == hits, "mercenary damage shows no hit spark")
	var stock := root.get_node("VillageResources")
	stock.add("potion:healing_potion", 1)
	data.equip_potion("healing_potion", 1)
	merc.current_hp = 20
	merc._tick_auto_potion()
	_check(merc.current_hp > 20 and stock.get_amount("potion:healing_potion") == 0, "real potion consumption still heals and spends stock")
	_check(_effects("heal").size() == 1, "successful potion healing spawns heal VFX")
	merc._tick_auto_potion()
	_check(_effects("heal").size() == 1, "consumed potion cannot spawn duplicate healing")
	var hp_with_potion := merc.current_hp
	merc.take_damage(0)
	_check(merc.current_hp == hp_with_potion, "zero damage does not change mercenary health")
	enemy.die()
	merc.die()
	var falls := func(id: String) -> Array: return get_nodes_in_group("skill_vfx_3d").filter(func(n): return n.name.begins_with(id))
	var deaths: Array = falls.call("AllyFall") + falls.call("FoeFall")
	_check(_effects("critical_burst").is_empty() and falls.call("AllyFall").size() == 1 and falls.call("FoeFall").size() == 1, "both deaths spawn their burst exactly once")
	enemy.die()
	merc.die()
	_check(_effects("critical_burst").is_empty() and falls.call("AllyFall").size() == 1 and falls.call("FoeFall").size() == 1, "duplicate death calls do not repeat bursts")
	await process_frame
	_check(not is_instance_valid(enemy) and not is_instance_valid(merc) and deaths.all(func(node): return is_instance_valid(node) and node.get_parent() == _world),
		"death effects outlive their actors even without a current scene")
	_world.queue_free()
	await process_frame
	_check(get_nodes_in_group("vfx_players_3d").is_empty() and get_nodes_in_group("skill_vfx_3d").is_empty(), "world teardown clears remaining effects")
	var passed := _failures == 0 and _checks == EXPECTED
	print("VFX_INTEGRATION_ASSERTIONS=%d/%d" % [_checks - _failures, EXPECTED])
	print("VFX_INTEGRATION_RESULT=%s" % ("PASS" if passed else "FAIL"))
	quit(0 if passed else 1)
