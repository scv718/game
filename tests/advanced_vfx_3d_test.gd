extends SceneTree

const VFX = preload("res://scripts/vfx_player_3d.gd")
const PROFILES = preload("res://scripts/mercenary_vfx_profiles_3d.gd")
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


func _clear_effects() -> void:
	for effect in get_nodes_in_group("vfx_players_3d"):
		effect.queue_free()
	await process_frame


func _merc(look: String) -> MercenaryActor3D:
	var merc: MercenaryActor3D = load("res://scenes/mercenary_3d.tscn").instantiate()
	merc.merc_data = MercenaryData.new("profile_" + look, look, MercenaryData.MercClass.SWORDSMAN)
	merc.model_look = look
	_world.add_child(merc)
	merc.set_physics_process(false)
	return merc


func _run() -> void:
	root.get_node("GameTime").set_auto_advance(false)
	root.get_node("ThreatSystem").set_auto_grow(false)
	_world = Node3D.new()
	root.add_child(_world)
	var camera := Camera3D.new()
	_world.add_child(camera)
	camera.position = Vector3(0, 12, 16)
	camera.look_at(Vector3.ZERO)
	camera.current = true
	_check(VFX.ADVANCED_EFFECTS.size() == 18, "all eighteen exported effects are registered")
	for id in VFX.ADVANCED_EFFECTS:
		var effect: Node = VFX.play(id, Vector3(2, 0, 0), _world)
		_check(effect != null and effect.texture != null and effect._frames.size() >= 7, "real advanced PNG and metadata load: " + id)
		if effect == null:
			continue
		var duration := 0.0
		for seconds in effect._durations:
			duration += seconds
		effect._process(duration + 0.001)
		await process_frame
		_check(not is_instance_valid(effect), "one-shot lifetime is bounded even for loop-capable art: " + id)
	for look in MercSprite3D.LOOKS:
		_check(PROFILES.ATTACKS.has(look), "explicit visual profile covers: " + look)
		var merc := _merc(look)
		var enemy: EnemyActor3D = load("res://scenes/enemy_3d.tscn").instantiate()
		enemy.position = Vector3.RIGHT * 2.0
		enemy.max_hp = 1000
		_world.add_child(enemy)
		enemy.set_physics_process(false)
		merc._target = enemy
		merc._attack_cd = 0.0
		var hp := enemy.current_hp
		var damage := merc._get_attack_damage()
		merc._tick_attack(0.016)
		var id := PROFILES.attack_for(look)
		var effects := _effects(id)
		_check(effects.size() == (2 if id == "hit_spark" else 1), "real attack spawns its own profile: " + look)
		_check(effects.any(func(effect): return effect.global_position.is_equal_approx(enemy.global_position + Vector3.UP * PROFILES.impact_height(id))), "ground/body placement follows the effect anchor: " + look)
		_check(enemy.current_hp == hp - damage and is_equal_approx(merc._attack_cd, merc._get_attack_interval()), "visual tier does not change damage or cooldown: " + look)
		_check(merc._sprite.animation == &"attack_east", "profile leaves target-facing character animation intact: " + look)
		merc.free()
		enemy.free()
		await _clear_effects()
	var healed_hp := -1
	for look in ["rustcloak_swordsman", "temple_healer", "greatstaff_mage"]:
		var merc := _merc(look)
		var stock := root.get_node("VillageResources")
		stock.add("potion:healing_potion", 1)
		var amount: int = stock.get_amount("potion:healing_potion")
		merc.merc_data.equip_potion("healing_potion", 1)
		merc.current_hp = 20
		merc._tick_auto_potion()
		_check(merc.current_hp > 20 and stock.get_amount("potion:healing_potion") == amount - 1, "actual potion consumption triggers healing: " + look)
		_check(_effects(PROFILES.heal_for(look)).size() == 1, "actual healing uses its own visual profile: " + look)
		if healed_hp == -1:
			healed_hp = merc.current_hp
		_check(merc.current_hp == healed_hp, "rare/legendary healing art does not change potion strength: " + look)
		merc._tick_auto_potion()
		_check(_effects(PROFILES.heal_for(look)).size() == 1, "consumed potion cannot repeat its visual: " + look)
		merc.free()
		await _clear_effects()
	for i in 8:
		var facing := Vector3(sin(i * TAU / 8.0), 0, cos(i * TAU / 8.0))
		var effect: Node3D = VFX.play("shadow_strike_rare", Vector3.ZERO, _world, 1, facing)
		var projected := Vector2(facing.dot(camera.global_basis.x), facing.dot(camera.global_basis.y)).normalized()
		var actual := Vector2(effect.global_basis.x.dot(camera.global_basis.x), effect.global_basis.x.dot(camera.global_basis.y)).normalized()
		_check(actual.dot(projected) > 0.999 and effect.billboard == BaseMaterial3D.BILLBOARD_DISABLED, "directional effect aligns on camera plane: octant %d" % i)
		_check(effect.alpha_cut == SpriteBase3D.ALPHA_CUT_DISCARD, "directional VFX remains visible to PixelView outline pass")
		effect.free()
	var slash: Node3D = VFX.play("crescent_slash", Vector3.ZERO, _world, 1, Vector3.RIGHT)
	var slash_front := slash.global_basis * Vector3(cos(PI / 4), sin(PI / 4), 0)
	_check(slash_front.dot(camera.global_basis.x) > 0.999, "crescent source arc is corrected to face the target")
	camera.rotate_y(0.5)
	slash._process(0.0)
	_check(absf(slash.global_basis.z.dot(camera.global_basis.z)) > 0.999, "directional VFX tracks camera rotation")
	slash.free()
	var radial: Node = VFX.play("arcane_vortex_unique", Vector3.ZERO, _world, 1, Vector3.RIGHT)
	_check(radial.billboard == BaseMaterial3D.BILLBOARD_ENABLED, "radial ground effect does not turn like a projectile")
	_check(PROFILES.attack_for("unknown") == "crescent_slash" and PROFILES.heal_for("unknown") == "heal", "unknown appearance keeps compatible common effects")
	_world.free()
	await process_frame
	_check(get_nodes_in_group("vfx_players_3d").is_empty(), "teardown leaves no VFX orphans")
	print("ADVANCED_VFX_ASSERTIONS=%d/%d" % [_checks - _failures, _checks])
	print("ADVANCED_VFX_RESULT=" + ("PASS" if _failures == 0 else "FAIL"))
	quit(0 if _failures == 0 else 1)
