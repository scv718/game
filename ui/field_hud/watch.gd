extends Control

## 시간과 진지의 방향은 게임에서 그대로 읽는다. 화면 위쪽 성문은 월드 -X다.
const P := preload("res://ui/field_hud/ink.gd")
const Hit := preload("res://ui/field_hud/hud_button.gd")
const CLOCK_ORIGIN := Vector2(12, 7.5)
const Town := preload("res://scripts/fortress_layout_3d.gd")
const GATES := ["west_gate", "small_gate", "east_gate"]
## 둥근 표지의 가운데와, 도시 가운데를 표지에 얹는 축척.
const DIAL := Vector2(76, 76)
const TOWN_MIDDLE := Vector2(60, 6)
const DIAL_SCALE := 0.25
## 원화(keep_base)에서 성문 그림만 오려 쓴다(옛 팔각 성벽은 덮는다).
const GATE_ART := Rect2(132, 36, 40, 40)
const SPEEDS := [GameTime.TIME_SCALE_PAUSE, GameTime.TIME_SCALE_1X, GameTime.TIME_SCALE_2X]
const STOCK := ["gold", "wood", "stone", "food", "meal"]
const ITEMS := ["gold", "wood", "stone", "crop", "meal"]
var hud
var clock: Hit
var resources: Hit
var dial: Hit
var gate_plate: Hit    # 정문
var small_plate: Hit   # 작은 문
var alert_plate: Hit   # 거점이나 뒷문이 상했을 때만
var people: Hit
var worker: Hit
var speeds: Array[Hit] = []
var _phase := ""
var _progress := 0.0
var _left := 0.0
var _surge := -1.0
var _gates: Array = []
var _keep := {}   # 거점이 맞았을 때만. 무너지면 지는 곳이라 성문보다 먼저 알린다
var _dots := PackedVector2Array()
var _icons: Array[Texture2D] = []


func _init(owner_hud) -> void:
	hud = owner_hud
	name = "Watch"
	mouse_filter = MOUSE_FILTER_IGNORE
	clock = Hit.new(self, "Clock", CLOCK_ORIGIN, Vector2(312, 144), _paint_clock, hud._toggle_left)
	P.cast_shadow(clock, "clock_night_front")
	for i in 3:
		var b := Hit.new(clock, "Pace%d" % i, Vector2(188 + i * 31.5, 102), Vector2(31, 33),
				_paint_speed.bind(i), _set_speed.bind(i))
		var note: String = ["일시정지 · Space", "보통 속도", "두 배속"][i]
		b.describe(note, note)
		speeds.append(b)
	resources = Hit.new(self, "Stores", Vector2(21, 156), Vector2(294, 39), _paint_stock)
	P.cast_shadow(resources, "strip_resource")
	for item in ITEMS:
		_icons.append(hud._icon("items/" + item))
	dial = Hit.new(self, "Stronghold", Vector2.ZERO, Vector2(152, 148), _paint_keep, _visit)
	P.cast_shadow(dial, "keep_base")
	gate_plate = _add_plate("Gate")
	small_plate = _add_plate("SmallGate")
	alert_plate = _add_plate("Alert")
	people = Hit.new(self, "Personnel", Vector2.ZERO, Vector2(144, 57), _paint_people, hud.toggle_squad_window)
	P.cast_shadow(people, "plate_workers")
	people.describe("병사", "부대 편성 · U")
	worker = Hit.new(people, "Workers", Vector2.ZERO, Vector2(144, 29), Callable(), hud.toggle_workers)
	worker.mouse_entered.connect(people.queue_redraw)
	worker.mouse_exited.connect(people.queue_redraw)
	worker.button_down.connect(people.queue_redraw)
	worker.button_up.connect(people.queue_redraw)


func _add_plate(tag: String) -> Hit:
	var b := Hit.new(self, tag, Vector2.ZERO, Vector2(120, 30), Callable(), _toggle_gates)
	b._draw_face = _paint_gate
	P.cast_shadow(b, "plate_gate")
	return b


func layout(width: float, battle: bool) -> void:
	dial.position = Vector2(roundf(width) - 169, 17)
	people.position = Vector2(dial.position.x + 4, 165)
	gate_plate.position = Vector2(dial.position.x + 16, 165)
	people.visible = not battle
	small_plate.position = gate_plate.position + Vector2(0, 33)
	alert_plate.position = gate_plate.position - Vector2(126, 0)
	gate_plate.visible = battle
	small_plate.visible = battle
	alert_plate.visible = battle and alert_plate.data.has("line")
	resources.visible = not battle and not hud._left_folded and not hud.elites_visible()


func refresh(battle: bool) -> void:
	var night := GameTime.get_phase() == GameTime.Phase.NIGHT
	_phase = "clock_night" if night else "clock_day"
	_progress = clampf(GameTime.get_phase_progress(), 0.0, 1.0)
	_left = maxf(0.0, GameTime.get_phase_duration() - GameTime.get_phase_elapsed())
	_surge = -1.0
	if battle and night:
		var spawner := get_tree().get_first_node_in_group("first_encounter_spawner_3d")
		if spawner and spawner.has_method("surge_status"):
			var info: Dictionary = spawner.surge_status()
			if info.total > 0 and info.next_in >= 0:
				_surge = clampf(_progress + float(info.next_in) / maxf(1.0, GameTime.get_phase_duration()), 0, 1)
	clock.data.dawn = battle and not night
	var summary: String = hud.time_label.text if battle else hud.time_label.tooltip_text
	var fold := "정보 펼치기" if hud._left_folded or hud.folded else "정보 접기"
	clock.describe(hud.date_label.text + " " + hud.time_label.text, (summary + "\n" + fold).strip_edges())
	clock.queue_redraw()
	_mark_speed()
	_read_gates(battle)
	if not battle:
		var counts: Array[int] = []
		var lines := PackedStringArray()
		for id in STOCK:
			var n: int = hud._resource_amount(id)
			counts.append(n)
			var gain: int = hud._dawn_stock.get(id, [0, 0])[1]
			lines.append("%s  %d" % [hud.RESOURCE_NAMES[id], n] + ("  (+%d)" % gain if gain > 0 else ""))
		if hud._food_days() >= 0:
			lines.append("식량  " + hud.food_label.text)
		resources.data.counts = counts
		resources.describe("마을 재고", "\n".join(lines))
		resources.queue_redraw()
		var count := WorkerRoster.get_count()
		people.data.workers = "%d / %d" % [count, WorkerRoster.get_worker_capacity()]
		people.data.troops = hud.squad_label.text
		worker.describe("일꾼", "일꾼 %d명 · 여관 정원 %d명\n%s" % [count, WorkerRoster.get_worker_capacity(), hud.worker_button.tooltip_text])
		people.queue_redraw()


func _set_speed(i: int) -> void:
	GameTime.set_time_scale(SPEEDS[i])
	_mark_speed()


func _mark_speed() -> void:
	for i in speeds.size():
		speeds[i].set_on(is_equal_approx(GameTime.get_time_scale(), SPEEDS[i]))


func _paint_clock(b: Hit) -> void:
	if _phase.is_empty():
		return
	P.stamp(b, _phase + "_sky")
	P.center(b, _phase + "_body", Vector2(51 + 210 * _progress, 56 - 18 * sin(PI * _progress)))
	P.stamp(b, _phase + "_front")
	var snap := CLOCK_ORIGIN - b.position
	P.stamp(b, "clock_track_empty", snap + Vector2(30, 94.5))
	var w := roundf(248 * _progress)
	if w > 0:
		b.draw_texture_rect_region(P.art("clock_track_fill"), Rect2((snap + Vector2(31.5, 96)).round(), Vector2(w, 4)), Rect2(0, 0, w * 2, 8))
	if _surge >= 0:
		P.center(b, "clock_raid_mark", Vector2(30 + 252 * _surge, 98))
	var day := GameTime.get_day_number()
	P.label(b, Vector2(31, 118), "%d일차" % day, 25 if day < 10 else (20 if day < 100 else (16 if day < 1000 else 14)), P.CREAM, 800, -1, 1, 74)
	var desc := "해 뜰 때까지" if _phase == "clock_night" else "해 질 때까지"
	P.label(b, Vector2(108, 111), "교전 중" if b.data.dawn else desc, 14, P.DIM, 0, -1)
	P.label(b, Vector2(108, 126), P.duration(_left), 15, P.CREAM, 700, -1)


func _paint_speed(b: Hit, i: int) -> void:
	var center := Vector2(16, 16)
	P.center(b, "disc_11" + ("_on" if b.active else "") + b.suffix(), center)
	var c := Color("ffe9b0") if b.active else Color("b9a988")
	var y := 1 if b.button_pressed else 0
	if i == 0:
		for x in [11, 17]:
			b.draw_rect(Rect2(x, 10 + y, 3, 12), c)
	else:
		for x in ([13] if i == 1 else [10, 16]):
			b.draw_colored_polygon(PackedVector2Array([Vector2(x, 10 + y), Vector2(x + 6, 16 + y), Vector2(x, 22 + y)]), c)


func _paint_stock(b: Hit) -> void:
	P.stamp(b, "strip_resource")
	if not b.data.has("counts"):
		return
	for i in 5:
		var n: int = b.data.counts[i]
		var value := P.short_count(n)
		var face := 700 if P.width(value, 14, 700) <= 33 else 0
		var wide := P.width(value, 14, face) > 28
		var x := 9.0 + 55.0 * i
		P.image(b, _icons[i], Vector2(x + (9 if wide else 10), 19), 18 if wide else 21)
		P.label(b, Vector2(x + (19 if wide else 24), 20), value, 14, P.CREAM, face, -1)


func _paint_people(b: Hit) -> void:
	P.stamp(b, "plate_workers")
	if b.data.is_empty():
		return
	for i in 2:
		var target: Hit = worker if i == 0 else b
		var y := 18 + i * 20
		if target.is_hovered() or (i == 0 and hud.workers_open):
			b.draw_rect(Rect2(9, y - 9, 126, 19), Color("f9dfb326") if not target.button_pressed else Color("130c1260"))
		P.label(b, Vector2(16, y), "일꾼" if i == 0 else "병사", 14, P.DIM, 0, -1)
		P.label(b, Vector2(127, y), b.data.workers if i == 0 else b.data.troops, 14, P.CREAM, 700, 1)


func _read_gates(battle: bool) -> void:
	_gates.clear()
	var lines := PackedStringArray()
	for i in GATES.size():
		var g := DefensePosts3D.gate_of(get_tree(), GATES[i])
		var ratio := clampf(float(g.current_hp) / maxf(1.0, g.max_hp), 0, 1) if is_instance_valid(g) else 1.0
		var broken: bool = is_instance_valid(g) and g.is_breached()
		var stage := "fallen" if broken else ("danger" if ratio < 0.50 else ("warn" if ratio < 1.0 else ""))
		var value := "붕괴" if broken else "%d%%" % clampi(roundi(ratio * 100), 1, 99 if ratio < 1.0 else 100)
		var text := DefensePosts3D.name_of(GATES[i]) + " " + value
		_gates.append({"stage": stage, "label": text})
		lines.append(text)
	_keep = {}
	var core = hud._defense_core()
	if core != null:
		var text := "거점 %d/%d" % [core.current_hp, core.max_hp]
		lines.append(text)
		if core.current_hp < core.max_hp:
			_keep = {"stage": "danger", "label": text}
	_dots.clear()
	if battle:
		# 같은 칸에 겹친 적은 한 점으로 표시한다.
		for foe in get_tree().get_nodes_in_group("enemies_3d"):
			if not is_instance_valid(foe) or not foe.get("alive"):
				continue
			var v := (_on_dial(Vector2(foe.global_position.x, foe.global_position.z)) - DIAL).limit_length(63.0).snapped(Vector2(7, 7))
			if v not in _dots:
				_dots.append(v)
	dial.describe("성문으로 이동", "\n".join(lines) + "\n성문을 누르면 그곳을 봅니다")
	gate_plate.data.line = _gates[0]
	small_plate.data.line = _gates[1]
	alert_plate.data.erase("line")
	if not _keep.is_empty():
		alert_plate.data.line = _keep
	elif not _gates[2].stage.is_empty():
		alert_plate.data.line = _gates[2]
	alert_plate.visible = battle and alert_plate.data.has("line")
	for b: Hit in [gate_plate, small_plate, alert_plate]:
		if b.data.has("line"):
			b.describe(b.data.line.label, "성문 열기 · 닫기")
		b.queue_redraw()
	dial.queue_redraw()


## 월드 (x, z) → 표지 위 자리. 화면처럼 -x가 위, -z가 오른쪽이다.
static func _on_dial(p: Vector2) -> Vector2:
	var d := p - TOWN_MIDDLE
	return DIAL + Vector2(-d.y, d.x) * DIAL_SCALE


static func _gate_spot(i: int) -> Vector2:
	return _on_dial(Town.GATES[GATES[i].trim_suffix("_gate")].at)


func _paint_keep(b: Hit) -> void:
	P.stamp(b, "keep_base")
	b.draw_circle(DIAL, 61.5, Color("27352f"), true, -1, true)
	var wall := PackedVector2Array(Town.TOWN_WALL.map(_on_dial))
	b.draw_colored_polygon(wall, Color("537546"))
	var keep := _on_dial(Town.POST_POINTS["manor"])
	for i in GATES.size():
		b.draw_line(_gate_spot(i), Vector2(_gate_spot(i).x, keep.y), Color("b79b70"), 3.0, true)
	wall.append(wall[0])
	b.draw_polyline(wall, P.BLACK, 6.0, true)
	b.draw_polyline(wall, Color("9597b3"), 3.5, true)
	for t in Town.TOWERS:
		var box := Rect2((_on_dial(t[0]) - Vector2(3.5, 3.5)).round(), Vector2(7, 7))
		b.draw_rect(box, P.BLACK)
		b.draw_rect(box.grow(-1), Color("5d80cf"))
	b.draw_rect(Rect2(keep + Vector2(-8, -3), Vector2(16, 14)), P.BLACK)
	b.draw_rect(Rect2(keep + Vector2(-7, -2), Vector2(14, 12)), Color("4a6fc0"))
	b.draw_rect(Rect2(keep + Vector2(-2, 4), Vector2(4, 6)), P.BLACK)
	b.draw_colored_polygon(PackedVector2Array([keep + Vector2(-12, 0), keep + Vector2(0, -14), keep + Vector2(12, 0)]), P.BLACK)
	b.draw_colored_polygon(PackedVector2Array([keep + Vector2(-9, -1), keep + Vector2(0, -12), keep + Vector2(9, -1)]), Color("86a9f0"))
	for i in _gates.size():
		var level: String = _gates[i].stage
		if level.is_empty():
			var at := (_gate_spot(i) - Vector2(10, 10)).round()
			for cut in [Vector2(2, 0), Vector2(0, 2)]:   # 둥근 모서리 밖의 바탕은 빼고 옮긴다
				b.draw_texture_rect_region(P.art("keep_base"), Rect2(at + cut, Vector2(20, 20) - cut * 2), Rect2(GATE_ART.position + cut * 2, GATE_ART.size - cut * 4))
		else:
			P.center(b, "keep_gate_" + level, _gate_spot(i))
	for v in _dots:
		P.center(b, "keep_foe", v + DIAL)


func _paint_gate(b: Hit) -> void:
	if not b.data.has("line"):
		return
	var line: Dictionary = b.data.line
	P.stamp(b, "plate_gate", Vector2.ZERO, Color(1.18, 1.18, 1.18) if b.is_hovered() or hud.gates_open else Color.WHITE)
	var c := Color("ff9782") if line.stage in ["danger", "fallen"] else P.CREAM
	P.label(b, Vector2(60, 15), line.label, 14, c)


func _toggle_gates() -> void:
	hud.gates_open = not hud.gates_open
	hud._layout()


func _visit() -> void:
	var goal: Vector2 = Town.POST_POINTS["manor"]
	var near := dial.press_pos.distance_to(_on_dial(goal))
	for i in GATES.size():
		var d := dial.press_pos.distance_to(_gate_spot(i))
		if d < near:
			near = d
			goal = Town.GATES[GATES[i].trim_suffix("_gate")].at
	hud._center_on(Vector3(goal.x, 0, goal.y))
