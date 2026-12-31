extends Control

## 시간과 진지의 방향은 게임에서 그대로 읽는다. 화면 위쪽 성문은 월드 -X다.
const P := preload("res://ui/field_hud/ink.gd")
const Hit := preload("res://ui/field_hud/hud_button.gd")
const CLOCK_ORIGIN := Vector2(12, 7.5)
const GATES := ["west_gate", "north_gate", "east_gate", "south_gate"]
const PATCH := [Vector2(66, 18), Vector2(114, 66), Vector2(66, 114), Vector2(18, 66)]
const SPEEDS := [GameTime.TIME_SCALE_PAUSE, GameTime.TIME_SCALE_1X, GameTime.TIME_SCALE_2X]
const STOCK := ["gold", "wood", "stone", "food", "meal"]
const ITEMS := ["gold", "wood", "stone", "crop", "meal"]
var hud
var clock: Hit
var resources: Hit
var dial: Hit
var gate_plate: Hit
var people: Hit
var worker: Hit
var speeds: Array[Hit] = []
var _phase := ""
var _progress := 0.0
var _left := 0.0
var _surge := -1.0
var _gates: Array = []
var _chosen_gate := 0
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
	gate_plate = Hit.new(self, "Gate", Vector2.ZERO, Vector2(120, 30), _paint_gate, _toggle_gates)
	P.cast_shadow(gate_plate, "plate_gate")
	people = Hit.new(self, "Personnel", Vector2.ZERO, Vector2(144, 57), _paint_people, hud.toggle_squad_window)
	P.cast_shadow(people, "plate_workers")
	people.describe("병사", "부대 편성 · U")
	worker = Hit.new(people, "Workers", Vector2.ZERO, Vector2(144, 29), Callable(), hud.toggle_workers)
	worker.mouse_entered.connect(people.queue_redraw)
	worker.mouse_exited.connect(people.queue_redraw)
	worker.button_down.connect(people.queue_redraw)
	worker.button_up.connect(people.queue_redraw)


func layout(width: float, battle: bool) -> void:
	dial.position = Vector2(roundf(width) - 169, 17)
	people.position = Vector2(dial.position.x + 4, 165)
	gate_plate.position = Vector2(dial.position.x + 16, 165)
	people.visible = not battle
	gate_plate.visible = battle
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
	var lowest := 1.01
	_chosen_gate = 0
	var lines := PackedStringArray()
	for i in 4:
		var g := DefensePosts3D.gate_of(get_tree(), GATES[i])
		var ratio := clampf(float(g.current_hp) / maxf(1.0, g.max_hp), 0, 1) if is_instance_valid(g) else 1.0
		var broken: bool = is_instance_valid(g) and g.is_breached()
		var stage := "fallen" if broken else ("danger" if ratio < 0.50 else ("warn" if ratio < 1.0 else ""))
		if ratio < lowest:
			lowest = ratio
			_chosen_gate = i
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
		# x는 화면 세로, -z는 가로. 같은 6px 칸에 겹친 적은 한 점으로 표시한다.
		for foe in get_tree().get_nodes_in_group("enemies_3d"):
			if not is_instance_valid(foe) or not foe.get("alive"):
				continue
			var p: Vector3 = foe.global_position
			var v := Vector2(-p.z, p.x)
			var d := v.length()
			if d < 1.0:
				continue
			v = v.normalized() * minf(65.0, d * 0.47)
			v = v.snapped(Vector2(7, 7))
			if absf(v.x) <= 7 and absf(v.y) <= 7:
				v.x = signf(v.x + 0.01) * 14
			if v not in _dots:
				_dots.append(v)
	dial.describe("성문으로 이동", "\n".join(lines) + "\n성문을 누르면 그곳을 봅니다")
	gate_plate.describe((_gates[_chosen_gate] if _keep.is_empty() else _keep).label, "성문 열기 · 닫기")
	dial.queue_redraw()
	gate_plate.queue_redraw()


func _paint_keep(b: Hit) -> void:
	P.stamp(b, "keep_base")
	for v in _dots:
		P.center(b, "keep_foe", v + Vector2(76, 76))
	for i in _gates.size():
		var level: String = _gates[i].stage
		if not level.is_empty():
			P.stamp(b, "keep_gate_" + level, PATCH[i])


func _paint_gate(b: Hit) -> void:
	if _gates.is_empty():
		return
	var line: Dictionary = _gates[_chosen_gate] if _keep.is_empty() else _keep
	P.stamp(b, "plate_gate", Vector2.ZERO, Color(1.18, 1.18, 1.18) if b.is_hovered() or hud.gates_open else Color.WHITE)
	var c := Color("ff9782") if line.stage in ["danger", "fallen"] else P.CREAM
	P.label(b, Vector2(60, 15), line.label, 14, c)


func _toggle_gates() -> void:
	hud.gates_open = not hud.gates_open
	hud._layout()


func _visit() -> void:
	var p := dial.press_pos - Vector2(76, 76)
	if p.length() < 23:
		hud._center_on(Vector3.ZERO)
		return
	var i := posmod(roundi(p.angle() / (PI * 0.5)) + 1, 4)
	var gate := DefensePosts3D.gate_of(get_tree(), GATES[i])
	if is_instance_valid(gate):
		hud._center_on(gate.global_position)
