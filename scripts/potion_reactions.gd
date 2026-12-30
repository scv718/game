extends RefCounted
## 개인 슬롯과 휴대품은 서로 다른 원장이다. 판정이 끝난 다음에만 각 원장에 소비를 요청한다.
const Meal = preload("res://scripts/meal_benefits.gd")
const CURES := {
	"ice": "thaw_potion", "burn": "quench_potion", "poison": "antidote_potion",
	"bleed": "hemostatic_potion", "slow": "unsnare_potion", "blind": "clarity_potion",
	"silence": "voice_potion", "heal_block": "restoration_potion"
}


static func drink(u: Variant, id: String, battle: Variant = null, before := false) -> bool:
	if u == null or not u.alive:
		return false
	if u is Node:
		return u.has_method("drink_event") and u.drink_event(id, before)
	if u.get("side") != "party" or battle == null or u.get("drank", false) or int(u.hp) <= 0:
		return false
	if not before and incapacitated(u):
		return false
	if not u.potions.has(id) or not PotionData.can_equip(id, u.get("spellcaster", false)):
		return false
	u.potions.erase(id)
	u.drank = true
	battle.potions_used += 1
	battle._log("%s · %s 사용" % [u.name, PotionData.get_definition(id).display_name], "potion")
	return true


static func incapacitated(u: Variant) -> bool:
	var s := Runes3D.Combat.state(u)
	return (s.has("stun") or s.has("petrified") or s.has("ice") or s.has("clay")
			or s.has("lift") or s.has("down") or (u is Node and ElementSkills3D.is_stunned(u)))


static func clear(s: Dictionary, key: String) -> void:
	s.erase(key)
	s.erase(key + "_left")


static func remedy(u: Variant, kind: String, battle: Variant = null) -> bool:
	if not CURES.has(kind) or not drink(u, CURES[kind], battle, kind == "ice"):
		return false
	var s := Runes3D.Combat.state(u)
	clear(s, kind)
	if kind == "poison":
		for key in s.keys():
			if str(key).begins_with("poison:"):
				s.erase(key)
	if u is Dictionary:
		if kind == "burn":
			u.merge({"burn_left":0.0, "burn_dps":0, "burn_acc":0.0}, true)
		elif kind == "slow":
			u.slow_left = 0.0
			u.slow = 1.0
	else:
		if kind == "burn":
			var node = u.get_node_or_null("RuneBurn")
			if node != null:
				node.left = 0.0
				node.per_second = 0
		elif kind == "slow" and u.has_meta("monster_residue_slow"):
			u.remove_meta("monster_residue_slow")
	return true


## 태그는 부여한 효과에서 전달한다. 적 이름과 속성만으로 상태를 추정하지 않는다.
static func inflict(u: Variant, kind: String, seconds: float, strength := 1.0, battle: Variant = null) -> float:
	if not u.alive or seconds <= 0.0 or strength <= 0.0:
		return 0.0
	var s := Runes3D.Combat.state(u)
	if kind in ["fear", "petrified"] and not s.has(kind):
		if drink(u, "composure_potion" if kind == "fear" else "petrification_relief_potion", battle, true):
			seconds *= 0.5
	Runes3D.Combat.status(s, kind, strength, seconds)
	if remedy(u, kind, battle):
		return 0.0
	return seconds


static func retry(u: Variant, battle: Variant = null) -> void:
	var s := Runes3D.Combat.state(u)
	if incapacitated(u):
		return
	for key in CURES:
		if s.has(key) and remedy(u, key, battle):
			return
	if u is Dictionary:
		if u.get("burn_left", 0.0) > 0.0:
			remedy(u, "burn", battle)
		if u.get("slow_left", 0.0) > 0.0:
			remedy(u, "slow", battle)
	else:
		if u.has_meta("monster_residue_slow"):
			remedy(u, "slow")
		var burn = u.get_node_or_null("RuneBurn")
		if burn != null and burn.left > 0:
			remedy(u, "burn")


static func engage(u: Variant, battle: Variant = null) -> void:
	var original := 1.0
	var meal: Dictionary
	if u is Dictionary:
		original = float(u.get("fatigue", 1.0))
		meal = u.get("meal_effects", {})
	elif u.has_method("drink_event") and u.merc_data:
		if not u.expedition_potion_use.is_valid() and drink(u, "iron_skin_tonic", null, true):
			Runes3D.Combat.status(Runes3D.Combat.state(u), "brew_iron", 1, 20.0)
			return
		original = float(u.merc_data.get_meta("night_fatigue", 1.0))
		meal = u.meal_effects
	else:
		return
	if original < 1.0 and float(meal.get("fatigue", 0.0)) < 0.5 and drink(u, "vigor_tonic", battle, true):
		Runes3D.Combat.status(Runes3D.Combat.state(u), "brew_vigor", 1, 12.0)


static func outgoing(u: Variant, foe: Variant, damage: int, spell: bool, battle: Variant = null) -> int:
	if damage <= 0:
		return damage
	var s := Runes3D.Combat.state(foe)
	if spell:
		# 직접 피해에는 공격 보급이 이미 반영되어 있으므로 차액만 더한다.
		var meal: Dictionary = u.get("meal_effects", {}) if u is Dictionary else u.meal_effects
		var prior := float(u.get("potion_attack", 0.0)) if u is Dictionary else maxf(u.potion_attack_multiplier, maxf(u.meal_attack_multiplier, u.expedition_attack_multiplier)) - 1.0
		var applied := Meal.attack_multiplier(meal, false, prior)
		var boosted := roundi(damage * Meal.attack_multiplier(meal, false, prior, 0.25) / applied)
		if boosted > damage and drink(u, "focus_draught", battle, true):
			damage = boosted
	if s.has("hunter") and (u is Dictionary or u is MercenaryActor3D):
		damage = roundi(damage * 1.1)
		s.hunter -= 1
		if s.hunter <= 0:
			clear(s, "hunter")
	return damage


static func landed(u: Variant, foe: Variant, basic: bool, battle: Variant = null) -> void:
	if u is Node and (not u.has_method("drink_event") or not u.merc_data):
		return
	engage(u, battle)
	var ranged: bool = u.get("ranged", false) if u is Dictionary else u.merc_data.is_ranged()
	var s := Runes3D.Combat.state(u)
	if u is Node and not u.expedition_potion_use.is_valid() and drink(u, "strength_draught", null, true):
		Runes3D.Combat.status(s, "brew_strength", 1, 8.0)
	if basic and not ranged and drink(u, "frenzy_draught", battle, true):
		Runes3D.Combat.status(s, "brew_frenzy", 1, 6.0)
	var elite: bool = foe.get("elite", false) if foe is Dictionary else foe.get_meta("tier", "") == "elite"
	if elite and foe.alive and not Runes3D.Combat.state(foe).has("hunter") and drink(u, "hunters_essence", battle, true):
		Runes3D.Combat.status(Runes3D.Combat.state(foe), "hunter", 3, 10.0)


static func displace(u: Variant, distance: float, battle: Variant = null) -> float:
	if not is_zero_approx(distance) and drink(u, "sandroot_tonic", battle):
		return distance * 0.5
	return distance


static func incoming(u: Variant, amount: int, tags: Dictionary, battle: Variant = null) -> int:
	if amount <= 0:
		return amount
	var s := Runes3D.Combat.state(u)
	var before_reduction := amount
	var direct: bool = tags.get("direct", true)
	if direct:
		engage(u, battle)
	var meal: Dictionary = u.get("meal_effects", {}) if u is Dictionary else u.meal_effects
	var base: float = float(u.get("potion_guard", 0.0)) if u is Dictionary else 1.0 - u.potion_damage_taken_multiplier
	if u is Node and 1.0 - u.meal_damage_taken_multiplier > float(meal.get("guard", 0.0)):
		meal = {"guard": 1.0 - u.meal_damage_taken_multiplier}
	var saved := amount * maxf(base, 0.2 if s.has("brew_iron") else 0.0)
	var winner := ""
	if direct and amount > 1:
		# 활성 효과를 먼저 비교한다. 더 큰 감산이 없으면 새 병이나 횟수를 쓰지 않는다.
		var bronze := amount * 0.3 if tags.get("projectile", false) else 0.0
		var stone := float(mini(2, amount - 1)) if amount <= 12 else 0.0
		if bronze > saved and s.has("brew_bronze"):
			saved = bronze
			winner = "brew_bronze"
		if stone > saved and s.has("brew_stone"):
			saved = stone
			winner = "brew_stone"
		var floor_saved := maxf(saved, amount * float(meal.get("guard", 0.0)))
		var can_drink: bool = (not u.get("drank", false) and not u.potions.is_empty()) if u is Dictionary else (
				not u._potion_consumed if u.expedition_potion_use.is_valid() else u.merc_data != null and u.merc_data.has_potion_slot())
		var candidates: Array = []
		if can_drink and stone > floor_saved:
			candidates.append([stone, "stonehide_tonic", "brew_stone", 6])
		if can_drink and tags.get("spell", false) and amount * 0.4 > floor_saved:
			candidates.append([amount * 0.4, "blackglass_tonic", "", 0])
		if can_drink and tags.get("area", false) and amount * 0.3 > floor_saved:
			candidates.append([amount * 0.3, "mistleaf_tonic", "", 0])
		if can_drink and bronze > floor_saved:
			candidates.append([bronze, "bronze_sap_tonic", "brew_bronze", 3])
		if candidates.size() > 1:
			candidates.sort_custom(func(a, b): return a[0] > b[0])
		for candidate in candidates:
			if drink(u, candidate[1], battle):
				saved = candidate[0]
				winner = candidate[2]
				if winner != "":
					Runes3D.Combat.status(s, winner, candidate[3], 15.0)
				break
	var result := Meal.reduction(amount, meal, saved)
	if result.potion_won and winner != "":
		s[winner] -= 1
		if s[winner] <= 0:
			clear(s, winner)
	saved = result.saved
	amount = maxi(1, roundi((amount - saved) * (1.2 if s.has("brew_frenzy") else 1.0)))
	var tactic := int(u.tactic_shield) if u is Node else 0
	if direct and before_reduction >= 20 and maxi(tactic, maxi(int(s.get("shell", 0)), int(s.get("glass", 0)))) < 20 and drink(u, "ward_tonic", battle):
		if u is Node:
			u.tactic_shield = 0
		clear(s, "glass")
		Runes3D.Combat.status(s, "shell", 20, 6.0)
	return amount
