extends SceneTree
## Mercs Dev Roster 갱신용(2026-12-06): 용병 외형·이름·직업·등급·속성·스킬 칸을 JSON으로 찍는다.
func _initialize() -> void:
	var E := ElementSkills3D
	var CN := {0: "검사", 1: "궁수", 2: "마법사"}
	for k in MercenaryData.MercClass.keys():
		CN[MercenaryData.MercClass[k]] = {"SWORDSMAN": "검사", "ARCHER": "궁수", "MAGE": "마법사", "HEALER": "힐러", "ROGUE": "도적", "LANCER": "창병", "WARRIOR": "전사"}.get(k, k)
	var out := {"mercs": [], "skills": {}, "passives": {}, "slot_kinds": E.SLOT_KINDS, "unlock": E.UNLOCK_LEVELS, "unique_slots": E.UNIQUE_SLOTS, "slot_tiers": E.SLOT_TIERS, "element_names": E.ELEMENT_NAMES, "legacy": {}}
	for look in MercSprite3D.LOOKS:
		var el := E.element_of_look(look)
		var c := MercCandidates.class_of_look(look)
		var g := str(MercCandidates.LOOK_GRADES.get(look, ""))
		var slots := {}
		for grade in E.SLOT_TIERS:
			if g != "" and grade != g:
				continue
			slots[grade] = E.describe(el, grade, look) if el != "" else []
		out.mercs.append({"id": look, "name": MercCandidates.name_of_look(look), "class": CN.get(c, str(c)), "grade": g, "element": E.ELEMENT_NAMES.get(el, ""), "slots": slots})
	for id in E.SKILLS:
		var d: Dictionary = E.SKILLS[id]
		out.skills[id] = {"name": d.name, "element": E.ELEMENT_NAMES.get(str(d.get("element", "")), ""), "tier": d.tier, "kind": d.kind, "cooldown": d.get("cooldown", 0), "power": d.get("power", 0), "note": d.get("note", "")}
	for c in RangedSkills3D.SKILLS:
		var by := {}
		for grade in RangedSkills3D.SKILLS[c]:
			var s: Dictionary = RangedSkills3D.SKILLS[c][grade]
			by[grade] = {"name": s.name, "kind": s.kind, "cooldown": s.cooldown, "power": s.power}
		out.legacy[CN.get(c, str(c))] = by
	print("JSON_START")
	print(JSON.stringify(out))
	print("JSON_END")
	quit(0)
