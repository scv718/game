extends RefCounted

const COOLDOWNS := {"firestorm": 3.0, "lava": 6.0, "squall": 3.0, "mud": 4.0, "geyser": 6.0, "ash": 4.0, "swamp": 5.0, "downpour": 6.0}


static func state(unit: Variant) -> Dictionary:
	if unit is Dictionary:
		if not unit.has("rune_state"):
			unit.rune_state = {}
		return unit.rune_state
	if not unit.has_meta("rune_state"):
		unit.set_meta("rune_state", {})
	return unit.get_meta("rune_state")


static func tick(unit: Variant, dt: float) -> void:
	if not (unit.has("rune_state") if unit is Dictionary else unit.has_meta("rune_state")):
		return
	var s := state(unit)
	for key in s.keys():
		if key.ends_with("_left"):
			s[key] -= dt
			if s[key] <= 0.00001:
				s.erase(key)
				s.erase(key.trim_suffix("_left"))


static func status(s: Dictionary, key: String, strength: float, seconds: float) -> void:
	if float(s.get(key, 0)) > strength:
		return
	s[key] = strength
	s[key + "_left"] = seconds


static func ready(s: Dictionary, id: String, duration: float) -> bool:
	if duration > 0 and s.has(id + "_cd_left"):
		return false
	if duration > 0:
		s[id + "_cd_left"] = duration
	return true


static func action(source: Node, skill := true, moving := false) -> Dictionary:
	if not is_instance_valid(source) or not source.is_inside_tree():
		return {}
	var tower := source.has_method("get_elite")
	var fx: Dictionary = {}
	var owner_id := ""
	if tower:
		var m: MercenaryData = source.get_elite()
		if m == null:
			return {}
		owner_id = m.id
		fx = Runes3D.effects_for(Runes3D.active(source.get_tree(), m))
	elif source.get("rune_fx") is Dictionary:
		fx = source.rune_fx
	if fx.is_empty() or (skill and source.has_meta("squad_rune_source")):
		return {}
	return {"source": weakref(source), "fx": fx, "skill": skill, "moving": moving, "used": false, "owner": owner_id}


static func next_wait(unit: Node, duration: float) -> float:
	var s: Dictionary = unit.get_meta("rune_state", {})
	var reduction := float(s.get("haste", 0))
	s.erase("haste")
	return duration * (1.0 - reduction)


static func owner_of(a: Dictionary) -> Node:
	if a.is_empty():
		return null
	var source: Node = a.source.get_ref()
	if not is_instance_valid(source) or not source.is_inside_tree() or source.is_queued_for_deletion() or source.get("alive") == false:
		return null
	if a.owner != "" and (source.elite_id != a.owner or not source.is_active()):
		return null
	return source


static func direct(a: Dictionary, target: Variant, damage: int, melee_attacker: EnemyActor3D = null, on_hp_loss: Callable = Callable(),
		hit_source: Node3D = null, basic_shooter: EnemyActor3D = null) -> void:
	if not is_instance_valid(target) or not target.is_inside_tree() or target.is_queued_for_deletion() or target.get("alive") == false or damage <= 0:
		return
	var source := owner_of(a)
	if not a.is_empty() and source == null:
		return
	# 직접 타격과 룬의 별도 피해 사이에서만 실제 체력 감소를 알린다.
	var previous_hp := int(target.current_hp) if on_hp_loss.is_valid() else 0
	var attacker := hit_source if hit_source != null else source as Node3D
	if melee_attacker != null and target.has_method("_receive_damage"):
		target._receive_damage(damage, melee_attacker)
	elif basic_shooter != null and target is MercenaryActor3D:
		# 일반 사격이 전달한 출처만 쓴다. 액션 소유자를 사수로 추정하면 특수기까지 연막을 소모한다.
		target._receive_direct(damage, null, basic_shooter)
	elif attacker != null and target.has_method("take_damage_from"):
		target.take_damage_from(damage, attacker)
	else:
		target.take_damage(damage)
	if previous_hp > 0 and is_instance_valid(target) and target.current_hp < previous_hp:
		on_hp_loss.call()
	if source == null or a.used or not is_instance_valid(target) or target.get_meta("rune_missed", false):
		return
	a.used = true
	trigger(source, target, a.get("base_damage", damage), a.fx, a.skill, a.moving)


static func dodge(unit: Variant, fx: Dictionary, roll: float) -> bool:
	var s := state(unit)
	if roll >= minf(0.6, Runes3D.evade_chance(fx) + float(s.get("mist", 0))):
		return false
	for id in ["haze", "tempest"]:
		if fx.has(id) and ready(s, id + "_charge", 6):
			status(s, id, 1.0, 4)
	return true


static func shield(unit: Variant, id: String, fraction: float) -> void:
	var s := state(unit)
	if not ready(s, id, 8):
		return
	var hp: int = unit.max_hp if unit is Dictionary or unit.get("merc_data") == null else unit.merc_data.max_hp
	status(s, id, maxi(1, roundi(hp * fraction)), 3)
	if id == "obsidian":
		s["opportunity"] = true


static func absorb(unit: Variant, amount: int) -> int:
	var s := state(unit)
	for id in ["earth", "obsidian"]:
		var used := mini(amount, int(s.get(id, 0)))
		if used > 0:
			s[id] -= used
			amount -= used
	return amount


static func marked(unit: Variant, damage: int) -> int:
	var s := state(unit)
	if not s.has("mark"):
		return damage
	var bonus := float(s.mark)
	s.erase("mark")
	return roundi(damage * (1.0 + bonus))


static func derived(target: Variant, damage: int, battle: Variant = null, source: Variant = null) -> void:
	if battle != null:
		battle._damage(source, target, maxi(1, roundi(damage * float(target.armor))), " (룬)")
	elif is_instance_valid(target) and target.get("alive") != false and not target.is_queued_for_deletion():
		if target.has_method("take_rune_damage"):
			target.take_rune_damage(damage)
		elif target.has_method("take_damage"):
			target.take_damage(damage)


static func nearby(source: Variant, center: Variant, skip: Variant, radius: float, limit: int, battle: Variant) -> Array:
	if battle != null:
		var units: Array = battle.enemies if source.side == "party" else battle.party
		var result: Array = []
		for offset in [0, -1, 1, -2, 2]:
			var i := int(center) + int(offset)
			if i >= 0 and i < units.size() and units[i].alive and not is_same(units[i], skip):
				result.append(units[i])
		return result.slice(0, limit)
	var group := "mercenaries_3d" if source.is_in_group("enemies_3d") else "enemies_3d"
	return Runes3D._near(source.get_tree(), group, center, radius, skip, limit)


static func slow(unit: Variant, amount: float, seconds: float) -> void:
	var factor := maxf(0.05, 1.0 - amount)
	if unit is Dictionary:
		if unit.get("slow_left", 0.0) <= 0 or unit.slow >= factor:
			unit.slow = factor
			unit.slow_left = seconds
	elif is_instance_valid(unit) and unit.is_inside_tree() and not unit.is_queued_for_deletion():
		RangedSkills3D._slow(unit, factor, seconds)


static func burn(unit: Variant, source: Variant, dps: int, seconds: float) -> void:
	if unit is Dictionary:
		if int(unit.get("burn_dps", 0)) <= dps:
			unit.burn_dps = dps
			unit.burn_left = seconds
			unit.burn_acc = unit.get("burn_acc", 0.0)
			unit.burn_by = source.name
	elif unit.get("alive") != false and not unit.is_queued_for_deletion():
		Runes3D.burn(unit, dps, seconds)


static func shield_skill(source: Node) -> bool:
	if ElementSkills3D.has_unlocked(source.merc_data, "k_aegis"):
		return true
	return source.get_meta("squad_leader", false) and SquadTactics3D.tactic_for(source.merc_data).get("id", "") == "shield"


static func trigger(source: Variant, target: Variant, damage: int, fx: Dictionary, skill := false, moving := false, battle: Variant = null) -> void:
	if fx.is_empty():
		return
	var s := state(source)
	var center: Variant = target.slot if battle != null else target.global_position
	var tower: bool = battle == null and source.has_method("get_elite")
	s["actions"] = int(s.get("actions", 0)) + 1
	for id in fx:
		var power := float(fx[id])
		var scale := damage * power
		var radius := 4.0 if skill else 3.0
		if not ready(s, id, 3.0 if id == "tempest" and skill else COOLDOWNS.get(id, 0.0)):
			continue
		match id:
			"fire":
				burn(target, source, maxi(1, roundi(scale * (0.125 if skill else 0.25))), 3)
			"water":
				slow(target, (0.15 if skill else 0.3) * minf(2, power), 2)
			"wind":
				if skill and not moving:
					status(s, "haste", minf(0.5, 0.1 * power), 4)
					if tower and source._elite_cd > 0:
						source._elite_cd = next_wait(source, source._elite_cd)
					elif "_attack_cd" in source and source._attack_cd > 0:
						source._attack_cd = next_wait(source, source._attack_cd)
			"earth":
				if skill and not tower and source.get("merc_data") != null and not shield_skill(source):
					shield(source, id, 0.04 * power)
			"steam":
				if skill and not tower and ready(s, "mist", 8):
					status(s, "mist", 0.1 * power, 2)
			"sandstorm", "tempest", "ash":
				var ratio := 0.25 if skill else 0.35
				var count := 3 if skill else 999
				if id == "tempest":
					ratio = 0.35 if skill else 0.5
					count = 2
				elif id == "ash":
					ratio = 0.30 if skill else 0.25
					count = 3 if skill else 2
				var foes := nearby(source, center, target, 5.0 if id == "tempest" else (radius if id == "ash" else 3.0), count, battle)
				for e in foes:
					if id == "ash":
						status(state(e), "weaken", 0.15 * power, 2)
					elif id == "sandstorm" or s.has("tempest"):
						slow(e, 0.2 * power, 1.5 if id == "sandstorm" else 2.0)
					if id == "tempest" and battle == null:
						RangedSkills3D.shot(center + Vector3.UP, e.global_position + Vector3.UP, source.get_parent(), Runes3D.color_of(id))
					derived(e, maxi(1, roundi(scale * ratio)), battle, source)
				if id == "tempest" and not foes.is_empty():
					s.erase("tempest")
			"firestorm", "haze":
				if id == "haze" and not s.erase("haze"):
					continue
				for e in [target] + nearby(source, center, target, radius, 2 if skill and id == "firestorm" else 1, battle):
					burn(e, source, maxi(1, roundi(scale * (0.15 if id == "haze" else 0.125))), 2)
			"mud", "swamp", "squall":
				var n := (1 if skill else 0) if id == "mud" else 2
				for e in [target] + nearby(source, center, target, 3.0 if id == "mud" else radius, n, battle):
					if id == "squall":
						slow(e, (0.3 if skill else 0.25) * power, 2)
						if skill:
							status(state(e), "chill", 0.1 * power, 2)
					else:
						var seconds := 3 if skill or id == "mud" else 2
						slow(e, (0.2 if id == "mud" else 0.3) * power, seconds)
						status(state(e), "mark", (0.15 if id == "mud" else 0.1) * power, seconds)
			"obsidian":
				if s.get("obsidian", 0) > 0 and s.erase("opportunity"):
					derived(target, maxi(1, roundi(scale * 0.25)), battle, source)
			"lava", "geyser", "downpour":
				var zone := {"id": id, "center": center, "power": power, "scale": scale, "skill": skill, "radius": 3.0 if skill or id == "downpour" else 2.5, "index": 0, "wait": 1.0}
				if battle != null:
					zone.source = source
					battle.rune_zones.append(zone)
				else:
					zone.primary = target.get_instance_id()
					var a := action(source, false)
					if a.is_empty():
						a = {"source": weakref(source), "owner": ""}
					var tween: Tween = source.create_tween()
					for i in 3:
						tween.tween_interval(1.0)
						tween.tween_callback(pulse.bind(a, zone))


static func pulse(a: Dictionary, zone: Dictionary, battle: Variant = null) -> void:
	var source: Variant = zone.source if battle != null else owner_of(a)
	if source == null or (battle != null and not source.alive):
		return
	zone.index += 1
	if battle == null:
		VfxPlayer3D.play("hit_spark", zone.center + Vector3.UP * 0.2, source.get_parent())
	var extra := 2
	for e in nearby(source, zone.center, null, zone.radius, 3, battle):
		if zone.id != "lava":
			slow(e, (0.2 if zone.id == "geyser" else 0.25) * zone.power, 1.05)
		if zone.skill and zone.index == 1:
			if zone.id == "geyser":
				status(state(e), "chill", 0.15 * zone.power, 2)
			elif zone.id == "downpour" and extra > 0 and e.get_instance_id() != zone.primary:
				derived(e, maxi(1, roundi(zone.scale * 0.20)), battle, source)
				extra -= 1
		derived(e, maxi(1, roundi(zone.scale * (0.12 if zone.id == "lava" else 0.10))), battle, source)
