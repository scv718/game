extends Node
## Clock transitions belong to GameTime. This node only requests one edge and
## observes the actors that actually entered the field.
signal feedback(text: String, failed: bool)
signal morning_ready(report: Dictionary)

var board
var clock
var busy := false
var night := 0
var gates := {}
var wounded := {}
var lost := {}
var last_report := {}


func _ready() -> void:
	add_to_group("day_cycle_flow")
	board = get_parent()
	clock = get_node("/root/GameTime")
	clock.phase_changed.connect(_phase)


func _group(key: String) -> Node:
	return get_tree().get_first_node_in_group(key)


func day_status() -> Dictionary:
	var raid = _group("first_encounter_spawner_3d")
	var field: int = raid.lingering_count() if raid else 0
	var total: int = raid.get_enemy_count() if raid else 0
	var waiting: int = maxi(total - field, raid.surge_status().waiting) if raid else 0
	var alerts: Array[String] = []
	var reason := ""
	var count := 0
	var day: bool = clock.get_phase() == clock.Phase.DAY
	var save = _group("save_game_3d")
	if busy or not day:
		reason = "이미 밤이 시작됐습니다"
	elif not raid or (save and not save.is_ready()):
		reason = "마을을 준비하고 있습니다"
	elif get_tree().paused or clock.get_time_scale() <= 0:
		reason = "일시정지를 먼저 해제하세요"
	elif field > 0:
		reason = "마을에 남은 적 %d명을 먼저 막으세요" % field
	if day and is_instance_valid(board.roster):
		var away = board.roster._members_on_dungeon_run()
		var towers := WatchTower3D.garrisoned_ids(get_tree())
		for m in board.roster.get_alive():
			if (
				m.defense_zone != MercenaryData.DefenseZone.NONE
				and not away.has(m.id)
				and not towers.has(m.id)
				and not MercCare3D.TRAITS.in_cure(m)
				and SquadRoster3D.deploys(get_tree(), m.id)
			):
				count += 1
		var squads = _group("squad_roster_3d")
		if squads:
			for s in squads.squads:
				count += s.soldiers
		if count == 0:
			alerts.append("출전할 정예와 부대 병사가 없습니다")
		var prep = _group("night_prep")
		if (
			prep
			and prep.summary().is_empty()
			and (waiting > 0 or get_node("/root/WaveManager").get_nights_until_wave() <= 1)
		):
			alerts.append("오늘 밤 방어 준비가 없습니다 · 함정·기름·식사 등을 확인하세요")
		for gate in board._town_gates():
			if gate.current_hp < gate.max_hp:
				alerts.append("%s 수리가 필요합니다" % DefensePosts3D.gate_name(gate.get_direction()))
				break
		var trip = get_node_or_null("/root/DungeonExpedition")
		if trip and trip.is_active():
			alerts.append("원정 마감으로 미귀환 전리품 일부를 잃습니다")
		if waiting > 0:
			alerts.append("다음 습격에 대기 중인 적 %d명이 합류합니다" % waiting)
	return {
		"can_start": reason.is_empty(),
		"reason": reason,
		"warnings": alerts,
		"defenders": count,
		"waiting": waiting,
		"enemies": field,
		"lingering": field if day else 0,
		"pending": total > 0 or waiting > 0
	}


func request_night(confirmed := false) -> Dictionary:
	var state := day_status()
	if not state.can_start:
		feedback.emit(state.reason, true)
		return {"ok": false, "confirm": false, "message": state.reason}
	if not confirmed and not state.warnings.is_empty():
		return {"ok": false, "confirm": true, "message": "\n".join(state.warnings)}
	# Do not synthesize worker ticks, close expeditions, or dispatch waves by hand.
	busy = true
	var remaining: float = clock.get_phase_duration() - clock.get_phase_elapsed()
	clock.advance((remaining + 0.0000001) / clock.get_time_scale())
	busy = false
	var ok: bool = clock.get_phase() == clock.Phase.NIGHT
	var msg := "밤이 시작됐습니다" if ok else "시간 전환 중입니다"
	feedback.emit(msg, not ok)
	return {"ok": ok, "confirm": false, "message": msg}


func _phase(phase: int, day: int) -> void:
	if phase == clock.Phase.NIGHT:
		night = day
		gates.clear()
		wounded.clear()
		lost.clear()
		last_report.clear()
		for g in board._town_gates():
			gates[g.get_direction()] = g.current_hp
		_watch.call_deferred(day)
	elif night == day - 1 and night > 0:
		var finished := night
		night = 0
		_report.call_deferred(finished)


func _watch(day: int) -> void:
	if day != night:
		return
	for a in get_tree().get_nodes_in_group("mercenaries_3d"):
		if a is MercenaryActor3D and a.alive:
			var id := a.get_instance_id()
			if not a.hit_taken.is_connected(_hit):
				a.hit_taken.connect(_hit.bind(id))
			if not a.died.is_connected(_death):
				a.died.connect(_death)


func _hit(amount: int, id: int) -> void:
	if night > 0 and amount > 0:
		wounded[id] = true


func _death(actor: Node) -> void:
	if night > 0:
		lost[actor.get_instance_id()] = true
		wounded.erase(actor.get_instance_id())


func _report(day: int) -> void:
	if clock.get_phase() != clock.Phase.DAY or clock.get_day_number() != day + 1:
		return
	var key := "west"
	var damage := 0
	for g in board._town_gates():
		var dir: String = g.get_direction()
		var loss: int = gates.get(dir, g.current_hp) - g.current_hp
		if loss > damage:
			key = dir
			damage = loss
	var target := key + "_gate"
	var gate = DefensePosts3D.gate_of(get_tree(), target)
	if not gate:
		return
	var state := day_status()
	var label := DefensePosts3D.gate_name(key)
	var action := label + (" 수리" if gate.current_hp < gate.max_hp else " 배치 확인")
	if state.lingering > 0:
		action = "남은 적 보기"
		target = "lingering"
	last_report = {
		"day": day,
		"gate_name": label,
		"gate_damage": damage,
		"gate_hp": gate.current_hp,
		"gate_max": gate.max_hp,
		"wounded": wounded.size(),
		"lost": lost.size(),
		"pending": state.pending,
		"lingering": state.lingering,
		"action": action,
		"target": target
	}
	morning_ready.emit(last_report)


func focus_report_target(id: String) -> void:
	if id == "lingering":
		for enemy in get_tree().get_nodes_in_group("enemies_3d"):
			if enemy is EnemyActor3D and enemy.alive:
				board._center_on(enemy.global_position)
				return
		id = "west_gate"
	var gate = DefensePosts3D.gate_of(get_tree(), id)
	if gate:
		board.select_structure(gate)
		board._center_on(gate.global_position)
