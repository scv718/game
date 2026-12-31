extends SceneTree

## 2026-12-23 룬 24종: 조합 규칙(SPEC 2-1) 전체 검사, 제단·도감·용병 창, 분해, 저장 왕복, 새 기능 스위치를 껐다 켜도 룬을 잃지 않는지.

const SLOT := "test_rune_mix"
var checks := 0
var failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
	print(("PASS: " if condition else "FAIL: ") + message)


func _frames(n: int) -> void:
	for i in n:
		await process_frame


## 중복을 허락한 모든 조합.
func _all(size: int, from := 0) -> Array:
	var ids := Runes3D.DEFS.keys()
	if size == 0:
		return [[]]
	var out: Array = []
	for i in range(from, ids.size()):
		for rest in _all(size - 1, i):
			out.append([ids[i]] + rest)
	return out


func _run() -> void:
	# ── 규칙 ──
	_check(Runes3D.DEFS.size() == 24 and Runes3D.live_ids().size() == 24, "룬 24종")
	for id in Runes3D.DEFS:
		var inside: Array = []
		for part in Runes3D.recipe_of(id):
			inside.append_array(Runes3D.elements_of(part))
		inside.sort()
		if "".join(PackedStringArray(inside)) != "".join(PackedStringArray(Runes3D.elements_of(id))):
			_check(false, "%s의 원소는 조합식 재료의 합" % id)
		if not Runes3D.Config.RUNES.has(id) or Runes3D.desc_of(id).contains("{") or Runes3D.skill_of(id).contains("{"):
			_check(false, "%s 설명의 수치가 모두 채워진다: %s / %s" % [id, Runes3D.desc_of(id), Runes3D.skill_of(id)])
	for pair in [[["fw", "f", "w"], "spring"], [["fw", "volt", "a", "e"], "glass"], [["fw", "ef", "eruption"], "blackbolt"], [["cloud", "fw", "storm"], "typhoon"]]:
		_check(Runes3D.mix(pair[0]) == {"id": pair[1], "left": [], "opened": []}, "%s → %s" % [pair[0], pair[1]])
	_check(Runes3D.mix(["typhoon", "f"]).opened == ["typhoon"] and Runes3D.mix(["typhoon", "f"]).left.size() == 12, "태풍 + 불: 태풍이 풀리고 원소 열둘이 돌아온다")
	_check(Runes3D.mix(["fw", "fw"]).is_empty() and Runes3D.combine(["f", "f"]) == "ff", "같은 룬끼리는 조합식이 있을 때만")
	var stuck := {}
	for size in [2, 3, 4]:
		var total := 0
		var wrong := 0
		var made := {}
		for parts in _all(size):
			total += 1
			var m := Runes3D.mix(parts)
			if m.is_empty():
				stuck[size] = int(stuck.get(size, 0)) + 1
				continue
			made[m.id] = true
			var have: Array = []
			for part in parts:
				have.append_array(Runes3D.elements_of(part))
			var after: Array = Runes3D.elements_of(m.id) + m.left
			have.sort()
			after.sort()
			if have != after or parts.has(m.id) or int(Runes3D.DEFS[m.id].get("level", 1)) >= size and not Runes3D.is_recipe(parts):
				wrong += 1
		_check(total == {2: 300, 3: 2600, 4: 17550}[size] and wrong == 0, "룬 %d개 조합 %d가지: 원소가 늘거나 줄지 않고, 넣은 룬이나 이른 룬이 나오지 않는다" % [size, total])
		_check(made.size() == {2: 10, 3: 17, 4: 20}[size], "룬 %d개로 나오는 룬 %d종" % [size, made.size()])
	_check(stuck == {2: 36, 3: 55, 4: 84}, "더 섞이지 않는 조합 수 %s" % [stuck])

	# ── 공방 ──
	root.get_node("GameTime").set_auto_advance(false)
	var main: Node = load("res://scenes/main_3d.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	await _frames(50)
	var res := root.get_node("VillageResources")
	for id in ["gold", "stone", "runebloom", "arcane_dust"]:
		res.add(id, 9000 if id == "gold" else 400)
	var smith := Runes3D.find_smith(self)
	smith.set_meta("upgrade_level", 1)
	_check(Runes3D.altar_slots(self) == 2 and Runes3D.upgrade(self) and Runes3D.altar_slots(self) == 3 and Runes3D.upgrade(self) and Runes3D.altar_slots(self) == 4 and not Runes3D.upgrade(self), "공방을 올리면 제단이 3칸, 4칸으로 열린다")
	# 기본 룬 19개(불5 물6 바람5 대지3)로 24종을 모두 본다: 하나 만들고 다시 나눈다.
	for pair in [["f", 5], ["w", 6], ["a", 5], ["e", 3]]:
		res.set_amount("rune_" + pair[0], pair[1]) if res.has_method("set_amount") else res.add("rune_" + pair[0], pair[1] - res.get_amount("rune_" + pair[0]))
	var tree := self
	var build := func(id: String, me: Callable) -> bool:
		for part in Runes3D.recipe_of(id):
			if not part in Runes3D.BASE and not me.call(part, me):
				return false
		return Runes3D.fuse(tree, Runes3D.recipe_of(id)) == id
	var tear := func(id: String, me: Callable) -> void:
		Runes3D.split(tree, id)
		for part in Runes3D.recipe_of(id):
			if not part in Runes3D.BASE:
				me.call(part, me)
	var seen := 0
	for id in Runes3D.DEFS:
		if id in Runes3D.BASE:
			continue
		seen += 1 if build.call(id, build) else 0
		tear.call(id, tear)
	_check(seen == 20 and Runes3D.stock(self) == {"f": 5, "w": 6, "a": 5, "e": 3}, "기본 룬 19개로 모두 만들고 나누면 그대로 돌아온다 (%d) %s" % [seen, Runes3D.stock(self)])
	_check(Runes3D.DEFS.keys().all(func(id): return Runes3D.is_known(self, id)), "도감이 모두 찬다")

	# ── 제단 화면 ──
	for id in Runes3D.DEFS:
		res.add("rune_" + id, 2)
	var shop: Node = load("res://scripts/shop_interior_ui.gd").open_in(self, "svc_runesmith")
	shop.use_station()
	await _frames(2)
	var ui := func(n: String) -> Node: return shop._panel.find_child(n, true, false)
	var words := func(n: String) -> String: return " ".join(PackedStringArray(ui.call(n).find_children("*", "Label", true, false).map(func(l): return l.text)))
	ui.call("AltarAdd_ff").pressed.emit()
	ui.call("AltarAdd_fw").pressed.emit()
	var before: Dictionary = res._amounts.duplicate()
	_check(ui.call("AltarNotReady") != null and ui.call("AltarNotReady").text.contains("더 섞이지 않는다") and ui.call("RuneFuse") == null and res._amounts == before, "새 룬이 안 나오는 조합은 알리기만 한다")
	ui.call("AltarRune1").pressed.emit()
	ui.call("AltarRune0").pressed.emit()
	ui.call("AltarAdd_typhoon").pressed.emit()
	ui.call("AltarAdd_f").pressed.emit()
	_check(words.call("AltarElements").contains("불 3") and words.call("AltarResult").contains("???") and words.call("AltarLeft").contains("바람 4") and ui.call("AltarOpens").text.contains("태풍의 룬"), "처음인 조합은 ???, 원소와 남을 원소는 늘 보이고 풀리는 큰 룬을 알린다 (%s / %s)" % [words.call("AltarElements"), words.call("AltarLeft")])
	before = res._amounts.duplicate()
	ui.call("RuneFuse").pressed.emit()
	await _frames(1)
	_check(res._amounts == before and ui.call("RuneFuse").text.begins_with("그래도"), "큰 룬이 풀리면 한 번 더 묻는다")
	ui.call("RuneFuse").pressed.emit()
	await _frames(1)
	_check(res.get_amount("rune_aw") == before.rune_aw + 1 and res.get_amount("rune_typhoon") == before.rune_typhoon - 1 and res.get_amount("rune_w") == before.rune_w + 5 and res.get_amount("gold") == before.gold, "물보라와 남은 원소를 받고, 처음 해 본 조합은 재료가 들지 않는다")
	_check(Runes3D.fuse_cost(self, ["typhoon", "f"]) == Runes3D.FUSE_COST and Runes3D.found_mixes(self, "aw") == [["f", "typhoon"]], "두 번째부터는 재료가 들고, 찾은 조합이 남는다")
	ui.call("OpenRuneCodex").pressed.emit()
	ui.call("CodexPage_even").pressed.emit()
	ui.call("Codex_aw").pressed.emit()
	_check(ui.call("RuneCodexCount").text.begins_with("24 / 24") and ui.call("CodexFound_aw") != null and ui.call("CodexFound_aw").text.contains("불 + 태풍"), "도감에 조합식과 직접 찾은 조합이 보인다")
	ui.call("CodexPage_w").pressed.emit()
	ui.call("Codex_typhoon").pressed.emit()
	ui.call("CodexLoad_typhoon").pressed.emit()
	_check(shop._altar == ["fw", "storm", "cloud"], "도감에서 조합식을 제단에 올린다 %s" % [shop._altar])
	shop.close()
	await _frames(2)

	# ── 용병 창: 스킬 칸 ──
	var roster := root.get_node("MercenaryRoster")
	var m := MercenaryData.new("rune_mora", "룬 모라", MercenaryData.MercClass.MAGE)
	m.set_meta("grade", "legendary")
	m.max_hp = 300
	m.attack_damage = 40
	m.level = 10
	MercSprite3D.assign_look(m.id, "moon_selene")
	roster.add_mercenary(m)
	for id in ["f", "typhoon", "glass"]:
		Runes3D.equip(self, m, id, false)
	_check(Runes3D.skill_line(self, m).contains("번개 + 불") and Runes3D.skill_line(self, m).contains("20%"), "스킬 칸 설명: %s" % Runes3D.skill_line(self, m))
	var detail: Node = load("res://scripts/merc_detail_window_3d.gd").open_in(self, m.id)
	await _frames(2)
	_check(detail.find_child("RuneSkillLine", true, false) != null and detail.find_child("RuneSkillLine", true, false).text.begins_with("스킬: 번개 + 불"), "용병 창에 반응 한 줄이 보인다")
	detail.find_child("RuneLead1", true, false).pressed.emit()
	await _frames(1)
	_check(Runes3D.equipped(m) == ["typhoon", "f", "glass"] and detail.find_child("RuneSkillLine", true, false).text.begins_with("스킬: 번개 + 물"), "단추로 스킬 칸 룬을 바꾼다")
	detail.close()

	# ── 저장과 스위치 ──
	var service := get_first_node_in_group("save_game_3d")
	var stock := Runes3D.stock(self)
	Runes3D.Config.on = false
	_check(Runes3D.active(self, m) == ["f"] and not Runes3D.stock(self).has("typhoon") and Runes3D.altar_slots(self) == 2 and Runes3D.mix(["fw", "f", "w"]).is_empty() and Runes3D.skill_line(self, m) == "", "끄면 14종만 켜지고 제단은 2칸")
	_check(service.save_slot(SLOT) and service.load_slot_now(SLOT), "끈 채로 저장하고 불러오기")
	await _frames(4)
	m = roster.get_mercenary("rune_mora")
	Runes3D.unequip(self, m, 2)   # 꺼져 있어도 새 룬을 빼면 보관함에 남는다
	Runes3D.Config.on = true
	stock["glass"] = int(stock.get("glass", 0)) + 1
	_check(Runes3D.equipped(m) == ["typhoon", "f"] and Runes3D.stock(self) == stock and Runes3D.is_known(self, "typhoon"), "다시 켜면 새 룬이 그대로 있다")
	_check(service.save_slot(SLOT) and service.load_slot_now(SLOT), "켠 채로 저장하고 불러오기")
	await _frames(4)
	m = roster.get_mercenary("rune_mora")
	_check(Runes3D.equipped(m) == ["typhoon", "f"] and Runes3D.stock(self) == stock and Runes3D.smith_level(self) == 3 and Runes3D.found_mixes(self, "aw") == [["f", "typhoon"]], "룬, 공방 레벨, 찾은 조합이 저장을 오간다")
	if service.has_method("delete_slot"):
		service.delete_slot(SLOT)
	main.queue_free()
	await _frames(3)
	print("RUNE_MIX checks=%d failures=%d" % [checks, failures])
	quit(0 if failures == 0 else 1)
