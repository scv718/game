extends Control

## 한 명은 기술 상태와 지휘 스위치, 부대/복수는 전술 명령 줄.
const P := preload("res://ui/field_hud/ink.gd")
const Hit := preload("res://ui/field_hud/hud_button.gd")
const Badges := preload("res://ui/field_hud/badges.gd")
const Ability := preload("res://ui/field_hud/ability.gd")
const TITLES := {"auto": "스킬 자동", "hold": "자리 고정", "autofire": "알아서 쏘기",
	"rally": "집결", "attack": "공격", "retreat": "퇴각", "point": "퇴각 지점"}
const HELP := {
	"auto": "공격할 때 사용 가능한 기술을 자동으로 씁니다",
	"hold": "적을 쫓지 않고 명령한 자리를 지킵니다",
	"autofire": "자리를 지키며 사거리 안의 적을 쏩니다",
	"rally": "집결할 곳을 선택합니다",
	"attack": "적을 집중 공격하거나 지정한 곳까지 싸우며 이동합니다",
	"retreat": "선택한 병력을 퇴각 지점으로 물립니다",
	"point": "퇴각 지점을 정합니다 · T"}
var hud
var hero: Hit
var band: Hit
var skills: Array[Hit] = []
var switches := {}
var actions := {}
var _solo := false
var _ranged := false


func _init(owner_hud) -> void:
	hud = owner_hud
	name = "Orders"
	mouse_filter = MOUSE_FILTER_IGNORE
	hero = Hit.new(self, "MercName", Vector2.ZERO, Vector2(396, 32), _title.bind("skill"))
	band = Hit.new(self, "GroupName", Vector2.ZERO, Vector2(300, 30), _title.bind("squad"))
	P.cast_shadow(hero, "strip_name_skill")
	P.cast_shadow(band, "strip_name_squad")
	for i in 3:
		var b := Hit.new(self, "Skill" + Ability.LEGENDS[i], Vector2.ZERO, Vector2(72, 95), Ability.paint.bind(i))
		P.cast_shadow(b, "slot")
		skills.append(b)
	for id in ["auto", "hold", "autofire", "retreat"]:
		var act := Callable() if id == "auto" else _command.bind(id)
		var b := Hit.new(self, "Merc_" + id, Vector2.ZERO, Vector2(62, 91), _switch.bind(id), act)
		P.cast_shadow(b, "disc_20")
		b.describe(TITLES[id], HELP[id])
		switches[id] = b
	for id in ["rally", "attack", "retreat", "point", "hold", "autofire"]:
		var b := Hit.new(self, "Selected" + id.capitalize(), Vector2.ZERO, Vector2(70, 95), _action.bind(id), _command.bind(id))
		P.cast_shadow(b, "disc_23")
		b.describe(TITLES[id], HELP[id])
		actions[id] = b
	hide()


func refresh(actors: Array, parties: Array[Hit], span: Vector2) -> void:
	if actors.is_empty():
		hud.unit_panel.hide()
		hide()
		return
	var members := actors.filter(func(a): return not a.has_meta("squad_id"))
	var squad_ids: Array = hud._selected_squad_ids(actors)
	var fixed := actors.all(func(a): return a.drafted)
	_solo = actors.size() == 1 and members.size() == 1 and members[0].get("merc_data") != null
	# 집결·공격을 받은 병력은 자리에 묶이므로, 부대도 여기서 풀 수 있어야 한다.
	_ranged = actors.any(func(a): return a.merc_data != null and a.merc_data.is_shooter())
	if _solo:
		var unit: Node = members[0]
		var merc: MercenaryData = unit.merc_data
		_name(hero, merc.display_name, "%s  레벨 %d" % [merc.get_class_name_ko(), merc.level])
		hero.help += "\n우클릭 이동·공격  ·  Shift와 끌기로 대형 지정"
		var slots := Ability.read(unit)
		for i in 3:
			Ability.fill(skills[i], slots[i] if i < slots.size() else {})
		switches.auto.set_on(true)
		switches.hold.set_on(fixed)
		switches.autofire.set_on(unit.fire_at_will)
	else:
		var title := "선택 병력 %d명" % actors.size()
		var note := "용병 %d명 · 부대 %d개" % [members.size(), squad_ids.size()]
		if squad_ids.is_empty():
			title = "용병 %d명" % actors.size()
			note = "자리 고정" if fixed else "자유 전투"
		elif members.is_empty() and squad_ids.size() == 1:
			for b in parties:
				var d := b.data
				if d.id == squad_ids[0]:
					title = d.name
					note = ("부대장 없음" if d.leader == "" else d.leader + " 지휘") + " · " + Badges.caption(d)
					break
		elif members.is_empty():
			title = "부대 %d개" % squad_ids.size()
			note = "병력 %d명" % actors.size()
		_name(band, title, note)
		actions.hold.set_on(fixed)
		actions.autofire.set_on(actors.all(func(a): return a.fire_at_will))
		var mode: int = hud.unit_command.target_order
		actions.attack.set_on(mode == UnitCommand3D.TargetOrder.ATTACK)
		actions.rally.set_on(mode == UnitCommand3D.TargetOrder.RALLY)
		actions.point.set_on(hud.roster.retreat_pick_active)
	_arrange(span)
	show()
	hud.unit_panel.show()


func _arrange(span: Vector2) -> void:
	# 이름표는 가운데에 두고, 퇴각과 사격까지 포함한 원판 묶음도 같은 축에 놓는다.
	var x := span.x * 0.5
	var y := span.y
	# 540p에서 오른쪽 끝이 메뉴와 닿을 때만 아래 조작판을 빈 쪽으로 옮긴다.
	var half := (264 if _ranged else 230) if _solo else (225 if _ranged else 188)
	x = minf(x, span.x - (316 if span.x < 1180.0 else 354) - half)
	hud.unit_panel.position = Vector2(x - half, y - 145).round()
	hud.unit_panel.size = Vector2(half * 2, 145)
	x = float(half)
	y = 145
	hero.visible = _solo
	hero.position = Vector2(x - 198, y - 145).round()
	band.visible = not _solo
	band.position = Vector2(x - 150, y - 141).round()
	for i in 3:
		skills[i].visible = _solo
		skills[i].position = Vector2(x - half + i * 85.5, y - 102).round()
	var index := 0
	for id in switches:
		var b: Hit = switches[id]
		b.visible = _solo and (id != "autofire" or _ranged)
		if b.visible:
			b.position = Vector2(x - half + 263 + index * 67.5, y - 97).round()
			index += 1
	index = 0
	for id in actions:
		var b: Hit = actions[id]
		b.visible = not _solo and (id != "autofire" or _ranged)
		if b.visible:
			b.position = Vector2(x - half + 2 + index * 75, y - 107).round()
			index += 1


func _name(b: Hit, title: String, details: String) -> void:
	b.data = {"title": title, "details": details}
	b.describe(title, title + " · " + details)
	b.queue_redraw()


func _title(b: Hit, style: String) -> void:
	if b.data.is_empty():
		return
	P.stamp(b, "strip_name_" + style)
	var room := minf(P.width(b.data.title, 16, 800), b.size.x * 0.54)
	P.label(b, Vector2(18, 16), b.data.title, 16, P.CREAM, 800, -1, 0, room)
	P.label(b, Vector2(b.size.x - 18, 16), b.data.details, 14, P.DIM, 0, 1, 0, b.size.x - room - 46)


func _action(b: Hit, id: String) -> void:
	P.stamp(b, "disc_23" + ("_on" if b.active else "") + b.suffix())
	var glyph := "order_" + id if id not in ["hold", "autofire"] else "icon_" + id + ("" if b.active else "_off")
	P.center(b, glyph, Vector2(35, 36 if b.button_pressed else 34))
	P.label(b, Vector2(35, 81), TITLES[id], 14, P.CREAM, 0, 0, 2)


func _switch(b: Hit, id: String) -> void:
	P.stamp(b, "disc_20" + ("_on" if b.active else "") + b.suffix())
	var bright := b.active or id == "retreat"
	var glyph := "icon_" + id + ("" if bright else "_off")
	P.center(b, glyph, Vector2(31, 33 if b.button_pressed else 31))
	P.label(b, Vector2(31, 80), TITLES[id], 14, P.CREAM if bright else P.DIM, 0, 0, 2)


func _command(id: String) -> void:
	var cmd: Node = hud.unit_command
	if not is_visible_in_tree() or hud._modal_open() or not is_instance_valid(cmd) or cmd.alive_selected().is_empty():
		return
	hud._cancel_point()
	cmd.cancel_target_order()
	match id:
		"rally", "attack":
			hud._begin_selected_order(id == "attack")
		"retreat":
			hud.roster.retreat_actors(cmd.alive_selected())
			cmd.selection_changed.emit()
		"point":
			hud._begin_retreat_pick()
		"hold":
			cmd.toggle_draft()
		"autofire":
			cmd.toggle_fire()
	hud._layout()
