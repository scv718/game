extends RefCounted

const PREFIX := "meal_combo_"
const INGREDIENTS := {
	"apple": {"name": "사과", "nutrition": 1, "effect": "fatigue", "value": 0.20},
	"carrot": {"name": "당근", "nutrition": 1, "effect": "ranged", "value": 0.05},
	"crop": {"name": "밀", "nutrition": 1, "effect": "guard", "value": 0.04},
	"herb": {"name": "약초", "nutrition": 0, "effect": "guard", "value": 0.03},
	"meat": {"name": "고기", "nutrition": 2, "effect": "attack", "value": 0.05},
	"mooncap": {"name": "달빛버섯", "nutrition": 0, "effect": "spell", "value": 0.06},
}
const LEGACY := {
	"meal_cooked_meat": "meal_combo_meat_meat",
	"meal_hearty_stew": "meal_combo_crop_meat",
	"meal_carrot_soup": "meal_combo_carrot_herb",
	"meal_apple_pie": "meal_combo_apple_crop",
	"meal_mooncap_stew": "meal_combo_carrot_mooncap",
}
const NAMES := {
	"meal_combo_meat_meat": "구운 고기",
	"meal_combo_crop_meat": "든든한 스튜",
	"meal_combo_carrot_herb": "당근 수프",
	"meal_combo_apple_crop": "사과 파이",
	"meal_combo_carrot_mooncap": "달빛버섯 스튜",
	"meal_combo_carrot_crop": "당근죽",
	"meal_combo_apple_meat": "사과 고기구이",
}
const EFFECT_LABELS := {
	"attack": "직접 공격 피해 +%d%%",
	"ranged": "물리 원거리 피해 +%d%%",
	"guard": "받는 피해 −%d%%",
	"fatigue": "피로 손실 %d%% 복구",
	"spell": "공격 주문 재사용 −%d%%",
}


static func combo(first: String, second: String) -> String:
	if not INGREDIENTS.has(first) or not INGREDIENTS.has(second):
		return ""
	var ids := [first, second]
	ids.sort()
	return PREFIX + "_".join(ids)


static func combo_ids() -> Array[String]:
	var out: Array[String] = []
	var ids := INGREDIENTS.keys()
	for first in ids.size():
		for second in range(first, ids.size()):
			out.append(combo(ids[first], ids[second]))
	return out


static func pair(id: String) -> PackedStringArray:
	if not id.begins_with(PREFIX):
		return PackedStringArray()
	var ids := id.trim_prefix(PREFIX).split("_")
	if ids.size() != 2 or combo(ids[0], ids[1]) != id:
		return PackedStringArray()
	return ids


static func is_meal(id: String) -> bool:
	return LEGACY.has(id) or (id.begins_with(PREFIX) and not pair(id).is_empty())


static func meal_name(id: String) -> String:
	var key: String = LEGACY.get(id, id)
	if NAMES.has(key):
		return NAMES[key]
	var ids := pair(key)
	if ids.is_empty():
		return id
	return "%s·%s 한 그릇" % [INGREDIENTS[ids[0]].name, INGREDIENTS[ids[1]].name]


static func legacy_icon(id: String) -> String:
	for old_id in LEGACY:
		if LEGACY[old_id] == id:
			return old_id
	return ""


static func cost(id: String, bowls: int) -> Dictionary:
	var inputs := {}
	for ingredient in pair(id):
		inputs[ingredient] = int(inputs.get(ingredient, 0)) + bowls
	return inputs


static func nutrition(id: String) -> int:
	var ids := pair(id)
	if ids.is_empty():
		return 0
	return 3 + int(INGREDIENTS[ids[0]].nutrition) + int(INGREDIENTS[ids[1]].nutrition)


static func effects(id: String) -> Dictionary:
	var result := {}
	for ingredient in pair(LEGACY.get(id, id)):
		var item: Dictionary = INGREDIENTS[ingredient]
		result[item.effect] = maxf(float(result.get(item.effect, 0.0)), float(item.value))
	return result


static func describe(id: String) -> String:
	var result := effects(id)
	var text: PackedStringArray = []
	for key in result:
		text.append(EFFECT_LABELS[key] % roundi(100.0 * float(result[key])))
	return " · ".join(text)
