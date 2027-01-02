extends RefCounted

## 첫날 안내는 기존 할 일과 같은 버튼을 쓴다. 실제 배치·고용·지불은 각 창에서만 한다.
const Shelf := preload("res://scripts/worker_shelf.gd")
const Style := preload("res://scripts/board_style.gd")
const Prep := preload("res://scripts/night_prep_3d.gd")
const GATE := "west_gate"
## 적이 오는 두 앞문. 첫날 안내의 수비 인원은 둘을 합친 수다.
const FRONT := ["west_gate", "small_gate"]

var hud: Control
var _visited := false
var _next := false


func _init(owner: Control) -> void:
	hud = owner


## 길목·원정·수리 알림은 유지하고 첫날 마을과 배치의 안내를 같은 순서로 맞춘다.
func first_day(coming: int, prep_rows: Array) -> Array:
	var rows := []
	var post: bool = hud.elites_visible()
	_visited = _visited or post
	_next = false
	if not post:
		rows.append(_farm())
	rows.append(_north(coming, post))
	rows.append_array(prep_rows)
	return rows


## 기본 준비 행 데이터(어제처럼 포함)는 그대로 두고 표시할 때만 현재 가격과 완료 상태를 붙인다.
func present(rows: Array) -> void:
	for i in rows.size():
		var row: Array = rows[i]
		if row[0] == "prep" and row.size() == 6:
			rows[i] = _preparation(row[4])
	if not hud.elites_visible():
		var offer := _hiring()
		if not offer.is_empty():
			rows.append(offer)
	else:
		var sr: Node = hud._squads()
		if sr != null and not sr.available_elites().is_empty() and sr.squads.any(func(q): return q.elite_id == ""):
			rows.append(_task("leaders", "dock_squad", "부대장 배정", "편성", hud.toggle_squad_window, "open"))


func _task(id: String, icon: String, title: String, note: String, action: Callable, state := "todo", hint := "") -> Array:
	if state == "todo" and not _next:
		state = "next"
		_next = true
	return [id, hud._icon(icon), title, note, action, false, state, hint]


func _field() -> Farm3D:
	var field: Farm3D
	for place in Shelf.sites(hud.get_tree()):
		if not place is Farm3D:
			continue
		# 여럿이면 빈 농장을 먼저 보여 준다. 일꾼이 실제로 일하는 곳만 완료이다.
		if field == null or WorkerRoster.get_workers_for_workplace(place).is_empty():
			field = place
			if Shelf.fill_block(field).is_empty() and WorkerRoster.get_workers_for_workplace(field).is_empty():
				break
	return field


func _farm() -> Array:
	var field := _field()
	if field == null:
		var reason: String = hud.build_reason("farm")
		var cost: int = hud._cost_of("farm").get("wood", 0)
		return _task("farm", "items/crop", "농장 짓기", "목재 %d" % cost if reason.is_empty() else reason,
			hud._pick_build.bind("farm"), "todo" if reason.is_empty() else "blocked", reason)
	var count := WorkerRoster.get_workers_for_workplace(field).size()
	if count > 0:
		return _task("farm", "items/crop", "농부 %d명 배치" % count, "완료", _open_farm, "done")
	var why := Shelf.fill_block(field)
	var note := "농장 열기"
	if not why.is_empty():
		note = "여관 정원 부족" if "정원" in why else "농부 부족"
	return _task("farm", "items/crop", "농부 배치", note, _open_farm,
		"todo" if why.is_empty() else "blocked", why)


func _open_farm() -> void:
	var field := _field()
	if field != null:
		hud.select_structure(field)
		hud._center_on(field.global_position)
		hud._layout()


func _north(coming: int, post: bool) -> Array:
	var count := 0
	for post_id in FRONT:
		var crew: Dictionary = hud.crew_of(post_id)
		count += crew.elites.size()
		for group in crew.squads:
			count += int(group[2])
	var gate := DefensePosts3D.name_of(GATE)
	var title := "오늘 밤 적 %d명" % coming if coming > 0 else "오늘 밤 습격 없음"
	var note := "두 성문 %d명" % count if count else gate + " 배치"
	var state := "done" if count > 0 and _visited else "todo"
	var hint := "부대 휘장이나 정예를 고른 뒤 %s 깃발을 누르세요." % gate
	if post:
		title = "두 성문 수비 %d명" % count
		note = "위치 보기" if count else "부대 선택"
		if _moving_to_gate():
			note = gate + "에 배치"
			state = "todo"
	elif not _visited:
		hint = "배치 화면에서 두 성문 수비를 확인합니다."
	if count == 0 and not _can_station():
		return _task("report", "threat", title, "병력 없음", _north_action, "blocked", "배치할 병력이 없습니다.")
	return _task("report", "threat", title, note, _north_action, state, hint)


func _can_station() -> bool:
	var sr: Node = hud._squads()
	return sr != null and (not sr.elite_list().is_empty() or sr.squads.any(func(q): return int(q.soldiers) > 0))


func _moving_to_gate() -> bool:
	var picked: Dictionary = hud.picked()
	if picked.has("squad"):
		var squad: Dictionary = hud._squads().get_squad(picked.squad)
		return not squad.is_empty() and squad.soldiers > 0 and DefensePosts3D.post_of_squad(squad) not in FRONT
	if picked.has("elite"):
		var merc: MercenaryData = hud.roster.get_mercenary(picked.elite)
		return merc != null and merc.alive and DefensePosts3D.post_of_merc(merc) not in FRONT
	return false


func _north_action() -> void:
	if not hud.elites_visible():
		hud.close_context()
		hud._set_view(true)
		return
	if _moving_to_gate():
		hud.post_pressed(GATE)
		hud.close_context()
	else:
		hud._center_on(DefensePosts3D.point_of(hud.get_tree(), GATE))
		if FRONT.all(func(p): return hud.crew_of(p).squads.is_empty() and hud.crew_of(p).elites.is_empty()):
			var sr: Node = hud._squads()
			for group in sr.squads:
				if group.soldiers > 0:
					hud._select_squad(group.id)
					return
			if not sr.elite_list().is_empty():
				hud._select_slot(0)


func _preparation(open: Callable) -> Array:
	var prep := Prep.service(hud.get_tree())
	var done: String = prep.summary()
	if not done.is_empty():
		return _task("prep", "moon", "방어 준비", done + " 완료", open, "done", "해가 지기 전에 바꾸거나 취소할 수 있습니다.")
	var trap: Dictionary = prep.pick_cost("trap")
	var note := ""
	if prep.missing(trap).is_empty():
		note = "함정 · 목재 %d" % trap.wood
	elif prep.missing(prep.pick_cost("oil")).is_empty():
		note = "기름 · 약초 %d" % Prep.OIL_COST.herb
	elif not prep.best_food().is_empty():
		note = "식사 준비"
	elif prep.total_of("ammo") > 0 and prep.missing(prep.unit_cost("ammo")).is_empty():
		note = "탄 보급"
	elif prep.total_of("charge") > 0 and prep.missing(prep.unit_cost("charge")).is_empty():
		note = "마력 충전"
	if note.is_empty():
		var missing: Dictionary = prep.missing(trap)
		return _task("prep", "moon", "방어 준비 보기", "목재 %d 부족" % missing.wood, open, "blocked",
			"방어 준비에 필요한 재료를 확인합니다. 아직 고를 수 있는 항목이 없습니다.")
	return _task("prep", "moon", "방어 준비", note, open, "todo", "지금 준비할 수 있는 항목을 고릅니다.")


func _hiring() -> Array:
	var price := -1
	if not is_instance_valid(hud.roster):
		return []
	for candidate in MercCandidates.today(hud.get_tree()):
		if hud.roster.get_mercenary(candidate.id) == null and (price < 0 or candidate.cost < price):
			price = candidate.cost
	if price < 0:
		return []
	var short := price - VillageResources.get_amount("gold")
	var note := ""
	if hud.roster.get_count() >= InnCapacity.get_mercenary_capacity():
		note = "여관 정원 부족"
	elif short > 0:
		note = "골드 %d 부족" % short
	if not note.is_empty():
		return _task("tavern", "dock_recruit", "용병 고용", note, Callable(), "blocked", note)
	return _task("tavern", "dock_recruit", "용병 고용", "%d골드부터" % price, _tavern)


func _tavern() -> void:
	TavernInteriorUI.open_in(hud.get_tree())


## 같은 줄에는 행동과 비용을 하나씩만 둔다. 완료·부족은 색을 못 보더라도 글로 구분된다.
func dress(b: Button, row: Array) -> void:
	var state: String = row[6]
	var active := state == "next"
	var complete := state == "done"
	var blocked := state == "blocked"
	var s: float = hud.k * hud.left_scale
	var tag: PanelContainer = b.get_child(0)
	var note: Label = tag.get_child(0)
	b.set_meta("guide_state", state)
	## 재료가 부족해도 준비 창에서 비용과 다른 선택지를 확인할 수 있어야 한다.
	b.disabled = blocked and row[0] != "prep"
	b.tooltip_text = row[7] if row[7] != "" else b.tooltip_text
	b.mouse_default_cursor_shape = Control.CURSOR_ARROW if b.disabled else Control.CURSOR_POINTING_HAND
	b.add_theme_font_size_override("font_size", maxi(14, roundi(18 * s)))
	note.add_theme_font_size_override("font_size", maxi(13, roundi(16 * s)))
	b.custom_minimum_size.y = maxf(39, 51 * s)
	var box: StyleBoxFlat = b.get_theme_stylebox("normal")
	box.bg_color = Color("623c1a") if active else Color("241a12ed")
	box.border_color = Style.TORCH if active else Color("8ca77b" if complete else "574331")
	box.border_width_left = roundi((6 if active else 3) * s)
	var ink := Style.TORCH if active else Style.BONE
	note.add_theme_color_override("font_color", Color("ead0b2") if blocked else (Style.GOOD if complete else ink))
	b.add_theme_color_override("font_disabled_color", Color("c8b499"))
	b.add_theme_color_override("icon_disabled_color", Color(1, 1, 1, 0.55))
	var fill: StyleBoxFlat = tag.get_theme_stylebox("panel")
	fill.bg_color = Color("ffdc8e20") if active else Color.TRANSPARENT
	tag.reset_size()
	var need := tag.get_combined_minimum_size()
	tag.offset_left = -need.x - 6 * s
	tag.offset_right = -6 * s
	tag.offset_top = -need.y * 0.5
	tag.offset_bottom = need.y * 0.5
	box.content_margin_right = need.x + 10 * s
	for mode in ["hover", "pressed"]:
		var surface: StyleBoxFlat = box.duplicate()
		surface.bg_color = box.bg_color.lightened(0.12) if mode == "hover" else Color("362410")
		surface.border_color = Style.TORCH
		b.add_theme_stylebox_override(mode, surface)
