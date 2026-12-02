extends RefCounted

## 2026-11-21 직업 변경에 맞춤: 제나(도끼 전사) = 베기, 하람·유나(마법사) = 마력탄, 이브(힐러) = 작은 불꽃.
const ATTACKS := {
	"dusk_cartographer": "arcane_bolt_rare",
	"rustcloak_swordsman": "crescent_slash",
	"mothbound_scholar": "arcane_vortex_unique",
	"rose_sash_duelist": "piercing_thrust",
	"night_courier": "shadow_strike_rare",
	"beastkin_archer": "piercing_thrust",
	"mountain_warder": "ground_slam",
	"field_alchemist": "hit_spark",
	"rune_artificer": "thunder_field_unique",
	"crimson_berserker": "crimson_cleave_unique",
	"temple_healer": "arcane_bolt_rare",
	"battle_medic": "arcane_bolt_rare",
	"grove_herbalist": "hit_spark",
	"fortress_guardian": "ground_slam",
	"iron_vanguard": "ground_slam",
	"greatstaff_mage": "astral_collapse_legendary",
	"shortwand_elven_mage": "crescent_slash",
	"crossbow_ranger": "piercing_thrust",
	"dagger_shadow_scout": "shadow_strike_rare",
	"polearm_lancer": "piercing_thrust",
	"shield_bulwark": "hit_spark",   # 방패 밀치기
	"militia_spear": "piercing_thrust",
	"militia_archer": "piercing_thrust",
}
const HEALS := {
	"temple_healer": "holy_mend_rare",
	"grove_herbalist": "holy_mend_rare",
	"greatstaff_mage": "solar_sanctuary_legendary",
	"field_alchemist": "holy_mend_rare",
}
const GROUND_ATTACKS := ["ground_slam", "arcane_vortex_unique", "thunder_field_unique"]


static func attack_for(look: String) -> String:
	return ATTACKS.get(look, "crescent_slash")


static func heal_for(look: String) -> String:
	return HEALS.get(look, "heal")


static func impact_height(effect: String) -> float:
	return 0.05 if effect in GROUND_ATTACKS else 2.5
