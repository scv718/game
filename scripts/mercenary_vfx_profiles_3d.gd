extends RefCounted

const ATTACKS := {
	"dusk_cartographer": "arcane_bolt_rare",
	"rustcloak_swordsman": "crescent_slash",
	"mothbound_scholar": "arcane_vortex_unique",
	"rose_sash_duelist": "piercing_thrust",
	"night_courier": "shadow_strike_rare",
	"beastkin_archer": "piercing_thrust",
	"mountain_warder": "ground_slam",
	"field_alchemist": "fireball_explosion",
	"rune_artificer": "thunder_field_unique",
	"crimson_berserker": "crimson_cleave_unique",
	"temple_healer": "hit_spark",
	"battle_medic": "piercing_thrust",
	"grove_herbalist": "hit_spark",
	"fortress_guardian": "ground_slam",
	"iron_vanguard": "ground_slam",
	"greatstaff_mage": "astral_collapse_legendary",
	"shortwand_elven_mage": "frost_lance_rare",
	"crossbow_ranger": "piercing_thrust",
	"dagger_shadow_scout": "shadow_strike_rare",
	"polearm_lancer": "piercing_thrust",
	"militia_spear": "piercing_thrust",
	"militia_archer": "piercing_thrust",
}
const HEALS := {
	"temple_healer": "holy_mend_rare",
	"grove_herbalist": "holy_mend_rare",
	"greatstaff_mage": "solar_sanctuary_legendary",
}
const GROUND_ATTACKS := ["ground_slam", "arcane_vortex_unique", "thunder_field_unique"]


static func attack_for(look: String) -> String:
	return ATTACKS.get(look, "crescent_slash")


static func heal_for(look: String) -> String:
	return HEALS.get(look, "heal")


static func impact_height(effect: String) -> float:
	return 0.05 if effect in GROUND_ATTACKS else 2.5
