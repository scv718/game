extends Node

## 치료소·목욕탕 진행 (autoload VillageCare, 2026-11-24). 규칙과 수치는 MercCare3D.
## - 낮에만: 병상의 용병은 1분에 최대 체력의 50~80%(치료소 레벨)를 회복, 다 나으면 저절로 일어난다.
## - 목욕은 BATH_TIME초 뒤 피로가 풀린다(무료).
## - 밤이 되면 병상·목욕탕을 비운다(모두 방어에 나선다). 못 다 씻은 피로는 남는다.
## - 아침: 다친 용병은 최대 체력의 30%를 저절로 회복한다(밤 전투 체력을 저장한 뒤 처리하도록 한 프레임 미룬다).

signal changed

## 병상 회복은 정수 체력이라 소수점을 쌓아 둔다(merc id → 남은 소수).
var _heal_carry: Dictionary = {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE
	var time := _time()
	if time != null:
		time.phase_changed.connect(_on_phase_changed)


func _time() -> Node:
	return get_node_or_null("/root/GameTime")


func _roster() -> Node:
	return get_node_or_null("/root/MercenaryRoster")


func _mercs() -> Array:
	var roster := _roster()
	return roster.get_alive() if roster != null else []


func _is_day() -> bool:
	var time := _time()
	return time == null or time.get_phase() == time.Phase.DAY


func _process(delta: float) -> void:
	var time := _time()
	if time == null or not _is_day():
		return
	step(delta / maxf(Engine.time_scale, 0.0001) * time.get_time_scale())


## 낮 시간을 seconds만큼 흘린다(_process가 부르고, 테스트가 직접 부른다).
func step(seconds: float) -> void:
	if seconds <= 0.0 or not _is_day():
		return
	var any := false
	var rate: float = MercCare3D.HEAL_PER_MIN.get(MercCare3D.level(get_tree(), MercCare3D.INFIRMARY), 0.5) / 60.0
	var heal_ok := MercCare3D.usable(get_tree(), MercCare3D.INFIRMARY)
	for m in MercCare3D.patients(_mercs()):
		if not heal_ok:
			break
		var gain := float(m.max_hp) * rate * seconds * (MercCare3D.TRAITS.N.bed if MercCare3D.TRAITS.of(m).has("quick_heal") else 1.0) + float(_heal_carry.get(m.id, 0.0))
		var whole := floori(gain)
		_heal_carry[m.id] = gain - whole
		if whole > 0:
			MercCare3D.set_hp(m, MercCare3D.hp(m) + whole)
			any = true
		if not MercCare3D.is_wounded(m):
			m.remove_meta(MercCare3D.IN_BED)
			_heal_carry.erase(m.id)
			any = true
	if MercCare3D.usable(get_tree(), MercCare3D.BATHHOUSE):
		for m in MercCare3D.bathers(_mercs()):
			var left := float(m.get_meta(MercCare3D.BATH_LEFT)) - seconds
			if left <= 0.0:
				m.remove_meta(MercCare3D.BATH_LEFT)
				if m.has_meta(MercCare3D.FATIGUE):
					m.remove_meta(MercCare3D.FATIGUE)
			else:
				m.set_meta(MercCare3D.BATH_LEFT, left)
			any = true
	if any:
		changed.emit()


# ── 병상 ─────────────────────────────────────────────────────

func _merc(id: String) -> MercenaryData:
	var roster := _roster()
	return roster.get_mercenary(id) if roster != null else null


func _away(id: String) -> bool:
	var ex := get_node_or_null("/root/DungeonExpedition")
	return ex != null and ex.away_ids().has(id)


func bed_block(id: String) -> String:
	var m := _merc(id)
	if m == null or not m.alive:
		return "없는 용병입니다"
	if not _is_day():
		return "밤에는 모두 방어에 나섭니다"
	if MercCare3D.find(get_tree(), MercCare3D.INFIRMARY) == null:
		return "치료소가 없습니다"
	if not MercCare3D.usable(get_tree(), MercCare3D.INFIRMARY):
		return "치료소가 무너졌습니다"
	if MercCare3D.in_bed(m):
		return "이미 누워 있습니다"
	if MercCare3D.TRAITS.in_cure(m):
		return "치료받는 중입니다"
	if not MercCare3D.is_wounded(m):
		return "다치지 않았습니다"
	if _away(id):
		return "원정 중입니다"
	if MercCare3D.in_bath(m):
		return "목욕 중입니다"
	if MercCare3D.patients(_mercs()).size() >= MercCare3D.bed_count(get_tree()):
		return "병상이 모두 찼습니다"
	return ""


func put_in_bed(id: String) -> String:
	var reason := bed_block(id)
	if reason == "":
		_merc(id).set_meta(MercCare3D.IN_BED, true)
		changed.emit()
	return reason


func leave_bed(id: String) -> void:
	var m := _merc(id)
	if m != null and m.has_meta(MercCare3D.IN_BED):
		m.remove_meta(MercCare3D.IN_BED)
		_heal_carry.erase(id)
		changed.emit()


# ── 목욕 ─────────────────────────────────────────────────────

func bath_block(id: String) -> String:
	var m := _merc(id)
	if m == null or not m.alive:
		return "없는 용병입니다"
	if not _is_day():
		return "밤에는 모두 방어에 나섭니다"
	if MercCare3D.find(get_tree(), MercCare3D.BATHHOUSE) == null:
		return "목욕탕이 없습니다"
	if not MercCare3D.usable(get_tree(), MercCare3D.BATHHOUSE):
		return "목욕탕이 무너졌습니다"
	if MercCare3D.in_bath(m):
		return "이미 씻는 중입니다"
	if not MercCare3D.is_fatigued(m):
		return "피로하지 않습니다"
	if _away(id):
		return "원정 중입니다"
	if MercCare3D.in_bed(m) or MercCare3D.TRAITS.in_cure(m):
		return "치료소에 누워 있습니다"
	if MercCare3D.bathers(_mercs()).size() >= MercCare3D.bath_count(get_tree()):
		return "자리가 모두 찼습니다"
	return ""


func start_bath(id: String) -> String:
	var reason := bath_block(id)
	if reason == "":
		_merc(id).set_meta(MercCare3D.BATH_LEFT, float(MercCare3D.BATH_TIME.get(MercCare3D.level(get_tree(), MercCare3D.BATHHOUSE), 20.0)))
		changed.emit()
	return reason


# ── 낮·밤 ────────────────────────────────────────────────────

func _on_phase_changed(phase: int, _day: int) -> void:
	var time := _time()
	if time == null:
		return
	if phase == time.Phase.NIGHT:
		# 밤: 모두 일어나 방어에 나선다. 못 다 씻은 사람의 피로는 남는다.
		for m in _mercs():
			if m.has_meta(MercCare3D.IN_BED):
				m.remove_meta(MercCare3D.IN_BED)
			if m.has_meta(MercCare3D.BATH_LEFT):
				m.remove_meta(MercCare3D.BATH_LEFT)
		_heal_carry.clear()
		changed.emit()
	else:
		_morning.call_deferred()


func _morning() -> void:
	MercCare3D.morning_recover(_mercs())
	MercCare3D.TRAITS.morning(get_tree(), _mercs(), _time().get_day_number())
	changed.emit()
