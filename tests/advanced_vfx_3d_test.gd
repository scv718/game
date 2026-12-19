extends SceneTree

const VFX = preload("res://scripts/vfx_player_3d.gd")
const FX = preload("res://scripts/vfx/skill_playback.gd")
const PROFILES = preload("res://scripts/mercenary_vfx_profiles_3d.gd")
const REQUIRED_EFFECT_GROUPS := {
	"advanced set": ["arcane_bolt_rare", "arcane_vortex_unique", "astral_collapse_legendary", "fire_lance_rare",
		"chain_lightning_rare", "holy_mend_rare", "frost_lance_rare", "thunder_field_unique", "shadow_strike_rare",
		"meteor_impact_unique", "frost_prison_unique", "crimson_cleave_unique", "absolute_zero_legendary",
		"aegis_barrier_unique", "thunder_judgment_legendary", "solar_sanctuary_legendary", "meteor_shower_legendary", "void_rift_legendary"],
	"Selena": ["void_collapse", "void_compress", "void_prison", "void_cut", "void_veil"],
	"Valter": ["knight_aegis", "knight_counter", "knight_smash", "knight_oath", "knight_undying", "knight_undying_burst"],
	"Kardin": ["kardin_wave", "kardin_execute", "kardin_afterimage", "kardin_behead", "kardin_instinct"],
	"wind": ["bolt_wind", "fx_wind_hit", "wind_gust", "fx_wind_swirl", "aoe_tornado"],
	"earth": ["bolt_earth", "fx_rock_impact", "fx_rock_hit"],
}
const SHARED_ATTACK_LOOKS := ["m1_bastard", "m2_veteran", "m3_knight", "f2_wanderer", "w2_spark_girl",
	"s2_tempest_witch", "f1_tsundere", "m1_lighter", "navy_musketeer", "moon_selene", "immortal_knight", "kardin_blade"]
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
	for effect in get_nodes_in_group("vfx_players_3d") + get_nodes_in_group("skill_vfx_3d"):
		effect.queue_free()
	await process_frame


func _merc(look: String, merc_class := MercenaryData.MercClass.SWORDSMAN) -> MercenaryActor3D:
	var merc: MercenaryActor3D = load("res://scenes/mercenary_3d.tscn").instantiate()
	merc.merc_data = MercenaryData.new("profile_" + look, look, merc_class)
	merc.model_look = look
	_world.add_child(merc)
	merc.set_physics_process(false)
	return merc


func _target() -> EnemyActor3D:
	var enemy: EnemyActor3D = load("res://scenes/enemy_3d.tscn").instantiate()
	enemy.position = Vector3.RIGHT * 2.0
	enemy.max_hp = 1000
	_world.add_child(enemy)
	enemy.set_physics_process(false)
	return enemy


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
	for group in REQUIRED_EFFECT_GROUPS:
		var missing: Array = REQUIRED_EFFECT_GROUPS[group].filter(func(id): return not VFX.ADVANCED_EFFECTS.has(id))
		_check(missing.is_empty(), "%s effects are registered (missing: %s)" % [group, missing])
	for id in VFX.ADVANCED_EFFECTS:
		var effect: Node = VFX.play(id, Vector3(2, 0, 0), _world)
		if effect == null:
			_check(false, "real advanced PNG and metadata load: " + id)
			continue
		effect.set_process(false)
		var base: String = VFX.ADVANCED_EFFECTS[id].base
		var metadata: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(base + ".json"))
		var frames: Array = metadata.frames
		_check(effect.texture != null and frames.size() > 1 and effect._frames.size() == frames.size() and effect._durations.size() == frames.size(), "real PNG loads every authored animation frame: " + id)
		var duration := 0.0
		for frame in frames:
			duration += float(frame.duration) / 1000.0
		var first_duration := float(frames[0].duration) / 1000.0
		effect._process(first_duration + 0.001)
		_check(effect._frame_index == 1 and not effect.is_queued_for_deletion(), "animation advances after its first authored frame: " + id)
		effect._process(duration - first_duration)
		await process_frame
		_check(not is_instance_valid(effect), "one-shot lifetime is bounded even for loop-capable art: " + id)
	for look in MercSprite3D.LOOKS:
		var id := PROFILES.attack_for(look)
		if look in SHARED_ATTACK_LOOKS:
			_check(id == "crescent_slash", "shared basic attack uses the common slash: " + look)
		else:
			_check(PROFILES.ATTACKS.has(look) and (VFX.EFFECTS.has(id) or VFX.ADVANCED_EFFECTS.has(id)), "custom basic attack resolves to a registered profile: " + look)
		var merc := _merc(look)
		var enemy := _target()
		merc._target = enemy
		merc._attack_cd = 0.0
		var hp := enemy.current_hp
		var damage := merc._get_attack_damage()
		merc._tick_attack(0.016)
		if merc._model3d and merc._model3d.has_strikes():
			_check(merc._model3d.time_to_release() > 0.0 and enemy.current_hp == hp, "no early hit during the windup: " + look)
			merc._model3d.update(0.0, merc._model3d.release_time)
			merc._tick_attack(0.016)
		var effects := _effects(id)
		if MercModel3D.has_look(look):
			var mark := _world.get_node_or_null("BladeMark") as MeshInstance3D
			_check(effects.is_empty() and mark != null and mark.mesh != null, "3D hit replaces legacy art: " + look)
			_check(mark != null and mark.global_position.is_equal_approx(FX.Contact.body(enemy)), "3D mark at torso: " + look)
			var model := merc._model3d
			_check(model != null and model._player.current_animation == model.current_motion and model.has_node("BladeTrail"), "live weapon motion drives the 3D ribbon: " + look)
		else:
			_check(effects.size() == 1, "real attack spawns its own profile: " + look)
			_check(effects.any(func(effect): return effect.global_position.is_equal_approx(enemy.global_position + Vector3.UP * PROFILES.impact_height(id))), "ground/body placement follows the effect anchor: " + look)
			_check(merc._sprite != null and merc._sprite.animation == &"attack_east", "profile leaves target-facing character animation intact: " + look)
		_check(enemy.current_hp == hp - damage and is_equal_approx(merc._attack_cd, merc._get_attack_interval()), "visual tier does not change damage or cooldown: " + look)
		merc.free()
		enemy.free()
		await _clear_effects()
	var selena := _merc("moon_selene", MercenaryData.MercClass.MAGE)
	selena.merc_data.set_meta("grade", "legendary")
	MercSprite3D.assign_look(selena.merc_data.id, "moon_selene")
	var target := _target()
	selena._target = target
	selena._attack_cd = 0.0
	var hp_before := target.current_hp
	var damage := selena._get_attack_damage()
	selena._tick_attack(0.016)
	if selena._model3d and selena._model3d.has_strikes():
		_check(not _world.has_node("SkillFlight") and target.current_hp == hp_before, "Selena's shot waits for the staff release")
		selena._model3d.update(0.0, selena._model3d.release_time)
		selena._tick_attack(0.016)
	_check(target.current_hp == hp_before, "Selena's basic attack waits for the normal magic projectile")
	await create_timer(0.3).timeout
	_check(_effects("void_cut").is_empty() and _effects("crescent_slash").is_empty() and _world.has_node("SkillImpact"),
		"Selena hits with her elemental impact, without the old slash or void cut")
	_check(target.current_hp == hp_before - damage, "Selena's basic attack deals normal unmodified damage")
	selena.free()
	target.free()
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
	var audio := root.get_node("AudioManager")
	var deadline := Time.get_ticks_msec() + 1500
	while audio.sfx_voice_count() > 0 and Time.get_ticks_msec() < deadline:
		await process_frame
	audio.stop_one_shots()
	await create_timer(0.15).timeout
	_check(get_nodes_in_group("vfx_players_3d").is_empty() and get_nodes_in_group("skill_vfx_3d").is_empty(), "teardown leaves no VFX orphans")
	print("ADVANCED_VFX_ASSERTIONS=%d/%d" % [_checks - _failures, _checks])
	print("ADVANCED_VFX_RESULT=" + ("PASS" if _failures == 0 else "FAIL"))
	quit(0 if _failures == 0 else 1)
