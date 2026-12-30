extends RefCounted
class_name PotionData

## 저장 중인 효과·발동 번호는 유지한다. 조건부 물약은 전투 사건에서만 차감한다.
enum EffectType { NONE, HEAL, ATTACK_BUFF, ARMOR_BUFF, REACTIVE, TRAVEL }
enum TriggerType { NONE, HP_BELOW_RATIO, BATTLE_START, EVENT, DEPARTURE }

const EFFECT_NAMES := {
	EffectType.REACTIVE: "REACTIVE", EffectType.TRAVEL: "TRAVEL",
	EffectType.NONE: "NONE",
	EffectType.HEAL: "HEAL",
	EffectType.ATTACK_BUFF: "ATTACK_BUFF",
	EffectType.ARMOR_BUFF: "ARMOR_BUFF",
}

const TRIGGER_NAMES := {
	TriggerType.EVENT: "EVENT", TriggerType.DEPARTURE: "DEPARTURE",
	TriggerType.NONE: "NONE",
	TriggerType.HP_BELOW_RATIO: "HP_BELOW_RATIO",
	TriggerType.BATTLE_START: "BATTLE_START",
}

const TRAVEL := "shadeleaf_draught"
const MARKET_HERBS := ["herb_frost_mugwort", "herb_ash_aloe", "herb_water_mugwort", "herb_honeywort"]
const HERBS := {"herb_frost_mugwort": "서리쑥", "herb_ash_aloe": "잿빛알로에", "herb_water_mugwort": "물쑥", "herb_honeywort": "꿀풀", "herb_sandroot": "모래뿌리", "herb_windroot": "바람뿌리", "herb_red_nettle": "붉은쐐기풀", "herb_stonemoss": "돌이끼", "herb_juniper_shoot": "향나무순", "herb_shadeleaf": "그늘잎", "herb_mooneye_flower": "달눈꽃", "herb_mistleaf": "물안개잎", "herb_silver_bellflower": "은방울꽃", "herb_snowlight_flower": "설광꽃", "herb_lilyroot": "백합뿌리", "herb_crystalgrass": "수정초", "herb_golden_thistle": "황금엉겅퀴"}
const DEFINITIONS := {
	"healing_potion": {
		"id": "healing_potion", "display_name": "치유 포션", "category": "회복",
		"description": "생존·HP 30% 이하이고 실회복 가능할 때 즉시 HP +30",
		"ingredients": {"herb": 2}, "alternate": {},
		"effect_type": EffectType.HEAL, "effect_amount": 30,
		"trigger_type": TriggerType.HP_BELOW_RATIO, "trigger_value": 0.3,
		"max_stack": 3, "guild_level": 1,
	},
	"greater_healing_potion": {
		"id": "greater_healing_potion", "display_name": "상급 치유 포션", "category": "회복",
		"description": "생존·HP 30% 이하이고 실회복 가능할 때 즉시 HP +50",
		"ingredients": {"herb": 2, "arcane_dust": 1, "ghost_essence": 1}, "alternate": {},
		"effect_type": EffectType.HEAL, "effect_amount": 50,
		"trigger_type": TriggerType.HP_BELOW_RATIO, "trigger_value": 0.3,
		"max_stack": 3, "guild_level": 2,
	},
	"thaw_potion": {
		"id": "thaw_potion", "display_name": "해빙 물약", "category": "해제",
		"description": "첫 서리 경직 해제, 살아 있으면 서리 경직 중 복용 허용",
		"ingredients": {"herb": 2, "herb_frost_mugwort": 1}, "alternate": {"herb": 2, "wood": 2},
		"effect_type": EffectType.REACTIVE, "effect_amount": 0,
		"trigger_type": TriggerType.EVENT, "trigger_value": 0.0,
		"max_stack": 3, "guild_level": 1,
	},
	"quench_potion": {
		"id": "quench_potion", "display_name": "진화 물약", "category": "해제",
		"description": "첫 유효 화상 적용 직후 남은 화상 피해 제거",
		"ingredients": {"herb": 2, "herb_ash_aloe": 1}, "alternate": {"herb": 2, "stone": 1},
		"effect_type": EffectType.REACTIVE, "effect_amount": 0,
		"trigger_type": TriggerType.EVENT, "trigger_value": 0.0,
		"max_stack": 3, "guild_level": 1,
	},
	"antidote_potion": {
		"id": "antidote_potion", "display_name": "해독 물약", "category": "해제",
		"description": "첫 유효 중독 전부 제거",
		"ingredients": {"herb": 2, "herb_water_mugwort": 2}, "alternate": {"herb": 2, "wood": 1, "stone": 1},
		"effect_type": EffectType.REACTIVE, "effect_amount": 0,
		"trigger_type": TriggerType.EVENT, "trigger_value": 0.0,
		"max_stack": 3, "guild_level": 1,
	},
	"hemostatic_potion": {
		"id": "hemostatic_potion", "display_name": "지혈 물약", "category": "해제",
		"description": "첫 진행 중 출혈 종료",
		"ingredients": {"herb": 2, "herb_honeywort": 1}, "alternate": {"herb": 2, "wood": 1},
		"effect_type": EffectType.REACTIVE, "effect_amount": 0,
		"trigger_type": TriggerType.EVENT, "trigger_value": 0.0,
		"max_stack": 3, "guild_level": 1,
	},
	"unsnare_potion": {
		"id": "unsnare_potion", "display_name": "둔화 해제 물약", "category": "해제",
		"description": "첫 적대적 이동 둔화 종료",
		"ingredients": {"herb": 1, "herb_water_mugwort": 1}, "alternate": {"herb": 2, "stone": 1},
		"effect_type": EffectType.REACTIVE, "effect_amount": 0,
		"trigger_type": TriggerType.EVENT, "trigger_value": 0.0,
		"max_stack": 3, "guild_level": 1,
	},
	"composure_potion": {
		"id": "composure_potion", "display_name": "공포 완화 물약", "category": "해제",
		"description": "첫 공포 부여 지속의 50%만 적용",
		"ingredients": {"herb": 2, "herb_juniper_shoot": 1}, "alternate": {"herb": 2, "herb_honeywort": 1},
		"effect_type": EffectType.REACTIVE, "effect_amount": 0,
		"trigger_type": TriggerType.EVENT, "trigger_value": 0.0,
		"max_stack": 3, "guild_level": 2,
	},
	"clarity_potion": {
		"id": "clarity_potion", "display_name": "실명 해제 물약", "category": "해제",
		"description": "첫 적대적 실명으로 인한 명중 저하 제거",
		"ingredients": {"herb": 2, "herb_snowlight_flower": 1}, "alternate": {},
		"effect_type": EffectType.REACTIVE, "effect_amount": 0,
		"trigger_type": TriggerType.EVENT, "trigger_value": 0.0,
		"max_stack": 3, "guild_level": 2,
	},
	"petrification_relief_potion": {
		"id": "petrification_relief_potion", "display_name": "석화 완화 물약", "category": "해제",
		"description": "첫 석화 부여 지속의 50%만 적용",
		"ingredients": {"herb": 2, "herb_crystalgrass": 1}, "alternate": {"herb": 2, "herb_stonemoss": 1, "stone": 1},
		"effect_type": EffectType.REACTIVE, "effect_amount": 0,
		"trigger_type": TriggerType.EVENT, "trigger_value": 0.0,
		"max_stack": 3, "guild_level": 2,
	},
	"voice_potion": {
		"id": "voice_potion", "display_name": "침묵 해제 물약", "category": "해제",
		"description": "첫 주문 봉쇄 즉시 해제",
		"ingredients": {"herb": 2, "herb_silver_bellflower": 1}, "alternate": {},
		"effect_type": EffectType.REACTIVE, "effect_amount": 0,
		"trigger_type": TriggerType.EVENT, "trigger_value": 0.0,
		"max_stack": 3, "guild_level": 2,
	},
	"restoration_potion": {
		"id": "restoration_potion", "display_name": "회복 저해 해제 물약", "category": "해제",
		"description": "첫 회복 저해/회복 금지 제거",
		"ingredients": {"herb": 2, "herb_lilyroot": 1}, "alternate": {"herb": 2, "herb_silver_bellflower": 1},
		"effect_type": EffectType.REACTIVE, "effect_amount": 0,
		"trigger_type": TriggerType.EVENT, "trigger_value": 0.0,
		"max_stack": 3, "guild_level": 2,
	},
	"strength_draught": {
		"id": "strength_draught", "display_name": "힘의 물약", "category": "강화",
		"description": "전투 시작부터 해당 전투",
		"ingredients": {"herb": 3, "mooncap": 1}, "alternate": {"herb": 2, "herb_windroot": 1},
		"effect_type": EffectType.ATTACK_BUFF, "effect_amount": 20,
		"trigger_type": TriggerType.BATTLE_START, "trigger_value": 0.0,
		"max_stack": 3, "guild_level": 2,
	},
	"frenzy_draught": {
		"id": "frenzy_draught", "display_name": "광폭 물약", "category": "강화",
		"description": "첫 유효 근접 기본공격 적중 후 6초 공격속도 +30%·받는 피해 +20%",
		"ingredients": {"herb": 2, "herb_red_nettle": 2, "arcane_dust": 1}, "alternate": {},
		"effect_type": EffectType.REACTIVE, "effect_amount": 0,
		"trigger_type": TriggerType.EVENT, "trigger_value": 0.0,
		"max_stack": 3, "guild_level": 3,
	},
	"focus_draught": {
		"id": "focus_draught", "display_name": "집중 물약", "category": "강화",
		"description": "다음 유효 공격 주문 1회 위력 +25%",
		"ingredients": {"herb": 2, "herb_mooneye_flower": 1}, "alternate": {},
		"effect_type": EffectType.REACTIVE, "effect_amount": 0,
		"trigger_type": TriggerType.EVENT, "trigger_value": 0.0,
		"max_stack": 3, "guild_level": 2,
	},
	"hunters_essence": {
		"id": "hunters_essence", "display_name": "사냥꾼의 정수", "category": "강화",
		"description": "첫 정예 적중 후 10초간 표식, 뒤이은 아군 직접 적중 최대 3회 피해 +10%",
		"ingredients": {"herb": 2, "herb_mooneye_flower": 1, "herb_red_nettle": 1, "arcane_dust": 1}, "alternate": {},
		"effect_type": EffectType.REACTIVE, "effect_amount": 0,
		"trigger_type": TriggerType.EVENT, "trigger_value": 0.0,
		"max_stack": 3, "guild_level": 3,
	},
	"iron_skin_tonic": {
		"id": "iron_skin_tonic", "display_name": "철갑 물약", "category": "강화",
		"description": "원정 전투 시작부터 해당 전투 받는 피해 -20%. 밤 첫 교전부터 20초 -20%",
		"ingredients": {"herb": 3, "stone": 2, "arcane_dust": 1}, "alternate": {"herb": 2, "stone": 2, "herb_mistleaf": 1},
		"effect_type": EffectType.ARMOR_BUFF, "effect_amount": 20,
		"trigger_type": TriggerType.BATTLE_START, "trigger_value": 0.0,
		"max_stack": 3, "guild_level": 3,
	},
	"ward_tonic": {
		"id": "ward_tonic", "display_name": "수호막 물약", "category": "방어",
		"description": "완화 후 보호막 전 단일 직접 피해가 20 이상이면 최대 20 흡수, 6초",
		"ingredients": {"herb": 2, "herb_mistleaf": 1, "stone": 1}, "alternate": {},
		"effect_type": EffectType.REACTIVE, "effect_amount": 0,
		"trigger_type": TriggerType.EVENT, "trigger_value": 0.0,
		"max_stack": 3, "guild_level": 2,
	},
	"stonehide_tonic": {
		"id": "stonehide_tonic", "display_name": "돌가죽 물약", "category": "방어",
		"description": "완화 후 보호막 전 직접 피해 2~12를 처음 받을 때 발동. 15초 안에 조건을 충족하는 최대 6회 피해 -2",
		"ingredients": {"herb": 2, "herb_stonemoss": 1, "stone": 1}, "alternate": {},
		"effect_type": EffectType.REACTIVE, "effect_amount": 0,
		"trigger_type": TriggerType.EVENT, "trigger_value": 0.0,
		"max_stack": 3, "guild_level": 2,
	},
	"bronze_sap_tonic": {
		"id": "bronze_sap_tonic", "display_name": "청동 수액", "category": "방어",
		"description": "첫 방어 대상 투사체 적중부터 15초 동안 최대 3발 직접 피해 -30%",
		"ingredients": {"herb": 2, "herb_golden_thistle": 1, "stone": 1}, "alternate": {"herb": 2, "herb_honeywort": 1, "stone": 1},
		"effect_type": EffectType.REACTIVE, "effect_amount": 0,
		"trigger_type": TriggerType.EVENT, "trigger_value": 0.0,
		"max_stack": 3, "guild_level": 2,
	},
	"blackglass_tonic": {
		"id": "blackglass_tonic", "display_name": "흑유리 물약", "category": "방어",
		"description": "첫 공격 주문 직접 피해 -40% (해당 적중 1회)",
		"ingredients": {"herb": 2, "herb_crystalgrass": 2, "arcane_dust": 1}, "alternate": {},
		"effect_type": EffectType.REACTIVE, "effect_amount": 0,
		"trigger_type": TriggerType.EVENT, "trigger_value": 0.0,
		"max_stack": 3, "guild_level": 3,
	},
	"mistleaf_tonic": {
		"id": "mistleaf_tonic", "display_name": "물안개 물약", "category": "방어",
		"description": "첫 광역 직접 적중 피해 -30% (해당 적중 1회)",
		"ingredients": {"herb": 2, "herb_mistleaf": 1}, "alternate": {},
		"effect_type": EffectType.REACTIVE, "effect_amount": 0,
		"trigger_type": TriggerType.EVENT, "trigger_value": 0.0,
		"max_stack": 3, "guild_level": 2,
	},
	"sandroot_tonic": {
		"id": "sandroot_tonic", "display_name": "모래뿌리 물약", "category": "방어",
		"description": "장비 저항 후 첫 강제 이동 거리 -50% (밀침·당김 1회)",
		"ingredients": {"herb": 2, "herb_sandroot": 1}, "alternate": {"herb": 2, "herb_stonemoss": 1, "stone": 1},
		"effect_type": EffectType.REACTIVE, "effect_amount": 0,
		"trigger_type": TriggerType.EVENT, "trigger_value": 0.0,
		"max_stack": 3, "guild_level": 2,
	},
	"vigor_tonic": {
		"id": "vigor_tonic", "display_name": "원기 물약", "category": "강화",
		"description": "피로 불이익이 있는 용병의 첫 교전부터 12초간 피로로 깎이는 수치의 50% 복구",
		"ingredients": {"herb": 1, "herb_honeywort": 1, "crop": 1}, "alternate": {},
		"effect_type": EffectType.REACTIVE, "effect_amount": 0,
		"trigger_type": TriggerType.EVENT, "trigger_value": 0.0,
		"max_stack": 3, "guild_level": 1,
	},
	"shadeleaf_draught": {
		"id": "shadeleaf_draught", "display_name": "그늘잎 물약", "category": "여행",
		"description": "선택한 길 한 구간의 매복 위험 ×0.75, 일행당 1병",
		"ingredients": {"herb": 2, "herb_shadeleaf": 1}, "alternate": {},
		"effect_type": EffectType.TRAVEL, "effect_amount": 0,
		"trigger_type": TriggerType.DEPARTURE, "trigger_value": 0.0,
		"max_stack": 3, "guild_level": 2,
	},
}


static func combat_ids() -> Array[String]:
	var ids := get_all_ids()
	ids.erase(TRAVEL)
	return ids


static func alternate(id: String) -> Dictionary:
	return DEFINITIONS.get(id, {}).get("alternate", {}).duplicate()


static func can_equip(id: String, caster: bool) -> bool:
	return is_known(id) and id != TRAVEL and (id != "focus_draught" or caster)


## 만들려면 필요한 연금술 길드 레벨.
static func required_guild_level(potion_id: String) -> int:
	return int((DEFINITIONS.get(potion_id, {}) as Dictionary).get("guild_level", 1))

var id: String = ""
var display_name: String = ""
var description: String = ""
var ingredients: Dictionary = {}
var effect_type: EffectType = EffectType.NONE
var effect_amount: int = 0
var trigger_type: TriggerType = TriggerType.NONE
var trigger_value: float = 0.0
var max_stack: int = 1


static func is_known(potion_id: String) -> bool:
	return DEFINITIONS.has(potion_id)


static func get_all_ids() -> Array[String]:
	var ids: Array[String] = []
	ids.assign(DEFINITIONS.keys())
	return ids


static func get_definition(potion_id: String) -> PotionData:
	var def: Dictionary = DEFINITIONS.get(potion_id, {})
	if def.is_empty():
		return null
	var data := PotionData.new()
	data.id = String(def.get("id", ""))
	data.display_name = String(def.get("display_name", ""))
	data.description = String(def.get("description", ""))
	data.ingredients = (def.get("ingredients", {}) as Dictionary).duplicate()
	data.effect_type = int(def.get("effect_type", EffectType.NONE))
	data.effect_amount = int(def.get("effect_amount", 0))
	data.trigger_type = int(def.get("trigger_type", TriggerType.NONE))
	data.trigger_value = float(def.get("trigger_value", 0.0))
	data.max_stack = int(def.get("max_stack", 1))
	return data


func get_effect_name() -> String:
	return EFFECT_NAMES.get(effect_type, "?")


func get_trigger_name() -> String:
	return TRIGGER_NAMES.get(trigger_type, "?")
