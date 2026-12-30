extends RefCounted

## Inputs are fractional values. A deferred or inactive effect supplies zero.
static func attack_multiplier(meal: Dictionary, physical_ranged: bool, potion_bonus: float,
		spell_bonus := 0.0) -> float:
	var meal_bonus := float(meal.get("attack", 0.0))
	if physical_ranged:
		meal_bonus = maxf(meal_bonus, float(meal.get("ranged", 0.0)))
	return 1.0 + maxf(meal_bonus, maxf(potion_bonus, spell_bonus))


## A consumable reduction only wins when it saves more damage than the meal.
## The caller owns charges, hit eligibility, shields and independent penalties.
static func reduction(raw: float, meal: Dictionary, potion_reduction: float) -> Dictionary:
	var meal_saved := raw * float(meal.get("guard", 0.0))
	var potion_saved := clampf(potion_reduction, 0.0, raw)
	return {"saved": maxf(meal_saved, potion_saved), "potion_won": potion_saved > meal_saved}


static func fatigue_multiplier(original: float, meal: Dictionary, potion_restore := 0.0) -> float:
	var restored := maxf(float(meal.get("fatigue", 0.0)), potion_restore)
	return original + (1.0 - original) * clampf(restored, 0.0, 1.0)


static func spell_cooldown(seconds: float, meal: Dictionary) -> float:
	return seconds * (1.0 - float(meal.get("spell", 0.0)))
