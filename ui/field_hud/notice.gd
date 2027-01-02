extends Control

## 낮에는 기존 안내가 정한 작업과 비용, 밤에는 실제 남은 적을 표시한다.
## 그리는 중에 작업이 바뀌어도 누른 행이 다른 작업으로 바뀌지 않게 한다.
const P := preload("res://ui/field_hud/ink.gd")
const Hit := preload("res://ui/field_hud/hud_button.gd")
const Timber := preload("res://scripts/timber.gd")
const PAGE := 4
var hud
var day: Hit
var raid: Hit
var next: Hit
var alarm: Hit   # 밤에 가장 많이 부서진 시설
var tasks: Array[Hit] = []
var _repeat: Array[Hit] = []
var _rows: Array = []
var _first := 0
var _enemies := []
var _deployments := 0
var _countdown := ""


func _init(owner_hud) -> void:
	hud = owner_hud
	name = "Notices"
	mouse_filter = MOUSE_FILTER_IGNORE
	day = Hit.new(self, "Today", Vector2(20, 200), Vector2(255, 160), _paint_today, hud._toggle_report)
	P.cast_shadow(day, "parch_today")
	day.describe("오늘 할 일", "할 일 접기 · V")
	day.gui_input.connect(_wheel)
	next = Hit.new(day, "More", Vector2(159, 16), Vector2(84, 30), _paint_more, _page)
	next.describe("다음 할 일", "다음 목록 · 휠로 이동")
	next.gui_input.connect(_wheel)
	for i in PAGE:
		var b := Hit.new(day, "Task%d" % i, Vector2(8, 48 + i * 26.25), Vector2(236, 26), _paint_task, _open.bind(i))
		b.gui_input.connect(_wheel)
		tasks.append(b)
		var again := Hit.new(b, "Repeat", Vector2(131, 0), Vector2(66, 26), _paint_again, _again.bind(i))
		again.describe("어제처럼", "어제와 같은 밤 준비를 한 번에 넣습니다")
		again.gui_input.connect(_wheel)
		_repeat.append(again)
	raid = Hit.new(self, "Raid", Vector2(20, 167), Vector2(297, 93), _paint_raid, hud._toggle_report)
	P.cast_shadow(raid, "parch_raid")
	alarm = Hit.new(self, "Damage", Vector2(20, 264), Vector2(297, 32), _paint_alarm, hud._inspect_damage)
	alarm.hide()


func layout(battle: bool) -> void:
	visible = not hud._left_folded and not hud.folded
	var plan: bool = not battle and hud.elites_visible()
	# 540p에서는 건설판이 이 자리까지 올라온다
	day.visible = not battle and not plan and not (hud.tray.visible and get_parent().size.y < 660)
	raid.visible = battle or plan
	alarm.visible = battle and not alarm.data.is_empty()


func refresh(battle: bool, rows: Array) -> void:
	if battle:
		_read_raid(rows)
	elif hud.elites_visible():
		_read_forecast()
	elif not _busy():
		var old_head := "" if _rows.is_empty() else String(_rows[_first][0])
		_rows = rows
		if _first > 0:
			for i in _rows.size():
				if _rows[i][0] == old_head:
					_first = i
					break
		_show_page()


func _busy() -> bool:
	return tasks.any(func(b): return b.button_pressed) or _repeat.any(func(b): return b.button_pressed)


func _page() -> void:
	_first = 0 if _first + PAGE >= _rows.size() else _first + PAGE
	_show_page()


func _wheel(event: InputEvent) -> void:
	if not event is InputEventMouseButton or not event.pressed or _busy():
		return
	if event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		_first += 1 if event.button_index == MOUSE_BUTTON_WHEEL_DOWN else -1
		_show_page()
		get_viewport().set_input_as_handled()


func _show_page() -> void:
	_first = clampi(_first, 0, maxi(0, _rows.size() - PAGE))
	next.visible = _rows.size() > PAGE
	next.queue_redraw()
	for i in PAGE:
		var b := tasks[i]
		b.visible = i + _first < _rows.size()
		if not b.visible:
			continue
		var row: Array = _rows[i + _first]
		var role := String(row[0])
		var state: String = row[6] if row.size() == 8 else ""
		var hint: String = row[7] if row.size() == 8 else ""
		var title := String(row[2])
		var action := String(row[3])
		var icon: Texture2D = row[1]
		var again := role == "prep" and row.size() == 7
		_repeat[i].visible = again
		b.disabled = (state == "blocked" and role != "prep") or not row[4].is_valid()
		b.mouse_default_cursor_shape = CURSOR_ARROW if b.disabled else CURSOR_POINTING_HAND
		if role == "prep":
			icon = hud._icon("dock_inn")
			if state == "":
				title = ("밤 준비" if again else "밤 준비 필요") if title.ends_with("미완료") else "밤 준비 완료"
				action = "준비" if title != "밤 준비 완료" else "변경"
		elif role == "farm" and state == "":
			title = "식재료 부족"
			action = "농장"
		elif role == "report" and state == "":
			title = title.get_slice(",", 0)
		b.data = {"id": role, "icon": icon, "title": title, "action": action, "state": state, "row": row}
		b.describe(title + " " + action, "%s · %s" % [row[2], row[3]] + ("\n" + hint if not hint.is_empty() else ""))
		b.queue_redraw()


func _open(i: int) -> void:
	var b := tasks[i]
	if b.disabled or not b.is_visible_in_tree() or hud._modal_open():
		return
	var action: Callable = b.data.row[4]
	if action.is_valid():
		action.call()


func _again(i: int) -> void:
	if _repeat[i].is_visible_in_tree() and not hud._modal_open():
		var action: Callable = tasks[i].data.row[6]
		if action.is_valid():
			action.call()


func _paint_today(b: Hit) -> void:
	P.stamp(b, "parch_today")
	P.label(b, Vector2(12, 30), "오늘 할 일", 19, P.INK, 800, -1)


func _paint_more(b: Hit) -> void:
	var s := "%d–%d / %d" % [_first + 1, mini(_rows.size(), _first + PAGE), _rows.size()]
	P.label(b, Vector2(80, 15), s, 14, P.RUST if b.is_hovered() else P.BROWN, 700, 1)


func _paint_task(b: Hit) -> void:
	if b.data.is_empty():
		return
	var d := b.data
	var color := P.RUST if d.id == "report" else P.INK
	var action_ink := P.BROWN
	if d.state == "done":
		color = Color("43552d")
		action_ink = color
	if d.state == "blocked":
		color = Color("695442")
		action_ink = P.RUST
	if b.is_hovered() and not b.disabled:
		b.draw_rect(Rect2(0, 0, 236, 26), Color("8a421038") if not b.button_pressed else Color("6c371465"))
	if d.state == "next":
		b.draw_rect(Rect2(0, 3, 2, 20), P.RUST)
	P.image(b, d.icon, Vector2(12, 12), 20)
	var width := 97.0 if d.row.size() == 7 else minf(P.width(d.action), 108.0)
	P.label(b, Vector2(29, 13), d.title, 14, color, 0, -1, 0, 196 - width)
	P.label(b, Vector2(231, 13), d.action, 14, action_ink, 0, 1, 0, 108)


func _paint_again(b: Hit) -> void:
	if b.is_hovered():
		b.draw_rect(Rect2(0, 1, 66, 24), Color("6c37143d"))
	P.label(b, Vector2(33, 13), "어제처럼", 14, P.BROWN)


func _read_raid(rows: Array) -> void:
	_enemies.clear()
	_countdown = ""
	_deployments = 0
	alarm.data = {}
	var lines := PackedStringArray()
	for row in rows:
		var id := String(row[0])
		if id == "repairs":
			alarm.data = {"icon": row[1], "title": row[2]}
			alarm.describe(row[2], "눌러서 그곳을 봅니다")
		if id.begins_with("foe"):
			_enemies.append([row[1], int(row[3])])
		elif id == "surge":
			_countdown = String(row[2]).get_slice(" (", 0)
			lines.append(row[2])
	var all := {}
	for foe in get_tree().get_nodes_in_group("enemies_3d"):
		if not is_instance_valid(foe) or not foe.get("alive"):
			continue
		var title := MonsterRoles3D.name_ko(MonsterRoles3D.role_for(foe.sprite_look, str(foe.get_meta("tier", "common"))))
		all[title] = int(all.get(title, 0)) + 1
		_deployments += 1
	for title in all:
		lines.append("%s  %d" % [title, all[title]])
	alarm.visible = not alarm.data.is_empty()
	alarm.queue_redraw()
	raid.describe("남은 적 %d" % _deployments, "\n".join(lines))
	raid.queue_redraw()


func _paint_alarm(b: Hit) -> void:
	if b.data.is_empty():
		return
	var held: Array = []
	Timber.paint(b.get_canvas_item(), Rect2(Vector2.ZERO, b.size), "plaque_on" if b.is_hovered() else "plaque", 1.0, Color.WHITE, 5.0, held)
	b.set_meta("held", held)   # 그린 재질을 다음 그리기까지 붙든다
	P.image(b, b.data.icon, Vector2(20, 16), 20)
	P.label(b, Vector2(37, 16), b.data.title, 14, Color("ffb39f"), 700, -1, 0, 205)
	P.label(b, Vector2(284, 16), "보기", 14, P.CREAM, 0, 1)


## 배치 화면: 오늘 밤 올 적.
func _read_forecast() -> void:
	_enemies.clear()
	_deployments = 0
	var lines := PackedStringArray()
	for row in hud.raid_forecast():   # [이름, 수, 그림]
		_enemies.append([row[2], int(row[1]), row[0]])
		_deployments += int(row[1])
		lines.append("%s  %d" % [row[0], row[1]])
	var gates: Dictionary = hud.raid_gates()
	_countdown = "" if gates.is_empty() else "%s %d · %s %d" % [DefensePosts3D.gate_name("west"), gates.west, DefensePosts3D.gate_name("small"), gates.small]
	raid.describe("오늘 밤 적 %d" % _deployments, "\n".join(lines))
	raid.queue_redraw()


func _paint_raid(b: Hit) -> void:
	P.stamp(b, "parch_raid")
	var fight: bool = hud._field._battle
	P.label(b, Vector2(13, 24), "남은 적 %d" % _deployments if fight else "오늘 밤", 19, P.INK, 800, -1)
	P.label(b, Vector2(283, 24), _countdown, 14, P.RUST, 0, 1)
	if _enemies.is_empty():
		P.label(b, Vector2(13, 59), "오늘 밤은 조용하다" if not fight else "다음 습격 대기" if not _countdown.is_empty() else "주변에 적이 없다", 14, P.BROWN, 0, -1)
	for i in _enemies.size():
		var n: int = _enemies[i][1]
		if not fight:   # 예보는 종류가 셋뿐이라 이름까지 적는다
			P.image(b, _enemies[i][0], Vector2(35 + 88 * i, 57), 38)
			P.label(b, Vector2(57 + 88 * i, 50), str(_enemies[i][2]), 12, P.BROWN, 0, -1)
			P.label(b, Vector2(57 + 88 * i, 66), str(n), 15, P.INK, 700, -1)
			continue
		var x := 27 + 56 * i
		P.image(b, _enemies[i][0], Vector2(x, 56), 41 if n < 100 else 35)
		P.label(b, Vector2(x + (17 if n < 100 else 13), 70), str(n), 14, P.INK, 700, -1)
