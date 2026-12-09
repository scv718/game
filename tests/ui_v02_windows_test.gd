extends SceneTree

## UI v0.2 새 창 검증(2026-12-03): 용병 상세창(스킬 해금·룬 끼우기/빼기·여관 진입), 사망 기록부(필터·상세), HUD 위/아래 바.

var checks := 0
var failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _check(value: bool, message: String) -> void:
	checks += 1
	if not value:
		failures += 1
	print(("PASS: " if value else "FAIL: ") + message)


func _frames(count: int) -> void:
	for i in count:
		await process_frame


func _run() -> void:
	root.get_node("GameTime").set_auto_advance(false)
	var main: Node = load("res://scenes/main_3d.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	await _frames(30)
	var hud: Control = get_first_node_in_group("command_hud_3d")
	_check(not hud.has_node("TopBar") and hud.dial.visible, "clock is visible without a full-width top bar")
	for size in [Vector2i(1920, 1080), Vector2i(1280, 720), Vector2i(1152, 648)]:
		root.content_scale_size = Vector2i.ZERO
		root.size = size
		await _frames(4)
		hud._layout()
		await _frames(2)
		_check(hud.dock.size.x < size.x * 0.6 and absf(hud.dock.get_rect().get_center().x - size.x * 0.5) <= 1.0, "icon dock stays compact and centered at %s" % size)
		_check(hud.resource_panel.position.x > hud.top.position.x + hud.top.size.x, "clock and resources do not overlap at %s" % size)
	var build_button: Button = hud.dock.get_child(0).get_child(0)
	_check(build_button.text.is_empty() and build_button.icon != null, "1152 wide: build is accessible as an icon")
	root.size = Vector2i(1600, 900)
	await _frames(4)
	hud._layout()
	_check(build_button.text.is_empty() and build_button.tooltip_text == "건설 (B)", "1600 wide: name and shortcut are shown in the tooltip")
	_check(hud.dock.get_child(0).get_child(0).name == "Dock_build", "first dock button is build")
	hud.speed_buttons[2].pressed.emit()
	_check(is_equal_approx(root.get_node("GameTime").get_time_scale(), 2.0), "clock 2x button sets GameTime")
	hud.speed_buttons[1].pressed.emit()
	# 용병 상세창
	var merc := MercenaryData.new()
	merc.id = "ui_v02_mage"
	merc.display_name = "검수 마법사"
	merc.merc_class = MercenaryData.MercClass.MAGE
	merc.level = 5
	merc.set_meta("grade", "epic")
	MercSprite3D.assign_look(merc.id, "mothbound_scholar")
	root.get_node("MercenaryRoster").add_mercenary(merc)
	await _frames(5)
	var window: Node = load("res://scripts/merc_detail_window_3d.gd").open_in(self, merc.id)
	await _frames(3)
	_check(window.visible and window.selected_id == merc.id, "detail window opens on the chosen mercenary")
	_check(window._tabs.get_tab_count() == 4 and window._tabs.get_tab_title(1) == "스킬", "skills and stats occupy distinct tabs")
	var skills: Array = window.find_children("Skill*", "PanelContainer", true, false)
	_check(skills.size() == 5, "all five current element skill slots appear (%d)" % skills.size())
	var locked := skills.filter(func(s): return s.modulate.a < 1.0).size()
	_check(locked == 2, "Lv.5 epic shows the two still-locked slots (%d)" % locked)
	MercCare3D.set_hp(merc, 40)
	await _frames(3)
	_check(window.find_child("MercCondition", true, false).text.contains("부상"), "condition readout updates when the mercenary is wounded")
	var resources := root.get_node("VillageResources")
	resources.add(Runes3D.res_key("fire"), 1)
	window._refresh()
	await _frames(2)
	var equip: Button = window.find_child("RuneEquip_fire", true, false)
	_check(equip != null and not equip.disabled, "stock rune can be equipped")
	if equip != null:
		equip.pressed.emit()
		await _frames(2)
	_check(Runes3D.equipped(merc) == ["fire"], "equip goes through Runes3D")
	_check(resources.get_amount(Runes3D.res_key("fire")) == 0, "equipped rune leaves shared stock")
	var slot: Button = window.find_child("RuneSlot0", true, false)
	if slot != null:
		slot.pressed.emit()
		await _frames(2)
	_check(Runes3D.equipped(merc).is_empty() and resources.get_amount(Runes3D.res_key("fire")) == 1, "slot button unequips back to stock")
	window._search.text = "없는이름"
	window._rebuild_list()
	_check(window._list.get_child_count() == 1 and window._list.get_child(0) is Label, "search with no match shows empty note")
	window._search.text = ""
	var esc := InputEventAction.new()
	esc.action = "ui_cancel"
	esc.pressed = true
	Input.parse_input_event(esc)
	await _frames(2)
	_check(not window.visible, "Esc closes the detail window")
	# 여관 → 상세
	var inn: Node = get_first_node_in_group("inn_roster_ui")
	inn.open()
	await _frames(2)
	var detail: Button = inn.find_child("Detail_" + merc.id, true, false)
	_check(detail != null, "inn row has a detail button")
	if detail != null:
		detail.pressed.emit()
		await _frames(2)
	_check(not inn.visible and window.visible and window.selected_id == merc.id, "inn detail button opens the detail window")
	window.close()
	# 사망 기록부
	var ledger := root.get_node("DeathLedger")
	var enemy := DeathRecord.new("")
	enemy.source_uid = "ui_v02_enemy"
	enemy.source_kind = DeathRecord.SourceKind.ENEMY
	enemy.display_name = "검수 해골"
	enemy.death_day = 2
	ledger.record_death(enemy.to_snapshot())
	var view: Node = get_first_node_in_group("death_ledger_view")
	view.open()
	await _frames(2)
	_check(view.get_record_count() >= 1 and view.get_row_text(0).contains("ENEMY"), "ledger lists the record (%s)" % view.get_row_text(0))
	view._kind_filter = DeathRecord.SourceKind.MERCENARY
	view._refresh()
	_check(view.get_row_text(0).contains("조건에 맞는 기록 없음"), "kind filter hides enemy records")
	view._kind_filter = -1
	view._refresh()
	_check(view._detail.get_child_count() > 3, "first record detail is shown")
	view.close()
	print("UI_V02_WINDOWS=%d/%d" % [checks - failures, checks])
	quit(0 if failures == 0 else 1)
